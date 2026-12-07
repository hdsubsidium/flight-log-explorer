# flight-log-explorer

An offline **ground-station-style dashboard** for replaying recorded drone telemetry, built with
Flutter. It loads CSV flight logs that ship inside the app, plots altitude, ground speed and battery
charge over a shared time axis, and lets you scrub or play through the recording at 0.5×–4× with
event markers pinned to the timeline.

No vehicle connection and no live link: the three bundled recordings are synthetic and the app only
ever reads assets that are compiled into it. The app makes no network calls of its own; build the
web release with `--no-web-resources-cdn` (as shown below and in CI) so CanvasKit and the fonts are
embedded and even the first load needs no CDN.

![Dashboard showing the Survey Alpha log](docs/screenshot.png)

## What it does

- **Three stacked telemetry lanes** — altitude, ground speed and battery, each with its own
  rounded y-scale, gradient fill, gridlines and a 20 % battery reference line, all sharing one
  time axis so events line up vertically.
- **Playback transport** — play/pause, 0.5×/1×/2×/4× speeds, a scrub slider, previous/next event
  jumps, and space / ← / → keyboard shortcuts. The playhead stops exactly at the end of the log
  and restarts from zero when you press play again.
- **Event markers** — every event in the CSV appears as a severity-coloured diamond in a rail
  above the chart, with a dashed drop line through all three lanes and a clickable entry in the
  sidebar that seeks straight to it.
- **Mission panel** — log provenance, duration, frame count, max altitude, max speed, minimum
  battery, drain rate and the full event index.
- **Hover readout** — move the pointer over the chart for a time tooltip and a crosshair; tap or
  drag the chart to seek.
- **Malformed-input handling** — a damaged CSV never crashes the viewer. Bad rows are skipped,
  repaired or de-duplicated with a note, and the dashboard says so in a banner and a
  *parser notes* section (see below).
- **Responsive layout** — sidebar + chart on desktop, a compact summary strip and an event sheet
  below 900 px.
- **Deep links** — `?log=degraded_link` (or `?log=Ridge%20Inspection`) opens a specific bundled
  recording on the web build.

## Requirements

- Flutter 3.50.2 / Dart 3.14.2 (the versions this was developed and verified against).
- No other dependencies: the project uses the Flutter SDK and `material_ui` only, so it builds
  offline once the SDK and pub cache are present.

## Run it

```bash
cd flight-log-explorer
flutter pub get

# Desktop (macOS in this repo's case) or the browser:
flutter run -d macos
flutter run -d chrome
```

Build and serve the web version:

```bash
# The CDN flag embeds CanvasKit and fonts locally so the first load works offline.
flutter build web --release --no-web-resources-cdn
python3 -m http.server 8000 --directory build/web
# open http://localhost:8000/?log=ridge_inspection
```

Quality gates:

```bash
flutter analyze                 # no issues
flutter test                    # 89 tests
dart format --output=none --set-exit-if-changed lib test
```

## Bundled sample logs

All three files live in `assets/flight_logs/` and are declared together in `pubspec.yaml`, so they
are compiled into every target.

| Log | Length | Frames | What it exercises |
|---|---|---|---|
| Survey Alpha | 2:29 | 150 | Nominal lawnmower survey: climb, four waypoints, RTL, landing. 7 events. |
| Ridge Inspection | 3:29 | 210 | Faster ridge-following pass with a wind-gust event, an obstacle-avoidance critical event and a low-battery warning. 8 events. |
| Degraded Link | 2:39 | 148 | Deliberately damaged: a non-numeric altitude, a short row, a 118 % battery reading, two duplicate timestamps, two out-of-order rows and two data gaps. Produces 8 parser notes. |

![Degraded log with the malformed-input banner](docs/degraded-input.png)

## Log format

A log is a flat CSV with a comment preamble. Everything is plain text; there is no binary log
support (no `.tlog`, `.ulg` or MAVLink frames).

```csv
# flight: Survey Alpha
# site: North Meadow (simulated)
time_ms,altitude_m,speed_ms,battery_pct,event,severity
0,0.00,0.00,100.0,arm,info
1000,5.50,2.00,99.8,,
```

- `# flight: <name>` sets the display name. Other `#` lines are ignored.
- Blank lines are ignored; CRLF and a UTF-8 BOM are tolerated.
- Columns may appear in any order and are matched by alias:

  | Field | Accepted headers |
  |---|---|
  | time | `time_ms`, `timestamp_ms`, `t_ms`, `time_millis`, `millis`, `time_s`, `timestamp_s`, `t_s`, `time_seconds`, `seconds`, `time_us`, `timestamp_us`, `t_us`, `time_micros`, `micros`, `time`, `timestamp`, `t` |
  | altitude | `altitude_m`, `altitude`, `alt_m`, `alt`, `height_m`, `altitude_agl`, `altitude_msl` |
  | speed | `speed_ms`, `speed_mps`, `speed`, `ground_speed_ms`, `velocity_ms` |
  | battery | `battery_pct`, `battery_percent`, `battery`, `batt_pct`, `batt` |
  | event (optional) | `event`, `label`, `marker`, `note` |
  | severity (optional) | `severity`, `event_level`, `level` — `info` / `warning` / `critical` |

