import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flight_log_explorer/domain/flight_event.dart';
import 'package:flight_log_explorer/domain/flight_log.dart';
import 'package:flight_log_explorer/domain/flight_sample.dart';
import 'package:flight_log_explorer/ui/dashboard_screen.dart';

FlightLog logA() => FlightLog(
  name: 'Survey Alpha',
  source: 'assets/flight_logs/survey_alpha.csv',
  samples: [
    for (var i = 0; i <= 60; i++)
      FlightSample(
        time: Duration(seconds: i),
        altitudeM: i < 30 ? i.toDouble() * 2 : (60 - i).toDouble() * 2,
        speedMs: 5 + (i % 7),
        batteryPct: 100 - i * 0.5,
      ),
  ],
  events: const [
    FlightEvent(
      time: Duration(seconds: 10),
      label: 'waypoint alpha',
      severity: EventSeverity.info,
    ),
    FlightEvent(
      time: Duration(seconds: 40),
      label: 'return to launch',
      severity: EventSeverity.warning,
    ),
  ],
);

FlightLog logB() => FlightLog(
  name: 'Ridge Inspection',
  source: 'assets/flight_logs/ridge_inspection.csv',
  samples: [
    for (var i = 0; i <= 20; i++)
      FlightSample(
        time: Duration(seconds: i),
        altitudeM: 30 + i.toDouble(),
        speedMs: 9,
        batteryPct: 70 - i.toDouble(),
      ),
  ],
  events: const [],
  warnings: const ['line 4: expected 5 columns, found 2 — row skipped'],
);

Widget wrap(Widget child) => MaterialApp(home: child);

