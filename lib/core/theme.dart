import 'package:flutter/material.dart';

/// Strict 4px/8px spacing rhythm shared across all screens.
class AppSpacing {
  AppSpacing._();

  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;

  /// Responsive page padding helper.
  static double pagePadding(double width) => width >= 980 ? xxl : lg;

  /// Maximum readable content widths on wide desktop viewports.
  static const double maxDashboardWidth = 1040;
  static const double maxAnalyticsWidth = 1120;
  static const double maxListWidth = 840;
}

/// Consistent corner radii shared across cards, controls, and modals.
class AppRadii {
  AppRadii._();

  static const double xs = 6;
  static const double sm = 8;
  static const double md = 10;
  static const double lg = 12;
  static const double modal = 16;
}

/// Enforce tabular figures on every currency amount, count, percentage, and date/time.
const List<FontFeature> kTabularFigures = [FontFeature.tabularFigures()];

/// Curated accent palettes for active navigation, primary CTAs, and focus states.
enum AppThemePalette {
  emerald(
    id: 'emerald',
    label: 'Emerald',
    description: 'Deep teal accent',
    seed: Color(0xFF0F766E),
    lightHeroStart: Color(0xFF0F766E),
    lightHeroEnd: Color(0xFF0F766E),
    darkHeroStart: Color(0xFF14B8A6),
    darkHeroEnd: Color(0xFF14B8A6),
    lightBackground: Color(0xFFF6F6F3),
    darkBackground: Color(0xFF111211),
    darkSurface: Color(0xFF181A18),
  ),
  ocean(
    id: 'ocean',
    label: 'Ocean',
    description: 'Cobalt blue accent',
    seed: Color(0xFF1D4ED8),
    lightHeroStart: Color(0xFF1D4ED8),
    lightHeroEnd: Color(0xFF1D4ED8),
    darkHeroStart: Color(0xFF60A5FA),
    darkHeroEnd: Color(0xFF60A5FA),
    lightBackground: Color(0xFFF6F6F3),
    darkBackground: Color(0xFF111211),
    darkSurface: Color(0xFF181A18),
  ),
  indigo(
    id: 'indigo',
    label: 'Indigo',
    description: 'Muted indigo accent',
    seed: Color(0xFF4338CA),
    lightHeroStart: Color(0xFF4338CA),
    lightHeroEnd: Color(0xFF4338CA),
    darkHeroStart: Color(0xFF818CF8),
    darkHeroEnd: Color(0xFF818CF8),
    lightBackground: Color(0xFFF6F6F3),
    darkBackground: Color(0xFF111211),
    darkSurface: Color(0xFF181A18),
  ),
  sunset(
    id: 'sunset',
    label: 'Amber',
    description: 'Burnt orange accent',
    seed: Color(0xFFB45309),
    lightHeroStart: Color(0xFFB45309),
    lightHeroEnd: Color(0xFFB45309),
    darkHeroStart: Color(0xFFF59E0B),
    darkHeroEnd: Color(0xFFF59E0B),
    lightBackground: Color(0xFFF6F6F3),
    darkBackground: Color(0xFF111211),
    darkSurface: Color(0xFF181A18),
  ),
  rose(
    id: 'rose',
    label: 'Rose',
    description: 'Deep berry accent',
    seed: Color(0xFF9D174D),
    lightHeroStart: Color(0xFF9D174D),
    lightHeroEnd: Color(0xFF9D174D),
    darkHeroStart: Color(0xFFF472B6),
    darkHeroEnd: Color(0xFFF472B6),
    lightBackground: Color(0xFFF6F6F3),
    darkBackground: Color(0xFF111211),
    darkSurface: Color(0xFF181A18),
  ),
  forest(
    id: 'forest',
    label: 'Forest',
    description: 'Pine green accent',
    seed: Color(0xFF166534),
    lightHeroStart: Color(0xFF166534),
    lightHeroEnd: Color(0xFF166534),
    darkHeroStart: Color(0xFF4ADE80),
    darkHeroEnd: Color(0xFF4ADE80),
    lightBackground: Color(0xFFF6F6F3),
    darkBackground: Color(0xFF111211),
    darkSurface: Color(0xFF181A18),
  );

