import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../domain/flight_event.dart';
import '../../domain/flight_log.dart';
import '../../domain/flight_sample.dart';
import '../../util/duration_format.dart';
import '../chart_scale.dart';
import '../theme.dart';

/// Paints three stacked telemetry lanes (altitude, speed, battery) that share a
/// single time axis, plus event markers and the playback cursor.
class TelemetryChartPainter extends CustomPainter {
  TelemetryChartPainter({
    required this.log,
    required this.position,
    this.hoverX,
  });

  final FlightLog log;
  final Duration position;
  final double? hoverX;

  static const leftGutter = 44.0;
  static const rightGutter = 14.0;
  static const bottomPad = 20.0;
  static const laneGap = 20.0;
  static const eventRail = 18.0;

  double _progress() {
    final total = log.duration.inMicroseconds;
    if (total <= 0) return 0;
    return (position.inMicroseconds / total).clamp(0.0, 1.0);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final plotLeft = leftGutter;
    final plotRight = size.width - rightGutter;
    final plotTop = eventRail + 6;
    final plotBottom = size.height - bottomPad;
    final plotWidth = plotRight - plotLeft;
    final plotHeight = plotBottom - plotTop;
    if (plotWidth < 40 || plotHeight < 60) return;

    final laneHeight = (plotHeight - laneGap * 2) / 3;
    if (laneHeight < 20) return;

    final lanes = <_Lane>[
      _Lane(
        'ALT',
        'm',
        AppColors.altitude,
        (s) => s.altitudeM,
        ChartScale.forSeries(log.samples.map((s) => s.altitudeM)),
      ),
      _Lane(
        'SPD',
        'm/s',
        AppColors.speed,
        (s) => s.speedMs,
        ChartScale.forSeries(log.samples.map((s) => s.speedMs)),
      ),
      _Lane(
        'BATT',
        '%',
        AppColors.battery,
        (s) => s.batteryPct,
        ChartScale.forSeries(log.samples.map((s) => s.batteryPct)),
      ),
    ];

    double xForFraction(double f) => plotLeft + f.clamp(0.0, 1.0) * plotWidth;
    double xForTime(Duration d) => xForFraction(
      log.duration.inMicroseconds <= 0
          ? 0
          : d.inMicroseconds / log.duration.inMicroseconds,
    );

    // Vertical time grid, shared by every lane.
    final gridPaint = Paint()
      ..color = AppColors.border.withValues(alpha: 0.55)
      ..strokeWidth = 1;
    const divisions = 4;
    for (var i = 0; i <= divisions; i++) {
      final x = plotLeft + plotWidth * i / divisions;
      canvas.drawLine(Offset(x, plotTop), Offset(x, plotBottom), gridPaint);
      final t = Duration(
        microseconds: (log.duration.inMicroseconds * i / divisions).round(),
      );
      final tp = _label(formatShort(t), AppColors.muted, size: 9.5);
      final dx = (x - tp.width / 2).clamp(
        plotLeft - 6,
        plotRight - tp.width + 6,
      );
      tp.paint(canvas, Offset(dx, plotBottom + 5));
    }

    for (var i = 0; i < lanes.length; i++) {
      final lane = lanes[i];
      final top = plotTop + i * (laneHeight + laneGap);
      final bottom = top + laneHeight;
      _paintLane(canvas, lane, top, bottom, plotLeft, plotRight, xForTime);
    }

    _paintEvents(canvas, xForTime, plotTop, plotBottom);

    final cursorX = xForFraction(_progress());
    final sample = log.sampleAt(position);
    final cursorPaint = Paint()
      ..color = AppColors.text.withValues(alpha: 0.55)
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(cursorX, plotTop - 2),
      Offset(cursorX, plotBottom),
      cursorPaint,
    );

