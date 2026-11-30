import 'package:flutter_test/flutter_test.dart';
import 'package:mediabrah/core/util/formatters.dart';

void main() {
  group('formatDuration', () {
    test('pads seconds and adds hours only when needed', () {
      expect(formatDuration(const Duration(seconds: 7)), '0:07');
      expect(formatDuration(const Duration(seconds: 90)), '1:30');
      expect(formatDuration(const Duration(minutes: 3, seconds: 7)), '3:07');
      expect(
        formatDuration(const Duration(hours: 1, minutes: 2, seconds: 3)),
        '1:02:03',
      );
    });

    test('handles unknown and negative durations', () {
      expect(formatDuration(null), '--:--');
      expect(formatDuration(const Duration(seconds: -1)), '--:--');
    });
  });

  group('formatBytes', () {
    test('uses binary units with one decimal below 100', () {
      expect(formatBytes(512), '512 B');
      expect(formatBytes(1536), '1.5 KB');
      expect(formatBytes(5 * 1024 * 1024), '5.0 MB');
      expect(formatBytes(250 * 1024 * 1024), '250 MB');
    });

    test('handles unknown sizes', () {
      expect(formatBytes(null), '—');
      expect(formatBytes(0), '—');
    });
  });

  group('formatCount', () {
    test('shortens large counts', () {
      expect(formatCount(999), '999');
      expect(formatCount(1234), '1.2K');
      expect(formatCount(15400), '15K');
      expect(formatCount(1500000), '1.5M');
      expect(formatCount(1500000000), '1.5B');
    });

    test('handles unknown counts', () {
      expect(formatCount(null), '—');
    });
  });

  group('formatQuality', () {
    test('prefers resolution, then bitrate', () {
      expect(formatQuality(height: 1080, fps: 30), '1080p');
      expect(formatQuality(height: 1080, fps: 60), '1080p60');
      expect(formatQuality(bitrate: 320), '320 kbps');
      expect(formatQuality(), 'Auto');
    });
  });
}
