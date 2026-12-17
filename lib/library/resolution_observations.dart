import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'cloud_library.dart';

/// Actual decoded dimensions, recorded only for single-video cloud entries.
/// Content-addressed IDs are stable across app container moves.
class ResolutionObservations {
  ResolutionObservations({this.directory});
  final Directory? directory;
  static final shared = ResolutionObservations();
  final Map<String, int> _ranks = {};
  Future<void>? _ready;
  Future<void> _writes = Future.value();

  static String? identity(String path) {
    if (!CloudLibrary.isCloudPath(path)) return null;
    return path.replaceAll('\\', '/').split('/').last;
  }

  static int? classify(int width, int height) {
    if (width <= 0 || height <= 0 || width < height) return null;
    if (width >= 3500 && height >= 1400) return 4;
    if (width >= 1800 && height >= 700) return 3;
    if (width >= 1150 && height >= 480) return 2;
    if (width >= 480 && height >= 300) return 1;
    return null;
  }

  Future<File> _file() async {
    final root = directory ?? await getApplicationSupportDirectory();
    return File('${root.path}/marea_resolution_observations_v1.json');
  }

  Future<void> load() => _ready ??= () async {
    try {
      final raw = jsonDecode(await (await _file()).readAsString());
      if (raw is Map) {
        for (final e in raw.entries) {
          if (e.key is String && e.value is int &&
              (e.value as int) >= 1 && (e.value as int) <= 4) {
            _ranks[e.key as String] = e.value as int;
          }
        }
      }
    } catch (_) {}
  }();

  int? rankFor(String path) => _ranks[identity(path)];

  Future<void> remember(String path, int width, int height) async {
    final id = identity(path);
    final rank = classify(width, height);
    if (id == null || rank == null) return;
    await load();
    if (_ranks[id] == rank) return;
    _ranks[id] = rank;
    _writes = _writes.then((_) async {
      try {
        final file = await _file();
        await file.parent.create(recursive: true);
        final temp = File('${file.path}.tmp');
        await temp.writeAsString(jsonEncode(_ranks), flush: true);
        await temp.rename(file.path);
      } catch (_) {}
    });
    await _writes;
  }
}
