// "Copiar biblioteca a la tele": sends the phone's NZB library to a paired
// Marea TV in signed batches. The TV keeps its own copy (it dedupes by
// segments and manifest), so it can play everything without the phone.
// Only NZB files and their manifests travel; never credentials.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'remote_client.dart';
import 'remote_protocol.dart';
import 'send_to_tv.dart';

/// Remembers which files were already copied to each TV, so a later copy
/// only sends what is new or changed. Holds file paths only (no secrets).
class LibrarySyncLedger {
  LibrarySyncLedger({this.directory});

  /// Test override; defaults to the app support folder.
  final Directory? directory;

  Future<File> _file(String tvId) async {
    final sep = Platform.pathSeparator;
    final root = directory ??
        Directory('${(await getApplicationSupportDirectory()).path}${sep}remote');
    await root.create(recursive: true);
    final safe = tvId.replaceAll(RegExp(r'[^0-9A-Za-z_-]'), '_');
    return File('${root.path}${sep}library_sent_$safe.json');
  }

  Future<Set<String>> load(String tvId) async {
    try {
      final value = jsonDecode(await (await _file(tvId)).readAsString());
      if (value is List) return value.whereType<String>().toSet();
    } catch (_) {}
    return <String>{};
  }

  Future<void> save(String tvId, Set<String> stamps) async {
    final file = await _file(tvId);
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(jsonEncode(stamps.toList()), flush: true);
    await temp.rename(file.path);
  }

  Future<void> clear(String tvId) async {
    try {
      await (await _file(tvId)).delete();
    } catch (_) {}
  }
}

/// Progress and outcome of one copy.
class LibrarySyncReport {
  /// Titles in the phone library.
  int total = 0;

  /// Titles already copied in an earlier run (not sent again).
  int skipped = 0;

  /// Titles to send in this run.
  int pending = 0;

  /// Titles sent so far in this run.
  int sent = 0;

  /// New titles saved on the TV.
  int added = 0;

  /// Titles the TV already had, or that were removed there on purpose.
  int known = 0;

  /// Unreadable or oversized files (left out).
  int failed = 0;

  bool cancelled = false;
}

/// Copies library files to [tv] in batches the receiver accepts.
class LibrarySync {
  LibrarySync({required this.client, required this.tv, LibrarySyncLedger? ledger})
      : ledger = ledger ?? LibrarySyncLedger();

  final MareaRemoteClient client;
  final PairedTv tv;
  final LibrarySyncLedger ledger;

  static Future<String?> _stamp(String nzbPath) async {
    try {
      final nzb = await File(nzbPath).stat();
      if (nzb.type == FileSystemEntityType.notFound) return null;
      final manifest =
          await File('${nzbPath.substring(0, nzbPath.length - 4)}.manifest.json').stat();
      final m = manifest.type == FileSystemEntityType.notFound
          ? '-'
          : '${manifest.size}:${manifest.modified.millisecondsSinceEpoch}';
      return '$nzbPath|${nzb.size}:${nzb.modified.millisecondsSinceEpoch}|$m';
    } catch (_) {
      return null;
    }
  }

  /// Sends every title in [nzbPaths] the TV has not received yet. Progress is
  /// saved after each batch, so an interrupted copy resumes where it stopped.
  /// Throws [RemoteException] or a network error when the TV stops answering.
  Future<LibrarySyncReport> run(
    List<String> nzbPaths, {
    bool resendAll = false,
    void Function(LibrarySyncReport report)? onProgress,
    bool Function()? cancelled,
  }) async {
    final report = LibrarySyncReport();
    final paths = nzbPaths.where((p) => p.toLowerCase().endsWith('.nzb')).toSet().toList();
    report.total = paths.length;
    final sent = resendAll ? <String>{} : await ledger.load(tv.id);
    final todo = <(String, String)>[];
    for (final path in paths) {
      final stamp = await _stamp(path);
      if (stamp == null) {
        report.failed++;
      } else if (sent.contains(stamp)) {
        report.skipped++;
      } else {
        todo.add((path, stamp));
      }
    }
    report.pending = todo.length;
    onProgress?.call(report);

    final batch = <RemoteLibraryFile>[];
    final stamps = <String>[];
    var bytes = 0;

    Future<void> flush() async {
      if (batch.isEmpty) return;
      RemoteLibraryReply reply;
      try {
        reply = await client.importLibrary(tv, batch);
      } on RemoteException catch (error) {
        if (error.status == 401 || error.status == 413) rethrow;
        await Future<void>.delayed(const Duration(seconds: 1));
        reply = await client.importLibrary(tv, batch);
      } on IOException {
        await Future<void>.delayed(const Duration(seconds: 1));
        reply = await client.importLibrary(tv, batch);
      } on TimeoutException {
        await Future<void>.delayed(const Duration(seconds: 1));
        reply = await client.importLibrary(tv, batch);
      }
      report
        ..added += reply.added
        ..known += reply.known
        ..sent += batch.length;
      sent.addAll(stamps);
      await ledger.save(tv.id, sent);
      batch.clear();
      stamps.clear();
      bytes = 0;
      onProgress?.call(report);
    }

    for (final (path, stamp) in todo) {
      if (cancelled?.call() ?? false) {
        report.cancelled = true;
        return report;
      }
      final Uint8List nzb;
      String? manifest;
      try {
        nzb = await File(path).readAsBytes();
        final sidecar = File('${path.substring(0, path.length - 4)}.manifest.json');
        if (await sidecar.exists()) manifest = await sidecar.readAsString();
      } catch (_) {
        report.failed++;
        continue;
      }
      if (nzb.isEmpty || nzb.length > kRemoteMaxNzbBytes) {
        report.failed++;
        continue;
      }
      if (batch.isNotEmpty &&
          (bytes + nzb.length > kRemoteLibraryBatchBytes ||
              batch.length >= kRemoteLibraryBatchItems)) {
        await flush();
      }
      batch.add(RemoteLibraryFile(
        nzbName: path.split(RegExp(r'[\\/]')).last,
        nzb: nzb,
        manifest: manifest,
      ));
      stamps.add(stamp);
      bytes += nzb.length;
    }
    if (cancelled?.call() ?? false) {
      report.cancelled = true;
      return report;
    }
    await flush();
    return report;
  }
}

