/// A single telemetry frame recorded from the (simulated) vehicle.
class FlightSample {
  const FlightSample({
    required this.time,
    required this.altitudeM,
    required this.speedMs,
    required this.batteryPct,
    this.event,
  });

  /// Time since the start of the recording.
  final Duration time;

  /// Altitude above the launch point, in metres.
  final double altitudeM;

  /// Ground speed, in metres per second.
  final double speedMs;

  /// Remaining pack charge, in percent (0–100).
  final double batteryPct;

  /// Optional event label attached to this frame.
  final String? event;

  Map<String, double> asValues() => {
    'altitude': altitudeM,
    'speed': speedMs,
    'battery': batteryPct,
  };

  @override
  String toString() =>
      'FlightSample(${time.inMilliseconds} ms, alt=$altitudeM, spd=$speedMs, batt=$batteryPct)';
}
