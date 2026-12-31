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
    final isDesktop = width >= AppConstants.desktopBreakpoint;
    final isWide = width >= 980;
    final hPad = AppSpacing.pagePadding(width);

    final netWorthAsync = ref.watch(totalNetWorthProvider);
    final accountsAsync = ref.watch(accountsWithBalancesProvider);
    final categoriesAsync = ref.watch(categoriesProvider);
    final monthSummaryAsync = ref.watch(currentMonthSummaryProvider);
    final transactionsAsync = ref.watch(filteredTransactionsProvider);
    final filter = ref.watch(transactionFilterProvider);
    final labelsAsync = ref.watch(allLabelsProvider);
    final syncState = ref.watch(syncControllerProvider);
    final scheme = Theme.of(context).colorScheme;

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
            tooltip: Theme.of(context).brightness == Brightness.dark
                ? 'Light mode'
                : 'Dark mode',
            onPressed: () => ref
                .read(themeSettingsProvider.notifier)
                .toggleDarkLight(Theme.of(context).brightness),
            icon: Icon(
              Theme.of(context).brightness == Brightness.dark
                  ? Icons.light_mode_outlined
                  : Icons.dark_mode_outlined,
            ),
          ),
          // Desktop already has Theme and Sync controls in the NavigationRail.
          if (!isDesktop) ...[
            IconButton(
              tooltip: 'Theme',
              onPressed: () => showThemePickerSheet(context),
              icon: const Icon(Icons.palette_outlined),
            ),
            const SizedBox(width: AppSpacing.xs),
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
          ],
          SizedBox(width: hPad),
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
            SliverConstrainedCrossAxis(
              maxExtent: AppSpacing.maxDashboardWidth,
              sliver: SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  hPad,
                  AppSpacing.lg,
                  hPad,
                  AppSpacing.md,
                ),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _NetWorthSummaryCard(
                        netWorth: netWorthAsync.valueOrNull ?? 0.0,
                        monthIncome:
                            monthSummaryAsync.valueOrNull?.income ?? 0.0,
                        monthExpense:
                            monthSummaryAsync.valueOrNull?.expense ?? 0.0,
                        accountCount: accountsAsync.valueOrNull?.length ?? 0,
                      ),
                      const SizedBox(height: AppSpacing.xxl),
                      Row(
                        children: [
                          Text(
                            'Accounts',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const Spacer(),
                          if (filter.accountId != null)
                            TextButton(
                              onPressed: () {
                                ref
                                    .read(transactionFilterProvider.notifier)
                                    .state = filter.copyWith(
                                  clearAccountId: true,
                                );
                              },
                              child: const Text('Show all'),
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      accountsAsync.when(
                        loading: () => const SizedBox(
                          height: 88,
                          child: Center(
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                        error: (e, _) => Text('Failed to load accounts: $e'),
                        data: (items) {
                          if (items.isEmpty) {
                            return _EmptyAccountsHint(
                              onAdd: widget.onAddTransaction,
                            );
                          }
                          if (isWide) {
                            return LayoutBuilder(
                              builder: (context, constraints) {
                                final cols = constraints.maxWidth >= 820
                                    ? 4
                                    : (constraints.maxWidth >= 560 ? 3 : 2);
                                const gap = AppSpacing.md;
                                final cardWidth =
                                    (constraints.maxWidth - gap * (cols - 1)) /
                                        cols;
                                return Wrap(
                                  spacing: gap,
                                  runSpacing: gap,
                                  children: [
                                    for (final item in items)
                                      SizedBox(
                                        width: cardWidth,
                                        child: _AccountCard(
                                          item: item,
                                          selected:
                                              filter.accountId == item.account.id,
                                          onTap: () => _toggleAccountFilter(
                                            item.account.id,
                                          ),
                                        ),
                                      ),
                                  ],
                                );
                              },
                            );
                          }
                          return SizedBox(
                            height: 104,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: items.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(width: AppSpacing.sm),
                              itemBuilder: (_, idx) {
                                final item = items[idx];
                                return SizedBox(
                                  width: 168,
                                  child: _AccountCard(
                                    item: item,
                                    selected:
                                        filter.accountId == item.account.id,
                                    onTap: () =>
                                        _toggleAccountFilter(item.account.id),
                                  ),
                                );
                              },
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: AppSpacing.xxl),
                      Row(
                        children: [
                          Text(
                            'Transactions',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const Spacer(),
                          if (transactionsAsync.valueOrNull != null)
                            Text(
                              '${transactionsAsync.valueOrNull!.length} '
                              '${transactionsAsync.valueOrNull!.length == 1 ? 'record' : 'records'}',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelMedium
                                  ?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                    fontFeatures: kTabularFigures,
                                  ),
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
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
                    ],
                  ),
                ),
              ),
            ),
            transactionsAsync.when(
              loading: () => const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(AppSpacing.xxxl),
                  child: Center(
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              ),
              error: (e, _) => SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(hPad),
                  child: Text('Failed to load transactions: $e'),
                ),
              ),
              data: (records) {
                if (records.isEmpty) {
                  return SliverConstrainedCrossAxis(
                    maxExtent: AppSpacing.maxDashboardWidth,
                    sliver: SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: hPad,
                          vertical: AppSpacing.xxxl,
                        ),
                        child: Column(
                          children: [
                            Icon(
                              Icons.receipt_long_outlined,
                              size: 36,
                              color: scheme.outline,
                            ),
                            const SizedBox(height: AppSpacing.md),
                            Text(
                              filter.hasActiveFilters
                                  ? 'No matching records'
                                  : 'No transactions yet',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              filter.hasActiveFilters
                                  ? 'Adjust filters or date range.'
                                  : 'Add a record or import a file in Settings.',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            const SizedBox(height: AppSpacing.lg),
                            if (filter.hasActiveFilters)
                              OutlinedButton.icon(
                                onPressed: () {
                                  _searchController.clear();
                                  ref
                                      .read(transactionFilterProvider.notifier)
                                      .state = const TransactionFilter();
                                },
                                icon: const Icon(
                                  Icons.clear_all_outlined,
                                  size: 18,
                                ),
                                label: const Text('Clear filters'),
                              )
                            else
                              FilledButton.icon(
                                onPressed: widget.onAddTransaction,
                                icon: const Icon(Icons.add_outlined, size: 18),
                                label: const Text('Add record'),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                }

                final grouped = _groupByDate(records);
                return SliverConstrainedCrossAxis(
                  maxExtent: AppSpacing.maxDashboardWidth,
                  sliver: SliverPadding(
                    padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 96),
                    sliver: SliverList.builder(
                      itemCount: grouped.length,
                      itemBuilder: (context, idx) {
                        final entry = grouped[idx];
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Trailing padding matches _TransactionTile so numeric
                            // totals align on the exact same right edge rail.
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                AppSpacing.lg,
                                AppSpacing.lg,
                                AppSpacing.lg,
                                AppSpacing.sm,
                              ),
                              child: Row(
                                children: [
                                  Text(
                                    entry.label,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelLarge
                                        ?.copyWith(
                                          color: scheme.onSurfaceVariant,
                                          fontFeatures: kTabularFigures,
                                        ),
                                  ),
                                  const Spacer(),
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
                                            fontWeight: FontWeight.w600,
                                            color: entry.netNonTransfer >= 0
                                                ? context.financeColors.income
                                                : context.financeColors.expense,
                                            fontFeatures: kTabularFigures,
                                          ),
                                    ),
                                ],
                              ),
                            ),
                            Card(
                              clipBehavior: Clip.antiAlias,
                              child: Column(
                                children: [
                                  for (var i = 0;
                                      i < entry.items.length;
                                      i++) ...[
                                    _TransactionTile(
                                      record: entry.items[i],
                                      account:
                                          accountsById[entry.items[i].accountId],
                                      category:
                                          entry.items[i].categoryId != null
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
                                      const Divider(
                                        height: 1,
                                        indent: 58,
                                      ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  void _toggleAccountFilter(String accountId) {
    final current = ref.read(transactionFilterProvider);
    ref.read(transactionFilterProvider.notifier).state =
        current.accountId == accountId
            ? current.copyWith(clearAccountId: true)
            : current.copyWith(accountId: accountId);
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
            : !syncState.auth.isSignedIn
                ? 'Offline'
                : isError
                    ? 'Retry'
                    : syncState.lastSyncedAtMs != null
                        ? DateFormat('HH:mm').format(
                            DateTime.fromMillisecondsSinceEpoch(
                              syncState.lastSyncedAtMs!,
                              isUtc: true,
                            ).toLocal(),
                          )
                        : 'Sync';

    return InkWell(
      borderRadius: BorderRadius.circular(AppRadii.sm),
      onTap: busy ? null : onPressed,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm + 2,
          vertical: AppSpacing.xs + 2,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadii.sm),
          border: Border.all(
            color: isError ? scheme.error.withValues(alpha: 0.5) : scheme.outlineVariant,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (busy)
              const SizedBox(
                width: 12,
                height: 12,
                child: CircularProgressIndicator(strokeWidth: 1.8),
              )
            else
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                ),
              ),
            const SizedBox(width: AppSpacing.xs + 2),
            Text(
              label,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: isError ? scheme.error : scheme.onSurface,
                    fontFeatures: kTabularFigures,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NetWorthSummaryCard extends StatelessWidget {
  const _NetWorthSummaryCard({
    required this.netWorth,
    required this.monthIncome,
    required this.monthExpense,
    required this.accountCount,
  });

  final double netWorth;
  final double monthIncome;
  final double monthExpense;
  final int accountCount;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final finance = context.financeColors;
    final monthNet = monthIncome - monthExpense;

    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'Net worth',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    const Spacer(),
                    Text(
                      '$accountCount ${accountCount == 1 ? 'account' : 'accounts'}',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            fontFeatures: kTabularFigures,
                          ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs + 2),
                Text(
                  CurrencyFormatter.format(netWorth),
                  style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                        fontFeatures: kTabularFigures,
                      ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: scheme.outlineVariant),
          IntrinsicHeight(
            child: Row(
              children: [
                Expanded(
                  child: _SummaryMetricCell(
                    label: 'Income',
                    value: CurrencyFormatter.format(monthIncome),
                    valueColor: finance.income,
                  ),
                ),
                VerticalDivider(width: 1, color: scheme.outlineVariant),
                Expanded(
                  child: _SummaryMetricCell(
                    label: 'Expense',
                    value: CurrencyFormatter.format(monthExpense),
                    valueColor: finance.expense,
                  ),
                ),
                VerticalDivider(width: 1, color: scheme.outlineVariant),
                Expanded(
                  child: _SummaryMetricCell(
                    label: 'Month net',
                    value: CurrencyFormatter.format(monthNet, showSign: true),
                    valueColor:
                        monthNet >= 0 ? finance.income : finance.expense,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryMetricCell extends StatelessWidget {
  const _SummaryMetricCell({
    required this.label,
    required this.value,
    required this.valueColor,
  });

  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall,
          ),
          const SizedBox(height: AppSpacing.xxs),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: valueColor,
                    fontFeatures: kTabularFigures,
                  ),
            ),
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

    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      decoration: BoxDecoration(
        color: selected ? scheme.primaryContainer : scheme.surface,
        borderRadius: BorderRadius.circular(AppRadii.lg),
        border: Border.all(
          color: selected ? scheme.primary : scheme.outlineVariant,
          width: 1,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadii.lg),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(
                      icon,
                      size: 16,
                      color:
                          selected ? scheme.primary : scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        item.account.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  CurrencyFormatter.format(
                    item.balance,
                    currency: item.account.currency,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: item.balance < 0
                            ? context.financeColors.expense
                            : scheme.onSurface,
                        fontFeatures: kTabularFigures,
                      ),
                ),
                Text(
                  '$typeLabel · ${item.account.currency}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            ),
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
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        child: Row(
          children: [
            Icon(
              Icons.account_balance_outlined,
              size: 18,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text(
                'No accounts yet',
                style: Theme.of(context).textTheme.bodyMedium,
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
        renderBox.localToGlobal(
          Offset(0, renderBox.size.height + AppSpacing.xs),
          ancestor: overlay,
        ),
        renderBox.localToGlobal(
          renderBox.size.bottomRight(Offset.zero),
          ancestor: overlay,
        ),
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
            height: 40,
            child: Row(
              children: [
                SizedBox(
                  width: 18,
                  child: item.selected
                      ? Icon(
                          Icons.check_outlined,
                          size: 16,
                          color: Theme.of(chipContext).colorScheme.primary,
                        )
                      : null,
                ),
                const SizedBox(width: AppSpacing.sm),
                Flexible(
                  child: Text(
                    item.label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight:
                          item.selected ? FontWeight.w600 : FontWeight.w400,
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
        : 'Date';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: searchController,
          onChanged: onSearchChanged,
          decoration: InputDecoration(
            hintText: 'Search transactions…',
            prefixIcon: const Icon(Icons.search_outlined, size: 18),
            suffixIcon: filter.search.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.close_outlined, size: 18),
                    onPressed: () {
                      searchController.clear();
                      onSearchChanged('');
                    },
                  )
                : null,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              FilterChip(
                avatar: const Icon(Icons.date_range_outlined, size: 15),
                label: Text(
                  dateLabel,
                  style: const TextStyle(fontFeatures: kTabularFigures),
                ),
                selected: filter.startDateMs != null,
                showCheckmark: false,
                onSelected: (_) => onPickDateRange(),
                onDeleted: filter.startDateMs != null
                    ? () => onFilterChanged(
                          filter.copyWith(
                            clearStartDate: true,
                            clearEndDate: true,
                          ),
                        )
                    : null,
              ),
              const SizedBox(width: AppSpacing.sm),
              Builder(
                builder: (chipCtx) => FilterChip(
                  avatar: const Icon(Icons.swap_vert_outlined, size: 15),
                  label: Text(
                    filter.type == null
                        ? 'Type'
                        : filter.type![0].toUpperCase() +
                            filter.type!.substring(1),
                  ),
                  selected: filter.type != null,
                  showCheckmark: false,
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
              const SizedBox(width: AppSpacing.sm),
              if (accounts.isNotEmpty) ...[
                Builder(
                  builder: (chipCtx) => FilterChip(
                    avatar:
                        const Icon(Icons.account_balance_outlined, size: 15),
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
                    showCheckmark: false,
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
                const SizedBox(width: AppSpacing.sm),
              ],
              if (categories.isNotEmpty) ...[
                FilterChip(
                  avatar: const Icon(Icons.category_outlined, size: 15),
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
                  showCheckmark: false,
                  onSelected: (_) async {
                    final picked = await showCategoryPickerModal(
                      context,
                      type: filter.type == 'income' || filter.type == 'expense'
                          ? filter.type
                          : null,
                      selectedCategoryId: filter.categoryId,
                      emptyOptionLabel: 'All categories',
                      title: 'Category',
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
                const SizedBox(width: AppSpacing.sm),
              ],
              if (labels.isNotEmpty) ...[
                Builder(
                  builder: (chipCtx) => FilterChip(
                    avatar: const Icon(Icons.label_outline, size: 15),
                    label: Text(
                      filter.label == null ? 'Label' : '#${filter.label}',
                    ),
                    selected: filter.label != null,
                    showCheckmark: false,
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
                const SizedBox(width: AppSpacing.sm),
              ],
              if (filter.hasActiveFilters)
                TextButton(
                  onPressed: onClearAll,
                  child: const Text('Clear'),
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
    final scheme = Theme.of(context).colorScheme;
    final finance = context.financeColors;
    final Color amountColor;
    final IconData icon;
    final Color? categoryDotColor;

    if (record.isTransfer) {
      amountColor = finance.transfer;
      icon = record.isTransferOut
          ? Icons.north_east_outlined
          : Icons.south_west_outlined;
      categoryDotColor = finance.transfer;
    } else if (record.isIncome) {
      amountColor = finance.income;
      icon = AppConstants.iconForKey(category?.icon);
      categoryDotColor = category?.color != null
          ? AppConstants.parseColorHex(category!.color, fallback: finance.income)
          : finance.income;
    } else {
      amountColor = finance.expense;
      icon = AppConstants.iconForKey(category?.icon);
      categoryDotColor = category?.color != null
          ? AppConstants.parseColorHex(
              category!.color,
              fallback: finance.expense,
            )
          : finance.expense;
    }

    final categoryLabel = category != null
        ? formatCategoryBreadcrumb(category!, categoriesById)
        : null;

    final title = record.isTransfer
        ? (record.isTransferOut ? 'Transfer out' : 'Transfer in')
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

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Subdued neutral icon square with a tiny semantic dot.
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(AppRadii.sm),
                  ),
                  child: Icon(
                    icon,
                    size: 16,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                Positioned(
                  right: -2,
                  bottom: -2,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: categoryDotColor,
                      shape: BoxShape.circle,
                      border: Border.all(color: scheme.surface, width: 1.5),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                  ),
                  if (subtitleParts.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      subtitleParts.join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                  if (description.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                  if (tags.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: [
                        for (final tag in tags.take(3))
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.xs + 2,
                              vertical: AppSpacing.xxs,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(AppRadii.xs),
                              border: Border.all(color: scheme.outlineVariant),
                            ),
                            child: Text(
                              '#$tag',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  CurrencyFormatter.format(
                    record.signedAmount,
                    currency: account?.currency ?? AppConstants.defaultCurrency,
                    showSign: true,
                  ),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: amountColor,
                        fontWeight: FontWeight.w600,
                        fontFeatures: kTabularFigures,
                      ),
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  DateFormat('HH:mm').format(record.dateTimeLocal),
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        fontFeatures: kTabularFigures,
                      ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
