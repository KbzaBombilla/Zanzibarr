import 'dart:async';

import 'package:flutter/material.dart';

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
    return IgnorePointer(
      child: Align(
        alignment: Alignment.topLeft,
        child: SafeArea(
          bottom: false,
          minimum: const EdgeInsets.only(left: 16, right: 104, top: 16),
          child: Padding(
            padding: EdgeInsets.only(top: widget.controlsVisible ? 56 : 0),
            child: AnimatedOpacity(
              opacity: _intro || widget.controlsVisible ? 1 : 0,
              duration: const Duration(milliseconds: 220),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 470),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xE6121820),
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: const Color(0x55FF8A5C)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(language == 'es' ? 'Estás viendo' : 'Now watching',
                          style: const TextStyle(color: Colors.white70, fontSize: 11)),
                        const SizedBox(height: 3),
                        Text(nowWatchingTitle(widget.title, languageCode: language),
                          maxLines: 2, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 14,
                              fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
