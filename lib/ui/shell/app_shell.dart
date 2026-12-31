import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants.dart';
import '../../core/theme.dart';
import '../../providers/app_providers.dart';
import '../accounts_categories/accounts_categories_screen.dart';
import '../analytics/analytics_screen.dart';
import '../dashboard/dashboard_screen.dart';
import '../settings_import/settings_import_screen.dart';
import '../transactions/transaction_form_dialog.dart';
import '../widgets/theme_picker_sheet.dart';

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  int _selectedIndex = 0;

  static const _destinations = [
    (
      label: 'Dashboard',
      icon: Icons.home_outlined,
      selectedIcon: Icons.home_outlined,
    ),
    (
      label: 'Analytics',
      icon: Icons.bar_chart_outlined,
      selectedIcon: Icons.bar_chart_outlined,
    ),
    (
      label: 'Accounts',
      icon: Icons.account_balance_wallet_outlined,
      selectedIcon: Icons.account_balance_wallet_outlined,
    ),
    (
      label: 'Settings',
      icon: Icons.settings_outlined,
      selectedIcon: Icons.settings_outlined,
    ),
  ];

  void _openAddTransaction() {
    showTransactionFormModal(context, ref);
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isDesktop = width >= AppConstants.desktopBreakpoint;
    final isExtended = width >= 1120;
    final syncState = ref.watch(syncControllerProvider);
    final scheme = Theme.of(context).colorScheme;

    final pages = [
      DashboardScreen(
        onAddTransaction: _openAddTransaction,
        onOpenSettings: () => setState(() => _selectedIndex = 3),
      ),
      const AnalyticsScreen(),
      const AccountsCategoriesScreen(),
      const SettingsImportScreen(),
    ];

    if (isDesktop) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: _selectedIndex,
              onDestinationSelected: (idx) =>
                  setState(() => _selectedIndex = idx),
              extended: isExtended,
              minWidth: 72,
              minExtendedWidth: 260,
              backgroundColor: scheme.surface,
              leading: Padding(
                padding: EdgeInsets.fromLTRB(
                  isExtended ? AppSpacing.lg : AppSpacing.sm,
                  AppSpacing.lg,
                  isExtended ? AppSpacing.lg : AppSpacing.sm,
                  AppSpacing.lg,
                ),
                child: SizedBox(
                  width: isExtended ? 228 : 48,
                  child: Column(
                    crossAxisAlignment: isExtended
                        ? CrossAxisAlignment.stretch
                        : CrossAxisAlignment.center,
                    children: [
                      if (syncState.auth.isSignedIn) ...[
                        _RailAccountInfo(
                          extended: isExtended,
                          displayName: syncState.auth.displayName,
                          email: syncState.auth.email,
                          onTap: () => setState(() => _selectedIndex = 3),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                      ],
                      isExtended
                          ? FilledButton.icon(
                              onPressed: _openAddTransaction,
                              icon: const Icon(Icons.add_outlined, size: 18),
                              label: const Text('Add Record'),
                            )
                          : IconButton.filled(
                              onPressed: _openAddTransaction,
                              tooltip: 'Add Record',
                              style: IconButton.styleFrom(
                                shape: RoundedRectangleBorder(
                                  borderRadius:
                                      BorderRadius.circular(AppRadii.md),
                                ),
                              ),
                              icon: const Icon(Icons.add_outlined, size: 20),
                            ),
                    ],
                  ),
                ),
              ),
              trailing: Expanded(
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      isExtended ? AppSpacing.lg : AppSpacing.sm,
                      AppSpacing.sm,
                      isExtended ? AppSpacing.lg : AppSpacing.sm,
                      AppSpacing.lg,
                    ),
                    child: SizedBox(
                      width: isExtended ? 228 : 48,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: isExtended
                            ? CrossAxisAlignment.stretch
                            : CrossAxisAlignment.center,
                        children: [
                          if (isExtended)
                            Divider(
                              color: scheme.outlineVariant,
                              height: AppSpacing.xl,
                            ),
                          if (isExtended)
                            OutlinedButton.icon(
                              onPressed: () => showThemePickerSheet(context),
                              icon: const Icon(
                                Icons.palette_outlined,
                                size: 17,
                              ),
                              label: const Text('Theme'),
                            )
                          else
                            IconButton(
                              onPressed: () => showThemePickerSheet(context),
                              tooltip: 'Theme',
                              icon:
                                  const Icon(Icons.palette_outlined, size: 20),
                            ),
                          const SizedBox(height: AppSpacing.sm),
                          _RailSyncIndicator(
                            extended: isExtended,
                            syncState: syncState,
                            onSync: () {
                              if (syncState.auth.isSignedIn) {
                                ref
                                    .read(syncControllerProvider.notifier)
                                    .syncNow();
                              } else {
                                setState(() => _selectedIndex = 3);
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              destinations: [
                for (final d in _destinations)
                  NavigationRailDestination(
                    icon: Icon(d.icon),
                    selectedIcon: Icon(d.selectedIcon),
                    label: Text(d.label),
                  ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(
              child: IndexedStack(
                index: _selectedIndex,
                children: pages,
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: pages,
      ),
      floatingActionButton: _selectedIndex == 0 || _selectedIndex == 1
          ? FloatingActionButton.extended(
              heroTag: 'mobile-add-fab',
              onPressed: _openAddTransaction,
              icon: const Icon(Icons.add_outlined, size: 20),
              label: const Text(
                'Add Record',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
              ),
            )
          : null,
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: scheme.outlineVariant, width: 1),
          ),
        ),
        child: NavigationBar(
          selectedIndex: _selectedIndex,
          onDestinationSelected: (idx) => setState(() => _selectedIndex = idx),
          destinations: [
            for (final d in _destinations)
              NavigationDestination(
                icon: Icon(d.icon),
                selectedIcon: Icon(d.selectedIcon),
                label: d.label,
              ),
          ],
        ),
      ),
    );
  }
}

class _RailAccountInfo extends StatelessWidget {
  const _RailAccountInfo({
    required this.extended,
    required this.displayName,
    required this.email,
    required this.onTap,
  });

  final bool extended;
  final String? displayName;
  final String? email;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasName = displayName != null && displayName!.trim().isNotEmpty;
    final hasEmail = email != null && email!.trim().isNotEmpty;
    final primaryText = hasName
        ? displayName!.trim()
        : (hasEmail ? email!.trim() : 'Google Drive');
    final secondaryText =
        hasEmail && hasName && displayName!.trim() != email!.trim()
            ? email!.trim()
            : null;
    final tooltip = secondaryText != null
        ? '$primaryText\n$secondaryText'
        : primaryText;

    if (!extended) {
      return IconButton(
        onPressed: onTap,
        tooltip: tooltip,
        icon: const Icon(Icons.account_circle_outlined, size: 20),
      );
    }

    return InkWell(
      borderRadius: BorderRadius.circular(AppRadii.sm),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          vertical: AppSpacing.xs,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(
                Icons.account_circle_outlined,
                size: 18,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    primaryText,
                    maxLines: 2,
                    softWrap: true,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: scheme.onSurface,
                          height: 1.25,
                        ),
                  ),
                  if (secondaryText != null) ...[
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      secondaryText,
                      maxLines: 2,
                      softWrap: true,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            fontSize: 11,
                            height: 1.25,
                          ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RailSyncIndicator extends StatelessWidget {
  const _RailSyncIndicator({
    required this.extended,
    required this.syncState,
    required this.onSync,
  });

  final bool extended;
  final SyncUiState syncState;
  final VoidCallback onSync;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final finance = context.financeColors;
    final isError = syncState.lastError != null;
    final busy = syncState.isSyncing || syncState.isAuthenticating;

    final dotColor = isError
        ? scheme.error
        : syncState.auth.isSignedIn
            ? finance.income
            : scheme.outline;

    final label = syncState.isAuthenticating
        ? 'Signing in'
        : syncState.isSyncing
            ? 'Syncing'
            : isError
                ? 'Retry sync'
                : syncState.auth.isSignedIn
                    ? 'Sync now'
                    : 'Drive off';

    if (!extended) {
      return IconButton(
        onPressed: busy ? null : onSync,
        tooltip: label,
        icon: busy
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 1.8),
              )
            : Icon(
                syncState.auth.isSignedIn
                    ? Icons.sync_outlined
                    : Icons.cloud_off_outlined,
                size: 20,
                color: dotColor,
              ),
      );
    }

    return SizedBox(
      width: 228,
      child: OutlinedButton(
        onPressed: busy ? null : onSync,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (busy)
              const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 1.8),
              )
            else
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                ),
              ),
            const SizedBox(width: AppSpacing.sm),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
