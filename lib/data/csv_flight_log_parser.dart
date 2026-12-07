import 'dart:math' as math;

import '../domain/flight_event.dart';
import '../domain/flight_log.dart';
import '../domain/flight_sample.dart';

/// Outcome of parsing one CSV log: either a usable log or a reason it failed.
sealed class FlightLogParseResult {
  const FlightLogParseResult();
}

final class FlightLogParseSuccess extends FlightLogParseResult {
  const FlightLogParseSuccess(this.log);

  final FlightLog log;

  @override
  String toString() => 'FlightLogParseSuccess(${log.name})';
}

final class FlightLogParseFailure extends FlightLogParseResult {
  const FlightLogParseFailure({required this.errors, required this.warnings});

  /// Fatal problems — no log can be built.
  final List<String> errors;

  /// Problems found before the fatal one, useful for diagnostics.
  final List<String> warnings;

  @override
  String toString() => 'FlightLogParseFailure(${errors.join('; ')})';
}

enum _TimeUnit { milliseconds, seconds, microseconds }

class _ColumnMap {
  const _ColumnMap({
    required this.time,
    required this.timeUnit,
    required this.altitude,
    required this.speed,
    required this.battery,
    required this.event,
    required this.severity,
  });

  final int time;
  final _TimeUnit timeUnit;
  final int altitude;
  final int speed;
  final int battery;
  final int? event;
  final int? severity;
}

class _Row {
  const _Row(this.lineNumber, this.fields);

  final int lineNumber;
  final List<String> fields;
}

/// Parses the bundled flight-log CSV dialect.
///
/// ```csv
/// # flight: Survey Alpha
/// time_ms,altitude_m,speed_ms,battery_pct,event,severity
/// 0,0,0,98.4,takeoff,info
/// ```
///
/// Blank lines and `#` comment lines are ignored; `# flight: <name>` sets the
/// display name. Columns may appear in any order and are matched by alias.
/// The time column's alias selects its unit (milliseconds, seconds or
/// microseconds); timestamps are kept at microsecond resolution. Absolute
/// origins are removed before the unit conversion, so a far-future origin (for
/// example GPS/UNIX epoch seconds around 1e13) still keeps neighbouring frames
/// distinct. Malformed rows never abort the parse: they are skipped with a
/// warning so a partially corrupt log can still be inspected.
class CsvFlightLogParser {
  const CsvFlightLogParser._();

  static const _timeUnits = <String, _TimeUnit>{
    // Explicit millisecond aliases. A `_millis` column must not be sniffed as
    // seconds just because the token contains no `ms` substring.
    'time_ms': _TimeUnit.milliseconds,
    'timestamp_ms': _TimeUnit.milliseconds,
    't_ms': _TimeUnit.milliseconds,
    'time_millis': _TimeUnit.milliseconds,
    'millis': _TimeUnit.milliseconds,
    'time_milliseconds': _TimeUnit.milliseconds,
    'milliseconds': _TimeUnit.milliseconds,
    // Seconds.
    'time_s': _TimeUnit.seconds,
    'timestamp_s': _TimeUnit.seconds,
    't_s': _TimeUnit.seconds,
    'time_seconds': _TimeUnit.seconds,
    'seconds': _TimeUnit.seconds,
    // Microseconds.
    'time_us': _TimeUnit.microseconds,
    'timestamp_us': _TimeUnit.microseconds,
    't_us': _TimeUnit.microseconds,
    'time_micros': _TimeUnit.microseconds,
    'micros': _TimeUnit.microseconds,
    'time_microseconds': _TimeUnit.microseconds,
    'microseconds': _TimeUnit.microseconds,
    // Undecorated timestamps keep the historical seconds interpretation.
    'time': _TimeUnit.seconds,
    'timestamp': _TimeUnit.seconds,
    't': _TimeUnit.seconds,
  };
  static const _altitudeAliases = {
    'altitude_m',
    'altitude',
    'alt_m',
    'alt',
    'height_m',
    'height',
    'altitude_agl',
    'altitude_msl',
    'z_m',
  };
  static const _speedAliases = {
    'speed_ms',
    'speed_mps',
    'speed',
    'ground_speed_ms',
    'gs_ms',
    'velocity_ms',
  };
  static const _batteryAliases = {
    'battery_pct',
    'battery_percent',
    'battery',
    'batt_pct',
    'batt',
    'battery_remaining_pct',
  };
  static const _eventAliases = {'event', 'events', 'label', 'marker', 'note'};
  static const _severityAliases = {
    'severity',
    'event_severity',
    'event_level',
    'level',
  };

