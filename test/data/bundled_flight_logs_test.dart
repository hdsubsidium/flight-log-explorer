import 'package:flutter_test/flutter_test.dart';
import 'package:flight_log_explorer/data/bundled_flight_logs.dart';

const _header = 'time_ms,altitude_m,speed_ms,battery_pct,event,severity';

String okCsv(String name) =>
    '''
# flight: $name
$_header
0,0,0,100,arm,info
1000,5,2,99,,
2000,10,3,98,land,info
''';

void main() {
  test('loads every manifest entry through the injected loader', () async {
    final requested = <String>[];
    final bundle = await BundledFlightLogs.load(
      loader: (key) async {
        requested.add(key);
        return okCsv('Log $key');
      },
    );

    expect(bundle.logs, hasLength(BundledFlightLogs.manifest.length));
    expect(
      requested,
      BundledFlightLogs.manifest.map((e) => e.assetPath).toList(),
    );
    expect(bundle.failures, isEmpty);
    expect(bundle.logs.first.name, startsWith('Log '));
  });

  test('keeps good logs and reports the ones that fail to parse', () async {
    final bundle = await BundledFlightLogs.load(
      loader: (key) async =>
          key.endsWith('degraded_link.csv') ? 'time_ms\nnope\n' : okCsv('Good'),
    );

    expect(bundle.logs, isNotEmpty);
    expect(bundle.failures, hasLength(1));
    expect(bundle.failures.single.assetPath, endsWith('degraded_link.csv'));
    expect(bundle.failures.single.message, isNotEmpty);
  });

  test('reports a missing asset instead of throwing', () async {
    final bundle = await BundledFlightLogs.load(
      loader: (key) async {
        if (key.contains('ridge')) throw Exception('Unable to load asset');
        return okCsv('Good');
      },
    );

    expect(bundle.failures, hasLength(1));
    expect(bundle.failures.single.message, contains('Unable to load asset'));
    expect(bundle.logs.length, BundledFlightLogs.manifest.length - 1);
  });

  test('manifest entries are unique and carry a fallback title', () {
    final paths = BundledFlightLogs.manifest.map((e) => e.assetPath).toSet();
    expect(paths.length, BundledFlightLogs.manifest.length);
    for (final entry in BundledFlightLogs.manifest) {
      expect(entry.fallbackTitle, isNotEmpty);
      expect(entry.assetPath, startsWith('assets/flight_logs/'));
    }
  });
}
