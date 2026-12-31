import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/constants.dart';
import '../../core/currency_formatter.dart';
import '../../core/theme.dart';
import '../../data/db/transaction_dao.dart';
import '../../data/models/account.dart';
import '../../data/models/transaction_record.dart';
import '../../providers/app_providers.dart';
import '../transactions/transaction_form_dialog.dart';

class AnalyticsScreen extends ConsumerStatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  ConsumerState<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends ConsumerState<AnalyticsScreen> {
  int _touchedPieIndex = -1;

  @override
  Widget build(BuildContext context) {
    final period = ref.watch(analyticsPeriodProvider);
    final selectedMonth = ref.watch(selectedAnalyticsMonthProvider);
    final breakdownType = ref.watch(analyticsBreakdownTypeProvider);
    final selectedParent = ref.watch(selectedAnalyticsParentProvider);
    final expandedSubId = ref.watch(expandedAnalyticsSubcategoryIdProvider);
    final snapshotAsync = ref.watch(analyticsSnapshotProvider);
    final subBreakdownAsync = ref.watch(subcategoryDrilldownProvider);
    final accountsAsync = ref.watch(accountsProvider);
    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= 980;
    final hPad = AppSpacing.pagePadding(width);

    final accountsById = <String, Account>{
      for (final a in accountsAsync.valueOrNull ?? const <Account>[]) a.id: a,
    };

    void selectSpecificMonth(DateTime? month) {
      setState(() => _touchedPieIndex = -1);
      ref.read(expandedAnalyticsSubcategoryIdProvider.notifier).state = null;
      ref.read(selectedAnalyticsParentProvider.notifier).state = null;
      ref.read(selectedAnalyticsMonthProvider.notifier).state =
          month == null ? null : DateTime(month.year, month.month, 1);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Analytics')),
      body: snapshotAsync.when(
        loading: () => const Center(
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        error: (e, _) => Center(child: Text('Failed to load analytics: $e')),
        data: (snapshot) {
          final isDrilledDown = selectedParent != null;
          final displayItems = isDrilledDown
              ? (subBreakdownAsync.valueOrNull ?? const <CategorySpending>[])
              : snapshot.categoryBreakdown;

          final categoryCard = _CategorySpendingCard(
            items: displayItems,
            isLoading: isDrilledDown && subBreakdownAsync.isLoading,
            breakdownType: breakdownType,
            selectedParent: selectedParent,
            expandedSubcategoryId: expandedSubId,
            accountsById: accountsById,
            touchedIndex: _touchedPieIndex,
            onTouch: (idx) => setState(() => _touchedPieIndex = idx),
            onTypeChanged: (t) {
              setState(() => _touchedPieIndex = -1);
              ref.read(analyticsBreakdownTypeProvider.notifier).state = t;
              ref.read(selectedAnalyticsParentProvider.notifier).state = null;
              ref.read(expandedAnalyticsSubcategoryIdProvider.notifier).state =
                  null;
            },
            onSelectCategory: (item) {
              final id = item.categoryId;
              if (id == null) return;
              if (!isDrilledDown) {
                setState(() => _touchedPieIndex = -1);
                ref.read(expandedAnalyticsSubcategoryIdProvider.notifier).state =
                    null;
                ref.read(selectedAnalyticsParentProvider.notifier).state = (
                  id: id,
                  name: item.categoryName,
                  colorHex: item.colorHex,
                );
              } else {
                final current =
                    ref.read(expandedAnalyticsSubcategoryIdProvider);
                ref.read(expandedAnalyticsSubcategoryIdProvider.notifier).state =
                    current == id ? null : id;
              }
            },
            onBackToCategories: () {
              setState(() => _touchedPieIndex = -1);
              ref.read(expandedAnalyticsSubcategoryIdProvider.notifier).state =
                  null;
              ref.read(selectedAnalyticsParentProvider.notifier).state = null;
            },
          );

          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(hPad, AppSpacing.lg, hPad, 88),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppSpacing.maxAnalyticsWidth,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Period chips + month filter bar
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final p in AnalyticsPeriod.values) ...[
                            ChoiceChip(
                              label: Text(p.label),
                              showCheckmark: false,
                              selected: selectedMonth == null && period == p,
                              onSelected: (_) {
                                setState(() => _touchedPieIndex = -1);
                                ref
                                    .read(
                                      selectedAnalyticsMonthProvider.notifier,
                                    )
                                    .state = null;
                                ref
                                    .read(analyticsPeriodProvider.notifier)
                                    .state = p;
                              },
                            ),
                            const SizedBox(width: AppSpacing.sm),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    _MonthNavigatorBar(
                      selectedMonth: selectedMonth,
                      onSelectMonth: selectSpecificMonth,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    _SummaryKpiCard(summary: snapshot.summary),
                    const SizedBox(height: AppSpacing.lg),
                    if (isWide)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: categoryCard),
                          const SizedBox(width: AppSpacing.lg),
                          Expanded(
                            child: _MonthlyCashFlowCard(
                              items: snapshot.monthlyCashFlow,
                              selectedMonth: selectedMonth,
                              onSelectMonth: selectSpecificMonth,
                            ),
                          ),
                        ],
                      )
                    else ...[
                      categoryCard,
                      const SizedBox(height: AppSpacing.lg),
                      _MonthlyCashFlowCard(
                        items: snapshot.monthlyCashFlow,
                        selectedMonth: selectedMonth,
                        onSelectMonth: selectSpecificMonth,
                      ),
                    ],
                    const SizedBox(height: AppSpacing.lg),
                    _BalanceTrendCard(points: snapshot.balanceTrend),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SummaryKpiCard extends StatelessWidget {
  const _SummaryKpiCard({required this.summary});

  final PeriodSummary summary;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final finance = context.financeColors;
    final savingsRate = summary.income > 0
        ? ((summary.net / summary.income) * 100).clamp(-999, 100)
        : 0.0;

    final cells = [
      (
        label: 'Income',
        value: CurrencyFormatter.format(summary.income),
        color: finance.income,
      ),
      (
        label: 'Expense',
        value: CurrencyFormatter.format(summary.expense),
        color: finance.expense,
      ),
      (
        label: 'Net flow',
        value: CurrencyFormatter.format(summary.net, showSign: true),
        color: summary.net >= 0 ? finance.income : finance.expense,
      ),
      (
        label: 'Savings rate',
        value: '${savingsRate.toStringAsFixed(1)}%',
        color: scheme.onSurface,
      ),
    ];

    return Card(
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= 640) {
            return IntrinsicHeight(
              child: Row(
                children: [
                  for (var i = 0; i < cells.length; i++) ...[
                    Expanded(
                      child: _KpiCell(
                        label: cells[i].label,
                        value: cells[i].value,
                        color: cells[i].color,
                      ),
                    ),
                    if (i < cells.length - 1)
                      VerticalDivider(width: 1, color: scheme.outlineVariant),
                  ],
                ],
              ),
            );
          }

          return Column(
            children: [
              IntrinsicHeight(
                child: Row(
                  children: [
                    Expanded(
                      child: _KpiCell(
                        label: cells[0].label,
                        value: cells[0].value,
                        color: cells[0].color,
                      ),
                    ),
                    VerticalDivider(width: 1, color: scheme.outlineVariant),
                    Expanded(
                      child: _KpiCell(
                        label: cells[1].label,
                        value: cells[1].value,
                        color: cells[1].color,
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
                      child: _KpiCell(
                        label: cells[2].label,
                        value: cells[2].value,
                        color: cells[2].color,
                      ),
                    ),
                    VerticalDivider(width: 1, color: scheme.outlineVariant),
                    Expanded(
                      child: _KpiCell(
                        label: cells[3].label,
                        value: cells[3].value,
                        color: cells[3].color,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _KpiCell extends StatelessWidget {
  const _KpiCell({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md + 2,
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
          const SizedBox(height: AppSpacing.xs),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w600,
                    fontFeatures: kTabularFigures,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CategorySpendingCard extends ConsumerWidget {
  const _CategorySpendingCard({
    required this.items,
    required this.isLoading,
    required this.breakdownType,
    required this.selectedParent,
    required this.expandedSubcategoryId,
    required this.accountsById,
    required this.touchedIndex,
    required this.onTouch,
    required this.onTypeChanged,
    required this.onSelectCategory,
    required this.onBackToCategories,
  });

  final List<CategorySpending> items;
  final bool isLoading;
  final String breakdownType;
  final ({String id, String name, String? colorHex})? selectedParent;
  final String? expandedSubcategoryId;
  final Map<String, Account> accountsById;
  final int touchedIndex;
  final ValueChanged<int> onTouch;
  final ValueChanged<String> onTypeChanged;
  final ValueChanged<CategorySpending> onSelectCategory;
  final VoidCallback onBackToCategories;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final total = items.fold<double>(0.0, (sum, e) => sum + e.total);
    final isDrilledDown = selectedParent != null;
    final scheme = Theme.of(context).colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.sm,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  isDrilledDown
                      ? selectedParent!.name
                      : (breakdownType == 'income'
                          ? 'Income by category'
                          : 'Spending by category'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'expense', label: Text('Expense')),
                    ButtonSegment(value: 'income', label: Text('Income')),
                  ],
                  selected: {breakdownType},
                  showSelectedIcon: false,
                  onSelectionChanged: (s) => onTypeChanged(s.first),
                  style: const ButtonStyle(
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ],
            ),
            if (isDrilledDown) ...[
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  TextButton.icon(
                    onPressed: onBackToCategories,
                    icon: const Icon(Icons.arrow_back_outlined, size: 15),
                    label: const Text('All categories'),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.xs,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_outlined,
                    size: 16,
                    color: scheme.outline,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Flexible(
                    child: Text(
                      selectedParent!.name,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                            color: scheme.onSurface,
                          ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            if (isLoading)
              const SizedBox(
                height: 200,
                child: Center(
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            else if (items.isEmpty || total <= 0)
              SizedBox(
                height: 160,
                child: Center(
                  child: Text(
                    isDrilledDown
                        ? 'No subcategory records'
                        : 'No ${breakdownType}s in this period',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              )
            else ...[
              Builder(
                builder: (context) {
                  final hoveredItem =
                      touchedIndex >= 0 && touchedIndex < items.length
                          ? items[touchedIndex]
                          : null;
                  final hoveredColor = hoveredItem != null
                      ? _sliceColor(hoveredItem, touchedIndex, isDrilledDown)
                      : null;
                  final hoveredPct = hoveredItem != null
                      ? (hoveredItem.total / total) * 100
                      : null;

                  return SizedBox(
                    height: 224,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        PieChart(
                          PieChartData(
                            centerSpaceRadius: 58,
                            sectionsSpace: 2,
                            pieTouchData: PieTouchData(
                              touchCallback: (event, response) {
                                final idx = response
                                        ?.touchedSection?.touchedSectionIndex ??
                                    -1;
                                if (event is FlTapUpEvent &&
                                    idx >= 0 &&
                                    idx < items.length) {
                                  onSelectCategory(items[idx]);
                                  return;
                                }
                                if (!event.isInterestedForInteractions ||
                                    response == null ||
                                    response.touchedSection == null) {
                                  onTouch(-1);
                                  return;
                                }
                                onTouch(idx);
                              },
                            ),
                            sections: [
                              for (var i = 0; i < items.length; i++)
                                PieChartSectionData(
                                  color: _sliceColor(
                                    items[i],
                                    i,
                                    isDrilledDown,
                                  ),
                                  value: items[i].total,
                                  radius: touchedIndex == i ||
                                          (isDrilledDown &&
                                              items[i].categoryId ==
                                                  expandedSubcategoryId)
                                      ? 48
                                      : 42,
                                  title: '',
                                ),
                            ],
                          ),
                        ),
                        SizedBox(
                          width: 104,
                          child: hoveredItem != null
                              ? Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Container(
                                          width: 6,
                                          height: 6,
                                          decoration: BoxDecoration(
                                            color: hoveredColor,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                        const SizedBox(width: AppSpacing.xs),
                                        Flexible(
                                          child: Text(
                                            hoveredItem.categoryName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            textAlign: TextAlign.center,
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelSmall
                                                ?.copyWith(
                                                  color: scheme.onSurface,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: AppSpacing.xxs),
                                    Text(
                                      CurrencyFormatter.formatCompact(
                                        hoveredItem.total,
                                      ),
                                      maxLines: 1,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall
                                          ?.copyWith(
                                            fontFeatures: kTabularFigures,
                                          ),
                                    ),
                                    Text(
                                      '${hoveredPct!.toStringAsFixed(1)}%',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            fontFeatures: kTabularFigures,
                                          ),
                                    ),
                                  ],
                                )
                              : Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'Total',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall,
                                    ),
                                    const SizedBox(height: AppSpacing.xxs),
                                    Text(
                                      CurrencyFormatter.formatCompact(total),
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium
                                          ?.copyWith(
                                            fontFeatures: kTabularFigures,
                                          ),
                                    ),
                                  ],
                                ),
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: AppSpacing.md),
              Divider(height: 1, color: scheme.outlineVariant),
              for (var i = 0; i < items.length; i++) ...[
                _BreakdownRow(
                  item: items[i],
                  color: _sliceColor(items[i], i, isDrilledDown),
                  percent: (items[i].total / total) * 100,
                  ratio: items[i].total / total,
                  isDrilledDown: isDrilledDown,
                  isExpanded: isDrilledDown &&
                      items[i].categoryId != null &&
                      items[i].categoryId == expandedSubcategoryId,
                  accountsById: accountsById,
                  onTap: items[i].categoryId != null
                      ? () => onSelectCategory(items[i])
                      : null,
                ),
                if (i < items.length - 1)
                  Divider(height: 1, color: scheme.outlineVariant),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Color _sliceColor(CategorySpending item, int idx, bool isDrilledDown) {
    final paletteHex = AppConstants
        .categoryColorHexPalette[idx % AppConstants.categoryColorHexPalette.length];
    if (isDrilledDown) {
      return AppConstants.parseColorHex(paletteHex);
    }
    return AppConstants.parseColorHex(
      item.colorHex,
      fallback: AppConstants.parseColorHex(paletteHex),
    );
  }
}

class _BreakdownRow extends ConsumerWidget {
  const _BreakdownRow({
    required this.item,
    required this.color,
    required this.percent,
    required this.ratio,
    required this.isDrilledDown,
    required this.isExpanded,
    required this.accountsById,
    required this.onTap,
  });

  final CategorySpending item;
  final Color color;
  final double percent;
  final double ratio;
  final bool isDrilledDown;
  final bool isExpanded;
  final Map<String, Account> accountsById;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(AppRadii.sm),
                          ),
                          child: Icon(
                            AppConstants.iconForKey(item.iconKey),
                            size: 15,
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
                              color: color,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: scheme.surface,
                                width: 1.5,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Text(
                        item.categoryName,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    SizedBox(
                      width: 48,
                      child: Text(
                        '${percent.toStringAsFixed(1)}%',
                        textAlign: TextAlign.right,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              fontFeatures: kTabularFigures,
                            ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Text(
                      CurrencyFormatter.format(item.total),
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            fontFeatures: kTabularFigures,
                          ),
                    ),
                    if (onTap != null) ...[
                      const SizedBox(width: AppSpacing.xs),
                      Icon(
                        isDrilledDown
                            ? (isExpanded
                                ? Icons.expand_less_outlined
                                : Icons.expand_more_outlined)
                            : Icons.chevron_right_outlined,
                        size: 16,
                        color: scheme.outline,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: AppSpacing.xs + 2),
                Row(
                  children: [
                    const SizedBox(width: 40),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(
                          value: ratio,
                          minHeight: 3,
                          color: color,
                          backgroundColor: scheme.surfaceContainer,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Text(
                      !isDrilledDown && item.subcategoryCount > 0
                          ? '${item.subcategoryCount} sub · ${item.count}'
                          : '${item.count} ${item.count == 1 ? 'rec' : 'recs'}',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            fontFeatures: kTabularFigures,
                          ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (isExpanded && item.categoryId != null)
          _InlineSubcategoryRecords(
            categoryId: item.categoryId!,
            accentColor: color,
            accountsById: accountsById,
          ),
      ],
    );
  }
}

class _InlineSubcategoryRecords extends ConsumerWidget {
  const _InlineSubcategoryRecords({
    required this.categoryId,
    required this.accentColor,
    required this.accountsById,
  });

  final String categoryId;
  final Color accentColor;
  final Map<String, Account> accountsById;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recordsAsync = ref.watch(subcategoryTransactionsProvider(categoryId));
    final scheme = Theme.of(context).colorScheme;
    final finance = context.financeColors;

    return Container(
      margin: const EdgeInsets.only(
        left: AppSpacing.lg,
        bottom: AppSpacing.md,
      ),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppRadii.sm),
        border: Border(
          left: BorderSide(color: accentColor, width: 2),
        ),
      ),
      child: recordsAsync.when(
        loading: () => const Padding(
          padding: EdgeInsets.all(AppSpacing.md),
          child: Center(
            child: SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 1.8),
            ),
          ),
        ),
        error: (e, _) => Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Text('Failed to load records: $e'),
        ),
        data: (records) {
          if (records.isEmpty) {
            return Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Text(
                'No records in this period',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            );
          }

          return Column(
            children: [
              for (var i = 0; i < records.length; i++) ...[
                _InlineRecordTile(
                  record: records[i],
                  account: accountsById[records[i].accountId],
                  amountColor:
                      records[i].isIncome ? finance.income : finance.expense,
                  onTap: () => showTransactionFormModal(
                    context,
                    ref,
                    existing: records[i],
                  ),
                ),
                if (i < records.length - 1)
                  Divider(height: 1, color: scheme.outlineVariant),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _InlineRecordTile extends StatelessWidget {
  const _InlineRecordTile({
    required this.record,
    required this.account,
    required this.amountColor,
    required this.onTap,
  });

  final TransactionRecord record;
  final Account? account;
  final Color amountColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasPayee = record.payee?.trim().isNotEmpty == true;
    final description = record.note?.trim() ?? '';
    final showDescriptionLine = hasPayee && description.isNotEmpty;

    final title = hasPayee
        ? record.payee!.trim()
        : (description.isNotEmpty
            ? description
            : (account?.name ?? 'Transaction'));

    final subtitleParts = <String>[
      DateFormat('d MMM y, HH:mm').format(record.dateTimeLocal),
      if (account != null) account!.name,
      if (record.paymentType != null && record.paymentType!.isNotEmpty)
        record.paymentType!,
    ];

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm + 2,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                  ),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    subtitleParts.join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          fontFeatures: kTabularFigures,
                        ),
                  ),
                  if (showDescriptionLine) ...[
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
                  if (record.labelList.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      record.labelList.take(3).map((t) => '#$t').join('  '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: scheme.outline,
                          ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Text(
              CurrencyFormatter.format(
                record.signedAmount,
                currency: account?.currency ?? AppConstants.defaultCurrency,
                showSign: true,
              ),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: amountColor,
                    fontWeight: FontWeight.w600,
                    fontFeatures: kTabularFigures,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Computes a clean, human-readable axis interval (1, 2, 5 × 10^n).
double _niceAxisInterval(double span, {int targetTicks = 4}) {
  if (span <= 0) return 100;
  final rough = span / targetTicks;
  final magnitude =
      math.pow(10, (math.log(rough) / math.ln10).floor()).toDouble();
  final residual = rough / magnitude;
  final niceFactor = residual <= 1.5
      ? 1.0
      : residual <= 3.5
          ? 2.0
          : residual <= 7.5
              ? 5.0
              : 10.0;
  return niceFactor * magnitude;
}

class _MonthNavigatorBar extends StatelessWidget {
  const _MonthNavigatorBar({
    required this.selectedMonth,
    required this.onSelectMonth,
  });

  final DateTime? selectedMonth;
  final ValueChanged<DateTime?> onSelectMonth;

  Future<void> _openMonthYearPicker(BuildContext context) async {
    final now = DateTime.now();
    var pickerYear = selectedMonth?.year ?? now.year;
    final currentSelected = selectedMonth;

    final picked = await showDialog<DateTime>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final scheme = Theme.of(ctx).colorScheme;
          return AlertDialog(
            title: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  tooltip: 'Previous year',
                  onPressed: () => setDialogState(() => pickerYear--),
                  icon: const Icon(Icons.chevron_left_outlined),
                ),
                Text(
                  '$pickerYear',
                  style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                        fontFeatures: kTabularFigures,
                      ),
                ),
                IconButton(
                  tooltip: 'Next year',
                  onPressed: pickerYear >= now.year
                      ? null
                      : () => setDialogState(() => pickerYear++),
                  icon: const Icon(Icons.chevron_right_outlined),
                ),
              ],
            ),
            content: SizedBox(
              width: 280,
              child: GridView.builder(
                shrinkWrap: true,
                itemCount: 12,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: AppSpacing.sm,
                  crossAxisSpacing: AppSpacing.sm,
                  childAspectRatio: 2.1,
                ),
                itemBuilder: (_, idx) {
                  final monthNum = idx + 1;
                  final isFuture =
                      pickerYear == now.year && monthNum > now.month;
                  final isSelected = currentSelected != null &&
                      currentSelected.year == pickerYear &&
                      currentSelected.month == monthNum;
                  final label = DateFormat('MMM').format(
                    DateTime(pickerYear, monthNum),
                  );
                  return OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      backgroundColor: isSelected
                          ? scheme.primaryContainer
                          : scheme.surface,
                      foregroundColor: isSelected
                          ? scheme.primary
                          : (isFuture ? scheme.outline : scheme.onSurface),
                      side: BorderSide(
                        color: isSelected
                            ? scheme.primary
                            : scheme.outlineVariant,
                      ),
                      padding: EdgeInsets.zero,
                    ),
                    onPressed: isFuture
                        ? null
                        : () => Navigator.of(ctx)
                            .pop(DateTime(pickerYear, monthNum, 1)),
                    child: Text(label),
                  );
                },
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Cancel'),
              ),
            ],
          );
        },
      ),
    );
    if (picked != null) {
      onSelectMonth(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final activeMonth = selectedMonth ?? DateTime(now.year, now.month, 1);
    final isCurrentOrFuture = activeMonth.year > now.year ||
        (activeMonth.year == now.year && activeMonth.month >= now.month);
    final isActive = selectedMonth != null;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xs,
        vertical: AppSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(
          color: isActive ? scheme.primary : scheme.outlineVariant,
        ),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Previous month',
            visualDensity: VisualDensity.compact,
            onPressed: () => onSelectMonth(
              DateTime(activeMonth.year, activeMonth.month - 1, 1),
            ),
            icon: const Icon(Icons.chevron_left_outlined, size: 18),
          ),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadii.sm),
              onTap: () => _openMonthYearPicker(context),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs + 2),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.calendar_month_outlined,
                      size: 16,
                      color: isActive
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Flexible(
                      child: Text(
                        isActive
                            ? DateFormat('MMMM yyyy').format(activeMonth)
                            : DateFormat('MMM yyyy').format(activeMonth),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              color:
                                  isActive ? scheme.primary : scheme.onSurface,
                              fontFeatures: kTabularFigures,
                            ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (isActive)
            IconButton(
              tooltip: 'Clear month filter',
              visualDensity: VisualDensity.compact,
              onPressed: () => onSelectMonth(null),
              icon: Icon(
                Icons.close_outlined,
                size: 16,
                color: scheme.primary,
              ),
            ),
          IconButton(
            tooltip: 'Next month',
            visualDensity: VisualDensity.compact,
            onPressed: isCurrentOrFuture
                ? null
                : () => onSelectMonth(
                      DateTime(activeMonth.year, activeMonth.month + 1, 1),
                    ),
            icon: const Icon(Icons.chevron_right_outlined, size: 18),
          ),
        ],
      ),
    );
  }
}

class _MonthlyCashFlowCard extends StatelessWidget {
  const _MonthlyCashFlowCard({
    required this.items,
    required this.selectedMonth,
    required this.onSelectMonth,
  });

  final List<MonthlyCashFlow> items;
  final DateTime? selectedMonth;
  final ValueChanged<DateTime?> onSelectMonth;

  DateTime _parseMonthKey(String key) {
    final parts = key.split('-');
    return DateTime(int.parse(parts[0]), int.parse(parts[1]), 1);
  }

  @override
  Widget build(BuildContext context) {
    final finance = context.financeColors;
    final scheme = Theme.of(context).colorScheme;
    final rawMaxY = items.fold<double>(
      100,
      (prev, e) => math.max(prev, math.max(e.income, e.expense)),
    );
    final yInterval = _niceAxisInterval(rawMaxY);
    final chartMaxY = ((rawMaxY / yInterval).ceil() * yInterval).toDouble();

    final years = items.map((e) => e.monthKey.split('-').first).toSet();
    final showYear = years.length > 1;
    final newestFirst = items.reversed.toList(growable: false);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.xs,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Monthly cash flow',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _LegendDot(color: finance.income, label: 'Income'),
                    const SizedBox(width: AppSpacing.md),
                    _LegendDot(color: finance.expense, label: 'Expense'),
                  ],
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            if (items.isEmpty)
              SizedBox(
                height: 180,
                child: Center(
                  child: Text(
                    'No data in this period',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              )
            else ...[
              LayoutBuilder(
                builder: (context, constraints) {
                  const leftAxisWidth = 48.0;
                  final plotAvailable =
                      math.max(180.0, constraints.maxWidth - leftAxisWidth);
                  final perMonthWidth = items.length <= 4
                      ? plotAvailable / math.max(1, items.length)
                      : math.max(54.0, plotAvailable / items.length);
                  final chartWidth = math.max(
                    plotAvailable,
                    items.length * perMonthWidth,
                  );
                  final needsScroll = chartWidth > plotAvailable + 1;
                  final barWidth = (perMonthWidth * 0.24).clamp(8.0, 14.0);

                  final barChart = SizedBox(
                    width: chartWidth + leftAxisWidth,
                    height: 224,
                    child: Padding(
                      padding: const EdgeInsets.only(
                        top: AppSpacing.sm,
                        right: AppSpacing.sm,
                      ),
                      child: BarChart(
                        BarChartData(
                          minY: 0,
                          maxY: chartMaxY,
                          alignment: BarChartAlignment.spaceAround,
                          gridData: FlGridData(
                            show: true,
                            drawVerticalLine: false,
                            horizontalInterval: yInterval,
                            getDrawingHorizontalLine: (_) => FlLine(
                              color: scheme.outlineVariant,
                              strokeWidth: 1,
                            ),
                          ),
                          borderData: FlBorderData(show: false),
                          titlesData: FlTitlesData(
                            topTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false),
                            ),
                            rightTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false),
                            ),
                            leftTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                reservedSize: leftAxisWidth,
                                interval: yInterval,
                                getTitlesWidget: (val, meta) {
                                  if (val < 0 || val > chartMaxY + 0.001) {
                                    return const SizedBox.shrink();
                                  }
                                  return SideTitleWidget(
                                    meta: meta,
                                    space: 6,
                                    child: Text(
                                      CurrencyFormatter.formatCompact(val),
                                      maxLines: 1,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            fontSize: 10.5,
                                            fontFeatures: kTabularFigures,
                                          ),
                                    ),
                                  );
                                },
                              ),
                            ),
                            bottomTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                reservedSize: showYear ? 34 : 24,
                                getTitlesWidget: (val, meta) {
                                  final idx = val.toInt();
                                  if (idx < 0 || idx >= items.length) {
                                    return const SizedBox.shrink();
                                  }
                                  final dt =
                                      _parseMonthKey(items[idx].monthKey);
                                  final isSelected = selectedMonth != null &&
                                      selectedMonth!.year == dt.year &&
                                      selectedMonth!.month == dt.month;
                                  final label = showYear
                                      ? "${DateFormat('MMM').format(dt)}\n'${DateFormat('yy').format(dt)}"
                                      : DateFormat('MMM').format(dt);
                                  return SideTitleWidget(
                                    meta: meta,
                                    space: 6,
                                    child: Text(
                                      label,
                                      textAlign: TextAlign.center,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            fontSize: 10.5,
                                            height: 1.15,
                                            fontWeight: isSelected
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                            color: isSelected
                                                ? scheme.primary
                                                : scheme.onSurfaceVariant,
                                            fontFeatures: kTabularFigures,
                                          ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                          barTouchData: BarTouchData(
                            handleBuiltInTouches: true,
                            touchCallback: (event, response) {
                              if (event is FlTapUpEvent) {
                                final idx =
                                    response?.spot?.touchedBarGroupIndex ?? -1;
                                if (idx >= 0 && idx < items.length) {
                                  onSelectMonth(
                                    _parseMonthKey(items[idx].monthKey),
                                  );
                                }
                              }
                            },
                            touchTooltipData: BarTouchTooltipData(
                              fitInsideHorizontally: true,
                              fitInsideVertically: true,
                              getTooltipColor: (_) => scheme.inverseSurface,
                              tooltipRoundedRadius: AppRadii.sm,
                              getTooltipItem: (group, groupIdx, rod, rodIdx) {
                                final dt = _parseMonthKey(
                                  items[groupIdx].monthKey,
                                );
                                final label = rodIdx == 0 ? 'In' : 'Out';
                                return BarTooltipItem(
                                  '${DateFormat('MMM yyyy').format(dt)}\n$label ${CurrencyFormatter.format(rod.toY)}',
                                  TextStyle(
                                    color: scheme.onInverseSurface,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 11.5,
                                    fontFeatures: kTabularFigures,
                                  ),
                                );
                              },
                            ),
                          ),
                          barGroups: [
                            for (var i = 0; i < items.length; i++)
                              BarChartGroupData(
                                x: i,
                                barsSpace: 3,
                                barRods: [
                                  BarChartRodData(
                                    toY: items[i].income,
                                    color: finance.income,
                                    width: barWidth,
                                    borderRadius: const BorderRadius.vertical(
                                      top: Radius.circular(3),
                                    ),
                                  ),
                                  BarChartRodData(
                                    toY: items[i].expense,
                                    color: finance.expense,
                                    width: barWidth,
                                    borderRadius: const BorderRadius.vertical(
                                      top: Radius.circular(3),
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ),
                  );

                  if (needsScroll) {
                    return SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      reverse: true,
                      child: barChart,
                    );
                  }
                  return barChart;
                },
              ),
              const SizedBox(height: AppSpacing.md),
              Divider(height: 1, color: scheme.outlineVariant),
              // Clean ledger table instead of redundant stacked bordered cards.
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                child: Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: Text(
                        'Month',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ),
                    Expanded(
                      flex: 3,
                      child: Text(
                        'In',
                        textAlign: TextAlign.right,
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ),
                    Expanded(
                      flex: 3,
                      child: Text(
                        'Out',
                        textAlign: TextAlign.right,
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ),
                    Expanded(
                      flex: 3,
                      child: Text(
                        'Net',
                        textAlign: TextAlign.right,
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: scheme.outlineVariant),
              for (var i = 0; i < newestFirst.length; i++) ...[
                Builder(
                  builder: (context) {
                    final m = newestFirst[i];
                    final dt = _parseMonthKey(m.monthKey);
                    final isSelected = selectedMonth != null &&
                        selectedMonth!.year == dt.year &&
                        selectedMonth!.month == dt.month;
                    return InkWell(
                      onTap: () => onSelectMonth(isSelected ? null : dt),
                      child: Container(
                        color: isSelected
                            ? scheme.primaryContainer
                            : Colors.transparent,
                        padding: const EdgeInsets.symmetric(
                          vertical: AppSpacing.sm + 2,
                          horizontal: AppSpacing.xxs,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              flex: 3,
                              child: Text(
                                DateFormat('MMM yy').format(dt),
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      color: isSelected
                                          ? scheme.primary
                                          : scheme.onSurface,
                                      fontWeight: isSelected
                                          ? FontWeight.w600
                                          : FontWeight.w500,
                                      fontFeatures: kTabularFigures,
                                    ),
                              ),
                            ),
                            Expanded(
                              flex: 3,
                              child: Text(
                                CurrencyFormatter.formatCompact(m.income),
                                textAlign: TextAlign.right,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      color: finance.income,
                                      fontFeatures: kTabularFigures,
                                    ),
                              ),
                            ),
                            Expanded(
                              flex: 3,
                              child: Text(
                                CurrencyFormatter.formatCompact(m.expense),
                                textAlign: TextAlign.right,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      color: finance.expense,
                                      fontFeatures: kTabularFigures,
                                    ),
                              ),
                            ),
                            Expanded(
                              flex: 3,
                              child: Text(
                                CurrencyFormatter.formatCompact(m.net),
                                textAlign: TextAlign.right,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: m.net >= 0
                                          ? finance.income
                                          : finance.expense,
                                      fontFeatures: kTabularFigures,
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                if (i < newestFirst.length - 1)
                  Divider(height: 1, color: scheme.outlineVariant),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _BalanceTrendCard extends StatelessWidget {
  const _BalanceTrendCard({required this.points});

  final List<BalanceTrendPoint> points;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    if (points.length < 2) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Net worth trend',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpacing.lg),
              SizedBox(
                height: 140,
                child: Center(
                  child: Text(
                    points.isEmpty
                        ? 'No balance history yet'
                        : 'Current balance: ${CurrencyFormatter.format(points.first.balance)}',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontFeatures: kTabularFigures,
                        ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final minY = points.fold<double>(
      double.infinity,
      (prev, e) => math.min(prev, e.balance),
    );
    final maxY = points.fold<double>(
      double.negativeInfinity,
      (prev, e) => math.max(prev, e.balance),
    );
    final pad = ((maxY - minY).abs() * 0.15).clamp(100.0, double.infinity);
    final lineMinY = minY - pad;
    final lineMaxY = maxY + pad;
    final yInterval = _niceAxisInterval(lineMaxY - lineMinY);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Net worth trend',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.lg),
            SizedBox(
              height: 220,
              child: LineChart(
                  LineChartData(
                    minY: lineMinY,
                    maxY: lineMaxY,
                    borderData: FlBorderData(show: false),
                    gridData: FlGridData(
                      show: true,
                      drawVerticalLine: false,
                      horizontalInterval: yInterval,
                      getDrawingHorizontalLine: (_) => FlLine(
                        color: scheme.outlineVariant,
                        strokeWidth: 1,
                      ),
                    ),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      rightTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 52,
                          interval: yInterval,
                          getTitlesWidget: (val, meta) => SideTitleWidget(
                            meta: meta,
                            space: 6,
                            child: Text(
                              CurrencyFormatter.formatCompact(val),
                              maxLines: 1,
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(
                                    fontSize: 10.5,
                                    fontFeatures: kTabularFigures,
                                  ),
                            ),
                          ),
                        ),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 26,
                          interval: math
                              .max(1, (points.length / 4).ceil())
                              .toDouble(),
                          getTitlesWidget: (val, meta) {
                            final idx = val.toInt();
                            if (idx < 0 || idx >= points.length) {
                              return const SizedBox.shrink();
                            }
                            final dt = DateTime.fromMillisecondsSinceEpoch(
                              points[idx].dateMs,
                              isUtc: true,
                            ).toLocal();
                            return SideTitleWidget(
                              meta: meta,
                              space: 6,
                              child: Text(
                                DateFormat('d MMM').format(dt),
                                style: Theme.of(context)
                                    .textTheme
                                    .labelSmall
                                    ?.copyWith(
                                      fontSize: 10.5,
                                      fontFeatures: kTabularFigures,
                                    ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    lineTouchData: LineTouchData(
                      touchTooltipData: LineTouchTooltipData(
                        fitInsideHorizontally: true,
                        fitInsideVertically: true,
                        getTooltipColor: (_) => scheme.inverseSurface,
                        tooltipRoundedRadius: AppRadii.sm,
                        getTooltipItems: (spots) => spots.map((s) {
                          final idx = s.x.toInt().clamp(0, points.length - 1);
                          final dt = DateTime.fromMillisecondsSinceEpoch(
                            points[idx].dateMs,
                            isUtc: true,
                          ).toLocal();
                          return LineTooltipItem(
                            '${DateFormat('d MMM y').format(dt)}\n${CurrencyFormatter.format(s.y)}',
                            TextStyle(
                              color: scheme.onInverseSurface,
                              fontWeight: FontWeight.w600,
                              fontSize: 11.5,
                              fontFeatures: kTabularFigures,
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    lineBarsData: [
                      LineChartBarData(
                        spots: [
                          for (var i = 0; i < points.length; i++)
                            FlSpot(i.toDouble(), points[i].balance),
                        ],
                        isCurved: false,
                        color: scheme.primary,
                        barWidth: 2,
                        dotData: FlDotData(show: points.length <= 12),
                        belowBarData: BarAreaData(show: false),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: AppSpacing.xs + 2),
        Text(label, style: Theme.of(context).textTheme.labelSmall),
      ],
    );
  }
}
