import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_localizations.dart';
import '../theme/marea_theme.dart';
import '../src/rust/api/streaming.dart';

/// Bölüm sonunda otomatik geçişten önce beklenen süre.
const upNextCountdown = Duration(seconds: 15);

// Only explicit closing-credit chapter labels can offer a manual advance.
// An unlabeled chapter or a percentage of duration is not evidence of credits.
bool isEndCreditsTitle(String title) {
  final normalized = title.toLowerCase().trim();
  return RegExp(r'^(?:\d+\s*[-.:]\s*)?(?:end credits?|closing credits?|final credits?|cr[eé]ditos finales|t[ií]tulos? de cr[eé]dito finales)$')
      .hasMatch(normalized);
}

Duration? episodeEndThreshold(Duration duration, {Duration? creditsStart}) {
  if (duration < const Duration(minutes: 1) || creditsStart == null) return null;
  final remaining = duration - creditsStart;
  // Reject suspiciously early markers. No threshold at all without evidence.
  if (creditsStart.inMilliseconds < duration.inMilliseconds * 0.90 ||
      remaining <= Duration.zero || remaining > const Duration(minutes: 3)) {
    return null;
  }
  return creditsStart;
}

bool reachedEpisodeEnd(Duration position, Duration duration, {Duration? creditsStart}) {
  final threshold = episodeEndThreshold(duration, creditsStart: creditsStart);
  return threshold != null && position >= threshold;
}

/// Doğal sıralı aday listesinden, seçilen adayın ardından gelenleri oynatma
/// kuyruğu olarak üretir.
///
/// Seçim, [listPlayableEntries] çıktısının anahtar uzayındadır (seçici
/// diyalog veya izleme geçmişinden gelen `entryKey`). Bilinmeyen/tek aday
/// durumlarında kuyruk boş döner; tek video içeren sıradan NZB'lerde otomatik
/// geçiş davranışı yoktur.
List<PlayableEntryDto> queueAfterEntry(
  List<PlayableEntryDto> entries,
  String? selectedKey,
) {
  if (selectedKey == null) return const [];
  final index = entries.indexWhere((entry) => entry.key == selectedKey);
  if (index < 0 || index + 1 >= entries.length) return const [];
  return List<PlayableEntryDto>.unmodifiable(entries.sublist(index + 1));
}

/// Bölüm sonunda sonraki bölümü duyuran geri sayım kartı (Android TV dahil
/// D-pad ile kullanılabilir).
///
/// - [onPlayNow]: "Şimdi oynat" veya geri sayım bitiminde çağrılır.
/// - [onCancel]: "Bölümü bitir", Geri/Esc veya geri sayım dışında kapatma.
/// - [onClearQueue]: "Kuyruğu temizle" — otomatik geçiş bu oturum için kapanır.
///
/// The card can appear during credits or at EOF; sonraki akış geçiş anında başlar ve motor
/// yalnızca oynatılan kareleri çeker (tembel akış kuralı). Kuyruk kurulumu ise
/// tamamen ağsız yapılır: NZB zaten ayrıştırılmış aday listesinden gelir.
class UpNextOverlay extends StatefulWidget {
  const UpNextOverlay({
    super.key,
    required this.entryName,
    required this.onPlayNow,
    required this.onCancel,
    this.onClearQueue,
    this.countdown = upNextCountdown,
    this.countdownEnabled = true,
    this.waitingForEnd = false,
  });

  final String entryName;
  final VoidCallback onPlayNow;
  final VoidCallback onCancel;
  final VoidCallback? onClearQueue;
  final Duration countdown;
  final bool countdownEnabled;
  /// During verified credits this card is manual-only; EOF starts the timer.
  final bool waitingForEnd;

  @override
  State<UpNextOverlay> createState() => _UpNextOverlayState();
}

