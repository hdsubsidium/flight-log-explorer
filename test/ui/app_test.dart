import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flight_log_explorer/app.dart';
import 'package:flight_log_explorer/data/bundled_flight_logs.dart';
import 'package:flight_log_explorer/domain/flight_log.dart';
import 'package:flight_log_explorer/domain/flight_sample.dart';

FlightLog sampleLog() => FlightLog(
  name: 'Boot Log',
  source: 'boot.csv',
  samples: [
    for (var i = 0; i <= 5; i++)
      FlightSample(
        time: Duration(seconds: i),
        altitudeM: i * 2.0,
        speedMs: 3,
        batteryPct: 90 - i.toDouble(),
      ),
  ],
  events: const [],
);

void main() {
  testWidgets('shows the loading screen, then the dashboard', (tester) async {
    final completer = Completer<BundledFlightLogBundle>();
    await tester.pumpWidget(
      FlightLogExplorerApp(loader: () => completer.future),
    );

    expect(find.text('LOADING BUNDLED TELEMETRY'), findsOneWidget);

    completer.complete(
      BundledFlightLogBundle(logs: [sampleLog()], failures: const []),
    );
    await tester.pumpAndSettle();

    expect(find.text('FLIGHT LOG EXPLORER'), findsOneWidget);
    expect(find.text('TELEMETRY'), findsOneWidget);
  });

  testWidgets('explains a total load failure instead of crashing', (
    tester,
  ) async {
    await tester.pumpWidget(
      FlightLogExplorerApp(
        loader: () async => const BundledFlightLogBundle(
          logs: [],
          failures: [
            LogLoadFailure(
              assetPath: 'assets/flight_logs/x.csv',
              message: 'bad',
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('NO USABLE SAMPLE LOGS'), findsOneWidget);
    expect(find.textContaining('bad'), findsOneWidget);
  });

  test('deep links resolve to the requested recording', () {
    FlightLog named(String name, String file) => FlightLog(
      name: name,
      source: 'assets/flight_logs/$file.csv',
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
    final logs = [
      named('Survey Alpha', 'survey_alpha'),
      named('Ridge Inspection', 'ridge_inspection'),
      named('Degraded Link', 'degraded_link'),
    ];

    expect(resolveInitialLogIndex(logs, Uri.parse('http://x/')), 0);
    expect(
      resolveInitialLogIndex(logs, Uri.parse('http://x/?log=degraded_link')),
      2,
    );
    expect(
      resolveInitialLogIndex(logs, Uri.parse('http://x/?log=degraded-link')),
      2,
    );
    expect(
      resolveInitialLogIndex(
        logs,
        Uri.parse('http://x/?log=Ridge%20Inspection'),
      ),
      1,
    );
    expect(resolveInitialLogIndex(logs, Uri.parse('http://x/?log=nope')), 0);
    expect(resolveInitialLogIndex(logs, Uri.parse('http://x/?log=')), 0);
  });

  testWidgets('surfaces an unexpected loader error', (tester) async {
    await tester.pumpWidget(
      FlightLogExplorerApp(loader: () async => throw StateError('disk gone')),
    );
    await tester.pumpAndSettle();

    expect(find.text('SAMPLE LOGS UNAVAILABLE'), findsOneWidget);
  });
}
