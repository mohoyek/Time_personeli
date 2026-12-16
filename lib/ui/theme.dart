import 'package:flutter/material.dart';

/// Brand colour constants that do not change with the theme.
///
/// Every other colour lives in [AppPalette] and is read with `context.palette`,
/// so a widget never hardcodes a `Color(0x...)` or a `Colors.grey` value.
class AppColors {
  AppColors._();

  /// Seed colour of the Material 3 colour scheme. Also the icon and splash
  /// background, so the launcher icon matches the app.
  static const Color seed = Color(0xFF1F5F5B);
}

/// Semantic colours for one brightness.
///
/// Light and dark values are defined once here. Widgets ask for a role
/// (`surface`, `textMuted`, `holidayBg`, ...), not for a raw colour.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.primary,
    required this.primarySoft,
    required this.accent,
    required this.success,
    required this.warning,
    required this.danger,
    required this.info,
    required this.canvas,
    required this.surface,
    required this.surfaceAlt,
    required this.border,
    required this.divider,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.textFaint,
    required this.workedBg,
    required this.workedBorder,
    required this.holidayBg,
    required this.holidayBorder,
    required this.holidaySwatch,
    required this.noticeBg,
    required this.noticeText,
    required this.onBrand,
    required this.brandGradientEnd,
  });

  /// Brand accent, used for numbers, icons and active controls.
  final Color primary;

  /// Soft brand container (banners, chips, icon tiles).
  final Color primarySoft;
  final Color accent;
  final Color success;
  final Color warning;
  final Color danger;

  /// Mission colour (a calm blue that is not part of the seed ramp).
  final Color info;

  /// Scaffold background.
  final Color canvas;

  /// Cards, sheets and popups.
  final Color surface;

  /// Input fill and slightly raised blocks.
  final Color surfaceAlt;
  final Color border;
  final Color divider;
  final Color textPrimary;

  /// Body text that is quieter than [textPrimary] (old `grey.shade700`).
  final Color textSecondary;

  /// Hints and captions (old `grey.shade600`).
  final Color textMuted;

  /// Empty-state icons (old `grey.shade500`).
  final Color textFaint;

  /// Calendar cell with hours.
  final Color workedBg;
  final Color workedBorder;

  /// Calendar cell for Friday and holidays.
  final Color holidayBg;
  final Color holidayBorder;

  /// Legend swatch for a holiday day.
  final Color holidaySwatch;

  /// Warning / "not saved yet" banner.
  final Color noticeBg;
  final Color noticeText;

  /// Text and icons drawn on the brand gradient.
  final Color onBrand;
  final Color brandGradientEnd;

  static const AppPalette light = AppPalette(
    primary: Color(0xFF1F5F5B),
    primarySoft: Color(0xFFE4EFEC),
    accent: Color(0xFFC98B4B),
    success: Color(0xFF2E7D5B),
    warning: Color(0xFFB4692A),
    danger: Color(0xFFB4403A),
    info: Color(0xFF3F6E9A),
    canvas: Color(0xFFF6F8F7),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFFFFFFF),
    border: Color(0xFFE3E9E7),
    divider: Color(0xFFE7ECEA),
    textPrimary: Color(0xFF1B2B29),
    textSecondary: Color(0xFF616161),
    textMuted: Color(0xFF757575),
    textFaint: Color(0xFF9E9E9E),
    workedBg: Color(0xFFEAF4F0),
    workedBorder: Color(0xFFCDE3DA),
    holidayBg: Color(0xFFFDF1F0),
    holidayBorder: Color(0xFFF2D6D3),
    holidaySwatch: Color(0xFFE7B9B6),
    noticeBg: Color(0xFFFFF4E6),
    noticeText: Color(0xFF8A5216),
    onBrand: Color(0xFFFFFFFF),
    brandGradientEnd: Color(0xFF2C7A72),
  );

  static const AppPalette dark = AppPalette(
    primary: Color(0xFF7FC9BE),
    primarySoft: Color(0xFF1E3A38),
    accent: Color(0xFFD8A46B),
    success: Color(0xFF7FCBA5),
    warning: Color(0xFFE0A86A),
    danger: Color(0xFFE89089),
    info: Color(0xFF8AB4DE),
    canvas: Color(0xFF0F1614),
    surface: Color(0xFF172220),
    surfaceAlt: Color(0xFF1D2A27),
    border: Color(0xFF2A3A36),
    divider: Color(0xFF253330),
    textPrimary: Color(0xFFE7EFEC),
    textSecondary: Color(0xFFC0CCC8),
    textMuted: Color(0xFF9AA8A4),
    textFaint: Color(0xFF7C8A86),
    workedBg: Color(0xFF1B302C),
    workedBorder: Color(0xFF2E534B),
    holidayBg: Color(0xFF2B1D1D),
    holidayBorder: Color(0xFF432A29),
    holidaySwatch: Color(0xFF8A5C58),
    noticeBg: Color(0xFF33261A),
    noticeText: Color(0xFFF0CBA0),
    onBrand: Color(0xFFFFFFFF),
    brandGradientEnd: Color(0xFF25635C),
  );

  @override
  AppPalette copyWith({
    Color? primary,
    Color? primarySoft,
    Color? accent,
    Color? success,
    Color? warning,
    Color? danger,
    Color? info,
    Color? canvas,
    Color? surface,
    Color? surfaceAlt,
    Color? border,
    Color? divider,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? textFaint,
    Color? workedBg,
    Color? workedBorder,
    Color? holidayBg,
    Color? holidayBorder,
    Color? holidaySwatch,
    Color? noticeBg,
    Color? noticeText,
    Color? onBrand,
    Color? brandGradientEnd,
  }) {
    return AppPalette(
      primary: primary ?? this.primary,
      primarySoft: primarySoft ?? this.primarySoft,
      accent: accent ?? this.accent,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      danger: danger ?? this.danger,
      info: info ?? this.info,
      canvas: canvas ?? this.canvas,
      surface: surface ?? this.surface,
      surfaceAlt: surfaceAlt ?? this.surfaceAlt,
      border: border ?? this.border,
      divider: divider ?? this.divider,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      textFaint: textFaint ?? this.textFaint,
      workedBg: workedBg ?? this.workedBg,
      workedBorder: workedBorder ?? this.workedBorder,
      holidayBg: holidayBg ?? this.holidayBg,
      holidayBorder: holidayBorder ?? this.holidayBorder,
      holidaySwatch: holidaySwatch ?? this.holidaySwatch,
      noticeBg: noticeBg ?? this.noticeBg,
      noticeText: noticeText ?? this.noticeText,
      onBrand: onBrand ?? this.onBrand,
      brandGradientEnd: brandGradientEnd ?? this.brandGradientEnd,
    );
  }

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t) ?? a;
    return AppPalette(
      primary: mix(primary, other.primary),
      primarySoft: mix(primarySoft, other.primarySoft),
      accent: mix(accent, other.accent),
      success: mix(success, other.success),
      warning: mix(warning, other.warning),
      danger: mix(danger, other.danger),
      info: mix(info, other.info),
      canvas: mix(canvas, other.canvas),
      surface: mix(surface, other.surface),
      surfaceAlt: mix(surfaceAlt, other.surfaceAlt),
      border: mix(border, other.border),
      divider: mix(divider, other.divider),
      textPrimary: mix(textPrimary, other.textPrimary),
      textSecondary: mix(textSecondary, other.textSecondary),
      textMuted: mix(textMuted, other.textMuted),
      textFaint: mix(textFaint, other.textFaint),
      workedBg: mix(workedBg, other.workedBg),
      workedBorder: mix(workedBorder, other.workedBorder),
      holidayBg: mix(holidayBg, other.holidayBg),
      holidayBorder: mix(holidayBorder, other.holidayBorder),
      holidaySwatch: mix(holidaySwatch, other.holidaySwatch),
      noticeBg: mix(noticeBg, other.noticeBg),
      noticeText: mix(noticeText, other.noticeText),
      onBrand: mix(onBrand, other.onBrand),
      brandGradientEnd: mix(brandGradientEnd, other.brandGradientEnd),
    );
  }
}

