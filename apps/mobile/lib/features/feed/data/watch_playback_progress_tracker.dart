/// Tracks real playback time without counting seek jumps or paused time.
class WatchPlaybackProgressTracker {
  int _watchedMilliseconds = 0;
  Duration? _lastPosition;

  int get watchedSeconds => _watchedMilliseconds ~/ 1000;

  /// Returns true only when playback naturally reaches the end.
  bool observe({
    required Duration position,
    required Duration duration,
    required bool isPlaying,
  }) {
    if (!isPlaying) {
      _lastPosition = null;
      return false;
    }

    final previous = _lastPosition;
    _lastPosition = position;
    if (previous == null) return false;

    final delta = position - previous;
    final isNaturalPlaybackStep =
        delta > Duration.zero && delta <= const Duration(seconds: 2);
    if (!isNaturalPlaybackStep) return false;

    _watchedMilliseconds += delta.inMilliseconds;
    final reachedEnd = duration > Duration.zero &&
        position >= duration - const Duration(milliseconds: 800);
    final watchedEnoughToComplete =
        _watchedMilliseconds >= (duration.inMilliseconds * 0.8).round();
    return reachedEnd && watchedEnoughToComplete;
  }

  /// Call before/after seeking, pausing, or changing playback lifecycle.
  void resetPosition() {
    _lastPosition = null;
  }

  /// Call when a new video controller is initialized.
  void reset() {
    _watchedMilliseconds = 0;
    _lastPosition = null;
  }
}