class _UpNextOverlayState extends State<UpNextOverlay> with WidgetsBindingObserver {
  late int _remaining = widget.countdown.inSeconds;
  Timer? _timer;
  bool _finished = false;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final state = WidgetsBinding.instance.lifecycleState;
    _foreground = state == null || state == AppLifecycleState.resumed;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || !_foreground || !widget.countdownEnabled || widget.waitingForEnd || _remaining <= 0 ||
          ModalRoute.of(context)?.isCurrent == false) {
        return;
      }
      setState(() => _remaining--);
      if (_remaining <= 0) _play();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  void _play() {
    if (_finished) return;
    _finished = true;
    _timer?.cancel();
    widget.onPlayNow();
  }

  void _cancel() {
    if (_finished) return;
    _finished = true;
    _timer?.cancel();
    widget.onCancel();
  }

  void _clearQueue() {
    if (_finished) return;
    _finished = true;
    _timer?.cancel();
    widget.onClearQueue?.call();
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape ||
        event.logicalKey == LogicalKeyboardKey.goBack) {
      _cancel();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    const foreground = MareaColors.foam;
    final spanish = Localizations.localeOf(context).languageCode == 'es';
    final total = widget.countdown.inSeconds;
    // P3: the countdown fills the «Siguiente capítulo» button itself.
    final elapsed = total <= 0 ? 0.0 : (1 - _remaining / total).clamp(0.0, 1.0);
    return Align(
      alignment: Alignment.bottomRight,
      child: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 0, 20, 112),
        child: Focus(
          onKeyEvent: _handleKey,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Material(
              color: const Color(0xDB0B0F14),
              surfaceTintColor: Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: const BorderSide(color: Colors.white12),
              ),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            spanish ? 'A continuación' : l10n.upNextTitle,
                            style: TextStyle(
                              color: foreground.withValues(alpha: 0.65),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                        Text(
                          widget.waitingForEnd
                              ? (spanish ? 'Al terminar el capítulo' : 'After the episode ends')
                              : (spanish ? 'Empieza en $_remaining s' : l10n.upNextStarting(_remaining)),
                          style: TextStyle(
                            color: foreground.withValues(alpha: 0.5),
                            fontSize: 12,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      widget.entryName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: foreground,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        TextButton(
                          onPressed: _cancel,
                          style: TextButton.styleFrom(
                            foregroundColor: foreground,
                            backgroundColor: Colors.white.withValues(alpha: 0.08),
                            minimumSize: const Size(0, 44),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                          child: Text(spanish ? 'Cancelar' : l10n.upNextFinish),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _CountdownButton(
                            fill: elapsed,
                            onPressed: _play,
                            label: spanish ? 'Siguiente capítulo' : l10n.upNextPlayNow,
                          ),
                        ),
                      ],
                    ),
                    if (widget.onClearQueue != null)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: _clearQueue,
                          style: TextButton.styleFrom(
                              foregroundColor: foreground.withValues(alpha: 0.7)),
                          child: Text(l10n.upNextClearQueue),
                        ),
                      ),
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

/// Coral button that fills from left to right as the countdown runs.
class _CountdownButton extends StatelessWidget {
  const _CountdownButton({required this.fill, required this.onPressed,
      required this.label});
  final double fill;
  final VoidCallback onPressed;
  final String label;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(12);
    return Material(
      color: MareaColors.coral.withValues(alpha: 0.35),
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        autofocus: true,
        onTap: onPressed,
        focusColor: Colors.white24,
        child: SizedBox(
          height: 44,
          // The label is drawn twice: light over the empty part, dark over
          // the coral fill, so it stays readable at every second.
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: fill),
            duration: const Duration(seconds: 1),
            builder: (_, value, _) => Stack(fit: StackFit.expand, children: [
              _label(context, Colors.white),
              ClipRect(
                clipper: _LeftFraction(value),
                child: ColoredBox(color: MareaColors.coral,
                    child: ExcludeSemantics(child: _label(context, MareaColors.onCoral, copy: true))),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  /// [copy] is the visual duplicate over the fill: a RichText, so finders
  /// and screen readers see one label only.
  Widget _label(BuildContext context, Color color, {bool copy = false}) {
    final style = DefaultTextStyle.of(context).style.merge(
        TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: color));
    return Center(
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.skip_next_rounded, size: 20, color: color),
        const SizedBox(width: 6),
        Flexible(child: copy
            ? RichText(maxLines: 1, overflow: TextOverflow.ellipsis,
                text: TextSpan(text: label, style: style))
            : Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: style)),
      ]),
    );
  }
}

class _LeftFraction extends CustomClipper<Rect> {
  _LeftFraction(this.fraction);
  final double fraction;
  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, size.width * fraction, size.height);
  @override
  bool shouldReclip(_LeftFraction old) => old.fraction != fraction;
}