- The time alias selects the unit: `*_ms`/`*_millis`/`millis` are milliseconds, `*_s`/`seconds` and
  a bare `time`/`timestamp` are seconds, and `*_us`/`*_micros`/`micros` are microseconds. Timestamps
  are converted to microseconds and kept at that resolution, so a 100 µs log keeps every frame and
  event. Times are shifted so the first frame sits at 0.
- `event` labels become timeline markers; `severity` defaults to `info` and controls the marker
  colour (blue / amber / red).
- Unknown extra columns are ignored, so a wider log from another tool still loads.

## Malformed input policy

Parsing never throws. Every repair is recorded as a warning and shown in the UI; fatal problems
(missing required columns, no valid rows) turn into a load failure for that file only, and the
remaining logs still open.

| Problem | Behaviour |
|---|---|
| Too few / too many columns | Row skipped, note names the line and the expected count |
| Non-numeric or `NaN`/`Infinity` value | Row skipped, note names the column and the value |
| Duplicate timestamp | Later row replaces the earlier one, note recorded |
| Out-of-order rows | Whole file sorted by timestamp, single note |
| Battery outside 0–100 | Clamped to the valid range, note recorded |
| Missing frames (gap > 3× the median interval) | Kept as a gap; values interpolate across it and a note reports the duration and position |
| Log not starting at t=0 | Shifted to zero silently — playback always starts at 00:00.0 |
| Missing required column, or nothing usable | That log fails to load with an explicit reason |

The bundled `Degraded Link` file demonstrates all of the recoverable cases.

## Architecture

```
lib/
  main.dart                     runApp entry point
  app.dart                      MaterialApp, asset bootstrap, ?log= deep link
  domain/                       FlightSample, FlightEvent, FlightLog (+ stats, interpolation)
  data/                         CSV parser and the bundled-log loader
  playback/                     PlaybackController (clock, speed, seek, event jumps)
  ui/                           theme, chart scale maths, duration formatting
  ui/dashboard_screen.dart      header, layout, chart panel, responsive behaviour
  ui/widgets/                   chart painter, mission sidebar, transport bar, banners
assets/flight_logs/             three sample recordings
test/                           89 unit, widget and asset tests
```

Design notes:

- **No chart package.** The chart is a single `CustomPainter`; the y-scale maths
  (`lib/ui/chart_scale.dart`) is pure and unit-tested, including 1/2/5 tick selection.
- **Time is injected.** `PlaybackController` never starts a timer itself — `tick(delta)` is called
  by a 50 ms timer in the widget. Tests advance playback deterministically without waiting.
- **Parsing is total.** `CsvFlightLogParser.parse` returns a sealed
  `FlightLogParseSuccess` / `FlightLogParseFailure`, so callers cannot forget the error path.
- **Assets are injectable.** `BundledFlightLogs.load({loader})` takes a loader function, so loader
  tests never touch the real bundle, while one test does verify the real assets parse.

## Tests

89 tests across 9 suites (`flutter test`):

| Suite | Tests | Covers |
|---|---|---|
| CSV parser | 31 | header aliases, unit inference (ms/s/µs, incl. `_millis` and sub-millisecond frames), comments, BOM/CRLF, events, every malformed case, fuzz-ish inputs |
| FlightLog domain | 11 | validation, duration, interpolation, clamping, event lookahead, stats |
| Playback controller | 12 | play/pause, speed, end-of-log, zero/negative delta guard, seek clamping, event jumps, log switching |
| Chart scale + formatting | 9 | value↔pixel mapping, padding, tick rounding, clock formats and negative clamping |
| Dashboard widget | 12 | rendering, transport, speed chips, log switching, warnings, scrubbing, chart tap, narrow layout |
| Chart painter | 4 | paints at degenerate sizes, single-frame logs, repaint rules |
| App bootstrap | 4 | loading → dashboard, empty bundle, loader error, deep links |
| Bundled log loader | 4 | manifest loading, partial failure, missing assets |
| Real assets | 2 | all three files parse; degraded file reports exactly 8 notes |

## Limitations

- **Simulated and offline only.** There is no link layer, no MAVLink/DroneCAN parsing and no way to
  command a vehicle. The "OFFLINE · SIMULATED" badge in the header is literal.
- **CSV only.** Binary logs and folder imports are out of scope; the three bundled files are the
  only inputs. There is no file picker and no drag-and-drop.
- **No map or attitude view.** The log has no position, heading or IMU channels, so the viewer is a
  time-series dashboard, not a moving-map display.
- **Linear interpolation across gaps.** Dropped frames are bridged with a straight line; the note
  tells you where, but no gap-aware uncertainty is drawn.
- **Client-side only.** Playback state is not persisted, there is no export or screenshot button,
  and the chart does its own painting rather than exposing accessible data points to screen
  readers (the numeric readouts below the chart are plain text).
- **Layout target.** Optimised for desktop widths; the compact layout works down to ~430 px, below
  that the playback readout starts to feel cramped.
- **Web payload.** The release web build embeds CanvasKit and the fonts locally
  (`--no-web-resources-cdn`); expect a few megabytes on first load, with no CDN fetch.

## License

MIT © Cem C. 2026 — see [LICENSE](LICENSE).
