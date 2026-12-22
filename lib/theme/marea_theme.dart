// Marea design system (proposal E, "Zanzibarr Signature").
//
// Coral is the action colour, lagoon the state colour (progress, "watched",
// focus rings). The wave is the graphic motif and posters use an asymmetric
// "drop" corner. All colours live here so screens never hard-code a palette.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../tv_focus.dart';

/// Visible product name. Bundle identifiers, storage folders and keychain
/// entries keep their historical "zanzibarr" ids on purpose: changing them
/// would orphan the user's library and history after an update.
const String kAppName = 'Marea';

abstract final class MareaColors {
  static const coral = Color(0xFFFF8A5C);
  static const coralDeep = Color(0xFFFF6F4A);
  static const onCoral = Color(0xFF24100A);
  static const lagoon = Color(0xFF3FC7C2);
  static const danger = Color(0xFFFF5F6D);

  // Dark (default)
  static const abyss = Color(0xFF0B0F14);
  static const surface = Color(0xFF121922);
  static const surface2 = Color(0xFF1A2430);
  static const foam = Color(0xFFF2EFE8);
  static const line = Color(0x1AA0DCE6);
  static const deepGlow = Color(0xFF173040);

  // Light
  static const sand = Color(0xFFF6F2EA);
  static const sandSurface = Color(0xFFFFFFFF);
  static const sandSurface2 = Color(0xFFECE6DA);
  static const ink = Color(0xFF0B0F14);
  static const lagoonDeep = Color(0xFF1E8F8B);
}

abstract final class MareaShapes {
  static const radius = 14.0;
  static const radiusLg = 22.0;

  /// Asymmetric poster corner ("gota").
  static const drop = BorderRadius.only(
    topLeft: Radius.circular(18),
    topRight: Radius.circular(18),
    bottomRight: Radius.circular(18),
    bottomLeft: Radius.circular(4),
  );
}

abstract final class MareaMotion {
  static const duration = Duration(milliseconds: 240);
  static const curve = Curves.easeOutBack;
}

abstract final class MareaTheme {
  static ThemeData dark({String? fontFamily}) => _build(
    fontFamily: fontFamily,
    brightness: Brightness.dark,
    background: MareaColors.abyss,
    surface: MareaColors.surface,
    surface2: MareaColors.surface2,
    text: MareaColors.foam,
    state: MareaColors.lagoon,
  );

  static ThemeData light({String? fontFamily}) => _build(
    fontFamily: fontFamily,
    brightness: Brightness.light,
    background: MareaColors.sand,
    surface: MareaColors.sandSurface,
    surface2: MareaColors.sandSurface2,
    text: MareaColors.ink,
    state: MareaColors.lagoonDeep,
  );

