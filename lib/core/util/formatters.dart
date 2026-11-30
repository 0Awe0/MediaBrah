/// Small display helpers shared by the downloader, library and players.
library;

/// `3:07`, `1:02:03` or `--:--` when the duration is unknown.
String formatDuration(Duration? duration) {
  if (duration == null || duration.isNegative) return '--:--';
  final hours = duration.inHours;
  final minutes = duration.inMinutes.remainder(60);
  final seconds = duration.inSeconds.remainder(60);
  final paddedSeconds = seconds.toString().padLeft(2, '0');
  if (hours > 0) {
    return '$hours:${minutes.toString().padLeft(2, '0')}:$paddedSeconds';
  }
  return '$minutes:$paddedSeconds';
}

/// `1.4 MB`, `812 KB`, `—` when the size is unknown.
String formatBytes(int? bytes) {
  if (bytes == null || bytes <= 0) return '—';
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  final decimals = value >= 100 || unit == 0 ? 0 : 1;
  return '${value.toStringAsFixed(decimals)} ${units[unit]}';
}

/// `1.2K`, `3.4M`, `1.5B` for view counts and other big integers.
String formatCount(int? count) {
  if (count == null || count < 0) return '—';
  const units = ['', 'K', 'M', 'B', 'T'];
  var value = count.toDouble();
  var unit = 0;
  while (value >= 1000 && unit < units.length - 1) {
    value /= 1000;
    unit++;
  }
  final decimals = value >= 10 || unit == 0 ? 0 : 1;
  return '${value.toStringAsFixed(decimals)}${units[unit]}';
}

/// `1080p60`, `720p`, `320 kbps` — the short label used on format chips.
String formatQuality({int? height, double? fps, double? bitrate}) {
  if (height != null && height > 0) {
    final suffix = (fps ?? 0) >= 50 ? '${fps!.round()}' : '';
    return '${height}p$suffix';
  }
  if (bitrate != null && bitrate > 0) return '${bitrate.round()} kbps';
  return 'Auto';
}
