import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flight_log_explorer/domain/flight_event.dart';
import 'package:flight_log_explorer/domain/flight_log.dart';
import 'package:flight_log_explorer/domain/flight_sample.dart';
import 'package:flight_log_explorer/ui/dashboard_screen.dart';

FlightLog painterLog({int frames = 200, int events = 8}) => FlightLog(
  name: 'paint',
  source: 'paint.csv',
  samples: [
    for (var i = 0; i < frames; i++)
      FlightSample(
        time: Duration(seconds: i),
        altitudeM: 20 + (i % 17).toDouble(),
        speedMs: 5 + (i % 5).toDouble(),
        batteryPct: 100 - i * 0.4,
      ),
  ],
  events: [
    for (var i = 0; i < events; i++)
      FlightEvent(
        time: Duration(seconds: i * (frames ~/ events)),
        label: 'event $i',
        severity: EventSeverity.values[i % EventSeverity.values.length],
      ),
  ],
);

void _paint(TelemetryChartPainter painter, Size size) {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  painter.paint(canvas, size);
  recorder.endRecording().dispose();
}

void main() {
  test('paints at a range of sizes without throwing', () {
    final log = painterLog();
    for (final size in const [
      Size.zero,
      Size(10, 10),
      Size(120, 80),
      Size(420, 300),
      Size(1400, 600),
    ]) {
      final painter = TelemetryChartPainter(log: log, position: Duration.zero);
      expect(() => _paint(painter, size), returnsNormally, reason: '$size');
    }
  });

  test('paints with the playhead past the end and with a hover', () {
    final log = painterLog();
    final painter = TelemetryChartPainter(
      log: log,
      position: const Duration(hours: 1),
      hoverX: 300,
    );
    expect(() => _paint(painter, const Size(900, 420)), returnsNormally);
  });

  test('paints a single-frame log', () {
    final log = FlightLog(
      name: 'single',
      source: 'single.csv',
      samples: const [
        FlightSample(
          time: Duration.zero,
          altitudeM: 4,
          speedMs: 1,
          batteryPct: 88,
        ),
      ],
      events: const [],
    );
    final painter = TelemetryChartPainter(log: log, position: Duration.zero);
    expect(() => _paint(painter, const Size(600, 300)), returnsNormally);
  });

  test('repaints only when the playhead, log or hover changes', () {
    final log = painterLog();
    final a = TelemetryChartPainter(log: log, position: Duration.zero);
    final b = TelemetryChartPainter(log: log, position: Duration.zero);
    final c = TelemetryChartPainter(
      log: log,
      position: const Duration(seconds: 4),
    );
    final d = TelemetryChartPainter(
      log: log,
      position: Duration.zero,
      hoverX: 10,
    );

    expect(a.shouldRepaint(b), isFalse);
    expect(a.shouldRepaint(c), isTrue);
    expect(a.shouldRepaint(d), isTrue);
  });
}