  const AppThemePalette({
    required this.id,
    required this.label,
    required this.description,
    required this.seed,
    required this.lightHeroStart,
    required this.lightHeroEnd,
    required this.darkHeroStart,
    required this.darkHeroEnd,
    required this.lightBackground,
    required this.darkBackground,
    required this.darkSurface,
  });

  final String id;
  final String label;
  final String description;
  final Color seed;
  final Color lightHeroStart;
  final Color lightHeroEnd;
  final Color darkHeroStart;
  final Color darkHeroEnd;
  final Color lightBackground;
  final Color darkBackground;
  final Color darkSurface;

  static AppThemePalette fromId(String? id) {
    if (id == null) return AppThemePalette.emerald;
    for (final p in AppThemePalette.values) {
      if (p.id == id) return p;
    }
    return AppThemePalette.emerald;
  }
}

@immutable
class AppThemeSettings {
  const AppThemeSettings({
    this.mode = ThemeMode.system,
    this.palette = AppThemePalette.emerald,
  });

  final ThemeMode mode;
  final AppThemePalette palette;

  AppThemeSettings copyWith({
    ThemeMode? mode,
    AppThemePalette? palette,
  }) {
    return AppThemeSettings(
      mode: mode ?? this.mode,
      palette: palette ?? this.palette,
    );
  }

  Map<String, dynamic> toJson() => {
        'mode': mode.name,
        'palette': palette.id,
      };

  static AppThemeSettings fromJson(Map<String, dynamic> json) {
    final modeName = json['mode'] as String?;
    final mode = switch (modeName) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    final palette = AppThemePalette.fromId(json['palette'] as String?);
    return AppThemeSettings(mode: mode, palette: palette);
  }
}

@immutable
class FinanceColors extends ThemeExtension<FinanceColors> {
  const FinanceColors({
    required this.income,
    required this.expense,
    required this.transfer,
    required this.incomeContainer,
    required this.expenseContainer,
    required this.transferContainer,
    required this.heroStart,
    required this.heroEnd,
    required this.subtleSurface,
    required this.hairline,
  });

  final Color income;
  final Color expense;
  final Color transfer;
  final Color incomeContainer;
  final Color expenseContainer;
  final Color transferContainer;
  final Color heroStart;
  final Color heroEnd;
  final Color subtleSurface;
  final Color hairline;

  factory FinanceColors.forPalette(
    AppThemePalette palette,
    Brightness brightness,
  ) {
    if (brightness == Brightness.dark) {
      return FinanceColors(
        income: const Color(0xFF4CC38A),
        expense: const Color(0xFFE5737B),
        transfer: const Color(0xFF6FA3E8),
        incomeContainer: const Color(0xFF15261F),
        expenseContainer: const Color(0xFF28191B),
        transferContainer: const Color(0xFF162130),
        heroStart: palette.darkHeroStart,
        heroEnd: palette.darkHeroEnd,
        subtleSurface: const Color(0xFF1E201E),
        hairline: const Color(0xFF2B2E2B),
      );
    }
    return FinanceColors(
      income: const Color(0xFF0E7C54),
      expense: const Color(0xFFBE2C34),
      transfer: const Color(0xFF2C5EA8),
      incomeContainer: const Color(0xFFEBF5F0),
      expenseContainer: const Color(0xFFFAEEEE),
      transferContainer: const Color(0xFFEDF2FA),
      heroStart: palette.lightHeroStart,
      heroEnd: palette.lightHeroEnd,
      subtleSurface: const Color(0xFFF1F1EC),
      hairline: const Color(0xFFE4E4DD),
    );
  }

  static final light =
      FinanceColors.forPalette(AppThemePalette.emerald, Brightness.light);
  static final dark =
      FinanceColors.forPalette(AppThemePalette.emerald, Brightness.dark);

  @override
  FinanceColors copyWith({
    Color? income,
    Color? expense,
    Color? transfer,
    Color? incomeContainer,
    Color? expenseContainer,
    Color? transferContainer,
    Color? heroStart,
    Color? heroEnd,
    Color? subtleSurface,
    Color? hairline,
  }) {
    return FinanceColors(
      income: income ?? this.income,
      expense: expense ?? this.expense,
      transfer: transfer ?? this.transfer,
      incomeContainer: incomeContainer ?? this.incomeContainer,
      expenseContainer: expenseContainer ?? this.expenseContainer,
      transferContainer: transferContainer ?? this.transferContainer,
      heroStart: heroStart ?? this.heroStart,
      heroEnd: heroEnd ?? this.heroEnd,
      subtleSurface: subtleSurface ?? this.subtleSurface,
      hairline: hairline ?? this.hairline,
    );
  }