    for (var i = 0; i < lanes.length; i++) {
      final lane = lanes[i];
      final top = plotTop + i * (laneHeight + laneGap);
      final bottom = top + laneHeight;
      final y = lane.scale.yFor(
        lane.value(sample),
        top: top + 4,
        bottom: bottom - 4,
      );
      canvas.drawCircle(Offset(cursorX, y), 3.4, Paint()..color = lane.color);
      canvas.drawCircle(
        Offset(cursorX, y),
        3.4,
        Paint()
          ..color = AppColors.background
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
    }

    final hover = hoverX;
    if (hover != null && hover > plotLeft && hover < plotRight) {
      _dashedLine(
        canvas,
        Offset(hover, plotTop),
        Offset(hover, plotBottom),
        AppColors.text.withValues(alpha: 0.22),
      );
      final fraction = ((hover - plotLeft) / plotWidth).clamp(0.0, 1.0);
      final t = Duration(
        microseconds: (log.duration.inMicroseconds * fraction).round(),
      );
      final tp = _label(formatClock(t), AppColors.text, size: 10);
      final boxWidth = tp.width + 10;
      final boxLeft = (hover - boxWidth / 2)
          .clamp(plotLeft, plotRight - boxWidth)
          .toDouble();
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(boxLeft, plotTop - 1, boxWidth, 16),
          const Radius.circular(3),
        ),
        Paint()..color = AppColors.panelRaised,
      );
      tp.paint(canvas, Offset(boxLeft + 5, plotTop + 1));
    }
  }

  void _paintLane(
    Canvas canvas,
    _Lane lane,
    double top,
    double bottom,
    double plotLeft,
    double plotRight,
    double Function(Duration) xForTime,
  ) {
    final rect = Rect.fromLTRB(plotLeft, top, plotRight, bottom);
    canvas.drawRect(
      rect,
      Paint()..color = AppColors.panel.withValues(alpha: 0.7),
    );

    final ticks = lane.scale.ticks(target: laneHeightTicks(bottom - top));
    final tickPaint = Paint()
      ..color = AppColors.border.withValues(alpha: 0.45)
      ..strokeWidth = 1;
    for (final tick in ticks) {
      final y = lane.scale.yFor(tick, top: top + 4, bottom: bottom - 4);
      canvas.drawLine(Offset(plotLeft, y), Offset(plotRight, y), tickPaint);
      final tp = _label(_tickLabel(tick), AppColors.muted, size: 9.5);
      tp.paint(canvas, Offset(plotLeft - tp.width - 6, y - tp.height / 2));
    }

    // Unit tag in the top-left of the lane.
    final unit = _label('${lane.name} ${lane.unit}', lane.color, size: 9);
    unit.paint(canvas, Offset(plotLeft + 6, top + 4));

    final samples = log.samples;
    if (samples.length == 1) {
      final s = samples.first;
      canvas.drawCircle(
        Offset(
          xForTime(s.time),
          lane.scale.yFor(lane.value(s), top: top + 4, bottom: bottom - 4),
        ),
        2.4,
        Paint()..color = lane.color,
      );
      return;
    }

    final line = Path();
    for (var i = 0; i < samples.length; i++) {
      final s = samples[i];
      final x = xForTime(s.time);
      final y = lane.scale.yFor(
        lane.value(s),
        top: top + 4,
        bottom: bottom - 4,
      );
      if (i == 0) {
        line.moveTo(x, y);
      } else {
        line.lineTo(x, y);
      }
    }

    final fill = Path.from(line)
      ..lineTo(xForTime(samples.last.time), bottom)
      ..lineTo(xForTime(samples.first.time), bottom)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            lane.color.withValues(alpha: 0.20),
            lane.color.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromLTRB(plotLeft, top, plotRight, bottom)),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = lane.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..strokeJoin = StrokeJoin.round,
    );

    // Battery reference line: a pack at 20 % is nearly out of usable margin.
    if (lane.name == 'BATT' && lane.scale.min <= 20 && lane.scale.max >= 20) {
      final y = lane.scale.yFor(20, top: top + 4, bottom: bottom - 4);
      _dashedLine(
        canvas,
        Offset(plotLeft, y),
        Offset(plotRight, y),
        AppColors.critical.withValues(alpha: 0.45),
      );
    }
  }

  void _paintEvents(
    Canvas canvas,
    double Function(Duration) xForTime,
    double plotTop,
    double plotBottom,
  ) {
    var lastLabelRight = double.negativeInfinity;
    for (final event in log.events) {
      final x = xForTime(event.time);
      final color = _severityColor(event.severity);
      _dashedLine(
        canvas,
        Offset(x, plotTop),
        Offset(x, plotBottom),
        color.withValues(alpha: 0.35),
        dash: 3,
        gap: 5,
      );
      // Marker in the event rail.
      final marker = Path()
        ..moveTo(x, eventRail - 9)
        ..lineTo(x + 4.5, eventRail - 3.5)
        ..lineTo(x, eventRail + 2)
        ..lineTo(x - 4.5, eventRail - 3.5)
        ..close();
      canvas.drawPath(marker, Paint()..color = color);

      final tp = _label(event.label, color, size: 9, maxWidth: 96);
      if (x - tp.width / 2 > lastLabelRight + 6) {
        tp.paint(canvas, Offset(x - tp.width / 2, eventRail - 16));
        lastLabelRight = x + tp.width / 2;
      }
    }
  }

  int laneHeightTicks(double height) => height < 80 ? 2 : 3;

  static Color _severityColor(EventSeverity severity) => switch (severity) {
    EventSeverity.info => AppColors.info,
    EventSeverity.warning => AppColors.warning,
    EventSeverity.critical => AppColors.critical,
  };

  static String _tickLabel(double value) {
    final abs = value.abs();
    if (abs >= 1000) return '${(value / 1000).toStringAsFixed(1)}k';
    if (abs >= 100) return value.toStringAsFixed(0);
    if (abs >= 10) return value.toStringAsFixed(0);
    if (abs >= 1) return value.toStringAsFixed(1);
    return value.toStringAsFixed(2);
  }

  static TextPainter _label(
    String text,
    Color color, {
    double size = 9,
    double? maxWidth,
  }) => TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontFamily: AppFonts.mono,
        fontFamilyFallback: AppFonts.monoFallback,
        fontSize: size,
        color: color,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    ),
    textDirection: TextDirection.ltr,
    maxLines: 1,
    ellipsis: maxWidth != null ? '…' : null,
  )..layout(maxWidth: maxWidth ?? double.infinity);

  void _dashedLine(
    Canvas canvas,
    Offset from,
    Offset to,
    Color color, {
    double dash = 4,
    double gap = 4,
  }) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    final delta = to - from;
    final length = delta.distance;
    if (length <= 0) return;
    final direction = delta / length;
    var travelled = 0.0;
    while (travelled < length) {
      final end = math.min(travelled + dash, length);
      canvas.drawLine(
        from + direction * travelled,
        from + direction * end,
        paint,
      );
      travelled += dash + gap;
    }
  }

  @override
  bool shouldRepaint(TelemetryChartPainter oldDelegate) =>
      oldDelegate.log != log ||
      oldDelegate.position != position ||
      oldDelegate.hoverX != hoverX;
}

