import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../providers/app_providers.dart';

Future<void> showThemePickerSheet(BuildContext context) async {
  final isWide = MediaQuery.sizeOf(context).width >= 680;
  if (isWide) {
    await showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        insetPadding: const EdgeInsets.all(AppSpacing.xxl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: const Padding(
            padding: EdgeInsets.all(AppSpacing.xl),
            child: _ThemePickerBody(isDialog: true),
          ),
        ),
      ),
    );
  } else {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.xl,
          AppSpacing.xs,
          AppSpacing.xl,
          AppSpacing.xxl,
        ),
        child: _ThemePickerBody(isDialog: false),
      ),
    );
  }
}

class _ThemePickerBody extends ConsumerWidget {
  const _ThemePickerBody({required this.isDialog});

  final bool isDialog;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(themeSettingsProvider);
    final controller = ref.read(themeSettingsProvider.notifier);

    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'Appearance',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const Spacer(),
              if (isDialog)
                IconButton(
                  tooltip: 'Close',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_outlined, size: 18),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          ThemeAppearanceControls(
            settings: settings,
            onModeChanged: controller.setMode,
            onPaletteChanged: controller.setPalette,
          ),
        ],
      ),
    );
  }
}

/// Reusable controls rendered inside both the Theme Picker modal and Settings card.
class ThemeAppearanceControls extends StatelessWidget {
  const ThemeAppearanceControls({
    super.key,
    required this.settings,
    required this.onModeChanged,
    required this.onPaletteChanged,
  });

  final AppThemeSettings settings;
  final ValueChanged<ThemeMode> onModeChanged;
  final ValueChanged<AppThemePalette> onPaletteChanged;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Mode',
          style: Theme.of(context).textTheme.labelLarge,
        ),
        const SizedBox(height: AppSpacing.sm),
        SegmentedButton<ThemeMode>(
          segments: const [
            ButtonSegment(
              value: ThemeMode.system,
              label: Text('System'),
            ),
            ButtonSegment(
              value: ThemeMode.light,
              label: Text('Light'),
            ),
            ButtonSegment(
              value: ThemeMode.dark,
              label: Text('Dark'),
            ),
          ],
          showSelectedIcon: false,
          selected: {settings.mode},
          onSelectionChanged: (s) => onModeChanged(s.first),
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(
          'Accent',
          style: Theme.of(context).textTheme.labelLarge,
        ),
        const SizedBox(height: AppSpacing.sm),
        LayoutBuilder(
          builder: (context, constraints) {
            final crossAxisCount = constraints.maxWidth >= 420 ? 3 : 2;
            const spacing = AppSpacing.sm;
            final cardWidth =
                (constraints.maxWidth - spacing * (crossAxisCount - 1)) /
                    crossAxisCount;

            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: [
                for (final palette in AppThemePalette.values)
                  SizedBox(
                    width: cardWidth,
                    child: _PaletteTile(
                      palette: palette,
                      isDark: isDark,
                      selected: settings.palette == palette,
                      onTap: () => onPaletteChanged(palette),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _PaletteTile extends StatelessWidget {
  const _PaletteTile({
    required this.palette,
    required this.isDark,
    required this.selected,
    required this.onTap,
  });

  final AppThemePalette palette;
  final bool isDark;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final swatch = isDark ? palette.darkHeroStart : palette.seed;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      decoration: BoxDecoration(
        color: selected
            ? Color.alphaBlend(
                swatch.withValues(alpha: isDark ? 0.16 : 0.08),
                scheme.surface,
              )
            : scheme.surface,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(
          color: selected ? swatch : scheme.outlineVariant,
          width: 1,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadii.md),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm + 2,
            ),
            child: Row(
              children: [
                Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    color: swatch,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    palette.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurface,
                          fontWeight:
                              selected ? FontWeight.w600 : FontWeight.w500,
                        ),
                  ),
                ),
                if (selected)
                  Icon(Icons.check_outlined, size: 14, color: swatch),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