  static ThemeData _build({
    String? fontFamily,
    required Brightness brightness,
    required Color background,
    required Color surface,
    required Color surface2,
    required Color text,
    required Color state,
  }) {
    final dark = brightness == Brightness.dark;
    final muted = text.withValues(alpha: 0.66);
    final line = dark ? MareaColors.line : const Color(0x1A0B0F14);
    final scheme = ColorScheme(
      brightness: brightness,
      primary: MareaColors.coral,
      onPrimary: MareaColors.onCoral,
      primaryContainer: dark
          ? const Color(0xFF3A2219)
          : const Color(0xFFFFE1D4),
      onPrimaryContainer: dark ? const Color(0xFFFFD3C2) : MareaColors.onCoral,
      secondary: state,
      onSecondary: dark ? const Color(0xFF04211F) : Colors.white,
      secondaryContainer: dark
          ? const Color(0xFF113A3B)
          : const Color(0xFFD3F2F0),
      onSecondaryContainer: dark
          ? const Color(0xFFBFF1EE)
          : const Color(0xFF053432),
      tertiary: state,
      onTertiary: dark ? const Color(0xFF04211F) : Colors.white,
      error: MareaColors.danger,
      onError: Colors.white,
      surface: surface,
      onSurface: text,
      onSurfaceVariant: muted,
      surfaceContainerLowest: background,
      surfaceContainerLow: surface,
      surfaceContainer: surface,
      surfaceContainerHigh: surface2,
      surfaceContainerHighest: surface2,
      outline: text.withValues(alpha: 0.28),
      outlineVariant: line,
      inverseSurface: text,
      onInverseSurface: background,
      shadow: Colors.black,
      scrim: Colors.black,
    );
    final base = ThemeData(
      useMaterial3: true,
      fontFamily: fontFamily,
      brightness: brightness,
      colorScheme: scheme,
    );
    final textTheme = base.textTheme
        .apply(bodyColor: text, displayColor: text)
        .copyWith(
          headlineLarge: base.textTheme.headlineLarge?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: -1.0,
            color: text,
          ),
          headlineMedium: base.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: -0.8,
            color: text,
          ),
          headlineSmall: base.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: -0.6,
            color: text,
          ),
          titleLarge: base.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: -0.4,
            color: text,
          ),
          titleMedium: base.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: text,
          ),
        );
    WidgetStateProperty<Color?> focusOverlay(double alpha) =>
        WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.focused)
              ? (isNativeTvBuild() ? Colors.transparent : state.withValues(alpha: alpha))
              : null,
        );
    // TV (D-pad): focused controls get a lagoon ring; touch is unchanged.
    ButtonStyle tvFocus(ButtonStyle style) => style.copyWith(
      overlayColor: focusOverlay(0.22),
      side: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.focused)
            ? BorderSide(color: state, width: 1.8)
            : null,
      ),
    );
    final pill = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(999),
    );
    return base.copyWith(
      scaffoldBackgroundColor: background,
      canvasColor: surface,
      dividerColor: line,
      focusColor: state.withValues(alpha: isNativeTvBuild() ? 0.08 : 0.24),
      textTheme: textTheme,
      dividerTheme: DividerThemeData(color: line, thickness: 1, space: 1),
      appBarTheme: AppBarTheme(
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        backgroundColor: Colors.transparent,
        foregroundColor: text,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: textTheme.titleLarge,
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 68,
        elevation: 0,
        backgroundColor: dark
            ? const Color(0xE00E141C)
            : const Color(0xF2FFFFFF),
        surfaceTintColor: Colors.transparent,
        indicatorColor: MareaColors.coral.withValues(alpha: dark ? 0.18 : 0.2),
        indicatorShape: pill,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(
            color: s.contains(WidgetState.selected) ? MareaColors.coral : muted,
            size: 24,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => textTheme.labelSmall!.copyWith(
            fontSize: 11.5,
            fontWeight: s.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
            color: s.contains(WidgetState.selected) ? text : muted,
          ),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: background,
        indicatorColor: MareaColors.coral.withValues(alpha: 0.18),
        selectedIconTheme: const IconThemeData(color: MareaColors.coral),
        unselectedIconTheme: IconThemeData(color: muted),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: text,
        unselectedLabelColor: muted,
        indicatorColor: MareaColors.coral,
        dividerColor: line,
        indicatorSize: TabBarIndicatorSize.label,
        labelStyle: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        unselectedLabelStyle: textTheme.titleSmall,
        overlayColor: focusOverlay(0.18),
      ),
      cardTheme: CardThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MareaShapes.radius),
          side: BorderSide(color: line),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: muted,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MareaShapes.radius),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surface2,
        selectedColor: MareaColors.coral,
        secondarySelectedColor: MareaColors.coral,
        side: BorderSide(color: line),
        shape: pill,
        labelStyle: textTheme.labelLarge?.copyWith(
          color: text,
          fontWeight: FontWeight.w600,
        ),
        secondaryLabelStyle: textTheme.labelLarge?.copyWith(
          color: MareaColors.onCoral,
          fontWeight: FontWeight.w700,
        ),
        checkmarkColor: MareaColors.onCoral,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: state,
        linearTrackColor: text.withValues(alpha: 0.12),
        circularTrackColor: Colors.transparent,
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: MareaColors.coral,
        thumbColor: MareaColors.coral,
        inactiveTrackColor: text.withValues(alpha: 0.18),
        overlayColor: MareaColors.coral.withValues(alpha: 0.16),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? MareaColors.onCoral : null,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? MareaColors.coral : null,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: dark
            ? Colors.white.withValues(alpha: 0.055)
            : Colors.black.withValues(alpha: 0.045),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 15,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(MareaShapes.radius),
          borderSide: BorderSide(color: line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(MareaShapes.radius),
          borderSide: BorderSide(color: line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(MareaShapes.radius),
          borderSide: BorderSide(color: state, width: 1.4),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: tvFocus(
          FilledButton.styleFrom(
            backgroundColor: MareaColors.coral,
            foregroundColor: MareaColors.onCoral,
            minimumSize: const Size(0, 46),
            padding: const EdgeInsets.symmetric(horizontal: 20),
            textStyle: textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
            shape: pill,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: tvFocus(
          OutlinedButton.styleFrom(
            foregroundColor: text,
            minimumSize: const Size(0, 44),
            shape: pill,
          ).copyWith(
            side: WidgetStateProperty.resolveWith(
              (s) => s.contains(WidgetState.focused)
                  ? BorderSide(color: state, width: 1.8)
                  : BorderSide(color: text.withValues(alpha: 0.24)),
            ),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: tvFocus(
          TextButton.styleFrom(foregroundColor: MareaColors.coral),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(style: tvFocus(const ButtonStyle())),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: tvFocus(
          SegmentedButton.styleFrom(
            selectedBackgroundColor: MareaColors.coral,
            selectedForegroundColor: MareaColors.onCoral,
          ),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: MareaColors.coral,
        foregroundColor: MareaColors.onCoral,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: dark ? MareaColors.surface2 : MareaColors.ink,
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: dark ? MareaColors.foam : MareaColors.sand,
        ),
        actionTextColor: MareaColors.coral,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MareaShapes.radius),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: dark ? MareaColors.surface2 : MareaColors.ink,
          borderRadius: BorderRadius.circular(8),
        ),
        textStyle: textTheme.bodySmall?.copyWith(
          color: dark ? MareaColors.foam : MareaColors.sand,
          fontSize: 11,
        ),
        waitDuration: const Duration(milliseconds: 450),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MareaShapes.radiusLg),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(MareaShapes.radiusLg),
          ),
        ),
      ),
    );
  }

  /// Background used by full-bleed screens (start-up, desktop home).
  static Gradient backdrop(Brightness brightness) => RadialGradient(
    center: const Alignment(-0.4, -1.0),
    radius: 1.4,
    colors: brightness == Brightness.dark
        ? const [MareaColors.deepGlow, MareaColors.abyss]
        : const [Colors.white, MareaColors.sand],
  );
}