class _Lane {
  const _Lane(this.name, this.unit, this.color, this.value, this.scale);

  final String name;
  final String unit;
  final Color color;
  final double Function(FlightSample sample) value;
  final ChartScale scale;
}

/// Interactive chart surface: hover for a time tooltip, tap or drag to seek.
class TelemetryChart extends StatefulWidget {
  const TelemetryChart({
    super.key,
    required this.log,
    required this.position,
    this.onSeek,
  });

  final FlightLog log;
  final Duration position;
  final ValueChanged<Duration>? onSeek;

  @override
  State<TelemetryChart> createState() => _TelemetryChartState();
}

class _TelemetryChartState extends State<TelemetryChart> {
  double? _hoverX;

  Duration _timeAt(double dx, double width) {
    final plotWidth =
        width -
        TelemetryChartPainter.leftGutter -
        TelemetryChartPainter.rightGutter;
    if (plotWidth <= 0) return Duration.zero;
    final fraction = ((dx - TelemetryChartPainter.leftGutter) / plotWidth)
        .clamp(0.0, 1.0);
    return Duration(
      microseconds: (widget.log.duration.inMicroseconds * fraction).round(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;
        return SizedBox(
          key: const Key('telemetry-chart'),
          width: width,
          height: height,
          child: MouseRegion(
            cursor: SystemMouseCursors.precise,
            onHover: (event) =>
                setState(() => _hoverX = event.localPosition.dx),
            onExit: (_) {
              if (_hoverX != null) setState(() => _hoverX = null);
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (details) {
                final seek = widget.onSeek;
                if (seek != null) {
                  seek(_timeAt(details.localPosition.dx, width));
                }
              },
              onHorizontalDragUpdate: (details) {
                final seek = widget.onSeek;
                if (seek != null) {
                  seek(_timeAt(details.localPosition.dx, width));
                }
              },
              child: CustomPaint(
                painter: TelemetryChartPainter(
                  log: widget.log,
                  position: widget.position,
                  hoverX: _hoverX,
                ),
                size: Size(width, height),
              ),
            ),
          ),
        );
      },
    );
  }
}
