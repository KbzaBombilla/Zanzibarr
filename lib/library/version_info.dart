// What a release name tells about a version (resolution, HDR, codec, audio
// language and format, size) and which versions deserve a badge. Everything
// is inferred from the name, never from inspecting the file: unknown stays
// unknown instead of being guessed.
import 'package:flutter/foundation.dart';

/// Audio language of a version, as the release name states it.
enum VersionAudio {
  /// Castellano (Spain) only.
  castellano,

  /// Spanish from Latin America.
  latino,

  /// Spanish plus the original language.
  dual,

  /// Several languages, Spanish among them.
  multi,

  /// Original version with Spanish subtitles.
  vose,

  /// No language stated.
  unknown,
}

/// Badge a version earns among its siblings.
enum VersionBadge { recommended, best, compatible, lightest }

@immutable
class VersionInfo {
  const VersionInfo({
    required this.rank,
    required this.resolution,
    this.dolbyVision = false,
    this.hdr,
    this.codec,
    this.audio = VersionAudio.unknown,
    this.audioFormat,
    this.atmos = false,
    this.channels,
    this.source,
    this.sizeBytes,
  });

  /// 4 = 4K, 3 = 1080p, 2 = 720p, 1 = SD, 0 = unknown.
  final int rank;

  /// "4K", "1080p", "720p", "SD", or null when unknown.
  final String? resolution;
  final bool dolbyVision;

  /// "HDR10+", "HDR10", "HDR", or null.
  final String? hdr;

  /// "HEVC", "H.264", "AV1", or null.
  final String? codec;
  final VersionAudio audio;

  /// "TrueHD", "DTS-HD", "DTS", "DD+", "Dolby Digital", "AAC", "FLAC".
  final String? audioFormat;
  final bool atmos;

  /// "7.1", "5.1", "2.0".
  final String? channels;

  /// "Remux", "BluRay", "WEB-DL", "WEBRip", "HDTV".
  final String? source;
  final int? sizeBytes;

  bool get hasSpanish =>
      audio == VersionAudio.castellano ||
      audio == VersionAudio.dual ||
      audio == VersionAudio.multi ||
      audio == VersionAudio.latino;

  /// Plays on almost anything: H.264, no HDR, not above 1080p.
  bool get broadlyCompatible =>
      codec == 'H.264' && hdr == null && !dolbyVision && rank <= 3 && rank > 0;

  static final _sizePattern = RegExp(
    r'(\d+(?:[.,]\d+)?)\s*(t|g|m)i?b\b',
    caseSensitive: false,
  );

