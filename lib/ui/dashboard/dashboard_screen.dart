import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/constants.dart';
import '../../core/currency_formatter.dart';
import '../../core/theme.dart';
import '../../data/db/transaction_dao.dart';
import '../../data/models/account.dart';
import '../../data/models/category.dart';
import '../../data/models/transaction_record.dart';
import '../../providers/app_providers.dart';
import '../transactions/category_picker_sheet.dart';
import '../transactions/transaction_form_dialog.dart';
import '../widgets/theme_picker_sheet.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({
    super.key,
    required this.onAddTransaction,
    required this.onOpenSettings,
  });

  final VoidCallback onAddTransaction;
  final VoidCallback onOpenSettings;

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _pickDateRange() async {
    final current = ref.read(transactionFilterProvider);
    final initialRange =
        current.startDateMs != null && current.endDateMs != null
            ? DateTimeRange(
                start: DateTime.fromMillisecondsSinceEpoch(
                  current.startDateMs!,
                  isUtc: true,
                ).toLocal(),
                end: DateTime.fromMillisecondsSinceEpoch(
                  current.endDateMs!,
                  isUtc: true,
                ).toLocal(),
              )
            : null;
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      initialDateRange: initialRange,
    );
    if (picked == null) return;
    final startMs = DateTime(
      picked.start.year,
      picked.start.month,
      picked.start.day,
    ).toUtc().millisecondsSinceEpoch;
    final endMs = DateTime(
      picked.end.year,
      picked.end.month,
      picked.end.day,
      23,
      59,
      59,
      999,
    ).toUtc().millisecondsSinceEpoch;

    ref.read(transactionFilterProvider.notifier).state = current.copyWith(
      startDateMs: startMs,
      endDateMs: endMs,
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= 980;
    final netWorthAsync = ref.watch(totalNetWorthProvider);
    final accountsAsync = ref.watch(accountsWithBalancesProvider);
    final categoriesAsync = ref.watch(categoriesProvider);
    final monthSummaryAsync = ref.watch(currentMonthSummaryProvider);
    final transactionsAsync = ref.watch(filteredTransactionsProvider);
    final filter = ref.watch(transactionFilterProvider);
    final labelsAsync = ref.watch(allLabelsProvider);
    final syncState = ref.watch(syncControllerProvider);

    final accountsById = <String, Account>{
      for (final a in accountsAsync.valueOrNull ?? const <AccountWithBalance>[])
        a.account.id: a.account,
    };
    final categoriesById = <String, Category>{
      for (final c in categoriesAsync.valueOrNull ?? const <Category>[]) c.id: c,
    };

    return Scaffold(
      appBar: AppBar(
        title: const Text('Dashboard'),
        actions: [
          IconButton(
            tooltip: 'Change theme',
            onPressed: () => showThemePickerSheet(context),
            icon: const Icon(Icons.palette_outlined),
          ),
          IconButton(
            tooltip: Theme.of(context).brightness == Brightness.dark
                ? 'Switch to light mode'
                : 'Switch to dark mode',
            onPressed: () => ref
                .read(themeSettingsProvider.notifier)
                .toggleDarkLight(Theme.of(context).brightness),
            icon: Icon(
              Theme.of(context).brightness == Brightness.dark
                  ? Icons.light_mode_outlined
                  : Icons.dark_mode_outlined,
            ),
          ),
          const SizedBox(width: 4),
          _SyncStatusChip(
            syncState: syncState,
            onPressed: () {
              if (syncState.auth.isSignedIn) {
                ref.read(syncControllerProvider.notifier).syncNow();
              } else {
                widget.onOpenSettings();
              }
            },
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          bumpDataRevision(ref);
          if (syncState.auth.isSignedIn) {
            await ref.read(syncControllerProvider.notifier).syncNow();
          }
        },
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                isWide ? 24 : 16,
                8,
                isWide ? 24 : 16,
                16,
              ),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _NetWorthHeroCard(
                      netWorth: netWorthAsync.valueOrNull ?? 0.0,
                      monthIncome: monthSummaryAsync.valueOrNull?.income ?? 0.0,
                      monthExpense: monthSummaryAsync.valueOrNull?.expense ?? 0.0,
                      accountCount: accountsAsync.valueOrNull?.length ?? 0,
                      onAddRecord: widget.onAddTransaction,
                    ),
                    const SizedBox(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Accounts',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                        if (filter.accountId != null)
                          TextButton(
                            onPressed: () {
                              ref.read(transactionFilterProvider.notifier).state =
                                  filter.copyWith(clearAccountId: true);
                            },
                            child: const Text('Show All'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    accountsAsync.when(
                      loading: () => const SizedBox(
                        height: 104,
                        child: Center(child: CircularProgressIndicator()),
                      ),
                      error: (e, _) => Text('Failed to load accounts: $e'),
                      data: (items) {
                        if (items.isEmpty) {
                          return _EmptyAccountsHint(
                            onAdd: widget.onAddTransaction,
                          );
                        }
                        if (isWide) {
                          return Wrap(
                            spacing: 12,
                            runSpacing: 12,
                            children: [
                              for (final item in items)
                                SizedBox(
                                  width: 220,
                                  child: _AccountCard(
                                    item: item,
                                    selected: filter.accountId == item.account.id,
                                    onTap: () {
                                      final current =
                                          ref.read(transactionFilterProvider);
                                      ref
                                          .read(transactionFilterProvider.notifier)
                                          .state = current.accountId ==
                                              item.account.id
                                          ? current.copyWith(clearAccountId: true)
                                          : current.copyWith(
                                              accountId: item.account.id,
                                            );
                                    },
                                  ),
                                ),
                            ],
                          );
                        }
                        return SizedBox(
                          height: 106,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: items.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(width: 10),
                            itemBuilder: (_, idx) {
                              final item = items[idx];
                              return SizedBox(
                                width: 176,
                                child: _AccountCard(
                                  item: item,
                                  selected: filter.accountId == item.account.id,
                                  onTap: () {
                                    final current =
                                        ref.read(transactionFilterProvider);
                                    ref
                                        .read(transactionFilterProvider.notifier)
                                        .state = current.accountId ==
                                            item.account.id
                                        ? current.copyWith(clearAccountId: true)
                                        : current.copyWith(
                                            accountId: item.account.id,
                                          );
                                  },
                                ),
                              );
                            },
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 24),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Transactions',
                          style:
                              Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                        ),
                        if (transactionsAsync.valueOrNull != null)
                          Text(
                            '${transactionsAsync.valueOrNull!.length} ${transactionsAsync.valueOrNull!.length == 1 ? 'record' : 'records'}',
                            style:
                                Theme.of(context).textTheme.labelMedium?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                                    ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _FilterBar(
                      searchController: _searchController,
                      filter: filter,
                      accounts: accountsAsync.valueOrNull
                              ?.map((e) => e.account)
                              .toList() ??
                          const [],
                      categories: categoriesAsync.valueOrNull ?? const [],
                      labels: labelsAsync.valueOrNull ?? const [],
                      onSearchChanged: (value) {
                        ref.read(transactionFilterProvider.notifier).state =
                            ref.read(transactionFilterProvider).copyWith(
                                  search: value,
                                );
                      },
                      onPickDateRange: _pickDateRange,
                      onFilterChanged: (updated) {
                        ref.read(transactionFilterProvider.notifier).state =
                            updated;
                      },
                      onClearAll: () {
                        _searchController.clear();
                        ref.read(transactionFilterProvider.notifier).state =
                            const TransactionFilter();
                      },
                    ),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ),
            transactionsAsync.when(
              loading: () => const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(40),
                  child: Center(child: CircularProgressIndicator()),
                ),
              ),
              error: (e, _) => SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('Failed to load transactions: $e'),
                ),
              ),
              data: (records) {
                if (records.isEmpty) {
                  return SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 48,
                      ),
                      child: Column(
                        children: [
                          Icon(
                            Icons.receipt_long_outlined,
                            size: 52,
                            color: Theme.of(context).colorScheme.outline,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            filter.hasActiveFilters
                                ? 'No transactions match your filters'
                                : 'No transactions yet',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            filter.hasActiveFilters
                                ? 'Try clearing filters or broadening your date range.'
                                : 'Add a record manually or import a Wallet CSV/XLSX in Settings.',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                          ),
                          const SizedBox(height: 16),
                          if (filter.hasActiveFilters)
                            OutlinedButton.icon(
                              onPressed: () {
                                _searchController.clear();
                                ref
                                    .read(transactionFilterProvider.notifier)
                                    .state = const TransactionFilter();
                              },
                              icon: const Icon(Icons.clear_all_rounded),
                              label: const Text('Clear Filters'),
                            )
                          else
                            FilledButton.icon(
                              onPressed: widget.onAddTransaction,
                              icon: const Icon(Icons.add_rounded),
                              label: const Text('Add First Record'),
                            ),
                        ],
                      ),
                    ),
                  );
                }

                final grouped = _groupByDate(records);
                return SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    isWide ? 24 : 16,
                    0,
                    isWide ? 24 : 16,
                    96,
                  ),
                  sliver: SliverList.builder(
                    itemCount: grouped.length,
                    itemBuilder: (context, idx) {
                      final entry = grouped[idx];
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  entry.label,
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelLarge
                                      ?.copyWith(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                        fontWeight: FontWeight.w600,
                                      ),
                                ),
                                if (entry.netNonTransfer != 0)
                                  Text(
                                    CurrencyFormatter.format(
                                      entry.netNonTransfer,
                                      showSign: true,
                                    ),
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium
                                        ?.copyWith(
                                          color: entry.netNonTransfer >= 0
                                              ? context.financeColors.income
                                              : context.financeColors.expense,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                  ),
                              ],
                            ),
                          ),
                          Card(
                            margin: EdgeInsets.zero,
                            child: Column(
                              children: [
                                for (var i = 0; i < entry.items.length; i++) ...[
                                  _TransactionTile(
                                    record: entry.items[i],
                                    account: accountsById[entry.items[i].accountId],
                                    category: entry.items[i].categoryId != null
                                        ? categoriesById[
                                            entry.items[i].categoryId]
                                        : null,
                                    categoriesById: categoriesById,
                                    onTap: () => showTransactionFormModal(
                                      context,
                                      ref,
                                      existing: entry.items[i],
                                    ),
                                  ),
                                  if (i < entry.items.length - 1)
                                    const Divider(height: 1, indent: 68),
                                ],
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  List<_DateGroup> _groupByDate(List<TransactionRecord> records) {
    final now = DateTime.now();
    final todayKey = DateFormat('yyyy-MM-dd').format(now);
    final yesterdayKey = DateFormat('yyyy-MM-dd').format(
      now.subtract(const Duration(days: 1)),
    );

    final groups = <String, List<TransactionRecord>>{};
    for (final r in records) {
      final key = DateFormat('yyyy-MM-dd').format(r.dateTimeLocal);
      groups.putIfAbsent(key, () => []).add(r);
    }

    return groups.entries.map((e) {
      String label;
      if (e.key == todayKey) {
        label = 'Today';
      } else if (e.key == yesterdayKey) {
        label = 'Yesterday';
      } else {
        final dt = DateTime.parse(e.key);
        label = DateFormat('EEE, d MMM yyyy').format(dt);
      }
      final net = e.value.where((t) => !t.isTransfer).fold<double>(
            0.0,
            (sum, t) => sum + t.signedAmount,
          );
      return _DateGroup(label: label, items: e.value, netNonTransfer: net);
    }).toList(growable: false);
  }
}

class _DateGroup {
  const _DateGroup({
    required this.label,
    required this.items,
    required this.netNonTransfer,
  });

  final String label;
  final List<TransactionRecord> items;
  final double netNonTransfer;
}

class _SyncStatusChip extends StatelessWidget {
  const _SyncStatusChip({
    required this.syncState,
    required this.onPressed,
  });

  final SyncUiState syncState;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final isError = syncState.lastError != null;
    final busy = syncState.isSyncing || syncState.isAuthenticating;
    final label = syncState.isAuthenticating
        ? 'Signing in...'
        : syncState.isSyncing
            ? 'Syncing...'
            : !syncState.auth.isSignedIn
                ? 'Offline'
                : isError
                    ? 'Retry Sync'
                    : syncState.lastSyncedAtMs != null
                        ? 'Synced ${DateFormat('HH:mm').format(DateTime.fromMillisecondsSinceEpoch(syncState.lastSyncedAtMs!, isUtc: true).toLocal())}'
                        : 'Sync Now';

    return ActionChip(
      avatar: busy
          ? const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(
              !syncState.auth.isSignedIn
                  ? Icons.cloud_off_outlined
                  : isError
                      ? Icons.sync_problem_outlined
                      : Icons.sync,
              size: 16,
              color: isError ? Theme.of(context).colorScheme.error : null,
            ),
      label: Text(label),
      onPressed: busy ? null : onPressed,
    );
  }
}

class _NetWorthHeroCard extends StatelessWidget {
  const _NetWorthHeroCard({
    required this.netWorth,
    required this.monthIncome,
    required this.monthExpense,
    required this.accountCount,
    required this.onAddRecord,
  });

  final double netWorth;
  final double monthIncome;
  final double monthExpense;
  final int accountCount;
  final VoidCallback onAddRecord;

  @override
  Widget build(BuildContext context) {
    final finance = context.financeColors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          colors: [finance.heroStart, finance.heroEnd],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: finance.heroStart.withValues(alpha: 0.25),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Total Net Worth',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontWeight: FontWeight.w500,
                    ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '$accountCount ${accountCount == 1 ? 'account' : 'accounts'}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            CurrencyFormatter.format(netWorth),
            style: Theme.of(context).textTheme.headlineLarge?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.8,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            children: [
              _HeroMetricPill(
                icon: Icons.south_west_rounded,
                label: 'Month Income',
                value: CurrencyFormatter.format(monthIncome),
              ),
              _HeroMetricPill(
                icon: Icons.north_east_rounded,
                label: 'Month Expense',
                value: CurrencyFormatter.format(monthExpense),
              ),
              _HeroMetricPill(
                icon: (monthIncome - monthExpense) >= 0
                    ? Icons.trending_up_rounded
                    : Icons.trending_down_rounded,
                label: 'Month Net',
                value: CurrencyFormatter.format(
                  monthIncome - monthExpense,
                  showSign: true,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroMetricPill extends StatelessWidget {
  const _HeroMetricPill({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white, size: 16),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.8),
                  fontSize: 11,
                ),
              ),
              Text(
                value,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final AccountWithBalance item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final icon =
        AppConstants.accountTypeIcons[item.account.type] ?? Icons.wallet_outlined;
    final typeLabel =
        AppConstants.accountTypeLabels[item.account.type] ?? item.account.type;

    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: selected
              ? scheme.primary
              : scheme.outlineVariant.withValues(alpha: 0.45),
          width: selected ? 2 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: selected
                          ? scheme.primary.withValues(alpha: 0.16)
                          : scheme.primaryContainer.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, size: 16, color: scheme.primary),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      item.account.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                CurrencyFormatter.format(
                  item.balance,
                  currency: item.account.currency,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: item.balance < 0
                      ? context.financeColors.expense
                      : scheme.onSurface,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              Text(
                '$typeLabel · ${item.account.currency}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyAccountsHint extends StatelessWidget {
  const _EmptyAccountsHint({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(
              Icons.account_balance_outlined,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Create an account in Accounts tab or import a Wallet export in Settings.',
              ),
            ),
            TextButton(onPressed: onAdd, child: const Text('Add')),
          ],
        ),
      ),
    );
  }
}

class _FilterBar extends StatelessWidget {
  const _FilterBar({
    required this.searchController,
    required this.filter,
    required this.accounts,
    required this.categories,
    required this.labels,
    required this.onSearchChanged,
    required this.onPickDateRange,
    required this.onFilterChanged,
    required this.onClearAll,
  });

  final TextEditingController searchController;
  final TransactionFilter filter;
  final List<Account> accounts;
  final List<Category> categories;
  final List<String> labels;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onPickDateRange;
  final ValueChanged<TransactionFilter> onFilterChanged;
  final VoidCallback onClearAll;

  static const _allSentinel = '__all__';

  Future<String?> _showChipMenu({
    required BuildContext chipContext,
    required List<({String value, String label, bool selected})> items,
  }) async {
    final renderBox = chipContext.findRenderObject() as RenderBox?;
    final overlay =
        Overlay.of(chipContext).context.findRenderObject() as RenderBox?;
    if (renderBox == null || overlay == null) return null;
    final position = RelativeRect.fromRect(
      Rect.fromPoints(
        renderBox.localToGlobal(Offset(0, renderBox.size.height),
            ancestor: overlay),
        renderBox.localToGlobal(renderBox.size.bottomRight(Offset.zero),
            ancestor: overlay),
      ),
      Offset.zero & overlay.size,
    );
    return showMenu<String>(
      context: chipContext,
      position: position,
      items: [
        for (final item in items)
          PopupMenuItem<String>(
            value: item.value,
            child: Row(
              children: [
                Icon(
                  item.selected
                      ? Icons.check_rounded
                      : Icons.circle_outlined,
                  size: 17,
                  color: item.selected
                      ? Theme.of(chipContext).colorScheme.primary
                      : Colors.transparent,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    item.label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight:
                          item.selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final dateLabel = filter.startDateMs != null && filter.endDateMs != null
        ? '${DateFormat('d MMM').format(DateTime.fromMillisecondsSinceEpoch(filter.startDateMs!, isUtc: true).toLocal())} – '
            '${DateFormat('d MMM').format(DateTime.fromMillisecondsSinceEpoch(filter.endDateMs!, isUtc: true).toLocal())}'
        : 'Date range';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: searchController,
          onChanged: onSearchChanged,
          decoration: InputDecoration(
            hintText: 'Search payee, note, category, account, label...',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: filter.search.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () {
                      searchController.clear();
                      onSearchChanged('');
                    },
                  )
                : null,
          ),
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              FilterChip(
                avatar: const Icon(Icons.date_range_outlined, size: 16),
                label: Text(dateLabel),
                selected: filter.startDateMs != null,
                onSelected: (_) => onPickDateRange(),
                onDeleted: filter.startDateMs != null
                    ? () => onFilterChanged(
                          filter.copyWith(clearStartDate: true, clearEndDate: true),
                        )
                    : null,
              ),
              const SizedBox(width: 8),
              Builder(
                builder: (chipCtx) => FilterChip(
                  avatar: const Icon(Icons.swap_vert_rounded, size: 16),
                  label: Text(
                    filter.type == null
                        ? 'Type'
                        : filter.type![0].toUpperCase() +
                            filter.type!.substring(1),
                  ),
                  selected: filter.type != null,
                  onSelected: (_) async {
                    final val = await _showChipMenu(
                      chipContext: chipCtx,
                      items: [
                        (
                          value: _allSentinel,
                          label: 'All types',
                          selected: filter.type == null,
                        ),
                        (
                          value: 'expense',
                          label: 'Expense',
                          selected: filter.type == 'expense',
                        ),
                        (
                          value: 'income',
                          label: 'Income',
                          selected: filter.type == 'income',
                        ),
                        (
                          value: 'transfer',
                          label: 'Transfer',
                          selected: filter.type == 'transfer',
                        ),
                      ],
                    );
                    if (val == null) return;
                    onFilterChanged(
                      val == _allSentinel
                          ? filter.copyWith(clearType: true)
                          : filter.copyWith(type: val),
                    );
                  },
                  onDeleted: filter.type != null
                      ? () => onFilterChanged(filter.copyWith(clearType: true))
                      : null,
                ),
              ),
              const SizedBox(width: 8),
              if (accounts.isNotEmpty) ...[
                Builder(
                  builder: (chipCtx) => FilterChip(
                    avatar: const Icon(Icons.account_balance_outlined, size: 16),
                    label: Text(
                      filter.accountId == null
                          ? 'Account'
                          : accounts
                              .firstWhere(
                                (a) => a.id == filter.accountId,
                                orElse: () => accounts.first,
                              )
                              .name,
                    ),
                    selected: filter.accountId != null,
                    onSelected: (_) async {
                      final val = await _showChipMenu(
                        chipContext: chipCtx,
                        items: [
                          (
                            value: _allSentinel,
                            label: 'All accounts',
                            selected: filter.accountId == null,
                          ),
                          for (final a in accounts)
                            (
                              value: a.id,
                              label: a.name,
                              selected: filter.accountId == a.id,
                            ),
                        ],
                      );
                      if (val == null) return;
                      onFilterChanged(
                        val == _allSentinel
                            ? filter.copyWith(clearAccountId: true)
                            : filter.copyWith(accountId: val),
                      );
                    },
                    onDeleted: filter.accountId != null
                        ? () => onFilterChanged(
                              filter.copyWith(clearAccountId: true),
                            )
                        : null,
                  ),
                ),
                const SizedBox(width: 8),
              ],
              if (categories.isNotEmpty) ...[
                FilterChip(
                  avatar: const Icon(Icons.category_outlined, size: 16),
                  label: Text(
                    filter.categoryId == null
                        ? 'Category'
                        : categories
                            .firstWhere(
                              (c) => c.id == filter.categoryId,
                              orElse: () => categories.first,
                            )
                            .name,
                  ),
                  selected: filter.categoryId != null,
                  onSelected: (_) async {
                    final picked = await showCategoryPickerModal(
                      context,
                      type: filter.type == 'income' || filter.type == 'expense'
                          ? filter.type
                          : null,
                      selectedCategoryId: filter.categoryId,
                      emptyOptionLabel: 'All categories',
                      title: 'Filter by Category',
                      allowQuickCreate: false,
                    );
                    if (picked != null) {
                      onFilterChanged(
                        picked.categoryId == null
                            ? filter.copyWith(clearCategoryId: true)
                            : filter.copyWith(categoryId: picked.categoryId),
                      );
                    }
                  },
                  onDeleted: filter.categoryId != null
                      ? () => onFilterChanged(
                            filter.copyWith(clearCategoryId: true),
                          )
                      : null,
                ),
                const SizedBox(width: 8),
              ],
              if (labels.isNotEmpty) ...[
                Builder(
                  builder: (chipCtx) => FilterChip(
                    avatar: const Icon(Icons.label_outline, size: 16),
                    label: Text(
                      filter.label == null ? 'Label' : '#${filter.label}',
                    ),
                    selected: filter.label != null,
                    onSelected: (_) async {
                      final val = await _showChipMenu(
                        chipContext: chipCtx,
                        items: [
                          (
                            value: _allSentinel,
                            label: 'All labels',
                            selected: filter.label == null,
                          ),
                          for (final l in labels)
                            (
                              value: l,
                              label: '#$l',
                              selected: filter.label == l,
                            ),
                        ],
                      );
                      if (val == null) return;
                      onFilterChanged(
                        val == _allSentinel
                            ? filter.copyWith(clearLabel: true)
                            : filter.copyWith(label: val),
                      );
                    },
                    onDeleted: filter.label != null
                        ? () =>
                            onFilterChanged(filter.copyWith(clearLabel: true))
                        : null,
                  ),
                ),
                const SizedBox(width: 8),
              ],
              if (filter.hasActiveFilters)
                TextButton.icon(
                  onPressed: onClearAll,
                  icon: const Icon(Icons.clear_all, size: 18),
                  label: const Text('Clear'),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TransactionTile extends StatelessWidget {
  const _TransactionTile({
    required this.record,
    required this.account,
    required this.category,
    required this.categoriesById,
    required this.onTap,
  });

  final TransactionRecord record;
  final Account? account;
  final Category? category;
  final Map<String, Category> categoriesById;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final finance = context.financeColors;
    final Color amountColor;
    final Color badgeColor;
    final IconData icon;

    if (record.isTransfer) {
      amountColor = finance.transfer;
      badgeColor = finance.transfer;
      icon = record.isTransferOut
          ? Icons.north_east_rounded
          : Icons.south_west_rounded;
    } else if (record.isIncome) {
      amountColor = finance.income;
      badgeColor = category?.color != null
          ? AppConstants.parseColorHex(category!.color, fallback: finance.income)
          : finance.income;
      icon = AppConstants.iconForKey(category?.icon);
    } else {
      amountColor = finance.expense;
      badgeColor = category?.color != null
          ? AppConstants.parseColorHex(category!.color, fallback: finance.expense)
          : finance.expense;
      icon = AppConstants.iconForKey(category?.icon);
    }

    final categoryLabel = category != null
        ? formatCategoryBreadcrumb(category!, categoriesById)
        : null;

    final title = record.isTransfer
        ? (record.isTransferOut ? 'Transfer Out' : 'Transfer In')
        : (record.payee?.isNotEmpty == true
            ? record.payee!
            : (category?.name ?? 'Uncategorized'));

    final subtitleParts = <String>[
      if (account != null) account!.name,
      if (!record.isTransfer && categoryLabel != null)
        (record.payee?.isNotEmpty == true
            ? categoryLabel
            : (category!.parentId != null &&
                    categoriesById.containsKey(category!.parentId!)
                ? categoriesById[category!.parentId!]!.name
                : '')),
      if (record.paymentType != null && record.paymentType!.isNotEmpty)
        record.paymentType!,
    ].where((s) => s.isNotEmpty).toList(growable: false);

    final description = record.note?.trim() ?? '';
    final tags = record.labelList;
    final scheme = Theme.of(context).colorScheme;

    return ListTile(
      onTap: onTap,
      isThreeLine: description.isNotEmpty,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      leading: CircleAvatar(
        backgroundColor: badgeColor.withValues(alpha: 0.14),
        foregroundColor: badgeColor,
        child: Icon(icon, size: 20),
      ),
      title: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (subtitleParts.isNotEmpty)
            Text(
              subtitleParts.join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
            ),
          if (description.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurface.withValues(alpha: 0.85),
                      height: 1.25,
                    ),
              ),
            ),
          if (tags.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Wrap(
                spacing: 4,
                runSpacing: 2,
                children: [
                  for (final tag in tags.take(4))
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '#$tag',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            CurrencyFormatter.format(
              record.signedAmount,
              currency: account?.currency ?? AppConstants.defaultCurrency,
              showSign: true,
            ),
            style: TextStyle(
              color: amountColor,
              fontWeight: FontWeight.w700,
              fontSize: 15,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          Text(
            DateFormat('HH:mm').format(record.dateTimeLocal),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
        ],
      ),
    );
  }
}