  static const _canonicalNames = {
    'time': 'time_ms',
    'altitude': 'altitude_m',
    'speed': 'speed_ms',
    'battery': 'battery_pct',
  };

  static FlightLogParseResult parse(
    String content, {
    required String sourceName,
    String? fallbackName,
  }) {
    final errors = <String>[];
    final warnings = <String>[];

    var text = content;
    if (text.startsWith('\uFEFF')) text = text.substring(1);

    var name = fallbackName ?? sourceName;
    final dataLines = <_Row>[];

    final rawLines = text.split(RegExp(r'\r\n|\r|\n'));
    for (var i = 0; i < rawLines.length; i++) {
      final line = rawLines[i].trim();
      if (line.isEmpty) continue;
      if (line.startsWith('#')) {
        final meta = line.substring(1).trim();
        final colon = meta.indexOf(':');
        if (colon > 0) {
          final key = meta.substring(0, colon).trim().toLowerCase();
          final value = meta.substring(colon + 1).trim();
          if (key == 'flight' && value.isNotEmpty) name = value;
        }
        continue;
      }
      dataLines.add(_Row(i + 1, line.split(',').map((f) => f.trim()).toList()));
    }

    if (dataLines.isEmpty) {
      return FlightLogParseFailure(
        errors: const ['file contains no data rows (is the header missing?)'],
        warnings: warnings,
      );
    }

    final header = dataLines.first;
    final columns = _mapColumns(header.fields, errors);
    if (columns == null) {
      return FlightLogParseFailure(errors: errors, warnings: warnings);
    }

    final fieldCount = header.fields.length;

    final rows = <_ParsedRow>[];
    final seenTimes = <int, _ParsedRow>{};
    var outOfOrder = false;
    var batteryClamped = false;
    var lastRawTime = double.negativeInfinity;

    for (final row in dataLines.skip(1)) {
      if (row.fields.length != fieldCount) {
        warnings.add(
          'line ${row.lineNumber}: expected $fieldCount columns, '
          'found ${row.fields.length} — row skipped',
        );
        continue;
      }

      final timeValue = _number(row, columns.time, header.fields, warnings);
      if (timeValue == null) continue;

      final altitude = _number(row, columns.altitude, header.fields, warnings);
      final speed = _number(row, columns.speed, header.fields, warnings);
      final battery = _number(row, columns.battery, header.fields, warnings);
      if (altitude == null || speed == null || battery == null) continue;

      var clippedBattery = battery;
      if (battery < 0 || battery > 100) {
        clippedBattery = battery.clamp(0, 100).toDouble();
        if (!batteryClamped) {
          warnings.add(
            'line ${row.lineNumber}: battery_pct ${_fmt(battery)} is outside '
            '0–100 — clamped to ${_fmt(clippedBattery)}',
          );
          batteryClamped = true;
        }
      }

      final label = columns.event == null
          ? null
          : _nonEmpty(row.fields[columns.event!]);
      var severity = EventSeverity.info;
      if (columns.severity != null) {
        final token = _nonEmpty(row.fields[columns.severity!]);
        if (token != null) severity = EventSeverity.fromToken(token);
      }

      rows.add(
        _ParsedRow(
          rawTime: timeValue,
          altitudeM: altitude,
          speedMs: speed,
          batteryPct: clippedBattery,
          event: label,
          severity: severity,
          lineNumber: row.lineNumber,
        ),
      );

      if (timeValue < lastRawTime) outOfOrder = true;
      lastRawTime = math.max(lastRawTime, timeValue);
    }

    if (rows.isEmpty) {
      return FlightLogParseFailure(
        errors: const ['no valid rows remain after skipping malformed lines'],
        warnings: warnings,
      );
    }

    // Convert to microseconds *relative to the earliest timestamp*: the
    // subtraction happens in the column's own unit, before any scaling. Doing
    // it the other way round multiplies the absolute origin too (1e13 s is
    // 1e19 µs), which overflows int64 and loses the low bits of the mantissa,
    // collapsing every frame of a log onto the same instant.
    var origin = rows.first.rawTime;
    for (final row in rows) {
      if (row.rawTime < origin) origin = row.rawTime;
    }

    final timedRows = <_ParsedRow>[];
    for (final row in rows) {
      final timeUs = _relativeMicroseconds(
        row.rawTime,
        origin,
        columns.timeUnit,
      );
      if (timeUs == null) {
        warnings.add(
          'line ${row.lineNumber}: ${header.fields[columns.time].trim()} value '
          'is too large to scale to microseconds — row skipped',
        );
        continue;
      }
      row.timeUs = timeUs;
      timedRows.add(row);
    }

    if (timedRows.isEmpty) {
      return FlightLogParseFailure(
        errors: const ['no valid rows remain after skipping malformed lines'],
        warnings: warnings,
      );
    }

    // Stable sort by (time, original order) so duplicates keep their order.
    final ordered = [...timedRows];
    for (var i = 0; i < ordered.length; i++) {
      ordered[i] = ordered[i]..order = i;
    }
    ordered.sort((a, b) {
      final byTime = a.timeUs.compareTo(b.timeUs);
      return byTime != 0 ? byTime : a.order.compareTo(b.order);
    });

    final deduped = <_ParsedRow>[];
    for (final row in ordered) {
      final existing = seenTimes[row.timeUs];
      if (existing != null) {
        warnings.add(
          'line ${row.lineNumber}: duplicate timestamp '
          '${_fmtSeconds(row.timeUs / 1000000)} — later row kept',
        );
        deduped[deduped.length - 1] = row;
        seenTimes[row.timeUs] = row;
      } else {
        seenTimes[row.timeUs] = row;
        deduped.add(row);
      }
    }

    if (outOfOrder) {
      warnings.add('rows out of order — sorted by timestamp');
    }

    // Timestamps are already relative to the earliest row, so playback starts
    // at zero without a second shift.
    final samples = <FlightSample>[
      for (final row in deduped)
        FlightSample(
          time: Duration(microseconds: row.timeUs),
          altitudeM: row.altitudeM,
          speedMs: row.speedMs,
          batteryPct: row.batteryPct,
          event: row.event,
        ),
    ];

    final events = <FlightEvent>[];
    for (final row in deduped) {
      final label = row.event;
      if (label == null) continue;
      events.add(
        FlightEvent(
          time: Duration(microseconds: row.timeUs),
          label: label,
          severity: row.severity,
        ),
      );
    }

    warnings.addAll(_findGaps(samples));

    return FlightLogParseSuccess(
      FlightLog(
        name: name,
        source: sourceName,
        samples: samples,
        events: events,
        warnings: warnings,
      ),
    );
  }

