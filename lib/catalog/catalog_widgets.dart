import 'package:flutter/material.dart';

import '../settings/http_user_agent.dart';
import '../theme/marea_theme.dart';

/// Ağdan gelen katalog görseli (afiş, fon, profil fotoğrafı).
///
/// Yol yoksa ya da indirme başarısız olursa yer tutucu simge gösterilir;
/// katalog ekranları bu yüzden çevrimdışıyken de okunur kalır.
class CatalogPoster extends StatelessWidget {
  const CatalogPoster({
    super.key,
    required this.path,
    required this.icon,
    this.fit = BoxFit.cover,
    this.iconSize = 28,
    this.title,
    this.year,
  });

  final String? path;
  final IconData icon;
  final BoxFit fit;
  final double iconSize;

  /// With a title, a missing image becomes a designed Marea poster instead
  /// of a grey box with an icon.
  final String? title;
  final int? year;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = title?.trim() ?? '';
    final fallback = name.isNotEmpty
        ? MareaGeneratedPoster(title: name, year: year, icon: icon)
        : ColoredBox(
            color: theme.colorScheme.surfaceContainerHighest,
            child: Center(
              child: Icon(
                icon,
                color: theme.colorScheme.onSurfaceVariant,
                size: iconSize,
              ),
            ),
          );
    final url = path;
    if (url == null) return fallback;
    return Image.network(
      url,
      headers: httpUserAgentHeaders,
      fit: fit,
      errorBuilder: (_, _, _) => fallback,
      loadingBuilder: (context, child, progress) =>
          progress == null ? child : fallback,
    );
  }
}

/// Two-tone gradients from the Marea palette; a title always gets the same.
const _posterTones = <(Color, Color, Color)>[
  (Color(0xFF173040), Color(0xFF0B0F14), MareaColors.lagoon),
  (Color(0xFF3A2219), Color(0xFF0B0F14), MareaColors.coral),
  (Color(0xFF113A3B), Color(0xFF0B1418), MareaColors.lagoon),
  (Color(0xFF2B1F33), Color(0xFF0B0F14), MareaColors.coral),
  (Color(0xFF1C2B44), Color(0xFF0B0F14), Color(0xFF8FB8FF)),
  (Color(0xFF332A18), Color(0xFF0E0D0B), Color(0xFFF2C46D)),
];

/// Screen tint for a title (Bajamar): its deep tone nudged towards its
/// accent in dark mode, the accent itself in light mode (MareaAmbient
/// washes it into the sand background).
Color mareaAmbientTint(BuildContext context, String title) {
  final (top, _, accent) = mareaPosterTone(title);
  return Theme.of(context).brightness == Brightness.dark
      ? Color.lerp(top, accent, 0.18)!
      : accent;
}

(Color, Color, Color) mareaPosterTone(String seed) {
  var hash = 0;
  for (final unit in seed.toLowerCase().codeUnits) {
    hash = (hash * 31 + unit) & 0x7fffffff;
  }
  return _posterTones[hash % _posterTones.length];
}

/// Placeholder poster: palette gradient, the Marea wave and the title set
/// like a printed poster. Scales with its box (rails, grids, details).
class MareaGeneratedPoster extends StatelessWidget {
  const MareaGeneratedPoster({
    super.key,
    required this.title,
    this.year,
    this.icon,
  });

  final String title;
  final int? year;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final (top, bottom, accent) = mareaPosterTone(title);
    return ExcludeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [top, bottom],
          ),
        ),
        child: LayoutBuilder(
          builder: (context, box) {
            final w = box.maxWidth.isFinite ? box.maxWidth : 120.0;
            final pad = w * 0.1;
            return Stack(
              fit: StackFit.expand,
              children: [
                Positioned(
                  left: -w * 0.1,
                  right: -w * 0.1,
                  top: box.maxHeight.isFinite ? box.maxHeight * 0.28 : w * 0.4,
                  height: w * 0.5,
                  child: CustomPaint(
                    painter: _PosterWavePainter(accent.withValues(alpha: 0.22)),
                  ),
                ),
                if (icon != null && w >= 90)
                  Positioned(
                    top: pad,
                    right: pad,
                    child: Icon(
                      icon,
                      size: w * 0.12,
                      color: accent.withValues(alpha: 0.7),
                    ),
                  ),
                // Painted, not a Text widget: the poster is an image; the
                // caption next to it is what screen readers announce.
                Positioned.fill(
                  child: CustomPaint(
                    painter: _PosterTitlePainter(
                      base: DefaultTextStyle.of(context).style,
                      title: title,
                      year: (year != null && w >= 70) ? '$year' : null,
                      accent: accent,
                      pad: pad,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _PosterWavePainter extends CustomPainter {
  const _PosterWavePainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.height * 0.06
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 3; i++) {
      final y = size.height * (0.3 + i * 0.22);
      final path = Path()..moveTo(0, y);
      for (var x = 0.0; x < size.width; x += size.width / 3) {
        path.relativeQuadraticBezierTo(
          size.width / 12,
          -size.height * 0.16,
          size.width / 6,
          0,
        );
        path.relativeQuadraticBezierTo(
          size.width / 12,
          size.height * 0.16,
          size.width / 6,
          0,
        );
      }
      canvas.drawPath(
        path,
        paint..color = color.withValues(alpha: color.a * (1 - i * 0.3)),
      );
    }
  }

  @override
  bool shouldRepaint(_PosterWavePainter old) => old.color != color;
}

class _PosterTitlePainter extends CustomPainter {
  const _PosterTitlePainter({
    required this.base,
    required this.title,
    required this.year,
    required this.accent,
    required this.pad,
  });

  /// The app's text style, so the painted title uses the theme font.
  final TextStyle base;
  final String title;
  final String? year;
  final Color accent;
  final double pad;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final maxWidth = (w - pad * 2).clamp(1.0, double.infinity);
    final titlePainter = TextPainter(
      text: TextSpan(
        text: title,
        style: base.copyWith(
          color: MareaColors.foam,
          fontSize: (w * 0.13).clamp(9.0, 30.0),
          fontWeight: FontWeight.w800,
          height: 1.05,
          letterSpacing: -0.3,
        ),
      ),
      maxLines: 3,
      ellipsis: '…',
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: maxWidth);
    TextPainter? yearPainter;
    if (year != null) {
      yearPainter = TextPainter(
        text: TextSpan(
          text: year,
          style: base.copyWith(
            color: MareaColors.foam.withValues(alpha: 0.6),
            fontSize: (w * 0.075).clamp(8.0, 15.0),
            fontWeight: FontWeight.w600,
            letterSpacing: 0.6,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: maxWidth);
    }
    var y = size.height - pad;
    if (yearPainter != null) {
      y -= yearPainter.height;
      yearPainter.paint(canvas, Offset(pad, y));
      y -= w * 0.03;
    }
    y -= titlePainter.height;
    titlePainter.paint(canvas, Offset(pad, y));
    y -= w * 0.05 + 2.5;
    canvas.drawRect(
      Rect.fromLTWH(pad, y, w * 0.16, 2.5),
      Paint()..color = accent,
    );
    titlePainter.dispose();
    yearPainter?.dispose();
  }

  @override
  bool shouldRepaint(_PosterTitlePainter old) =>
      old.base != base ||
      old.title != title ||
      old.year != year ||
      old.accent != accent ||
      old.pad != pad;
}