void main() {
  setUp(() {
    // A generous desktop viewport so the wide ground-station layout is used.
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  Future<void> pumpDashboard(
    WidgetTester tester,
    List<FlightLog> logs, {
    Size size = const Size(1440, 900),
    int initialIndex = 0,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      wrap(DashboardScreen(logs: logs, initialIndex: initialIndex)),
    );
    await tester.pump();
  }

  testWidgets('renders the mission summary and the event list', (tester) async {
    await pumpDashboard(tester, [logA()]);

    expect(find.text('Survey Alpha'), findsWidgets);
    expect(find.textContaining('MAX ALT'), findsOneWidget);
    expect(find.textContaining('waypoint alpha'), findsOneWidget);
    expect(find.textContaining('00:10.0'), findsWidgets);
    expect(find.text('TELEMETRY'), findsOneWidget);
    expect(find.text('ALT (m)'), findsOneWidget);
    expect(find.text('SPD (m/s)'), findsOneWidget);
    expect(find.text('BATT (%)'), findsOneWidget);
    expect(find.byKey(const Key('telemetry-chart')), findsOneWidget);
  });

  testWidgets('play advances the clock and pause stops it', (tester) async {
    await pumpDashboard(tester, [logA()]);

    expect(readClock(tester), startsWith('00:00.0'));

    await tester.tap(find.byKey(const Key('playback-toggle')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(readClock(tester), startsWith('00:02'));

    await tester.tap(find.byKey(const Key('playback-toggle')));
    await tester.pump();
    final frozen = readClock(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(readClock(tester), frozen);
  });

  testWidgets('speed chips multiply playback rate', (tester) async {
    await pumpDashboard(tester, [logA()]);
    await tester.tap(find.byKey(const Key('playback-toggle')));
    await tester.pump();

    await tester.tap(find.text('4x'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));

    final clock = readClock(tester);
    final seconds = int.parse(clock.split(':')[1].split('.').first);
    expect(seconds, inInclusiveRange(7, 8));
  });

  testWidgets('tapping an event jumps the playhead there', (tester) async {
    await pumpDashboard(tester, [logA()]);

    await tester.tap(find.byKey(const Key('event-1')));
    await tester.pump();

    expect(readClock(tester), startsWith('00:40.0'));
  });

  testWidgets('switching logs resets the playhead and shows its warnings', (
    tester,
  ) async {
    await pumpDashboard(tester, [logA(), logB()]);
    await tester.tap(find.byKey(const Key('playback-toggle')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    await tester.tap(find.byKey(const Key('playback-toggle')));
    await tester.pump();

    expect(find.byKey(const Key('warning-banner')), findsNothing);

    await tester.tap(find.byKey(const Key('log-selector')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ridge Inspection').last);
    await tester.pumpAndSettle();

    expect(find.text('Ridge Inspection'), findsWidgets);
    expect(find.byKey(const Key('warning-banner')), findsOneWidget);
    expect(find.textContaining('row skipped'), findsOneWidget);
    expect(readClock(tester), startsWith('00:00.0'));
    expect(find.text('00:20.0'), findsWidgets);
  });

  testWidgets('dragging the timeline scrubs the playhead', (tester) async {
    await pumpDashboard(tester, [logA()]);

    final slider = find.byKey(const Key('timeline-slider'));
    final rect = tester.getRect(slider);
    await tester.dragFrom(
      rect.centerLeft + const Offset(8, 0),
      const Offset(300, 0),
    );
    await tester.pump();

    expect(readClock(tester), isNot(startsWith('00:00.0')));
  });

  testWidgets('the chart repaints as the playhead moves', (tester) async {
    await pumpDashboard(tester, [logA()]);
    final before = chartPainter(tester).position;

    await tester.tap(find.byKey(const Key('playback-toggle')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
    await tester.tap(find.byKey(const Key('playback-toggle')));
    await tester.pump();

    final after = chartPainter(tester).position;
    expect(after, greaterThan(before));
  });

  testWidgets('step buttons walk between event markers', (tester) async {
    await pumpDashboard(tester, [logA()]);

    await tester.tap(find.byKey(const Key('next-event')));
    await tester.pump();
    expect(readClock(tester), startsWith('00:10.0'));

    await tester.tap(find.byKey(const Key('next-event')));
    await tester.pump();
    expect(readClock(tester), startsWith('00:40.0'));

    await tester.tap(find.byKey(const Key('prev-event')));
    await tester.pump();
    expect(readClock(tester), startsWith('00:10.0'));
  });

  testWidgets('honours the initial log index', (tester) async {
    await pumpDashboard(tester, [logA(), logB()], initialIndex: 1);

    expect(find.text('Ridge Inspection'), findsWidgets);
    expect(find.text('00:20.0'), findsWidgets);
    expect(readClock(tester), startsWith('00:00.0'));
  });

  testWidgets('space toggles playback and arrows step the playhead', (
    tester,
  ) async {
    await pumpDashboard(tester, [logA()]);
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(readClock(tester), startsWith('00:01'));

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    final paused = readClock(tester);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(readClock(tester), isNot(paused));

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(readClock(tester), paused);
  });

  testWidgets('tapping the chart seeks the playhead to that point', (
    tester,
  ) async {
    await pumpDashboard(tester, [logA()]);

    final rect = tester.getRect(find.byKey(const Key('telemetry-chart')));
    await tester.tapAt(Offset(rect.left + rect.width * 0.5, rect.center.dy));
    await tester.pump();

    final seconds = int.parse(readClock(tester).split(':')[1].split('.').first);
    expect(seconds, inInclusiveRange(26, 36));
  });

  testWidgets('lays out without overflow on a narrow window', (tester) async {
    await pumpDashboard(tester, [logA()], size: const Size(430, 860));

    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('telemetry-chart')), findsOneWidget);
    // The sidebar collapses into a drawer-style summary on narrow screens.
    expect(find.byKey(const Key('summary-strip')), findsOneWidget);
  });
}

String readClock(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('clock-readout'))).data!;

TelemetryChartPainter chartPainter(WidgetTester tester) {
  final paint = tester.widget<CustomPaint>(
    find.descendant(
      of: find.byKey(const Key('telemetry-chart')),
      matching: find.byType(CustomPaint),
    ),
  );
  return paint.painter! as TelemetryChartPainter;
}