/// The Marea symbol, «Marea alta»: a rounded coral play with the tide
/// rising inside it. With the default colours it is drawn in full brand
/// colour (gradients and foam lines); any other pair draws it flat, e.g.
/// dark on the coral dock button.
class MareaMark extends StatelessWidget {
  const MareaMark({
    super.key,
    this.size = 28,
    this.waveColor = MareaColors.lagoon,
    this.playColor = MareaColors.coral,
  });

  final double size;
  final Color waveColor;
  final Color playColor;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: Size.square(size),
      painter: _MareaMarkPainter(waveColor, playColor),
    ),
  );
}

/// Full app icon (square, full bleed): the symbol on the deep Marea
/// background with a warm halo. Exported to every platform's icon files by
/// `test/marea_icon_export_test.dart` + `tools/generate_icons.py`.
class MareaAppIcon extends StatelessWidget {
  const MareaAppIcon({super.key, this.size = 1024});

  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: Size.square(size),
      painter: const _MareaAppIconPainter(),
    ),
  );
}

// The symbol lives in a 100×100 design box (see the proposals canvas, L1).
const _playPoints = [Offset(37, 28), Offset(37, 72), Offset(73, 50)];
// Rounded corners = the triangle plus a 10-unit round-joined stroke.
const _playStroke = 10.0;
const _symbolBounds = Rect.fromLTRB(32, 23, 78, 77);

Path _playPath() => Path()..addPolygon(_playPoints, true);

Path _wave(double y0, double y1, double y2, double y3, double y4) => Path()
  ..moveTo(20, y0)
  ..cubicTo(29, y1, 37, y1, 46, y2)
  ..cubicTo(55, 2 * y2 - y1, 64, y3, 80, y4);

