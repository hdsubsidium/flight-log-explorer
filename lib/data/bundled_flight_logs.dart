import 'package:flutter/services.dart' show rootBundle;

import '../domain/flight_log.dart';
import 'csv_flight_log_parser.dart';

/// Reads an asset by key. Injectable so tests never touch the asset bundle.
typedef AssetLoader = Future<String> Function(String key);

class BundledLogEntry {
  const BundledLogEntry({required this.assetPath, required this.fallbackTitle});

  final String assetPath;
  final String fallbackTitle;
}

class LogLoadFailure {
  const LogLoadFailure({required this.assetPath, required this.message});

  final String assetPath;
  final String message;

  @override
  String toString() => '$assetPath: $message';
}

class BundledFlightLogBundle {
  const BundledFlightLogBundle({required this.logs, required this.failures});

  final List<FlightLog> logs;
  final List<LogLoadFailure> failures;

  bool get isEmpty => logs.isEmpty;
}

/// The sample recordings shipped in `assets/flight_logs/`.
///
/// Everything here is synthetic: no live telemetry is read and nothing is sent
/// to a vehicle. A broken file degrades to a [LogLoadFailure] entry so the rest
/// of the dashboard still works.
abstract final class BundledFlightLogs {
  static const manifest = <BundledLogEntry>[
    BundledLogEntry(
      assetPath: 'assets/flight_logs/survey_alpha.csv',
      fallbackTitle: 'Survey Alpha',
    ),
    BundledLogEntry(
      assetPath: 'assets/flight_logs/ridge_inspection.csv',
      fallbackTitle: 'Ridge Inspection',
    ),
    BundledLogEntry(
      assetPath: 'assets/flight_logs/degraded_link.csv',
      fallbackTitle: 'Degraded Link',
    ),
  ];

  static Future<BundledFlightLogBundle> load({AssetLoader? loader}) async {
    final read = loader ?? (key) => rootBundle.loadString(key);
    final logs = <FlightLog>[];
    final failures = <LogLoadFailure>[];

    for (final entry in manifest) {
      try {
        final content = await read(entry.assetPath);
        final result = CsvFlightLogParser.parse(
          content,
          sourceName: entry.assetPath,
          fallbackName: entry.fallbackTitle,
        );
        switch (result) {
          case FlightLogParseSuccess(:final log):
            logs.add(log);
          case FlightLogParseFailure(:final errors):
            failures.add(
              LogLoadFailure(
                assetPath: entry.assetPath,
                message: errors.join(' '),
              ),
            );
        }
      } catch (error) {
        failures.add(
          LogLoadFailure(assetPath: entry.assetPath, message: '$error'),
        );
      }
    }

    return BundledFlightLogBundle(logs: logs, failures: failures);
  }
}
