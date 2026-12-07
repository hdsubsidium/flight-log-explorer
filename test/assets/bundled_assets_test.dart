import 'package:flutter_test/flutter_test.dart';
import 'package:flight_log_explorer/data/bundled_flight_logs.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every bundled log parses from the real asset bundle', () async {
    final bundle = await BundledFlightLogs.load();

    expect(bundle.failures, isEmpty);
    expect(bundle.logs, hasLength(BundledFlightLogs.manifest.length));
    expect(
      bundle.logs.map((log) => log.name),
      containsAll(['Survey Alpha', 'Ridge Inspection', 'Degraded Link']),
    );

    for (final log in bundle.logs) {
      expect(log.samples.length, greaterThan(100), reason: log.name);
      expect(log.duration, greaterThan(const Duration(minutes: 2)));
      expect(log.events, isNotEmpty);
      expect(log.altitude.max, greaterThan(0));
      expect(log.speed.max, greaterThan(0));
      expect(log.battery.min, inInclusiveRange(0, 100));
    }

    for (final name in ['Survey Alpha', 'Ridge Inspection']) {
      final clean = bundle.logs.firstWhere((log) => log.name == name);
      expect(clean.warnings, isEmpty, reason: '$name should parse cleanly');
    }
  });

  test(
    'the degraded sample keeps its usable frames and reports notes',
    () async {
      final bundle = await BundledFlightLogs.load();
      final degraded = bundle.logs.firstWhere(
        (log) => log.name == 'Degraded Link',
      );

      expect(degraded.samples.length, greaterThan(140));
      // The 118 % frame must have been clamped instead of dropped.
      expect(degraded.samples.every((s) => s.batteryPct <= 100), isTrue);

      final notes = degraded.warnings;
      expect(notes, hasLength(8));
      expect(notes.where((w) => w.contains('not a number')), hasLength(1));
      expect(
        notes.where((w) => w.contains('expected 6 columns')),
        hasLength(1),
      );
      expect(notes.where((w) => w.contains('outside 0–100')), hasLength(1));
      expect(
        notes.where((w) => w.contains('duplicate timestamp')),
        hasLength(2),
      );
      expect(notes.where((w) => w.contains('out of order')), hasLength(1));
      expect(notes.where((w) => w.contains('data gap')), hasLength(2));
    },
  );
}
