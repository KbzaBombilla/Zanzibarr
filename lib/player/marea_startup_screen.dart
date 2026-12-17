// Player loading screen shared by the phone/desktop and TV players.
// No media_kit types here: TV builds must not pull libmpv.
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/marea_theme.dart';

/// Loading screen of the player (proposal A2 "Mínimo"): black, the Marea wave
/// breathing, the human title and one short status word. Never a file name.
class MareaStartupScreen extends StatelessWidget {
  const MareaStartupScreen({
    super.key,
    required this.title,
    required this.status,
    this.onClose,
  });

  final String title;
  final String status;
  final VoidCallback? onClose;

  /// "Almacenando en búfer: Faro norte" → "Almacenando en búfer".
  static String phase(String status, String title) {
    var text = status;
    if (title.isNotEmpty) text = text.replaceAll(title, '');
    return text.replaceAll(RegExp(r'^[\s:·\-–]+|[\s:·\-–]+$'), '').trim();
  }

  @override
  Widget build(BuildContext context) {
    final phaseText = phase(status, title);
    return Semantics(
      liveRegion: true,
      label: phaseText.isEmpty ? title : '$title. $phaseText',
      child: ColoredBox(
        color: const Color(0xFF05080B),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const _MareaWave(),
                    const SizedBox(height: 18),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: MareaColors.foam,
                        fontSize: 22,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.2,
                      ),
                    ),
                    if (phaseText.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        phaseText,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFF8C97A3),
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (onClose != null)
              SafeArea(
                child: Align(
                  alignment: AlignmentDirectional.topStart,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: IconButton(
                      tooltip: AppLocalizations.of(context).closePlayer,
                      color: Colors.white70,
                      icon: const Icon(Icons.close_rounded),
                      onPressed: onClose,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The Marea wave, breathing; still when the system asks for less motion.
class _MareaWave extends StatefulWidget {
  const _MareaWave();

  @override
  State<_MareaWave> createState() => _MareaWaveState();
}

class _MareaWaveState extends State<_MareaWave>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _controller
        ..stop()
        ..value = 1;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, _) => CustomPaint(
      size: const Size(72, 28),
      painter: _WavePainter(
        0.45 + 0.55 * Curves.easeInOut.transform(_controller.value),
      ),
    ),
  );
}

class _WavePainter extends CustomPainter {
  const _WavePainter(this.opacity);
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final path = Path()
      ..moveTo(w * 0.03, h * 0.64)
      ..cubicTo(w * 0.14, h * 0.28, w * 0.25, h * 0.28, w * 0.36, h * 0.64)
      ..cubicTo(w * 0.47, h, w * 0.58, h, w * 0.69, h * 0.64)
      ..cubicTo(w * 0.78, h * 0.28, w * 0.88, h * 0.28, w * 0.97, h * 0.5);
    canvas.drawPath(
      path,
      Paint()
        ..color = MareaColors.lagoon.withValues(alpha: opacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_WavePainter old) => old.opacity != opacity;
}
