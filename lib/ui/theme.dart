import 'package:material_ui/material_ui.dart';

/// Ground-station palette: near-black panels, cyan/amber/green channel colours.
abstract final class AppColors {
  static const background = Color(0xFF080B10);
  static const panel = Color(0xFF0F151D);
  static const panelRaised = Color(0xFF141C26);
  static const border = Color(0xFF1F2C3A);
  static const text = Color(0xFFE8F0F8);
  static const muted = Color(0xFF7C8FA6);
  static const dim = Color(0xFF4C5E72);

  static const altitude = Color(0xFF35E1C9);
  static const speed = Color(0xFFFFB454);
  static const battery = Color(0xFF6BE38B);

  static const info = Color(0xFF5FB8FF);
  static const warning = Color(0xFFFFC24B);
  static const critical = Color(0xFFFF6B6B);
}

abstract final class AppFonts {
  static const mono = 'Menlo';
  static const monoFallback = <String>[
    'SF Mono',
    'Consolas',
    'DejaVu Sans Mono',
    'Courier New',
    'monospace',
  ];
}

TextStyle monoText({
  double size = 12,
  FontWeight weight = FontWeight.w500,
  Color color = AppColors.text,
  double? letterSpacing,
}) => TextStyle(
  fontFamily: AppFonts.mono,
  fontFamilyFallback: AppFonts.monoFallback,
  fontSize: size,
  fontWeight: weight,
  color: color,
  letterSpacing: letterSpacing,
  fontFeatures: const [FontFeature.tabularFigures()],
);

TextStyle labelText({Color color = AppColors.muted, double size = 9.5}) =>
    TextStyle(
      fontSize: size,
      fontWeight: FontWeight.w600,
      letterSpacing: 1.4,
      color: color,
    );

ThemeData buildAppTheme() {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: AppColors.altitude,
        brightness: Brightness.dark,
      ).copyWith(
        surface: AppColors.panel,
        primary: AppColors.altitude,
        secondary: AppColors.speed,
        error: AppColors.critical,
      );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.background,
    canvasColor: AppColors.panel,
    dividerColor: AppColors.border,
    splashFactory: InkSparkle.splashFactory,
    textTheme: const TextTheme(
      bodyMedium: TextStyle(color: AppColors.text, fontSize: 13),
      bodySmall: TextStyle(color: AppColors.muted, fontSize: 11),
    ),
    iconTheme: const IconThemeData(color: AppColors.muted, size: 20),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: AppColors.panelRaised,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(4),
      ),
      textStyle: const TextStyle(color: AppColors.text, fontSize: 11),
    ),
    sliderTheme: SliderThemeData(
      trackHeight: 3,
      activeTrackColor: AppColors.altitude,
      inactiveTrackColor: AppColors.border,
      thumbColor: AppColors.text,
      overlayColor: AppColors.altitude.withValues(alpha: 0.12),
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
      trackShape: const RectangularSliderTrackShape(),
    ),
  );
}
