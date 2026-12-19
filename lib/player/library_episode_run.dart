import 'dart:async';

import 'package:flutter/material.dart';

/// A short-lived handoff between a library series detail and a single player
/// route. Pack-internal queues take precedence. No persistent global queue.
class LibraryEpisodeRun {
  LibraryEpisodeRun(this.path, this.nextLabel);
  final String path;
  final String? nextLabel;
  bool advance = false;
  bool _offered = false;
  static LibraryEpisodeRun? active;

  static bool contains(String path) => active?.path == path;

  static Future<bool> offer(BuildContext context, String path) async {
    final run = active;
    if (run == null || run.path != path || run._offered ||
        run.nextLabel == null || ModalRoute.of(context)?.isCurrent != true) {
      return false;
    }
    run._offered = true;
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _NextEpisodeDialog(label: run.nextLabel!),
    );
    if (!identical(active, run) || result != true) return false;
    run.advance = true;
    return true;
  }
}

class _NextEpisodeDialog extends StatefulWidget {
  const _NextEpisodeDialog({required this.label});
  final String label;
  @override
  State<_NextEpisodeDialog> createState() => _NextEpisodeDialogState();
}

class _NextEpisodeDialogState extends State<_NextEpisodeDialog> {
  int seconds = 10;
  Timer? timer;
  bool closed = false;

  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || closed) return;
      if (seconds <= 1) {
        finish(true);
      } else {
        setState(() => seconds--);
      }
    });
  }

  void finish(bool play) {
    if (closed) return;
    closed = true;
    timer?.cancel();
    Navigator.of(context).pop(play);
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final es = Localizations.localeOf(context).languageCode == 'es';
    return AlertDialog(
      title: Text(es ? 'Siguiente capítulo' : 'Next episode'),
      content: Text('${widget.label}\n${es ? "Empieza en" : "Starting in"} $seconds s'),
      actions: [
        TextButton(autofocus: true, onPressed: () => finish(false),
          child: Text(es ? 'Cancelar' : 'Cancel')),
        FilledButton(onPressed: () => finish(true),
          child: Text(es ? 'Reproducir ahora' : 'Play now')),
      ],
    );
  }
}