  static VersionInfo parse(String releaseName, {int? observedRank}) {
    final raw = releaseName;
    // Separators to spaces so "\b" works on "Faro.Norte.1080p.x265".
    final n =
        ' ${raw.toLowerCase().replaceAll(RegExp(r'[._\[\]\(\)\{\}\-,+]'), ' ')} ';
    bool has(String pattern) => RegExp(pattern).hasMatch(n);

    final lowerName = raw.toLowerCase();
    // Some releases join resolution directly to a known HDR/codec tag.
    bool joinedResolution(String tag) => RegExp(
      r'\b(?:' + tag + r')(?=(?:dovi|dv|hdr10|hdr|hevc|x265|h265|x264|h264)(?:\b|[0-9]))',
    ).hasMatch(lowerName);
    // Use explicit resolution tags or pixel dimensions. HDR/DV/HEVC do not
    // imply 4K. Bare numbers must be bracketed or follow a quality label,
    // so years or movie titles are not accidentally treated as resolution.
    bool explicitNumber(String height) =>
        RegExp(r'\[\s*' + height + r'\s*\]|\(\s*' + height +
            r'\s*\)|\b(?:quality|calidad|resolution|resolucion)\s*[:=]?\s*' +
            height + r'\b').hasMatch(lowerName);
    bool dimensions(String widths, String heights) =>
        RegExp(r'\b(?:' + widths + r')\s*[x×]\s*(?:' +
            heights + r')\b').hasMatch(lowerName);
    final int rank;
    final String? resolution;
    if (observedRank != null && observedRank >= 1 && observedRank <= 4) {
      rank = observedRank;
      resolution = const ['','SD','720p','1080p','4K'][rank];
    } else if (has(r'\b(?:2160\s*[pi]|4\s*k|u\s*hd|ultra\s*hd)\b') ||
        dimensions('3840|4096', '2160|1600|1608|1644|1716|1720|1800|2024') ||
        explicitNumber('2160') || joinedResolution('2160p|4k|uhd')) {
      (rank, resolution) = (4, '4K');
    } else if (has(r'\b(?:1080\s*[pi]|full\s*hd|fhd)\b') ||
        dimensions('1920', '1080|800|804|808|816|960') ||
        explicitNumber('1080') || joinedResolution('1080p|fhd')) {
      (rank, resolution) = (3, '1080p');
    } else if (has(r'\b720\s*[pi]\b') ||
        dimensions('1280', '720|534|536|544') ||
        explicitNumber('720') || joinedResolution('720p')) {
      (rank, resolution) = (2, '720p');
    } else if (has(r'\b(?:480\s*[pi]|576\s*[pi]|sd|dvdrip|xvid)\b') ||
        dimensions('640|720', '480|576')) {
      (rank, resolution) = (1, 'SD');
    } else {
      (rank, resolution) = (0, null);
    }

    final lower = raw.toLowerCase();
    final dv = has(r'\b(dv|dovi|dolby ?vision)\b');
    final String? hdr = lower.contains('hdr10+') || has(r'\bhdr10plus\b')
        ? 'HDR10+'
        : has(r'\bhdr10\b')
        ? 'HDR10'
        : has(r'\bhdr\b')
        ? 'HDR'
        : null;
    final String? codec = has(r'\b(hevc|[xh] ?265)\b')
        ? 'HEVC'
        : has(r'\b(avc|[xh] ?264)\b')
        ? 'H.264'
        : has(r'\bav1\b')
        ? 'AV1'
        : null;

    final spanishCode = has(r'\b(spa|esp)\b');
    final castellano =
        has(r'\b(castellano|spanish|espanol|español|cast)\b') ||
        has(r'\bspa\b') ||
        has(r'\besp\b');
    final latino = has(r'\b(latino|lat|latam|spanish la)\b');
    final english = has(r'\b(eng|english|ingles|inglés)\b');
    final VersionAudio audio;
    if (latino && !has(r'\b(castellano|cast|es es|españa|espana)\b')) {
      audio = VersionAudio.latino;
    } else if (has(r'\bdual\b') ||
        (castellano && english) ||
        (spanishCode && english)) {
      audio = VersionAudio.dual;
    } else if (has(r'\bmulti\b') && (castellano || spanishCode || latino)) {
      audio = VersionAudio.multi;
    } else if (has(r'\b(vose|vos|subesp|subs? esp)\b')) {
      audio = VersionAudio.vose;
    } else if (latino) {
      audio = VersionAudio.latino;
    } else if (castellano || spanishCode) {
      audio = VersionAudio.castellano;
    } else {
      audio = VersionAudio.unknown;
    }

    final String? audioFormat = has(r'\btruehd\b')
        ? 'TrueHD'
        : has(r'\bdts ?(hd|ma|x)\b')
        ? 'DTS-HD'
        : has(r'\bdts\b')
        ? 'DTS'
        : has(r'\b(eac3|ddp|ddplus)\b') ||
              has(r'\bddp ?[257]') ||
              lower.contains('dd+')
        ? 'DD+'
        : has(r'\b(ac3|dd)\b') || has(r'\bdd ?[257]')
        ? 'Dolby Digital'
        : has(r'\baac\b')
        ? 'AAC'
        : has(r'\bflac\b')
        ? 'FLAC'
        : null;
    final atmos = has(r'\batmos\b');
    String? channels;
    final dotted = RegExp(
      r'(?:^|[^0-9])([257])[ .]([01])(?![0-9])',
    ).firstMatch(lower);
    if (dotted != null) {
      channels = '${dotted.group(1)}.${dotted.group(2)}';
    } else {
      final ch = RegExp(r'(?:^|[^0-9])([268])ch\b').firstMatch(lower);
      if (ch != null) {
        channels = switch (ch.group(1)) {
          '8' => '7.1',
          '6' => '5.1',
          _ => '2.0',
        };
      }
    }

    final String? source = has(r'\bremux\b')
        ? 'Remux'
        : has(r'\b(bluray|blu ray|bdrip|brrip)\b')
        ? 'BluRay'
        : has(r'\bweb ?dl\b')
        ? 'WEB-DL'
        : has(r'\bwebrip\b')
        ? 'WEBRip'
        : has(r'\bhdtv\b')
        ? 'HDTV'
        : null;

    int? sizeBytes;
    final size = _sizePattern.firstMatch(raw) ??
        RegExp(r'\((\d+(?:[.,]\d+)?)\s*(t|g|m)\s*\)',
            caseSensitive: false).firstMatch(raw);
    if (size != null) {
      final value = double.tryParse(size.group(1)!.replaceAll(',', '.'));
      if (value != null) {
        final unit = switch (size.group(2)!.toLowerCase()) {
          't' => 1 << 40,
          'g' => 1 << 30,
          _ => 1 << 20,
        };
        sizeBytes = (value * unit).round();
      }
    }

    return VersionInfo(
      rank: rank,
      resolution: resolution,
      dolbyVision: dv,
      hdr: hdr,
      codec: codec,
      audio: audio,
      audioFormat: audioFormat,
      atmos: atmos,
      channels: channels,
      source: source,
      sizeBytes: sizeBytes,
    );
  }

