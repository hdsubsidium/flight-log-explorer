import 'package:flutter_test/flutter_test.dart';
import 'package:flight_log_explorer/ui/chart_scale.dart';
import 'package:flight_log_explorer/util/duration_format.dart';

void main() {
  group('ChartScale', () {
    test('maps the min to the bottom and the max to the top', () {
      const scale = ChartScale(min: 0, max: 100);
      expect(scale.yFor(0, top: 10, bottom: 210), 210);
      expect(scale.yFor(100, top: 10, bottom: 210), 10);
      expect(scale.yFor(50, top: 10, bottom: 210), 110);
    });

    test('clamps values outside the range', () {
      const scale = ChartScale(min: 10, max: 20);
      expect(scale.fractionOf(5), 0);
      expect(scale.fractionOf(25), 1);
    });

    test('forSeries pads the observed range a little', () {
      final scale = ChartScale.forSeries([0, 50, 100]);
      expect(scale.min, lessThan(0));
      expect(scale.max, greaterThan(100));
    });

    test('forSeries handles a constant series without a zero span', () {
      final scale = ChartScale.forSeries([42, 42, 42]);
      expect(scale.span, greaterThan(0));
      expect(scale.fractionOf(42), closeTo(0.5, 0.01));
    });

    test('niceTicks lands on round numbers inside the range', () {
      final ticks = niceTicks(0, 63, target: 4);
      expect(ticks, [0, 20, 40, 60]);
    });

    test('niceTicks copes with narrow ranges and zero spans', () {
      final narrow = niceTicks(0.4, 0.62, target: 4);
      expect(narrow.length, greaterThanOrEqualTo(2));
      for (final t in narrow) {
        expect(t, inInclusiveRange(0.4, 0.62));
      }
      expect(niceTicks(5, 5), [5]);
    });
  });

  group('duration formatting', () {
    test('formats the clock readout with tenths', () {
      expect(formatClock(Duration.zero), '00:00.0');
      expect(formatClock(const Duration(milliseconds: 83400)), '01:23.4');
      expect(
        formatClock(const Duration(hours: 1, minutes: 2, seconds: 3)),
        '62:03.0',
      );
    });

    test('formats short durations for axis labels', () {
      expect(formatShort(const Duration(seconds: 0)), '0:00');
      expect(formatShort(const Duration(seconds: 75)), '1:15');
    });

    test('clamps negative durations to zero', () {
      expect(formatClock(const Duration(seconds: -5)), '00:00.0');
      expect(formatShort(const Duration(seconds: -5)), '0:00');
    });
  });
}