  static _ColumnMap? _mapColumns(List<String> header, List<String> errors) {
    final normalised = header.map(_normalise).toList();
    final missing = <String>[];

    int findRole(Set<String> aliases, String role) {
      for (var i = 0; i < normalised.length; i++) {
        if (aliases.contains(normalised[i])) return i;
      }
      missing.add(_canonicalNames[role]!);
      return -1;
    }

    int findTime(String role) {
      for (var i = 0; i < normalised.length; i++) {
        if (_timeUnits.containsKey(normalised[i])) return i;
      }
      missing.add(_canonicalNames[role]!);
      return -1;
    }

    final time = findTime('time');
    final altitude = findRole(_altitudeAliases, 'altitude');
    final speed = findRole(_speedAliases, 'speed');
    final battery = findRole(_batteryAliases, 'battery');
    int? optional(Set<String> aliases) {
      for (var i = 0; i < normalised.length; i++) {
        if (aliases.contains(normalised[i])) return i;
      }
      return null;
    }

    if (missing.isNotEmpty) {
      errors.add('header is missing required column(s): ${missing.join(', ')}');
      return null;
    }

    final timeToken = normalised[time];
    final unit = _timeUnits[timeToken]!;

    return _ColumnMap(
      time: time,
      timeUnit: unit,
      altitude: altitude,
      speed: speed,
      battery: battery,
      event: optional(_eventAliases),
      severity: optional(_severityAliases),
    );
  }