/// `context.palette.surface` instead of `Colors.white`.
extension AppPaletteContext on BuildContext {
  AppPalette get palette =>
      Theme.of(this).extension<AppPalette>() ?? AppPalette.light;
}

/// One theme builder for both brightnesses, so the shapes stay identical.
ThemeData buildAppTheme(Brightness brightness) {
  final bool dark = brightness == Brightness.dark;
  final AppPalette palette = dark ? AppPalette.dark : AppPalette.light;

  final ColorScheme scheme = ColorScheme.fromSeed(
    seedColor: AppColors.seed,
    brightness: brightness,
  ).copyWith(
    primary: palette.primary,
    secondary: palette.accent,
    error: palette.danger,
    surface: palette.surface,
    onSurface: palette.textPrimary,
  );

  final TextTheme base = (dark
          ? Typography.material2021(platform: TargetPlatform.android).white
          : Typography.material2021(platform: TargetPlatform.android).black)
      .apply(fontFamily: 'Vazirmatn', bodyColor: palette.textPrimary);

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: 'Vazirmatn',
    scaffoldBackgroundColor: palette.canvas,
    extensions: <ThemeExtension<dynamic>>[palette],
    textTheme: base.copyWith(
      titleLarge: base.titleLarge?.copyWith(fontWeight: FontWeight.w700),
      titleMedium: base.titleMedium?.copyWith(fontWeight: FontWeight.w700),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: palette.surface,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: palette.border),
      ),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: palette.canvas,
      foregroundColor: palette.textPrimary,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: palette.surface,
      surfaceTintColor: Colors.transparent,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: palette.surface,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: palette.surface,
      dragHandleColor: palette.border,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: palette.surfaceAlt,
      isDense: true,
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: palette.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: palette.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: palette.primary, width: 1.4),
      ),
      hintStyle: TextStyle(color: palette.textFaint),
      labelStyle: TextStyle(color: palette.textMuted),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 46),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 46),
        side: BorderSide(color: palette.border),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: palette.primary),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: palette.primarySoft,
      side: BorderSide.none,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      labelStyle: TextStyle(fontFamily: 'Vazirmatn', fontSize: 13),
    ),
    dividerTheme: DividerThemeData(
      color: palette.divider,
      thickness: 1,
      space: 1,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? palette.surfaceAlt : null,
      contentTextStyle: dark ? TextStyle(color: palette.textPrimary) : null,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: palette.surface,
      indicatorColor: palette.primarySoft,
      height: 68,
      labelTextStyle: WidgetStateProperty.all(
        const TextStyle(fontFamily: 'Vazirmatn', fontSize: 11.5),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: palette.surface,
      indicatorColor: palette.primarySoft,
      selectedIconTheme: IconThemeData(color: palette.primary),
      selectedLabelTextStyle: TextStyle(
        fontFamily: 'Vazirmatn',
        color: palette.primary,
        fontWeight: FontWeight.w600,
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: palette.primary,
      foregroundColor: dark ? const Color(0xFF0F1614) : Colors.white,
    ),
    listTileTheme: ListTileThemeData(
      iconColor: palette.textSecondary,
      textColor: palette.textPrimary,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: palette.primary),
  );
}
