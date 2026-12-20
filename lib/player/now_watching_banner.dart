import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/marea_theme.dart';
import 'display_title.dart';

/// Brief, non-interactive title strip. Reappears when the viewer opens controls.
class NowWatchingBanner extends StatefulWidget {
  const NowWatchingBanner({
    super.key,
    required this.title,
    required this.controlsVisible,
  });

  final String title;
  final bool controlsVisible;

  @override
  State<NowWatchingBanner> createState() => _NowWatchingBannerState();
}

class _NowWatchingBannerState extends State<NowWatchingBanner> {
  Timer? _timer;
  bool _intro = true;

  @override
  void initState() {
    super.initState();
    _arm();
  }

  @override
  void didUpdateWidget(covariant NowWatchingBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.title != widget.title) {
      _intro = true;
      _arm();
    }
  }

  void _arm() {
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 6), () {
      if (mounted) setState(() => _intro = false);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final language = Localizations.localeOf(context).languageCode;
    if (widget.title.trim().isEmpty) return const SizedBox.shrink();
    final es = language == 'es';
    // P1: «ESTÁS VIENDO», the series in large type, then a T·E badge.
    final match = RegExp(r'^(?:(.*?) · )?[TS](\d+) · E(\d+)$').firstMatch(widget.title);
    final name = match == null ? widget.title : (match.group(1) ?? '');
    final season = match?.group(2);
    final episode = match?.group(3);
    const shadow = [Shadow(color: Color(0xB3000000), blurRadius: 16, offset: Offset(0, 2))];
    final controls = widget.controlsVisible;
    return IgnorePointer(
      child: Align(
        // At the start it sits low on the left, like a film title; with the
        // controls open it moves under the top bar so it never covers them.
        alignment: controls ? Alignment.topLeft : Alignment.bottomLeft,
        child: SafeArea(
          minimum: EdgeInsets.only(left: 24, right: 160,
              top: controls ? 72 : 16, bottom: controls ? 16 : 104),
          child: AnimatedOpacity(
            opacity: _intro || controls ? 1 : 0,
            duration: const Duration(milliseconds: 260),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Semantics(
                label: '${es ? 'Estás viendo' : 'Now watching'}: '
                    '${nowWatchingTitle(widget.title, languageCode: language)}',
                excludeSemantics: true,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(es ? 'ESTÁS VIENDO' : 'NOW WATCHING',
                      style: TextStyle(color: MareaColors.foam.withValues(alpha: 0.75),
                          fontSize: 10.5, letterSpacing: 3, fontWeight: FontWeight.w700,
                          shadows: shadow)),
                    if (name.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(name, maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: Colors.white,
                            fontSize: controls ? 20 : 28, height: 1.08,
                            fontWeight: FontWeight.w800, letterSpacing: -0.4,
                            shadows: shadow)),
                    ],
                    if (season != null && episode != null) ...[
                      const SizedBox(height: 6),
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: MareaColors.foam.withValues(alpha: 0.55)),
                            color: const Color(0x66000000),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                            child: Text('${es ? 'T' : 'S'}$season E$episode',
                              style: const TextStyle(color: Colors.white, fontSize: 11,
                                  fontWeight: FontWeight.w700)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(es ? 'Temporada $season · Capítulo $episode'
                            : 'Season $season · Episode $episode',
                          style: const TextStyle(color: Colors.white, fontSize: 13,
                              shadows: shadow)),
                      ]),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
