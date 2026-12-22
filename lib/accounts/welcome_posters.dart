import 'dart:async';
import 'dart:math' as math;
import 'dart:collection';
import 'package:http/http.dart' as http;
import 'package:flutter/material.dart';
import '../metadata/metadata_service.dart';
import '../theme/marea_theme.dart';

/// Resolve candidates in bounded batches; never replace usable art with failures.
Future<List<MapEntry<String, T>>> prepareWelcomePosterGroup<T>(
  List<String> candidates, Future<T?> Function(String) prepare, {
  List<MapEntry<String, T>>? previous,
}) async {
  final prior = previous ?? <MapEntry<String, T>>[];
  final result = <MapEntry<String, T>>[];
  final unique = candidates.toSet().toList();
  for (var start = 0; start < math.min(unique.length, 12) && result.length < 5; start += 3) {
    final batch = unique.skip(start).take(3);
    final loaded = await Future.wait(batch.map((url) async {
      try {
        final value = await prepare(url);
        return value == null ? null : MapEntry(url, value);
      } catch (_) { return null; }
    }));
    result.addAll(loaded.whereType<MapEntry<String, T>>().take(5 - result.length));
  }
  if (result.isEmpty) return prior;
  for (final entry in prior) {
    if (result.length >= 5) break;
    if (!result.any((item) => item.key == entry.key)) result.add(entry);
  }
  return result;
}


/// Public TMDB artwork only. It never uses the private local library.
class WelcomePosters extends StatefulWidget {
  const WelcomePosters({super.key, required this.wide, this.load, this.height});
  final bool wide;
  final double? height;
  final Future<List<String>> Function()? load;
  @override
  State<WelcomePosters> createState() => _WelcomePostersState();
}

class _WelcomePostersState extends State<WelcomePosters> {
  final _random = math.Random();
  final _client = http.Client();
  final _ready = LinkedHashMap<String, ImageProvider>();
  final _retryAfter = <String, DateTime>{};
  List<String> _pool = const [];
  List<MapEntry<String, ImageProvider>> _visible = const [];
  bool _loading = false;
  Timer? _timer;
  int _revision = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    _timer=Timer.periodic(const Duration(seconds: 9), (_) {
      if (mounted && !MediaQuery.disableAnimationsOf(context) && TickerMode.of(context)) unawaited(_shuffle());
    });
  }

  Future<void> _load() async {
    try {
      final result=await (widget.load ?? MetadataService.shared.welcomePosterUrls)();
      if (!mounted) return;
      _pool=result.toSet().toList();
      await _shuffle();
    } catch (_) {}
  }

  // Download and decode before changing the displayed group. Retaining the
  // compressed bytes avoids a second network request if Flutter evicts a frame.
  Future<ImageProvider?> _prepare(String url) async {
    if (!mounted) return null;
    final cached = _ready.remove(url);
    if (cached != null) {
      _ready[url] = cached;
      return cached;
    }
    final retry = _retryAfter[url];
    if (retry != null && retry.isAfter(DateTime.now())) return null;
    try {
      final uri = Uri.parse(url);
      if (uri.scheme != 'https' || uri.host != 'image.tmdb.org' ||
          !uri.path.startsWith('/t/p/w342/') || uri.hasQuery ||
          uri.userInfo.isNotEmpty || uri.hasFragment) return null;
      final response = await _client.get(uri).timeout(const Duration(seconds: 8));
      if (!mounted) return null;
      if (response.statusCode != 200 || response.bodyBytes.isEmpty ||
          response.bodyBytes.length > 2 * 1024 * 1024 ||
          !(response.headers['content-type'] ?? '').startsWith('image/')) {
        throw const FormatException('Invalid poster response');
      }
      final provider = ResizeImage.resizeIfNeeded(
        342, null, MemoryImage(response.bodyBytes),
      );
      var failed = false;
      await precacheImage(provider, context, onError: (_, _) {
        failed = true;
      }).timeout(const Duration(seconds: 5));
      if (!mounted) return null;
      if (failed) throw const FormatException('Invalid poster image');
      _retryAfter.remove(url);
      _ready[url] = provider;
      while (_ready.length > 16) {
        _ready.remove(_ready.keys.first);
      }
      return provider;
    } catch (_) {
      if (mounted) {
        _retryAfter[url] = DateTime.now().add(const Duration(minutes: 2));
      }
      return null;
    }
  }

  Future<void> _shuffle() async {
    if (_loading || _pool.isEmpty || !mounted) return;
    _loading = true;
    try {
      final options = List<String>.of(_pool)..shuffle(_random);
      final previous = _visible.map((entry) => entry.key).toSet();
      final ordered = [
        ...options.where((url) => !previous.contains(url)),
        ...options.where(previous.contains),
      ];
      final next = await prepareWelcomePosterGroup<ImageProvider>(
        ordered, _prepare, previous: _visible,
      );
      if (!mounted || next.isEmpty) return;
      if (next.length == _visible.length &&
          List.generate(next.length, (i) => next[i].key == _visible[i].key).every((same) => same)) {
        return;
      }
      setState(() {
        _visible = next;
        _revision++;
      });
    } finally {
      _loading = false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _client.close();
    _ready.clear();
    super.dispose();
  }

  Widget _poster(int index, double width, double height) {
    final entry = _visible.isEmpty ? null : _visible[index % _visible.length];
    return Transform.rotate(
      angle: -.15,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(width: width, height: height,
          child: ColoredBox(
            color: MareaColors.surface2,
            child: entry == null ? null : Image(
              key: ValueKey(entry.key),
              image: entry.value,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => const SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme=Theme.of(context), color=theme.scaffoldBackgroundColor;
    final height=widget.height ?? (widget.wide?260.0:164.0);
    return ExcludeSemantics(child: ClipRect(child: SizedBox(height:height,width:double.infinity,
      child: Stack(fit:StackFit.expand,children:[
        LayoutBuilder(builder:(context,constraints){
          final width=constraints.maxWidth/3.5;
          return AnimatedSwitcher(
            duration: MediaQuery.disableAnimationsOf(context)?Duration.zero:const Duration(milliseconds:700),
            child: OverflowBox(
              key: ValueKey(_revision), minWidth:0,maxWidth:width*5+40,
              minHeight:height*1.65,maxHeight:height*1.65,
              alignment:Alignment.center,
              child: Row(mainAxisSize:MainAxisSize.min,children:[
                for(var i=0;i<5;i++) Padding(padding:const EdgeInsets.symmetric(horizontal:4),
                  child:Transform.translate(offset:Offset(0,i.isEven?-12:8),
                    child:_poster(i,width,height*1.42))),
              ]),
            ),
          );
        }),
        DecoratedBox(decoration:BoxDecoration(gradient:LinearGradient(
          begin:Alignment.topCenter,end:Alignment.bottomCenter,
          colors:[color.withValues(alpha:.02),color.withValues(alpha:.12),color],
          stops:const [0,.48,1],
        ))),
      ]),
    )));
  }
}
