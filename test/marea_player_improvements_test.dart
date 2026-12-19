import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/library/local_library.dart';
import 'package:zanzibarr/player/intro_markers.dart';
import 'package:zanzibarr/player/rebuffer_policy.dart';
import 'package:zanzibarr/player/playback_startup_guard.dart';

void main() {
  test('PAR2 is not offered for NNTP authentication or network failures', () {
    expect(canRepairStreamStartupError('NNTP authentication timed out'), isFalse);
    expect(canRepairStreamStartupError('authentication failed'), isFalse);
    expect(canRepairStreamStartupError('too many connections'), isFalse);
    expect(canRepairStreamStartupError('connection reset'), isFalse);
    expect(canRepairStreamStartupError('missing segment'), isTrue);
    expect(canRepairStreamStartupError('article not found'), isTrue);
  });
  test('intro range is bounded and offers skip only inside the segment', () {
    const range = IntroRange(Duration(seconds: 15), Duration(seconds: 65));
    expect(IntroRange.decode(range.encode())?.end, const Duration(seconds: 65));
    expect(range.canSkip(const Duration(seconds: 20), const Duration(minutes: 40)), isTrue);
    expect(range.canSkip(const Duration(seconds: 10), const Duration(minutes: 40)), isFalse);
    expect(range.canSkip(const Duration(seconds: 65), const Duration(minutes: 40)), isFalse);
    expect(range.canSkip(const Duration(seconds: 20), const Duration(seconds: 60)), isFalse);
    expect(IntroRange.decode('[20000,10000]'), isNull);
  });
  test('intro scope is exact TV ID and season; unverified files stay separate', () {
    LocalLibraryItem ep(String path, int? id, int season) => LocalLibraryItem(
      nzbPath: path, releaseName: path, title: 'Show', year: null,
      imported: true, tmdbId: id, season: season, episode: 1);
    expect(IntroRange.scopeFor(ep('a', 100, 1)), IntroRange.scopeFor(ep('b', 100, 1)));
    expect(IntroRange.scopeFor(ep('a', 100, 1)), isNot(IntroRange.scopeFor(ep('a', 100, 2))));
    expect(IntroRange.scopeFor(ep('a', null, 1)), isNot(IntroRange.scopeFor(ep('b', null, 1))));
  });
  test('buffer adaptation requires two sustained stalls, only once per media', () {
    final policy = RebufferPolicy();
    final start = DateTime(2026, 1, 1);
    bool observe(int seconds, bool buffering, {bool eligible = true}) => policy.observe(
      buffering: buffering, eligible: eligible, now: start.add(Duration(seconds: seconds)));
    expect(observe(0, true), isFalse);
    expect(observe(2, false), isFalse);
    expect(observe(4, true), isFalse);
    expect(observe(6, false), isTrue);
    expect(observe(7, true), isFalse);
    expect(observe(9, false), isFalse);
    policy.reset();
    expect(observe(10, true, eligible: false), isFalse);
    expect(observe(12, false), isFalse);
    expect(observe(14, true), isFalse);
    policy.interrupt();
    expect(observe(16, false), isFalse);
  });
}
