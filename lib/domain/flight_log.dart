import 'dart:math' as math;

import 'flight_event.dart';
import 'flight_sample.dart';

/// Min / max / mean of one telemetry channel.
class TelemetryStats {
  const TelemetryStats({
    required this.min,
    required this.max,
    required this.mean,
  });

  final double min;
  final double max;
  final double mean;

  factory TelemetryStats.fromValues(Iterable<double> values) {
    final list = values.toList(growable: false);
    if (list.isEmpty) return const TelemetryStats(min: 0, max: 0, mean: 0);
    var min = list.first;
    var max = list.first;
    var sum = 0.0;
    for (final v in list) {
      min = math.min(min, v);
      max = math.max(max, v);
      sum += v;
    }
    return TelemetryStats(min: min, max: max, mean: sum / list.length);
  }
}

/// An immutable, time-ordered recording.
///
/// Samples are expected to start at [Duration.zero] — the parser shifts any
/// incoming log so that the first frame sits at zero.
class FlightLog {
  FlightLog({
    required this.name,
    required this.source,
    required List<FlightSample> samples,
    required List<FlightEvent> events,
    List<String> warnings = const [],
  }) : samples = List.unmodifiable(samples),
       events = List.unmodifiable(
         [...events]..sort((a, b) => a.time.compareTo(b.time)),
       ),
       warnings = List.unmodifiable(warnings) {
    if (samples.isEmpty) {
      throw ArgumentError.value(
        samples,
        'samples',
        'a log needs at least one sample',
      );
    }
    for (var i = 1; i < samples.length; i++) {
      if (samples[i].time < samples[i - 1].time) {
        throw ArgumentError.value(
          samples,
          'samples',
          'samples must be sorted by time (index $i is out of order)',
        );
      }
    }
  }

  final String name;
  final String source;
  final List<FlightSample> samples;
  final List<FlightEvent> events;

  /// Non-fatal problems found while building this log (skipped rows, gaps…).
  final List<String> warnings;

  late final TelemetryStats altitude = TelemetryStats.fromValues(
    samples.map((s) => s.altitudeM),
  );
  late final TelemetryStats speed = TelemetryStats.fromValues(
    samples.map((s) => s.speedMs),
  );
  late final TelemetryStats battery = TelemetryStats.fromValues(
    samples.map((s) => s.batteryPct),
  );

  Duration get duration => samples.last.time - samples.first.time;

  double get batteryDrainPerMinute {
    final minutes = duration.inMilliseconds / 60000;
    if (minutes <= 0) return 0;
    return (samples.first.batteryPct - samples.last.batteryPct) / minutes;
  }

  /// Index of the last sample whose time is <= [time].
  int indexAt(Duration time) {
    var low = 0;
    var high = samples.length - 1;
    if (time <= samples.first.time) return 0;
    while (low < high) {
      final mid = (low + high + 1) >> 1;
      if (samples[mid].time <= time) {
        low = mid;
      } else {
        high = mid - 1;
      }
    }
    return low;
  }

  /// The frame at [time], linearly interpolated between surrounding samples and
  /// clamped to the recording window.
  FlightSample sampleAt(Duration time) {
    if (time <= samples.first.time) return samples.first;
    if (time >= samples.last.time) return samples.last;

    final i = indexAt(time);
    final a = samples[i];
    final b = samples[i + 1];
    final span = (b.time - a.time).inMicroseconds;
    if (span <= 0) return b;
    final t = (time - a.time).inMicroseconds / span;
    return FlightSample(
      time: time,
      altitudeM: a.altitudeM + (b.altitudeM - a.altitudeM) * t,
      speedMs: a.speedMs + (b.speedMs - a.speedMs) * t,
      batteryPct: a.batteryPct + (b.batteryPct - a.batteryPct) * t,
    );
  }

  FlightEvent? nextEventAfter(Duration time) {
    for (final event in events) {
      if (event.time > time) return event;
    }
    return null;
  }

  FlightEvent? previousEventBefore(Duration time) {
    for (var i = events.length - 1; i >= 0; i--) {
      if (events[i].time < time) return events[i];
    }
    return null;
  }

  @override
  String toString() =>
      'FlightLog($name, ${samples.length} samples, ${events.length} events)';
}