String _t(BuildContext context, String es, String en) =>
    Localizations.localeOf(context).languageCode == 'es' ? es : en;

/// Picks a Marea TV (pairing if needed) and copies the library to it.
Future<void> showCopyLibraryToTv(
  BuildContext context, {
  required Future<List<String>> Function() nzbPaths,
  LibrarySyncLedger? ledger,
}) async {
  final client = SendToTv.clientFactory();
  final tv = await pickMareaTv(context, client);
  if (tv == null || !context.mounted) return;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _CopyLibraryDialog(
      sync: LibrarySync(client: client, tv: tv, ledger: ledger),
      nzbPaths: nzbPaths,
    ),
  );
}

class _CopyLibraryDialog extends StatefulWidget {
  const _CopyLibraryDialog({required this.sync, required this.nzbPaths});

  final LibrarySync sync;
  final Future<List<String>> Function() nzbPaths;

  @override
  State<_CopyLibraryDialog> createState() => _CopyLibraryDialogState();
}

class _CopyLibraryDialogState extends State<_CopyLibraryDialog> {
  LibrarySyncReport? _report;
  bool _running = false;
  bool _cancel = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  Future<void> _start({bool resendAll = false}) async {
    setState(() {
      _running = true;
      _cancel = false;
      _error = null;
      _report = null;
    });
    try {
      final paths = await widget.nzbPaths();
      final report = await widget.sync.run(
        paths,
        resendAll: resendAll,
        cancelled: () => _cancel || !mounted,
        onProgress: (report) {
          if (mounted) setState(() => _report = report);
        },
      );
      if (mounted) setState(() => _report = report);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  String _errorText(BuildContext context) {
    final error = _error;
    if (error is RemoteException && error.status == 401 && error.message == 'clock') {
      return _t(context,
          'La hora de la tele y la del teléfono no coinciden. Ajusta la fecha y hora automáticas en la tele y reintenta.',
          'The TV and phone clocks differ. Turn on automatic date and time on the TV and try again.');
    }
    if (error is RemoteException && error.status == 401) {
      return _t(context,
          'La tele ya no reconoce este teléfono. Olvídala en la lista y vuelve a emparejarla.',
          'The TV no longer recognises this phone. Forget it in the list and pair again.');
    }
    return _t(context,
        'Se ha cortado la conexión con ${widget.sync.tv.name}. Lo ya copiado se conserva; '
            'comprueba que Marea sigue abierta en la tele y reintenta.',
        'Lost the connection to ${widget.sync.tv.name}. What was copied is kept; '
            'make sure Marea is still open on the TV and try again.');
  }

  @override
  Widget build(BuildContext context) {
    final report = _report;
    final tvName = widget.sync.tv.name;
    final Widget body;
    if (_error != null) {
      body = Text(_errorText(context));
    } else if (_running) {
      final pending = report?.pending ?? 0;
      final done = report?.sent ?? 0;
      body = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        LinearProgressIndicator(value: pending == 0 ? null : done / pending),
        const SizedBox(height: 12),
        Text(report == null
            ? _t(context, 'Preparando la biblioteca…', 'Preparing the library…')
            : _cancel
                ? _t(context, 'Terminando el lote en curso…', 'Finishing the current batch…')
                : _t(context, 'Enviando $done de $pending títulos…', 'Sending $done of $pending titles…')),
      ]);
    } else {
      final r = report ?? LibrarySyncReport();
      final lines = <String>[
        if (r.cancelled) _t(context, 'Copia detenida. Lo enviado se conserva.', 'Copy stopped. What was sent is kept.'),
        if (!r.cancelled && r.pending == 0)
          _t(context, 'La tele ya tenía toda tu biblioteca.', 'The TV already had your whole library.'),
        if (r.added > 0) _t(context, 'Nuevos en la tele: ${r.added}', 'New on the TV: ${r.added}'),
        if (r.known > 0) _t(context, 'Ya estaban en la tele: ${r.known}', 'Already on the TV: ${r.known}'),
        if (r.skipped > 0)
          _t(context, 'Copiados en otra ocasión: ${r.skipped}', 'Copied earlier: ${r.skipped}'),
        if (r.failed > 0)
          _t(context, 'No se pudieron leer: ${r.failed}', 'Could not be read: ${r.failed}'),
      ];
      body = Text(lines.join('\n'));
    }
    return AlertDialog(
      title: Text(_t(context, 'Copiar a $tvName', 'Copy to $tvName')),
      content: body,
      actions: [
        if (_running)
          TextButton(
            onPressed: _cancel ? null : () => setState(() => _cancel = true),
            child: Text(_t(context, 'Detener', 'Stop')),
          )
        else ...[
          if (_error == null && (report?.skipped ?? 0) > 0)
            TextButton(
              onPressed: () => unawaited(_start(resendAll: true)),
              child: Text(_t(context, 'Enviar todo otra vez', 'Send everything again')),
            ),
          if (_error != null || (report?.cancelled ?? false))
            TextButton(
              onPressed: () => unawaited(_start()),
              child: Text(_t(context, 'Reintentar', 'Retry')),
            ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(_t(context, 'Cerrar', 'Close')),
          ),
        ],
      ],
    );
  }
}
