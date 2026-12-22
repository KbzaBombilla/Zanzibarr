import 'package:flutter/material.dart';

import '../tv_focus.dart';
import 'marea_theme.dart';

/// Marea on the TV (LG webOS / Samsung Tizen), seen from ~3 m away.
abstract final class MareaTv {
  /// True on native TV builds (`ZANZIBARR_TV_OS`). Tests and previews may
  /// switch it on to draw the TV layouts.
  static bool enabled = isNativeTvBuild();

  /// The whole app is drawn this much larger on the TV: a 1920×1080 panel
  /// becomes a 1280×720 canvas, so every screen (including those without a
  /// TV layout of their own, such as settings or dialogs) reads from the sofa.
  static const scale = 1.5;

  // Native webOS video surfaces use layout coordinates, not Flutter paint
  // transforms. While a player owns the viewport, keep the navigator at 1x.
  static final ValueNotifier<int> nativeVideoOwners = ValueNotifier(0);

  static VoidCallback acquireNativeVideoViewport() {
    nativeVideoOwners.value++;
    var released = false;
    return () {
      if (released) return;
      released = true;
      nativeVideoOwners.value--;
    };
  }
}

/// Draws [child] [MareaTv.scale] times larger: the layout sees a smaller
/// screen (size, padding and insets divided) and the result is scaled up to
/// fill the panel. Taps and focus keep working through the transform.
class MareaTvScale extends StatelessWidget {
  const MareaTvScale({
    super.key,
    required this.child,
    this.scale = MareaTv.scale,
    this.nativeVideoAware = false,
  });

  final Widget child;
  final double scale;
  final bool nativeVideoAware;

  @override
  Widget build(BuildContext context) {
    if (!nativeVideoAware) return _layout(context, scale, child);
    return ValueListenableBuilder<int>(
      valueListenable: MareaTv.nativeVideoOwners,
      child: child,
      builder: (context, owners, child) =>
          _layout(context, owners > 0 ? 1.0 : scale, child!),
    );
  }

  Widget _layout(BuildContext context, double effectiveScale, Widget child) {
    final media = MediaQuery.of(context);
    final logical = media.size / effectiveScale;
    return FittedBox(
      fit: BoxFit.fill,
      alignment: Alignment.topLeft,
      child: SizedBox.fromSize(
        size: logical,
        child: MediaQuery(
          data: media.copyWith(
            size: logical,
            navigationMode: NavigationMode.directional,
            devicePixelRatio: media.devicePixelRatio * effectiveScale,
            padding: media.padding / effectiveScale,
            viewPadding: media.viewPadding / effectiveScale,
            viewInsets: media.viewInsets / effectiveScale,
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Grows its child a little and lights a foam border with a coral halo while
/// anything inside it has the remote's focus. It never takes focus itself.
class MareaFocusHalo extends StatefulWidget {
  const MareaFocusHalo({
    super.key,
    required this.child,
    required this.radius,
    this.scale = 1.05,
  });

  final Widget child;
  final double radius;
  final double scale;

  @override
  State<MareaFocusHalo> createState() => _MareaFocusHaloState();
}

class _MareaFocusHaloState extends State<MareaFocusHalo> {
  // Never focusable itself: it only watches whether focus is inside it.
  late final FocusNode _node = FocusNode(
    debugLabel: 'MareaFocusHalo',
    canRequestFocus: false,
    skipTraversal: true,
  )..addListener(_changed);

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _node
      ..removeListener(_changed)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // A remounted halo can receive an already focused child without any
    // focus event: check once the child is attached.
    final focused = _node.hasFocus;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _node.hasFocus != focused) setState(() {});
    });
    return Focus(
      focusNode: _node,
      child: AnimatedScale(
        scale: focused && !MareaTv.enabled ? widget.scale : 1,
        duration: MareaMotion.duration,
        curve: MareaMotion.curve,
        child: AnimatedContainer(
          duration: MareaMotion.duration,
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius + 4),
            border: Border.all(
              color: focused
                  ? (MareaTv.enabled ? MareaColors.coral : MareaColors.foam)
                  : Colors.transparent,
              width: MareaTv.enabled ? 2 : 3,
            ),
            boxShadow: [
              if (focused && !MareaTv.enabled)
                BoxShadow(
                  color: MareaColors.coral.withValues(alpha: 0.45),
                  blurRadius: 32,
                  spreadRadius: 1,
                ),
            ],
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

