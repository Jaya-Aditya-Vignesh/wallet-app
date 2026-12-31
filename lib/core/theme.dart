import 'package:flutter/material.dart';

/// Curated, high-contrast color palettes designed for personal finance apps.
enum AppThemePalette {
  emerald(
    id: 'emerald',
    label: 'Emerald',
    description: 'Fresh teal & mint',
    seed: Color(0xFF0F766E),
    lightHeroStart: Color(0xFF0F766E),
    lightHeroEnd: Color(0xFF0D9488),
    darkHeroStart: Color(0xFF115E59),
    darkHeroEnd: Color(0xFF0F766E),
    lightBackground: Color(0xFFF3F6F6),
    darkBackground: Color(0xFF0E1514),
    darkSurface: Color(0xFF16201F),
  ),
  ocean(
    id: 'ocean',
    label: 'Ocean',
    description: 'Calm cobalt & sky',
    seed: Color(0xFF1D4ED8),
    lightHeroStart: Color(0xFF1E40AF),
    lightHeroEnd: Color(0xFF2563EB),
    darkHeroStart: Color(0xFF1E3A8A),
    darkHeroEnd: Color(0xFF1D4ED8),
    lightBackground: Color(0xFFF3F6FB),
    darkBackground: Color(0xFF0D1320),
    darkSurface: Color(0xFF151E30),
  ),
  indigo(
    id: 'indigo',
    label: 'Indigo',
    description: 'Modern royal violet',
    seed: Color(0xFF4F46E5),
    lightHeroStart: Color(0xFF4338CA),
    lightHeroEnd: Color(0xFF6366F1),
    darkHeroStart: Color(0xFF3730A3),
    darkHeroEnd: Color(0xFF4F46E5),
    lightBackground: Color(0xFFF4F4FA),
    darkBackground: Color(0xFF101020),
    darkSurface: Color(0xFF191930),
  ),
  sunset(
    id: 'sunset',
    label: 'Sunset',
    description: 'Warm amber & coral',
    seed: Color(0xFFC2410C),
    lightHeroStart: Color(0xFF9A3412),
    lightHeroEnd: Color(0xFFEA580C),
    darkHeroStart: Color(0xFF7C2D12),
    darkHeroEnd: Color(0xFFC2410C),
    lightBackground: Color(0xFFFAF6F3),
    darkBackground: Color(0xFF19120E),
    darkSurface: Color(0xFF251B16),
  ),
  rose(
    id: 'rose',
    label: 'Rose',
    description: 'Refined berry & blush',
    seed: Color(0xFFBE185D),
    lightHeroStart: Color(0xFF9D174D),
    lightHeroEnd: Color(0xFFDB2777),
    darkHeroStart: Color(0xFF831843),
    darkHeroEnd: Color(0xFFBE185D),
    lightBackground: Color(0xFFFAF4F6),
    darkBackground: Color(0xFF191016),
    darkSurface: Color(0xFF251821),
  ),
  forest(
    id: 'forest',
    label: 'Forest',
    description: 'Grounded sage & pine',
    seed: Color(0xFF15803D),
    lightHeroStart: Color(0xFF166534),
    lightHeroEnd: Color(0xFF16A34A),
    darkHeroStart: Color(0xFF14532D),
    darkHeroEnd: Color(0xFF15803D),
    lightBackground: Color(0xFFF3F7F4),
    darkBackground: Color(0xFF0E1610),
    darkSurface: Color(0xFF162219),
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

  factory FinanceColors.forPalette(
    AppThemePalette palette,
    Brightness brightness,
  ) {
    if (brightness == Brightness.dark) {
      return FinanceColors(
        income: const Color(0xFF34D399),
        expense: const Color(0xFFFB7185),
        transfer: const Color(0xFF60A5FA),
        incomeContainer: const Color(0xFF0E3328),
        expenseContainer: const Color(0xFF3A1822),
        transferContainer: const Color(0xFF152946),
        heroStart: palette.darkHeroStart,
        heroEnd: palette.darkHeroEnd,
        subtleSurface: palette.darkSurface,
      );
    }
    return FinanceColors(
      income: const Color(0xFF059669),
      expense: const Color(0xFFDC2626),
      transfer: const Color(0xFF2563EB),
      incomeContainer: const Color(0xFFE6F7F1),
      expenseContainer: const Color(0xFFFEECEC),
      transferContainer: const Color(0xFFEBF2FE),
      heroStart: palette.lightHeroStart,
      heroEnd: palette.lightHeroEnd,
      subtleSurface: const Color(0xFFF8FAFC),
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
    final baseScheme = ColorScheme.fromSeed(
      seedColor: palette.seed,
      brightness: brightness,
    );
    final scaffoldBg =
        isDark ? palette.darkBackground : palette.lightBackground;
    final cardSurface = isDark ? palette.darkSurface : Colors.white;
    final fieldFill = isDark
        ? Color.alphaBlend(Colors.white.withValues(alpha: 0.04), cardSurface)
        : const Color(0xFFF7F9FA);

    final scheme = isDark
        ? baseScheme.copyWith(
            surface: cardSurface,
            surfaceContainerLowest: palette.darkBackground,
            surfaceContainerLow:
                Color.alphaBlend(Colors.white.withValues(alpha: 0.03), cardSurface),
            surfaceContainer:
                Color.alphaBlend(Colors.white.withValues(alpha: 0.05), cardSurface),
            surfaceContainerHigh:
                Color.alphaBlend(Colors.white.withValues(alpha: 0.08), cardSurface),
            surfaceContainerHighest:
                Color.alphaBlend(Colors.white.withValues(alpha: 0.12), cardSurface),
          )
        : baseScheme.copyWith(
            surface: Colors.white,
            surfaceContainerLow: const Color(0xFFF7F9FA),
            surfaceContainer: const Color(0xFFF1F4F6),
          );

    final borderSide = BorderSide(
      color: scheme.outlineVariant.withValues(alpha: isDark ? 0.32 : 0.45),
    );
    final financeColors = FinanceColors.forPalette(palette, brightness);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: scaffoldBg,
      extensions: [financeColors],
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant.withValues(alpha: isDark ? 0.28 : 0.4),
        thickness: 1,
        space: 1,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scaffoldBg,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: scheme.onSurface,
          fontSize: 22,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.4,
        ),
        iconTheme: IconThemeData(color: scheme.onSurface),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: cardSurface,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: borderSide,
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: cardSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: borderSide,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: cardSurface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: cardSurface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: scheme.primaryContainer,
        elevation: 0,
        height: 68,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? scheme.primary : scheme.onSurfaceVariant,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: cardSurface,
        indicatorColor: scheme.primaryContainer,
        selectedIconTheme: IconThemeData(color: scheme.onPrimaryContainer),
        unselectedIconTheme: IconThemeData(color: scheme.onSurfaceVariant),
        selectedLabelTextStyle: TextStyle(
          fontWeight: FontWeight.w700,
          color: scheme.primary,
          fontSize: 13.5,
        ),
        unselectedLabelTextStyle: TextStyle(
          fontWeight: FontWeight.w500,
          color: scheme.onSurfaceVariant,
          fontSize: 13.5,
        ),
      ),
      tabBarTheme: TabBarThemeData(
        dividerColor: scheme.outlineVariant.withValues(alpha: 0.35),
        labelColor: scheme.primary,
        unselectedLabelColor: scheme.onSurfaceVariant,
        indicatorSize: TabBarIndicatorSize.label,
        labelStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: fieldFill,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: borderSide,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: isDark ? 0.35 : 0.55),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.primary, width: 1.6),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          side: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: isDark ? 0.5 : 0.8),
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        elevation: 2,
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        side: BorderSide(
          color: scheme.outlineVariant.withValues(alpha: isDark ? 0.38 : 0.55),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          side: WidgetStatePropertyAll(
            BorderSide(
              color: scheme.outlineVariant.withValues(alpha: isDark ? 0.4 : 0.65),
            ),
          ),
          textStyle: const WidgetStatePropertyAll(
            TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}

extension FinanceColorsContext on BuildContext {
  FinanceColors get financeColors =>
      Theme.of(this).extension<FinanceColors>() ?? FinanceColors.light;
}