  static String _normalise(String raw) {
    var s = raw.trim().toLowerCase();
    s = s.replaceAll(RegExp(r'\([^)]*\)'), '');
    s = s.replaceAll(RegExp(r'[^a-z0-9%]+'), '_');
    s = s.replaceAll(RegExp(r'^_+|_+$'), '');
    return s;
  }

  static double? _number(
    _Row row,
    int index,
    List<String> header,
    List<String> warnings,
  ) {
    final raw = row.fields[index];
    final value = double.tryParse(raw);
    if (value == null || !value.isFinite) {
      final column = header[index].trim();
      warnings.add(
        'line ${row.lineNumber}: $column is not a number ("$raw") — row skipped',
      );
      return null;
    }
    return value;
  }

  /// Converts [value] to whole microseconds relative to [origin].
  ///
  /// The subtraction runs in the column's own unit so the scaled magnitude
  /// stays comparable to the log duration: scaling an absolute origin first
  /// (1e13 s → 1e19 µs) exceeds both the 53-bit mantissa and int64, rounding
  /// nearby frames onto the same microsecond. Returns null when the scaled
  /// delta is not representable, so the caller can skip the row with a warning
  /// instead of throwing.
  static int? _relativeMicroseconds(
    double value,
    double origin,
    _TimeUnit unit,
  ) {
    final delta = value - origin;
    if (!delta.isFinite) return null;
    final scaled =
        delta *
        switch (unit) {
          _TimeUnit.milliseconds => 1000,
          _TimeUnit.seconds => 1000000,
          _TimeUnit.microseconds => 1,
        };
    // Leave headroom below int64's 9.22e18 µs so round() cannot overflow.
    if (!scaled.isFinite || scaled.abs() >= 9.0e18) return null;
    return scaled.round();
  }

  static String? _nonEmpty(String value) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static List<String> _findGaps(List<FlightSample> samples) {
    if (samples.length < 3) return const [];
    final deltas = <int>[];
    for (var i = 1; i < samples.length; i++) {
      final delta = (samples[i].time - samples[i - 1].time).inMicroseconds;
      if (delta > 0) deltas.add(delta);
    }
    if (deltas.isEmpty) return const [];
    deltas.sort();
    final median = deltas[deltas.length ~/ 2];
    final threshold = math.max(median * 3, 2500000);
    final gaps = <String>[];
    for (var i = 1; i < samples.length; i++) {
      final delta = (samples[i].time - samples[i - 1].time).inMicroseconds;
      if (delta > threshold) {
        gaps.add(
          'data gap of ${(delta / 1000000).toStringAsFixed(1)} s at '
          '${_fmtSeconds(samples[i - 1].time.inMicroseconds / 1000000)} — '
          'values are interpolated across it',
        );
      }
    }
    return gaps;
  }

  static String _fmt(double value) => value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value.toString();

  static String _fmtSeconds(double seconds) {
    final totalTenths = (seconds * 10).round();
    final m = totalTenths ~/ 600;
    final s = (totalTenths % 600) / 10;
    return '${m.toString().padLeft(2, '0')}:${s.toStringAsFixed(1).padLeft(4, '0')}';
  }
}

class _ParsedRow {
  _ParsedRow({
    required this.rawTime,
    required this.altitudeM,
    required this.speedMs,
    required this.batteryPct,
    required this.event,
    required this.severity,
    required this.lineNumber,
  });

  /// Timestamp exactly as written in the log, in the column's own unit.
  final double rawTime;

  /// [rawTime] minus the earliest timestamp, in microseconds. Assigned once the
  /// origin is known (int64 cannot hold a large absolute origin in µs).
  late final int timeUs;

  final double altitudeM;
  final double speedMs;
  final double batteryPct;
  final String? event;
  final EventSeverity severity;
  final int lineNumber;
  int order = 0;
}
