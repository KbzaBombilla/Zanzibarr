/// Rebalances the bounded demux buffer only after two real playback stalls.
class RebufferPolicy {
  DateTime? _started;
  final List<DateTime> _recent = [];
  bool _applied = false;

  void reset() {
    _started = null;
    _recent.clear();
    _applied = false;
  }

  void interrupt() {
    _started = null;
    _recent.clear();
  }

  bool observe({required bool buffering, required bool eligible, required DateTime now}) {
    if (_applied || !eligible) {
      _started = null;
      return false;
    }
    if (buffering) {
      _started ??= now;
      return false;
    }
    final start = _started;
    _started = null;
    if (start == null || now.difference(start) < const Duration(seconds: 1)) return false;
    _recent.removeWhere((event) => now.difference(event) > const Duration(seconds: 90));
    _recent.add(now);
    if (_recent.length < 2) return false;
    _applied = true;
    return true;
  }
}
