/// `mm:ss.d` — the ground-station clock readout.
String formatClock(Duration d) {
  final clamped = d.isNegative ? Duration.zero : d;
  final totalTenths = clamped.inMilliseconds ~/ 100;
  final minutes = totalTenths ~/ 600;
  final seconds = (totalTenths % 600) / 10;
  return '${minutes.toString().padLeft(2, '0')}:'
      '${seconds.toStringAsFixed(1).padLeft(4, '0')}';
}

/// `m:ss` — compact axis labels.
String formatShort(Duration d) {
  final clamped = d.isNegative ? Duration.zero : d;
  final totalSeconds = clamped.inMilliseconds ~/ 1000;
  final minutes = totalSeconds ~/ 60;
  final seconds = totalSeconds % 60;
  return '$minutes:${seconds.toString().padLeft(2, '0')}';
}