  @override
  FinanceColors lerp(ThemeExtension<FinanceColors>? other, double t) {
    if (other is! FinanceColors) return this;
    return FinanceColors(
      income: Color.lerp(income, other.income, t)!,
      expense: Color.lerp(expense, other.expense, t)!,
      transfer: Color.lerp(transfer, other.transfer, t)!,
      incomeContainer: Color.lerp(incomeContainer, other.incomeContainer, t)!,
      expenseContainer:
          Color.lerp(expenseContainer, other.expenseContainer, t)!,
      transferContainer:
          Color.lerp(transferContainer, other.transferContainer, t)!,
      heroStart: Color.lerp(heroStart, other.heroStart, t)!,
      heroEnd: Color.lerp(heroEnd, other.heroEnd, t)!,
      subtleSurface: Color.lerp(subtleSurface, other.subtleSurface, t)!,
      hairline: Color.lerp(hairline, other.hairline, t)!,
    );
  }
}

class AppTheme {
  AppTheme._();

  static ThemeData light({AppThemePalette palette = AppThemePalette.emerald}) =>
      _build(palette: palette, brightness: Brightness.light);

  static ThemeData dark({AppThemePalette palette = AppThemePalette.emerald}) =>
      _build(palette: palette, brightness: Brightness.dark);

