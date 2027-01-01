import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../l10n/app_localizations.dart';
import '../marea_startup_screen.dart';
import '../player_format.dart';

/// Lightweight, entirely Flutter-rendered TV chrome. It deliberately shares
/// no media_kit types, so Tizen/webOS packages never pull in libmpv.
class TvPlayerControls extends StatelessWidget {
  const TvPlayerControls({
    super.key,
    required this.visible,
    required this.ready,
    required this.playing,
    required this.buffering,
    required this.filename,
    required this.status,
    this.showLegacyTitle = true,
    this.playbackBadge,
    required this.position,
    required this.duration,
    required this.rate,
    required this.volume,
    required this.volumeSupported,
    required this.audioTracks,
    required this.subtitleEnabled,
    required this.playButtonFocusNode,
    required this.onClose,
    required this.onTogglePlay,
    this.onNextEpisode,
    required this.onSeek,
    required this.onSeekRelative,
    required this.onRate,
    required this.onVolume,
    required this.onAudioTrack,
    required this.onToggleSubtitles,
    required this.onSearchSubtitles,
  });

  final bool visible;
  final bool ready;
  final bool playing;
  final bool buffering;
  final String filename;
  final String status;
  final bool showLegacyTitle;
  final String? playbackBadge;
  final Duration position;
  final Duration duration;
  final double rate;
  final double volume;
  final bool volumeSupported;
  final List<VideoAudioTrack> audioTracks;
  final bool subtitleEnabled;
  final FocusNode playButtonFocusNode;
  final VoidCallback onClose;
  final VoidCallback onTogglePlay;
  final VoidCallback? onNextEpisode;
  final ValueChanged<Duration> onSeek;
  final ValueChanged<Duration> onSeekRelative;
  final ValueChanged<double> onRate;
  final ValueChanged<double> onVolume;
  final ValueChanged<String> onAudioTrack;
  final VoidCallback onToggleSubtitles;
  final VoidCallback onSearchSubtitles;

  static const _rates = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final shown = ready && (visible || !playing);
    return Stack(
      fit: StackFit.expand,
      children: [
        // A2 "Mínimo": the Marea loading screen until the video plays.
        if (!ready)
          MareaStartupScreen(
            title: filename,
            status: status,
            onClose: onClose,
          ),
        if (buffering && ready)
          const Center(
            child: SizedBox.square(
              dimension: 44,
              child: CircularProgressIndicator(strokeWidth: 3),
            ),
          ),
        if (shown) ...[
          const Align(
            alignment: Alignment.topCenter,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xCC000000), Colors.transparent],
                ),
              ),
              child: SizedBox(height: 116),
            ),
          ),
          Positioned(
            left: 18,
            right: 18,
            top: 16,
            child: Row(
              children: [
                IconButton(
                  tooltip: l10n.closePlayer,
                  onPressed: onClose,
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (showLegacyTitle) Text(
                        filename,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (showLegacyTitle || playbackBadge != null) Text(
                        showLegacyTitle ? status : playbackBadge!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white60,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Align(
            alignment: Alignment.bottomCenter,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Color(0xE6000000)],
                ),
              ),
              child: SizedBox(height: 190),
            ),
          ),
          Positioned(
            left: 20,
            right: 20,
            bottom: 16,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 3,
                          thumbShape: const RoundSliderThumbShape(
                            enabledThumbRadius: 6,
                          ),
                        ),
                        child: Slider(
                          value: duration.inMilliseconds <= 0
                              ? 0
                              : (position.inMilliseconds /
                                        duration.inMilliseconds)
                                    .clamp(0.0, 1.0),
                          onChanged: ready && duration.inMilliseconds > 0
                              ? (value) => onSeek(
                                  Duration(
                                    milliseconds:
                                        (value * duration.inMilliseconds)
                                            .round(),
                                  ),
                                )
                              : null,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '${formatPlayerDuration(position)} / ${formatPlayerDuration(duration)}',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 11,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    IconButton(
                      focusNode: playButtonFocusNode,
                      tooltip: playing ? l10n.pause : l10n.play,
                      onPressed: ready ? onTogglePlay : null,
                      iconSize: 32,
                      icon: Icon(
                        playing
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                      ),
                    ),
                    IconButton(
                      tooltip: l10n.seekBackSeconds(10),
                      onPressed: ready
                          ? () => onSeekRelative(const Duration(seconds: -10))
                          : null,
                      icon: const Icon(Icons.replay_10_rounded),
                    ),
                    IconButton(
                      tooltip: l10n.seekForwardSeconds(10),
                      onPressed: ready
                          ? () => onSeekRelative(const Duration(seconds: 10))
                          : null,
                      icon: const Icon(Icons.forward_10_rounded),
                    ),
                    if (onNextEpisode != null)
                      IconButton(
                        tooltip: Localizations.localeOf(context).languageCode == 'es'
                            ? 'Siguiente capítulo' : l10n.upNextTitle,
                        onPressed: ready ? onNextEpisode : null,
                        icon: const Icon(Icons.skip_next_rounded),
                      ),
                    PopupMenuButton<double>(
                      tooltip: l10n.playbackSpeedTooltip,
                      initialValue: rate,
                      onSelected: onRate,
                      itemBuilder: (_) => [
                        for (final value in _rates)
                          PopupMenuItem(
                            value: value,
                            child: Text('${formatPlayerRate(value)}×'),
                          ),
                      ],
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(
                          '${formatPlayerRate(rate)}×',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const Spacer(),
                    if (audioTracks.isNotEmpty)
                      PopupMenuButton<String>(
                        tooltip: l10n.audioTrack,
                        icon: const Icon(Icons.audiotrack_rounded),
                        onSelected: onAudioTrack,
                        itemBuilder: (_) => [
                          for (final track in audioTracks)
                            PopupMenuItem(
                              value: track.id,
                              child: Text(
                                track.label?.isNotEmpty == true
                                    ? track.label!
                                    : '${track.language ?? l10n.audioTrack} · ${track.id}',
                              ),
                            ),
                        ],
                      ),
                    IconButton(
                      tooltip: l10n.subtitleTrack,
                      onPressed: onToggleSubtitles,
                      icon: Icon(
                        subtitleEnabled
                            ? Icons.subtitles_rounded
                            : Icons.subtitles_outlined,
                      ),
                    ),
                    IconButton(
                      tooltip: l10n.subtitleSearchTooltip,
                      onPressed: onSearchSubtitles,
                      icon: const Icon(Icons.travel_explore_rounded),
                    ),
                    if (volumeSupported) ...[
                      const SizedBox(width: 8),
                      const Icon(Icons.volume_up_rounded, size: 20),
                      SizedBox(
                        width: 120,
                        child: Slider(
                          value: (volume / 100).clamp(0.0, 1.0),
                          onChanged: (value) => onVolume(value * 100),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
