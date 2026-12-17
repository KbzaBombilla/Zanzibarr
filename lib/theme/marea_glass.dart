// Bajamar (proposal D3): every title tints the screen with its own colour
// and controls sit on translucent "glass". Phone and desktop only: the TV
// app has its own screens and never builds these widgets.
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'marea_theme.dart';

/// Translucent surface. [blur] frosts what is behind it: worth it only where
/// content scrolls underneath (the dock). Off by default: next to a coral
/// button the blur smears the coral in, and over video a backdrop filter is
/// re-rendered every frame.
class MareaGlass extends StatelessWidget {
  const MareaGlass({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(
      Radius.circular(MareaShapes.radius),
    ),
    this.padding = EdgeInsets.zero,
    this.blur = false,
    this.strong = false,
    this.fillColor,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry padding;
  final bool blur;

  /// A denser fill, for surfaces that must stay legible over bright art.
  final bool strong;

  /// Overrides the default translucent fill.
  final Color? fillColor;

  /// Test hook: golden and widget tests can turn the blur off.
  static bool blurEnabled = true;

  static Color fill(BuildContext context, {bool strong = false}) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (dark) {
      return strong
          ? const Color(0xB30E141C)
          : MareaColors.foam.withValues(alpha: 0.07);
    }
    return strong
        ? const Color(0xE6FFFFFF)
        : Colors.white.withValues(alpha: 0.6);
  }

  static Color edge(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? Colors.white.withValues(alpha: 0.12)
      : MareaColors.ink.withValues(alpha: 0.08);

  @override
  Widget build(BuildContext context) {
    Widget body = DecoratedBox(
      decoration: BoxDecoration(
        color: fillColor ?? fill(context, strong: strong),
        borderRadius: borderRadius,
        border: Border.all(color: edge(context)),
      ),
      child: Padding(padding: padding, child: child),
    );
    if (blur && blurEnabled) {
      body = BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: body,
      );
    }
    return ClipRRect(borderRadius: borderRadius, child: body);
  }
}

/// Round glass icon button (favourite, trailer, cast...). Keeps the tooltip
/// so it stays reachable by screen readers.
class MareaGlassIconButton extends StatelessWidget {
  const MareaGlassIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.size = 48,
    this.color,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => MareaGlass(
    borderRadius: BorderRadius.circular(size / 2),
    child: SizedBox.square(
      dimension: size,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(icon, color: color),
      ),
    ),
  );
}

/// The screen-wide wash of a title's colour: a radial glow from the top
/// fading into the page. [tint] animates when it changes (carousel swipes).
class MareaAmbient extends StatelessWidget {
  const MareaAmbient({
    super.key,
    required this.tint,
    this.child,
    this.center = const Alignment(0, -0.75),
    this.radius = 1.1,
  });

  final Color tint;
  final Widget? child;
  final Alignment center;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final base = theme.scaffoldBackgroundColor;
    final dark = theme.brightness == Brightness.dark;
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return TweenAnimationBuilder<Color?>(
      tween: ColorTween(end: tint),
      duration: reduce ? Duration.zero : const Duration(milliseconds: 520),
      curve: Curves.easeOutCubic,
      builder: (context, color, child) {
        final glow = dark
            ? (color ?? tint)
            : Color.lerp(base, color ?? tint, 0.16)!;
        return DecoratedBox(
          decoration: BoxDecoration(
            color: base,
            gradient: RadialGradient(
              center: center,
              radius: radius,
              colors: [glow, base],
              stops: const [0, 0.78],
            ),
          ),
          child: child,
        );
      },
      child: child,
    );
  }
}