  static ThemeData _build({
    required AppThemePalette palette,
    required Brightness brightness,
  }) {
    final isDark = brightness == Brightness.dark;
    final scaffoldBg =
        isDark ? palette.darkBackground : palette.lightBackground;
    final cardSurface = isDark ? palette.darkSurface : const Color(0xFFFFFFFF);
    final hairline = isDark ? const Color(0xFF2B2E2B) : const Color(0xFFE4E4DD);
    final inkPrimary =
        isDark ? const Color(0xFFECEDE9) : const Color(0xFF181917);
    final inkSecondary =
        isDark ? const Color(0xFF9EA29B) : const Color(0xFF63665F);
    final inkMuted =
        isDark ? const Color(0xFF6F736C) : const Color(0xFF8C8F87);
    final accent = isDark ? palette.darkHeroStart : palette.seed;
    final onAccent = isDark ? const Color(0xFF0C1211) : Colors.white;
    final accentContainer = Color.alphaBlend(
      accent.withValues(alpha: isDark ? 0.16 : 0.10),
      cardSurface,
    );

    final baseScheme = ColorScheme.fromSeed(
      seedColor: palette.seed,
      brightness: brightness,
    );

    final scheme = baseScheme.copyWith(
      primary: accent,
      onPrimary: onAccent,
      primaryContainer: accentContainer,
      onPrimaryContainer: isDark ? accent : palette.seed,
      surface: cardSurface,
      onSurface: inkPrimary,
      onSurfaceVariant: inkSecondary,
      outline: inkMuted,
      outlineVariant: hairline,
      surfaceContainerLowest: scaffoldBg,
      surfaceContainerLow:
          isDark ? const Color(0xFF1E201E) : const Color(0xFFF6F6F2),
      surfaceContainer:
          isDark ? const Color(0xFF232623) : const Color(0xFFF0F0EA),
      surfaceContainerHigh:
          isDark ? const Color(0xFF292C29) : const Color(0xFFE9E9E2),
      surfaceContainerHighest:
          isDark ? const Color(0xFF313531) : const Color(0xFFE2E2DA),
      inverseSurface:
          isDark ? const Color(0xFFECEDE9) : const Color(0xFF1E201E),
      onInverseSurface:
          isDark ? const Color(0xFF181A18) : const Color(0xFFF6F6F3),
    );

    final borderSide = BorderSide(color: hairline, width: 1);
    final financeColors = FinanceColors.forPalette(palette, brightness);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: scaffoldBg,
      extensions: [financeColors],
      dividerTheme: DividerThemeData(
        color: hairline,
        thickness: 1,
        space: 1,
      ),
      textTheme: TextTheme(
        headlineLarge: TextStyle(
          color: inkPrimary,
          fontSize: 30,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.8,
          height: 1.15,
        ),
        headlineMedium: TextStyle(
          color: inkPrimary,
          fontSize: 24,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.5,
          height: 1.2,
        ),
        titleLarge: TextStyle(
          color: inkPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.3,
        ),
        titleMedium: TextStyle(
          color: inkPrimary,
          fontSize: 15,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.15,
        ),
        titleSmall: TextStyle(
          color: inkPrimary,
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
        bodyLarge: TextStyle(
          color: inkPrimary,
          fontSize: 14.5,
          fontWeight: FontWeight.w400,
        ),
        bodyMedium: TextStyle(
          color: inkPrimary,
          fontSize: 14,
          fontWeight: FontWeight.w400,
        ),
        bodySmall: TextStyle(
          color: inkSecondary,
          fontSize: 12.5,
          fontWeight: FontWeight.w400,
        ),
        labelLarge: TextStyle(
          color: inkSecondary,
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
        ),
        labelMedium: TextStyle(
          color: inkSecondary,
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
        labelSmall: TextStyle(
          color: inkMuted,
          fontSize: 11.5,
          fontWeight: FontWeight.w500,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scaffoldBg,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        toolbarHeight: 56,
        centerTitle: false,
        shape: Border(bottom: borderSide),
        titleTextStyle: TextStyle(
          color: inkPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.3,
        ),
        iconTheme: IconThemeData(color: inkSecondary, size: 20),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: cardSurface,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.lg),
          side: borderSide,
        ),
      ),
      dialogTheme: DialogThemeData(
        elevation: 0,
        backgroundColor: cardSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.modal),
          side: borderSide,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        elevation: 0,
        backgroundColor: cardSurface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: hairline,
        shape: const RoundedRectangleBorder(
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(AppRadii.modal)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: cardSurface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: accentContainer,
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
        ),
        elevation: 0,
        height: 64,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? accent : inkSecondary,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 20,
            color: selected ? accent : inkSecondary,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: cardSurface,
        indicatorColor: accentContainer,
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
        ),
        selectedIconTheme: IconThemeData(color: accent, size: 20),
        unselectedIconTheme: IconThemeData(color: inkSecondary, size: 20),
        selectedLabelTextStyle: TextStyle(
          fontWeight: FontWeight.w600,
          color: inkPrimary,
          fontSize: 13.5,
        ),
        unselectedLabelTextStyle: TextStyle(
          fontWeight: FontWeight.w500,
          color: inkSecondary,
          fontSize: 13.5,
        ),
      ),
      tabBarTheme: TabBarThemeData(
        dividerColor: hairline,
        labelColor: inkPrimary,
        unselectedLabelColor: inkSecondary,
        indicatorSize: TabBarIndicatorSize.label,
        indicator: UnderlineTabIndicator(
          borderSide: BorderSide(color: accent, width: 2),
        ),
        labelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
        unselectedLabelStyle:
            const TextStyle(fontWeight: FontWeight.w500, fontSize: 13.5),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: cardSurface,
        isDense: true,
        hintStyle: TextStyle(color: inkMuted, fontSize: 13.5),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          borderSide: borderSide,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          borderSide: borderSide,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          borderSide: BorderSide(color: accent, width: 1.4),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.md),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          side: borderSide,
          foregroundColor: inkPrimary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.md),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13.5),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.sm),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
        disabledElevation: 0,
        backgroundColor: accent,
        foregroundColor: onAccent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.lg),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: cardSurface,
        selectedColor: accentContainer,
        elevation: 0,
        pressElevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.sm),
        ),
        side: borderSide,
        labelStyle: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
          color: inkPrimary,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          elevation: const WidgetStatePropertyAll(0),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadii.sm),
            ),
          ),
          side: WidgetStatePropertyAll(borderSide),
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) return accentContainer;
            return cardSurface;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return isDark ? accent : palette.seed;
            }
            return inkSecondary;
          }),
          textStyle: const WidgetStatePropertyAll(
            TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        elevation: 2,
        color: cardSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          side: borderSide,
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: inkSecondary,
        titleTextStyle: TextStyle(
          color: inkPrimary,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
        subtitleTextStyle: TextStyle(
          color: inkSecondary,
          fontSize: 12.5,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: TextStyle(
          color: scheme.onInverseSurface,
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
        ),
      ),
    );
  }
}

extension FinanceColorsContext on BuildContext {
  FinanceColors get financeColors =>
      Theme.of(this).extension<FinanceColors>() ?? FinanceColors.light;
}
