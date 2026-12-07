import 'package:flutter_test/flutter_test.dart';
import 'package:flight_log_explorer/data/csv_flight_log_parser.dart';
import 'package:flight_log_explorer/domain/flight_event.dart';
import 'package:flight_log_explorer/domain/flight_log.dart';

const _header = 'time_ms,altitude_m,speed_ms,battery_pct';

FlightLog parseOk(String body, {String name = 'test.csv'}) {
  final result = CsvFlightLogParser.parse('$_header\n$body', sourceName: name);
  expect(result, isA<FlightLogParseSuccess>(), reason: '$result');
  return (result as FlightLogParseSuccess).log;
}

void main() {
  group('well formed input', () {
    test('parses the header and every row in order', () {
      final log = parseOk('''
0,0,0,100
1000,12.5,6.4,99.2
2000,31.0,9.1,98.5
''');

      expect(log.samples, hasLength(3));
      expect(log.samples.first.time, Duration.zero);
      expect(log.samples.first.altitudeM, 0);
      expect(log.samples[1].altitudeM, 12.5);
      expect(log.samples[1].speedMs, 6.4);
      expect(log.samples.last.batteryPct, 98.5);
      expect(log.warnings, isEmpty);
    });

    test('reads the flight name from a comment directive', () {
      final result = CsvFlightLogParser.parse(
        '# flight: Survey Alpha\n$_header\n0,0,0,100\n1000,1,1,99\n',
        sourceName: 'survey.csv',
      ) as FlightLogParseSuccess;

      expect(result.log.name, 'Survey Alpha');
      expect(result.log.source, 'survey.csv');
    });

    test('falls back to the source name when no directive is present', () {
      final log = parseOk('0,0,0,100\n1000,1,1,99\n', name: 'fallback.csv');
      expect(log.name, 'fallback.csv');
    });

    test('normalises CRLF line endings and a UTF-8 BOM', () {
      final content = '\uFEFF$_header\r\n0,0,0,100\r\n1000,4,3,97\r\n';
      final result = CsvFlightLogParser.parse(
        content,
        sourceName: 'crlf.csv',
      ) as FlightLogParseSuccess;

      expect(result.log.samples, hasLength(2));
      expect(result.log.samples.last.batteryPct, 97);
      expect(result.log.warnings, isEmpty);
    });

    test('accepts column aliases and column reordering', () {
      final result = CsvFlightLogParser.parse(
        'timestamp_s, BATT ,alt,speed\n0,100,0,0\n1,99,2,3\n',
        sourceName: 'aliases.csv',
      ) as FlightLogParseSuccess;

      // timestamp_s is inferred as seconds by the _s suffix.
      expect(result.log.samples.last.time, const Duration(seconds: 1));
      expect(result.log.samples.last.altitudeM, 2);
      expect(result.log.samples.last.speedMs, 3);
      expect(result.log.samples.last.batteryPct, 99);
    });

    test('tolerates a trailing blank line and trailing spaces', () {
      final log = parseOk('0,0,0,100   \n1000,2,2,95\n\n');
      expect(log.samples, hasLength(2));
      expect(log.warnings, isEmpty);
    });

    test('collects events from the event column with severities', () {
      final result = CsvFlightLogParser.parse(
        'time_ms,altitude_m,speed_ms,battery_pct,event,severity\n'
        '0,0,0,100,takeoff,info\n'
        '1000,10,3,99,,\n'
        '2000,20,4,98,gust alert,warning\n'
        '3000,20,4,97,battery critical,critical\n',
        sourceName: 'events.csv',
      ) as FlightLogParseSuccess;

      expect(result.log.events, hasLength(3));
      expect(result.log.events[0].label, 'takeoff');
      expect(result.log.events[0].severity, EventSeverity.info);
      expect(result.log.events[1].label, 'gust alert');
      expect(result.log.events[1].severity, EventSeverity.warning);
      expect(result.log.events[2].severity, EventSeverity.critical);
      expect(result.log.samples.first.event, 'takeoff');
      expect(result.log.samples[1].event, isNull);
    });
  });

  group('time units', () {
    FlightLog parseWith(String header, String body) {
      final result = CsvFlightLogParser.parse(
        '$header\n$body',
        sourceName: 'units.csv',
      );
      expect(result, isA<FlightLogParseSuccess>(), reason: '$result');
      return (result as FlightLogParseSuccess).log;
    }

    test('reads time_millis as milliseconds, not seconds', () {
      final log = parseWith(
        'time_millis,altitude_m,speed_ms,battery_pct',
        '0,0,0,100\n1500,5,2,99\n',
      );

      expect(log.samples.last.time, const Duration(milliseconds: 1500));
      expect(log.duration, const Duration(milliseconds: 1500));
    });

    test('reads the bare millis alias as milliseconds', () {
      final log = parseWith(
        'millis,altitude_m,speed_ms,battery_pct',
        '0,0,0,100\n2500,5,2,99\n',
      );

      expect(
        log.samples.last.time,
        const Duration(seconds: 2, milliseconds: 500),
      );
    });

    test('keeps 100 µs frames distinct under time_us', () {
      final log = parseWith(
        'time_us,altitude_m,speed_ms,battery_pct',
        '0,0,0,100\n100,1,1,99\n200,2,2,98\n',
      );

      expect(log.samples, hasLength(3));
      expect(log.samples[1].time, const Duration(microseconds: 100));
      expect(log.samples[2].time, const Duration(microseconds: 200));
      expect(log.warnings, isEmpty);
    });

    test('does not lose events separated by 100 µs', () {
      final log = parseWith(
        'time_us,altitude_m,speed_ms,battery_pct,event,severity',
        '0,0,0,100,arm,info\n'
            '100,1,1,99,waypoint,info\n'
            '200,2,2,98,gust,warning\n',
      );

      expect(log.events.map((e) => e.label), ['arm', 'waypoint', 'gust']);
      expect(log.events[1].time, const Duration(microseconds: 100));
      expect(log.events[2].time, const Duration(microseconds: 200));
    });

    test('accepts time_micros and micros aliases at full resolution', () {
      final explicit = parseWith(
        'time_micros,altitude_m,speed_ms,battery_pct',
        '1000,0,0,100\n1200,1,1,99\n',
      );
      final bare = parseWith(
        'micros,altitude_m,speed_ms,battery_pct',
        '1000,0,0,100\n1200,1,1,99\n',
      );

      expect(explicit.samples.first.time, Duration.zero);
      expect(explicit.samples.last.time, const Duration(microseconds: 200));
      expect(bare.samples.last.time, const Duration(microseconds: 200));
    });
  });

  group('large absolute timestamps', () {
    FlightLog parseWith(String header, String body) {
      final result = CsvFlightLogParser.parse(
        '$header\n$body',
        sourceName: 'absolute.csv',
      );
      expect(result, isA<FlightLogParseSuccess>(), reason: '$result');
      return (result as FlightLogParseSuccess).log;
    }

    test('keeps 1 s spacing for a 1e13-second origin', () {
      final log = parseWith(
        'timestamp_s,altitude_m,speed_ms,battery_pct',
        '10000000000000,0,0,100\n'
            '10000000000001,5,2,99\n'
            '10000000000002,10,3,98\n',
      );

      expect(log.samples, hasLength(3));
      expect(log.samples.map((s) => s.time.inMicroseconds), [
        0,
        1000000,
        2000000,
      ]);
      expect(log.duration, const Duration(seconds: 2));
      expect(log.warnings, isEmpty);
    });

    test('keeps 250 ms spacing under the same huge origin', () {
      final log = parseWith(
        'time_s,altitude_m,speed_ms,battery_pct',
        '10000000000000,0,0,100\n'
            '10000000000000.25,1,1,99\n'
            '10000000000000.5,2,2,98\n',
      );

      expect(log.samples.map((s) => s.time.inMicroseconds), [
        0,
        250000,
        500000,
      ]);
    });

    test('keeps 1 µs spacing under a large time_us origin', () {
      final log = parseWith(
        'time_us,altitude_m,speed_ms,battery_pct',
        '1000000000000,0,0,100\n'
            '1000000000001,1,1,99\n'
            '1000000000002,2,2,98\n',
      );

      expect(log.samples.map((s) => s.time.inMicroseconds), [0, 1, 2]);
      expect(log.warnings, isEmpty);
    });

    test('keeps 1 ms spacing under a large millis alias origin', () {
      final log = parseWith(
        'millis,altitude_m,speed_ms,battery_pct',
        '1000000000000000,0,0,100\n'
            '1000000000000001,1,1,99\n'
            '1000000000000002,2,2,98\n',
      );

      expect(log.samples.map((s) => s.time.inMicroseconds), [0, 1000, 2000]);
    });

    test('keeps event times at large absolute origins', () {
      final log = parseWith(
        'timestamp_s,altitude_m,speed_ms,battery_pct,event,severity',
        '10000000000000,0,0,100,arm,info\n'
            '10000000000120,5,2,99,waypoint,info\n'
            '10000000000240,10,3,98,land,warning\n',
      );

      expect(log.events.map((e) => e.label), ['arm', 'waypoint', 'land']);
      expect(log.events[1].time, const Duration(seconds: 120));
      expect(log.events[2].time, const Duration(seconds: 240));
    });

    test('sorts out-of-order large timestamps and says so', () {
      final log = parseWith(
        'timestamp_s,altitude_m,speed_ms,battery_pct',
        '10000000000002,10,3,98\n'
            '10000000000000,0,0,100\n'
            '10000000000001,5,2,99\n',
      );

      expect(log.samples.map((s) => s.altitudeM), [0, 5, 10]);
      expect(log.samples.map((s) => s.time.inMicroseconds), [
        0,
        1000000,
        2000000,
      ]);
      expect(log.warnings.join(' '), contains('out of order'));
    });

    test('still spotlights duplicate timestamps at a huge origin', () {
      final log = parseWith(
        'timestamp_s,altitude_m,speed_ms,battery_pct',
        '10000000000000,0,0,100\n'
            '10000000000000,7,3,97\n'
            '10000000000001,5,2,99\n',
      );

      expect(log.samples, hasLength(2));
      expect(log.samples.first.altitudeM, 7);
      expect(log.warnings.join(' '), contains('duplicate'));
    });

    test('skips non-finite and overflowing timestamps without throwing', () {
      final log = parseWith(
        'timestamp_s,altitude_m,speed_ms,battery_pct',
        '0,0,0,100\n'
            'NaN,1,1,99\n'
            'Infinity,2,2,98\n'
            '1e308,3,3,97\n'
            '2000,4,4,96\n',
      );

      expect(log.samples, hasLength(2));
      expect(log.samples.last.time, const Duration(seconds: 2000));
      expect(
        log.warnings.where((w) => w.contains('timestamp_s')),
        hasLength(3),
      );
    });
  });

  group('malformed input', () {
    test('rejects a file with no header', () {
      final result = CsvFlightLogParser.parse('', sourceName: 'empty.csv');
      expect(result, isA<FlightLogParseFailure>());
      final failure = result as FlightLogParseFailure;
      expect(failure.errors.join(' '), contains('no data'));
    });

    test('reports every missing required column', () {
      final result = CsvFlightLogParser.parse(
        'time_ms,altitude_m\n0,0\n1000,1\n',
        sourceName: 'missing.csv',
      ) as FlightLogParseFailure;

      expect(result.errors.join(' '), contains('speed_ms'));
      expect(result.errors.join(' '), contains('battery_pct'));
    });

    test('skips rows with the wrong column count and keeps the rest', () {
      final log = parseOk('0,0,0,100\n1000,5\n2000,10,4,95\n');

      expect(log.samples, hasLength(2));
      expect(log.warnings, hasLength(1));
      expect(log.warnings.single, contains('line 3'));
      expect(log.warnings.single, contains('columns'));
    });

    test('skips rows with a non-numeric field and names the column', () {
      final log = parseOk('0,0,0,100\n1000,n/a,4,95\n2000,10,4,95\n');

      expect(log.samples, hasLength(2));
      expect(log.samples.last.time, const Duration(seconds: 2));
      expect(log.warnings.single, contains('altitude_m'));
      expect(log.warnings.single, contains('n/a'));
    });

    test('sorts rows that arrive out of order and says so', () {
      final log = parseOk('2000,10,4,95\n0,0,0,100\n1000,5,2,98\n');

      expect(log.samples.map((s) => s.time.inMilliseconds), [0, 1000, 2000]);
      expect(log.warnings.join(' '), contains('out of order'));
    });

    test('keeps the later row when a timestamp is duplicated', () {
      final log = parseOk('0,0,0,100\n1000,5,2,98\n1000,7,3,97\n');

      expect(log.samples, hasLength(2));
      expect(log.samples.last.altitudeM, 7);
      expect(log.warnings.join(' '), contains('duplicate'));
    });

    test('shifts a log that does not start at zero', () {
      final log = parseOk('5000,10,4,95\n6000,12,4,94\n');
      expect(log.samples.first.time, Duration.zero);
      expect(log.samples.last.time, const Duration(seconds: 1));
    });

    test('clamps an impossible battery reading and warns', () {
      final log = parseOk('0,0,0,140\n1000,5,2,98\n');

      expect(log.samples.first.batteryPct, 100);
      expect(log.warnings.join(' '), contains('battery'));
    });

    test('flags a gap in the sample stream', () {
      final log = parseOk(
        '0,0,0,100\n1000,5,2,99\n2000,9,3,98\n20000,15,3,90\n',
      );

      expect(log.samples, hasLength(4));
      expect(log.warnings.join(' '), contains('gap'));
    });

    test('fails when every data row is malformed', () {
      final result = CsvFlightLogParser.parse(
        '$_header\n0,0\nhello,world,x,y\n',
        sourceName: 'broken.csv',
      );

      expect(result, isA<FlightLogParseFailure>());
      final failure = result as FlightLogParseFailure;
      expect(failure.errors.join(' '), contains('no valid rows'));
      expect(failure.warnings, isNotEmpty);
    });

    test('never throws on arbitrary text', () {
      for (final input in [
        '\u0000\u0001',
        ',,,',
        'time_ms,altitude_m,speed_ms,battery_pct\nNaN,Infinity,-,0\n',
        '#' * 200,
      ]) {
        expect(
          () => CsvFlightLogParser.parse(input, sourceName: 'fuzz.csv'),
          returnsNormally,
          reason: input,
        );
      }
    });
  });
}
