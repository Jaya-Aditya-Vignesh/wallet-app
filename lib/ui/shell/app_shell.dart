import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants.dart';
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
      icon: Icons.dashboard_outlined,
      selectedIcon: Icons.dashboard,
    ),
    (
      label: 'Analytics',
      icon: Icons.bar_chart_outlined,
      selectedIcon: Icons.bar_chart,
    ),
    (
      label: 'Accounts',
      icon: Icons.account_balance_wallet_outlined,
      selectedIcon: Icons.account_balance_wallet,
    ),
    (
      label: 'Settings',
      icon: Icons.settings_outlined,
      selectedIcon: Icons.settings,
    ),
  ];

  void _openAddTransaction() {
    showTransactionFormModal(context, ref);
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isDesktop = width >= AppConstants.desktopBreakpoint;
    final syncState = ref.watch(syncControllerProvider);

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
              onDestinationSelected: (idx) => setState(() => _selectedIndex = idx),
              extended: width >= 1120,
              minWidth: 76,
              minExtendedWidth: 210,
              backgroundColor: Theme.of(context).colorScheme.surface,
              leading: Padding(
                padding: const EdgeInsets.fromLTRB(12, 16, 12, 20),
                child: Column(
                  crossAxisAlignment: width >= 1120
                      ? CrossAxisAlignment.start
                      : CrossAxisAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.asset(
                            'assets/images/app_logo.png',
                            width: 38,
                            height: 38,
                            fit: BoxFit.cover,
                          ),
                        ),
                        if (width >= 1120) ...[
                          const SizedBox(width: 10),
                          const Text(
                            AppConstants.appName,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.3,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 18),
                    width >= 1120
                        ? FilledButton.icon(
                            onPressed: _openAddTransaction,
                            icon: const Icon(Icons.add),
                            label: const Text('Add Record'),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(180, 44),
                            ),
                          )
                        : FloatingActionButton.small(
                            heroTag: 'desktop-add-fab',
                            onPressed: _openAddTransaction,
                            tooltip: 'Add Record',
                            child: const Icon(Icons.add),
                          ),
                  ],
                ),
              ),
              trailing: Expanded(
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (width >= 1120)
                          SizedBox(
                            width: 180,
                            child: OutlinedButton.icon(
                              onPressed: () => showThemePickerSheet(context),
                              icon: const Icon(Icons.palette_outlined, size: 18),
                              label: const Text('Themes'),
                            ),
                          )
                        else
                          IconButton(
                            onPressed: () => showThemePickerSheet(context),
                            tooltip: 'Themes & Appearance',
                            icon: const Icon(Icons.palette_outlined),
                          ),
                        const SizedBox(height: 8),
                        _RailSyncIndicator(
                          extended: width >= 1120,
                          syncState: syncState,
                          onSync: () {
                            if (syncState.auth.isSignedIn) {
                              ref.read(syncControllerProvider.notifier).syncNow();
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
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add Record'),
            )
          : null,
      bottomNavigationBar: NavigationBar(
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
    final color = syncState.lastError != null
        ? Theme.of(context).colorScheme.error
        : syncState.auth.isSignedIn
            ? Theme.of(context).colorScheme.primary
            : Theme.of(context).colorScheme.outline;

    final busy = syncState.isSyncing || syncState.isAuthenticating;
    final label = syncState.isAuthenticating
        ? 'Signing in...'
        : syncState.isSyncing
            ? 'Syncing...'
            : syncState.auth.isSignedIn
                ? 'Sync Now'
                : 'Drive Off';

    if (!extended) {
      return IconButton(
        onPressed: busy ? null : onSync,
        tooltip: label,
        icon: busy
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(
                syncState.auth.isSignedIn ? Icons.sync : Icons.cloud_off_outlined,
                color: color,
              ),
      );
    }

    return OutlinedButton.icon(
      onPressed: busy ? null : onSync,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(180, 40),
      ),
      icon: busy
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(
              syncState.auth.isSignedIn ? Icons.sync : Icons.cloud_off_outlined,
              size: 18,
              color: color,
            ),
      label: Text(label),
    );
  }
}
