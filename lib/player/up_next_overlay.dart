import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_localizations.dart';
import '../src/rust/api/streaming.dart';

/// Bölüm sonunda otomatik geçişten önce beklenen süre.
const upNextCountdown = Duration(seconds: 15);

// Only explicit end-credit labels near the end are trusted. Generic chapter
// numbers, opening titles and post-credit scenes are not credit markers.
bool isEndCreditsTitle(String title) {
  final normalized = title.toLowerCase().trim();
  if (RegExp(r'\b(opening|intro|post|after|mid|inicio|apertura|escena)\b')
      .hasMatch(normalized)) return false;
  return RegExp(r'\b(end credits?|closing credits?|final credits?|credits?|cr[eé]ditos(?: finales)?|ending|outro)\b')
      .hasMatch(normalized);
}

Duration? episodeEndThreshold(Duration duration, {Duration? creditsStart}) {
  if (duration < const Duration(minutes: 1)) return null;
  if (creditsStart != null &&
      creditsStart.inMilliseconds >= duration.inMilliseconds * 0.75 &&
      creditsStart < duration) return creditsStart;
  return Duration(milliseconds: (duration.inMilliseconds * 0.97).ceil());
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
  });

  final String entryName;
  final VoidCallback onPlayNow;
  final VoidCallback onCancel;
  final VoidCallback? onClearQueue;
  final Duration countdown;
  final bool countdownEnabled;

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
      if (!mounted || !_foreground || !widget.countdownEnabled || _remaining <= 0 ||
          ModalRoute.of(context)?.isCurrent == false) return;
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
    const foreground = Colors.white;
    final spanish = Localizations.localeOf(context).languageCode == 'es';
    return Align(
      alignment: Alignment.bottomRight,
      child: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 0, 20, 112),
        child: Focus(
          onKeyEvent: _handleKey,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 370),
            child: Material(
              color: const Color(0xF21A2430),
              surfaceTintColor: Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: const BorderSide(color: Colors.white12),
              ),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.upcoming_outlined,
                          size: 16,
                          color: foreground.withValues(alpha: 0.6),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            spanish ? 'A continuación' : l10n.upNextTitle,
                            style: TextStyle(
                              color: foreground.withValues(alpha: 0.6),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                        Text(
                          l10n.upNextStarting(_remaining),
                          style: TextStyle(
                            color: foreground.withValues(alpha: 0.45),
                            fontSize: 12,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: widget.countdown.inSeconds <= 0 ? 0 :
                          _remaining / widget.countdown.inSeconds,
                      minHeight: 3,
                      backgroundColor: Colors.white12,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      widget.entryName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: foreground.withValues(alpha: 0.92),
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 12),
                    // Dar ekranlarda/uzun etiketlerde satır taşmaması için
                    // düğmeler satırsonra sarılır (TV'de D-pad sırayla gezer).
                    Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        if (widget.onClearQueue != null) TextButton(
                          onPressed: _clearQueue,
                          child: Text(l10n.upNextClearQueue),
                        ),
                        TextButton(
                          onPressed: _cancel,
                          child: Text(spanish ? 'Cancelar' : l10n.upNextFinish),
                        ),
                        FilledButton.icon(
                          autofocus: true,
                          onPressed: _play,
                          icon: const Icon(Icons.skip_next_rounded),
                          label: Text(spanish ? 'Siguiente capítulo' : l10n.upNextPlayNow),
                        ),
                      ],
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
