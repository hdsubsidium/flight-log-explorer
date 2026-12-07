import 'dart:math' as math;

/// Maps a telemetry value onto a pixel band, and back.
class ChartScale {
  const ChartScale({required this.min, required this.max});

  final double min;
  final double max;

  /// Builds a scale from observed values, padded so the trace never touches
  /// the lane edges.
  factory ChartScale.forSeries(
    Iterable<double> values, {
    double padFraction = 0.08,
  }) {
    final list = values.toList(growable: false);
    if (list.isEmpty) return const ChartScale(min: 0, max: 1);
    var lo = list.first;
    var hi = list.first;
    for (final v in list) {
      lo = math.min(lo, v);
      hi = math.max(hi, v);
    }
    if ((hi - lo).abs() < 1e-9) {
      final pad = math.max(1.0, lo.abs() * 0.1);
      return ChartScale(min: lo - pad, max: hi + pad);
    }
    final pad = (hi - lo) * padFraction;
    return ChartScale(min: lo - pad, max: hi + pad);
  }

  double get span => max - min;

  /// Position of [value] in 0..1, clamped to the scale.
  double fractionOf(double value) {
    if (span <= 0) return 0.5;
    return ((value - min) / span).clamp(0, 1).toDouble();
  }

  /// Pixel y for [value]; [top] is the lane's upper edge.
  double yFor(double value, {required double top, required double bottom}) =>
      bottom - fractionOf(value) * (bottom - top);

  /// Round-ish tick values inside the range.
  List<double> ticks({int target = 4}) => niceTicks(min, max, target: target);
}

/// Picks 1/2/5×10ⁿ steps that fall inside [min, max].
List<double> niceTicks(double min, double max, {int target = 4}) {
  if (target < 1) target = 1;
  if (!min.isFinite || !max.isFinite) return const [];
  if (max - min < 1e-9) return [min];

  final rawStep = (max - min) / target;
  final magnitude = math
      .pow(10, (math.log(rawStep) / math.ln10).floor())
      .toDouble();
  final residual = rawStep / magnitude;
  final step =
      (residual <= 1
          ? 1
          : residual <= 2
          ? 2
          : residual <= 5
          ? 5
          : 10) *
      magnitude;

  final ticks = <double>[];
  var value = (min / step).ceil() * step;
  // Guard against pathological loops on tiny steps.
  var guard = 0;
  while (value <= max + step * 1e-9 && guard++ < 64) {
    // Snap away binary noise like 0.30000000000000004.
    final decimals = math.max(0, -(math.log(step) / math.ln10).floor());
    ticks.add(double.parse(value.toStringAsFixed(math.min(decimals, 6))));
    value += step;
  }
  return ticks;
}
