import 'package:flutter_test/flutter_test.dart';
import 'package:flight_log_explorer/domain/flight_event.dart';
import 'package:flight_log_explorer/domain/flight_log.dart';
import 'package:flight_log_explorer/domain/flight_sample.dart';

FlightLog buildLog() => FlightLog(
  name: 'unit',
  source: 'unit.csv',
  samples: [
    const FlightSample(
      time: Duration.zero,
      altitudeM: 0,
      speedMs: 0,
      batteryPct: 100,
    ),
    const FlightSample(
      time: Duration(seconds: 1),
      altitudeM: 10,
      speedMs: 4,
      batteryPct: 96,
    ),
    const FlightSample(
      time: Duration(seconds: 2),
      altitudeM: 30,
      speedMs: 8,
      batteryPct: 92,
    ),
    const FlightSample(
      time: Duration(seconds: 3),
      altitudeM: 20,
      speedMs: 6,
      batteryPct: 88,
    ),
  ],
  events: const [
    FlightEvent(
      time: Duration(seconds: 1),
      label: 'takeoff',
      severity: EventSeverity.info,
    ),
    FlightEvent(
      time: Duration(seconds: 2),
      label: 'gust',
      severity: EventSeverity.warning,
    ),
  ],
);

void main() {
  group('construction', () {
    test('rejects an empty sample list', () {
      expect(
        () => FlightLog(
          name: 'x',
          source: 'x',
          samples: const [],
          events: const [],
        ),
        throwsArgumentError,
      );
    });

    test('rejects unsorted samples', () {
      expect(
        () => FlightLog(
          name: 'x',
          source: 'x',
          samples: const [
            FlightSample(
              time: Duration(seconds: 2),
              altitudeM: 1,
              speedMs: 1,
              batteryPct: 1,
            ),
            FlightSample(
              time: Duration(seconds: 1),
              altitudeM: 1,
              speedMs: 1,
              batteryPct: 1,
            ),
          ],
          events: const [],
        ),
        throwsArgumentError,
      );
    });
  });

  group('timeline', () {
    test('duration spans the first to the last sample', () {
      expect(buildLog().duration, const Duration(seconds: 3));
    });

    test('sampleAt returns the exact sample on a boundary', () {
      final log = buildLog();
      expect(log.sampleAt(const Duration(seconds: 2)).altitudeM, 30);
    });

    test('sampleAt interpolates between samples', () {
      final log = buildLog();
      final mid = log.sampleAt(const Duration(milliseconds: 1500));
      expect(mid.altitudeM, closeTo(20, 1e-9));
      expect(mid.speedMs, closeTo(6, 1e-9));
      expect(mid.batteryPct, closeTo(94, 1e-9));
    });

    test('sampleAt clamps outside the recording window', () {
      final log = buildLog();
      expect(log.sampleAt(const Duration(seconds: -5)).altitudeM, 0);
      expect(log.sampleAt(const Duration(hours: 1)).altitudeM, 20);
    });

    test('indexAt finds the last sample at or before a time', () {
      final log = buildLog();
      expect(log.indexAt(const Duration(milliseconds: 999)), 0);
      expect(log.indexAt(const Duration(seconds: 1)), 1);
      expect(log.indexAt(const Duration(seconds: 99)), 3);
    });

    test('nextEventAfter and previousEventBefore walk the event list', () {
      final log = buildLog();
      expect(
        log.nextEventAfter(const Duration(milliseconds: 500))?.label,
        'takeoff',
      );
      expect(
        log.nextEventAfter(const Duration(milliseconds: 1500))?.label,
        'gust',
      );
      expect(log.nextEventAfter(const Duration(seconds: 2)), isNull);
      expect(
        log.previousEventBefore(const Duration(milliseconds: 2500))?.label,
        'gust',
      );
      expect(log.previousEventBefore(Duration.zero), isNull);
    });
  });

  group('statistics', () {
    test('altitude, speed and battery stats', () {
      final log = buildLog();
      expect(log.altitude.max, 30);
      expect(log.altitude.min, 0);
      expect(log.altitude.mean, closeTo(15, 1e-9));
      expect(log.speed.max, 8);
      expect(log.samples.last.batteryPct, 88);
      expect(log.battery.min, 88);
      expect(log.battery.max, 100);
    });

    test('reports battery consumption per minute', () {
      final log = buildLog();
      // 12 points over 3 s -> 240 points per minute.
      expect(log.batteryDrainPerMinute, closeTo(240, 1e-6));
    });

    test('reports a zero drain for a zero-length log', () {
      final log = FlightLog(
        name: 'one',
        source: 'one.csv',
        samples: const [
          FlightSample(
            time: Duration.zero,
            altitudeM: 0,
            speedMs: 0,
            batteryPct: 50,
          ),
        ],
        events: const [],
      );
      expect(log.batteryDrainPerMinute, 0);
    });
  });
}
