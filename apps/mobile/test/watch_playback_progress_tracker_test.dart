import 'package:flutter_test/flutter_test.dart';
import 'package:winna_mobile/features/feed/data/watch_playback_progress_tracker.dart';

void main() {
  group('WatchPlaybackProgressTracker', () {
    test('accumulates natural playback time', () {
      final tracker = WatchPlaybackProgressTracker();
      const duration = Duration(seconds: 30);

      expect(tracker.observe(
        position: Duration.zero, duration: duration, isPlaying: true,
      ), isFalse);
      expect(tracker.observe(
        position: const Duration(milliseconds: 600),
        duration: duration, isPlaying: true,
      ), isFalse);
      expect(tracker.observe(
        position: const Duration(seconds: 1, milliseconds: 200),
        duration: duration, isPlaying: true,
      ), isFalse);
      expect(tracker.watchedSeconds, 1);
    });

    test('does not count forward or backward seek jumps', () {
      final tracker = WatchPlaybackProgressTracker();
      const duration = Duration(seconds: 30);
      tracker.observe(position: Duration.zero, duration: duration, isPlaying: true);
      tracker.observe(
        position: const Duration(seconds: 1), duration: duration, isPlaying: true,
      );
      tracker.resetPosition();
      tracker.observe(
        position: const Duration(seconds: 20), duration: duration, isPlaying: true,
      );
      tracker.observe(
        position: const Duration(seconds: 19), duration: duration, isPlaying: true,
      );
      expect(tracker.watchedSeconds, 1);
    });

    test('does not count paused time and starts a fresh baseline on resume', () {
      final tracker = WatchPlaybackProgressTracker();
      const duration = Duration(seconds: 30);
      tracker.observe(position: Duration.zero, duration: duration, isPlaying: true);
      tracker.observe(
        position: const Duration(seconds: 1), duration: duration, isPlaying: true,
      );
      tracker.observe(
        position: const Duration(seconds: 1), duration: duration, isPlaying: false,
      );
      tracker.observe(
        position: const Duration(seconds: 10), duration: duration, isPlaying: true,
      );
      tracker.observe(
        position: const Duration(seconds: 11), duration: duration, isPlaying: true,
      );
      expect(tracker.watchedSeconds, 2);
    });

    test('marks completion only on a natural playback step at the end', () {
      final tracker = WatchPlaybackProgressTracker();
      const duration = Duration(seconds: 10);
      tracker.observe(
        position: Duration.zero, duration: duration, isPlaying: true,
      );
      for (var second = 1; second <= 9; second++) {
        expect(tracker.observe(
          position: Duration(seconds: second),
          duration: duration, isPlaying: true,
        ), isFalse);
      }
      expect(tracker.observe(
        position: const Duration(milliseconds: 9500),
        duration: duration, isPlaying: true,
      ), isTrue);

      final seeked = WatchPlaybackProgressTracker();
      seeked.observe(position: Duration.zero, duration: duration, isPlaying: true);
      seeked.resetPosition();
      seeked.observe(
        position: const Duration(milliseconds: 9800),
        duration: duration, isPlaying: true,
      );
      expect(seeked.observe(
        position: const Duration(milliseconds: 9900),
        duration: duration, isPlaying: true,
      ), isFalse);
    });

    test('reset clears accumulated time', () {
      final tracker = WatchPlaybackProgressTracker();
      const duration = Duration(seconds: 20);
      tracker.observe(position: Duration.zero, duration: duration, isPlaying: true);
      tracker.observe(
        position: const Duration(seconds: 1), duration: duration, isPlaying: true,
      );
      tracker.observe(
        position: const Duration(seconds: 2), duration: duration, isPlaying: true,
      );
      expect(tracker.watchedSeconds, 2);
      tracker.reset();
      expect(tracker.watchedSeconds, 0);
    });
  });
}
