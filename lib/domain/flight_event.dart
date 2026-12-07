/// How much attention an event marker deserves on the timeline.
enum EventSeverity {
  info,
  warning,
  critical;

  static EventSeverity fromToken(String token) =>
      switch (token.trim().toLowerCase()) {
        'info' || 'notice' || 'ok' => EventSeverity.info,
        'warn' || 'warning' || 'caution' => EventSeverity.warning,
        'crit' || 'critical' || 'error' || 'fault' => EventSeverity.critical,
        _ => EventSeverity.info,
      };

  String get label => switch (this) {
    EventSeverity.info => 'INFO',
    EventSeverity.warning => 'WARN',
    EventSeverity.critical => 'CRIT',
  };
}

/// A named point of interest on the flight timeline.
class FlightEvent {
  const FlightEvent({
    required this.time,
    required this.label,
    this.severity = EventSeverity.info,
  });

  final Duration time;
  final String label;
  final EventSeverity severity;

  @override
  String toString() =>
      'FlightEvent(${time.inMilliseconds} ms, $label, ${severity.name})';
}