void _paintSymbol(Canvas canvas, {Color? flatPlay, Color? flatWave}) {
  final brand = flatPlay == null;
  final play = _playPath();
  // Mask: the rounded play shape.
  canvas.saveLayer(const Rect.fromLTWH(0, 0, 100, 100), Paint());
  final mask = Paint()..color = const Color(0xFFFFFFFF);
  canvas.drawPath(play, mask);
  canvas.drawPath(
    play,
    Paint()
      ..color = const Color(0xFFFFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = _playStroke
      ..strokeJoin = StrokeJoin.round,
  );
  // Content clipped to the mask (srcATop keeps the mask's alpha).
  final coral = Paint()..blendMode = BlendMode.srcATop;
  if (brand) {
    coral.shader = const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFFFFB27E), Color(0xFFFF6A48)],
    ).createShader(const Rect.fromLTWH(20, 15, 70, 70));
  } else {
    coral.color = flatPlay;
  }
  canvas.drawRect(const Rect.fromLTWH(20, 15, 70, 70), coral);
  final water = _wave(57, 49, 55, 63, 51)
    ..lineTo(80, 90)
    ..lineTo(20, 90)
    ..close();
  final sea = Paint()..blendMode = BlendMode.srcATop;
  if (brand) {
    sea.shader = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xFF63E3DC), Color(0xFF14706D)],
    ).createShader(const Rect.fromLTRB(20, 49, 80, 90));
  } else {
    sea.color = flatWave!;
  }
  canvas.drawPath(water, sea);
  if (brand) {
    final foam = Paint()
      ..blendMode = BlendMode.srcATop
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(
      _wave(57, 49, 55, 63, 51),
      foam
        ..color = const Color(0xD9DDFBF8)
        ..strokeWidth = 2.2,
    );
    canvas.drawPath(
      _wave(66, 60, 65, 71, 62),
      foam
        ..color = const Color(0x59DDFBF8)
        ..strokeWidth = 1.4,
    );
  }
  canvas.restore();
}

class _MareaMarkPainter extends CustomPainter {
  _MareaMarkPainter(this.wave, this.play);

  final Color wave;
  final Color play;

  @override
  void paint(Canvas canvas, Size size) {
    // Fit the symbol's own bounds (not the icon's 100-unit box) into size.
    final b = _symbolBounds;
    final scale = size.shortestSide / b.height;
    canvas.translate(
      (size.width - b.width * scale) / 2 - b.left * scale,
      (size.height - b.height * scale) / 2 - b.top * scale,
    );
    canvas.scale(scale);
    final brand = wave == MareaColors.lagoon && play == MareaColors.coral;
    if (brand) {
      _paintSymbol(canvas);
    } else {
      _paintSymbol(canvas, flatPlay: play, flatWave: wave);
    }
  }

  @override
  bool shouldRepaint(_MareaMarkPainter old) =>
      old.wave != wave || old.play != play;
}

class _MareaAppIconPainter extends CustomPainter {
  const _MareaAppIconPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 100, 100),
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.44, -0.64),
          radius: 0.95,
          colors: [Color(0xFF1F4152), Color(0xFF0F1A24), Color(0xFF090D12)],
          stops: [0, 0.55, 1],
        ).createShader(const Rect.fromLTWH(0, 0, 100, 100)),
    );
    // Warm halo behind the play.
    final glow = Paint()
      ..color = const Color(0x73FF7A50)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);
    canvas.drawPath(_playPath(), glow);
    canvas.drawPath(
      _playPath(),
      glow
        ..style = PaintingStyle.stroke
        ..strokeWidth = _playStroke
        ..strokeJoin = StrokeJoin.round,
    );
    _paintSymbol(canvas);
  }

  @override
  bool shouldRepaint(_MareaAppIconPainter old) => false;
}

/// Symbol + lowercase word mark, used in app bars and the start-up screen.
class MareaLockup extends StatelessWidget {
  const MareaLockup({super.key, this.size = 22});

  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = (theme.textTheme.titleLarge ?? const TextStyle()).copyWith(
      fontSize: size,
      fontWeight: FontWeight.w800,
      letterSpacing: -size * 0.03,
      color: theme.colorScheme.onSurface,
    );
    return Semantics(
      label: kAppName,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          MareaMark(size: size * 1.12),
          SizedBox(width: size * 0.35),
          Text(kAppName.toLowerCase(), style: style),
        ],
      ),
    );
  }
}

/// Thin wave divider: the signature separator between home sections.
class MareaWaveDivider extends StatelessWidget {
  const MareaWaveDivider({super.key, this.height = 18});

  final double height;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _WavePainter(
          Theme.of(context).colorScheme.secondary.withValues(alpha: 0.5),
        ),
      ),
    ),
  );
}

class _WavePainter extends CustomPainter {
  _WavePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final mid = size.height / 2;
    final path = Path()..moveTo(0, mid);
    const period = 50.0;
    for (var x = 0.0; x <= size.width; x += 2) {
      path.lineTo(x, mid - math.sin(x / period * 2 * math.pi) * mid * 0.8);
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_WavePainter old) => old.color != color;
}