  /// Group known resolutions by dynamic range; unknown is never assumed 4K.
  String get qualityCategory => '$rank:${dolbyVision || hdr != null ? 'hdr' : 'standard'}';

  String? get qualityLabel => resolution == null ? null :
      (dolbyVision || hdr != null ? '$resolution HDR' : resolution);

  /// Higher wins within a category: explicitly Castilian/dual, then
  /// technical features; size is only a final tie-break, not proof of quality.
  int get languagePreference => switch (audio) {
    VersionAudio.castellano || VersionAudio.dual => 4,
    VersionAudio.multi => 3,
    VersionAudio.latino => 2,
    VersionAudio.vose => 1,
    _ => 0,
  };

  int get groupScore => languagePreference * 100000 +
      qualityScore * 10 + (broadlyCompatible ? 3 : 0);

  /// Quality score for "Mejor calidad": resolution, then HDR, source, audio.
  int get qualityScore =>
      rank * 1000 +
      (dolbyVision ? 120 : 0) +
      (hdr != null ? 100 : 0) +
      switch (source) {
        'Remux' => 60,
        'BluRay' => 40,
        'WEB-DL' => 30,
        'WEBRip' => 20,
        _ => 0,
      } +
      (atmos ? 15 : 0) +
      (audioFormat == 'TrueHD' || audioFormat == 'DTS-HD' ? 10 : 0);
}

/// Badges for each index of [infos]. [maxRank] is the best resolution the
/// device plays comfortably (3 = 1080p on phones, 4 = 4K on TVs/desktops).
/// One version alone gets no badge: there is nothing to compare.
List<Set<VersionBadge>> versionBadges(
  List<VersionInfo> infos, {
  int maxRank = 4,
}) {
  final badges = [for (final _ in infos) <VersionBadge>{}];
  if (infos.length < 2) return badges;

  int argBest(int Function(VersionInfo) score) {
    var best = 0;
    for (var i = 1; i < infos.length; i++) {
      if (score(infos[i]) > score(infos[best])) best = i;
    }
    return best;
  }

  // Recommended: Spanish audio first, then the best resolution the device
  // handles, then HEVC/H.264 (cheaper to decode than AV1), then quality.
  final recommended = argBest((v) {
    // Above what the device plays well: just below its best, above the rest.
    final fit = v.rank > maxRank ? maxRank * 1000 - 500 : v.rank * 1000;
    return v.languagePreference * 30000 +
        fit +
        (v.codec == 'HEVC' || v.codec == 'H.264' ? 300 : 0) +
        v.qualityScore % 1000;
  });
  badges[recommended].add(VersionBadge.recommended);

  final best = argBest((v) => v.qualityScore);
  if (best != recommended &&
      infos[best].qualityScore > infos[recommended].qualityScore) {
    badges[best].add(VersionBadge.best);
  }

  final sized = [
    for (var i = 0; i < infos.length; i++)
      if (infos[i].sizeBytes != null) i,
  ];
  if (sized.length >= 2) {
    var light = sized.first;
    for (final i in sized) {
      if (infos[i].sizeBytes! < infos[light].sizeBytes!) light = i;
    }
    if (badges[light].isEmpty) badges[light].add(VersionBadge.lightest);
  }

  final compatible = [
    for (var i = 0; i < infos.length; i++)
      if (infos[i].broadlyCompatible) i,
  ];
  if (compatible.isNotEmpty && compatible.length < infos.length) {
    final pick = compatible.reduce(
      (a, b) => infos[a].rank >= infos[b].rank ? a : b,
    );
    if (badges[pick].isEmpty) badges[pick].add(VersionBadge.compatible);
  }
  return badges;
}
