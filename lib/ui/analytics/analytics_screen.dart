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
      appBar: AppBar(title: const Text('Analytics & Reports')),
      body: snapshotAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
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
                // Toggle inline records under this subcategory.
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
            padding: EdgeInsets.fromLTRB(
              isWide ? 24 : 16,
              8,
              isWide ? 24 : 16,
              48,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final p in AnalyticsPeriod.values) ...[
                        ChoiceChip(
                          label: Text(p.label),
                          selected: selectedMonth == null && period == p,
                          onSelected: (_) {
                            setState(() => _touchedPieIndex = -1);
                            ref.read(selectedAnalyticsMonthProvider.notifier)
                                .state = null;
                            ref.read(analyticsPeriodProvider.notifier).state = p;
                          },
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                _MonthNavigatorBar(
                  selectedMonth: selectedMonth,
                  onSelectMonth: selectSpecificMonth,
                ),
                const SizedBox(height: 16),
                _SummaryKpiRow(summary: snapshot.summary),
                const SizedBox(height: 16),
                if (isWide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: categoryCard),
                      const SizedBox(width: 16),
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
                  const SizedBox(height: 16),
                  _MonthlyCashFlowCard(
                    items: snapshot.monthlyCashFlow,
                    selectedMonth: selectedMonth,
                    onSelectMonth: selectSpecificMonth,
                  ),
                ],
                const SizedBox(height: 16),
                _BalanceTrendCard(points: snapshot.balanceTrend),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _SummaryKpiRow extends StatelessWidget {
  const _SummaryKpiRow({required this.summary});

  final PeriodSummary summary;

  @override
  Widget build(BuildContext context) {
    final finance = context.financeColors;
    final savingsRate = summary.income > 0
        ? ((summary.net / summary.income) * 100).clamp(-999, 100)
        : 0.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final tiles = [
          _KpiTile(
            label: 'Income',
            value: CurrencyFormatter.format(summary.income),
            color: finance.income,
            icon: Icons.south_west_rounded,
          ),
          _KpiTile(
            label: 'Expense',
            value: CurrencyFormatter.format(summary.expense),
            color: finance.expense,
            icon: Icons.north_east_rounded,
          ),
          _KpiTile(
            label: 'Net Cash Flow',
            value: CurrencyFormatter.format(summary.net, showSign: true),
            color: summary.net >= 0 ? finance.income : finance.expense,
            icon: Icons.trending_up_rounded,
          ),
          _KpiTile(
            label: 'Savings Rate',
            value: '${savingsRate.toStringAsFixed(1)}%',
            color: Theme.of(context).colorScheme.primary,
            icon: Icons.savings_outlined,
          ),
        ];

        if (constraints.maxWidth >= 720) {
          return Row(
            children: [
              for (var i = 0; i < tiles.length; i++) ...[
                Expanded(child: tiles[i]),
                if (i < tiles.length - 1) const SizedBox(width: 12),
              ],
            ],
          );
        }

        return Column(
          children: [
            Row(
              children: [
                Expanded(child: tiles[0]),
                const SizedBox(width: 10),
                Expanded(child: tiles[1]),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: tiles[2]),
                const SizedBox(width: 10),
                Expanded(child: tiles[3]),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _KpiTile extends StatelessWidget {
  const _KpiTile({
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
  });

  final String label;
  final String value;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 165),
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 16, color: color),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                value,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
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
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  isDrilledDown
                      ? '${selectedParent!.name} · Subcategories'
                      : (breakdownType == 'income'
                          ? 'Income by Category'
                          : 'Spending by Category'),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'expense', label: Text('Expense')),
                    ButtonSegment(value: 'income', label: Text('Income')),
                  ],
                  selected: {breakdownType},
                  onSelectionChanged: (s) => onTypeChanged(s.first),
                  style: const ButtonStyle(
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (isDrilledDown)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        TextButton.icon(
                          onPressed: onBackToCategories,
                          icon: const Icon(Icons.arrow_back, size: 16),
                          label: const Text('All Categories'),
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                        ),
                        const Icon(Icons.chevron_right, size: 16),
                        Flexible(
                          child: Text(
                            selectedParent!.name,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Text(
                        'Click any subcategory or slice to view its records.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                      ),
                    ),
                  ],
                ),
              )
            else if (items.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'Click any category or slice to view its subcategories.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                ),
              ),
            const SizedBox(height: 8),
            if (isLoading)
              const SizedBox(
                height: 220,
                child: Center(child: CircularProgressIndicator()),
              )
            else if (items.isEmpty || total <= 0)
              SizedBox(
                height: 180,
                child: Center(
                  child: Text(
                    isDrilledDown
                        ? 'No subcategory transactions in this period.'
                        : 'No ${breakdownType}s recorded in this period.',
                  ),
                ),
              )
            else ...[
              SizedBox(
                height: 220,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    PieChart(
                      PieChartData(
                        centerSpaceRadius: 58,
                        sectionsSpace: 2,
                        pieTouchData: PieTouchData(
                          touchCallback: (event, response) {
                            final idx =
                                response?.touchedSection?.touchedSectionIndex ??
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
                              color: _sliceColor(items[i], i, isDrilledDown),
                              value: items[i].total,
                              radius: touchedIndex == i ||
                                      (isDrilledDown &&
                                          items[i].categoryId ==
                                              expandedSubcategoryId)
                                  ? 64
                                  : 54,
                              title: (items[i].total / total) >= 0.08
                                  ? '${((items[i].total / total) * 100).toStringAsFixed(0)}%'
                                  : '',
                              titleStyle: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                        ],
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          isDrilledDown ? 'Category Total' : 'Total',
                          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                        ),
                        Text(
                          CurrencyFormatter.formatCompact(total),
                          style:
                              Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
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
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: color.withValues(alpha: 0.16),
                  foregroundColor: color,
                  child: Icon(
                    AppConstants.iconForKey(item.iconKey),
                    size: 17,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              item.categoryName,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                          Text(
                            '${percent.toStringAsFixed(1)}%  ',
                            style: Theme.of(context)
                                .textTheme
                                .labelSmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                          Text(
                            CurrencyFormatter.format(item.total),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                          if (onTap != null)
                            Padding(
                              padding: const EdgeInsets.only(left: 4),
                              child: Icon(
                                isDrilledDown
                                    ? (isExpanded
                                        ? Icons.expand_less
                                        : Icons.expand_more)
                                    : Icons.chevron_right,
                                size: 18,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        !isDrilledDown && item.subcategoryCount > 0
                            ? '${item.subcategoryCount} ${item.subcategoryCount == 1 ? 'subcategory' : 'subcategories'} · ${item.count} txns'
                            : '${item.count} ${item.count == 1 ? 'transaction' : 'transactions'}',
                        style: Theme.of(context)
                            .textTheme
                            .labelSmall
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                      const SizedBox(height: 4),
                      LinearProgressIndicator(
                        value: ratio,
                        minHeight: 5,
                        borderRadius: BorderRadius.circular(4),
                        color: color,
                        backgroundColor: scheme.surfaceContainerHighest,
                      ),
                    ],
                  ),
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
      margin: const EdgeInsets.fromLTRB(22, 2, 6, 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border(
          left: BorderSide(color: accentColor, width: 3),
        ),
      ),
      child: recordsAsync.when(
        loading: () => const Padding(
          padding: EdgeInsets.all(14),
          child: Center(
            child: SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        ),
        error: (e, _) => Padding(
          padding: const EdgeInsets.all(12),
          child: Text('Failed to load records: $e'),
        ),
        data: (records) {
          if (records.isEmpty) {
            return const Padding(
              padding: EdgeInsets.all(12),
              child: Text('No records found in this period.'),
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
                  Divider(
                    height: 1,
                    indent: 14,
                    endIndent: 14,
                    color: scheme.outlineVariant.withValues(alpha: 0.4),
                  ),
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
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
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
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitleParts.join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                  ),
                  if (showDescriptionLine)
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
                  if (record.labelList.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Wrap(
                        spacing: 4,
                        children: [
                          for (final tag in record.labelList.take(3))
                            Text(
                              '#$tag',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(color: scheme.primary),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              CurrencyFormatter.format(
                record.signedAmount,
                currency: account?.currency ?? AppConstants.defaultCurrency,
                showSign: true,
              ),
              style: TextStyle(
                color: amountColor,
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Computes a clean, human-readable axis interval (1, 2, 5 × 10^n) so Y-axis
/// labels never crowd or repeat on mobile charts.
double _niceAxisInterval(double span, {int targetTicks = 4}) {
  if (span <= 0) return 100;
  final rough = span / targetTicks;
  final magnitude = math.pow(10, (math.log(rough) / math.ln10).floor()).toDouble();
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
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                Text(
                  '$pickerYear',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                IconButton(
                  tooltip: 'Next year',
                  onPressed: pickerYear >= now.year
                      ? null
                      : () => setDialogState(() => pickerYear++),
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ],
            ),
            content: SizedBox(
              width: 300,
              child: GridView.builder(
                shrinkWrap: true,
                itemCount: 12,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 2.0,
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
                  return FilledButton.tonal(
                    style: FilledButton.styleFrom(
                      backgroundColor: isSelected
                          ? scheme.primary
                          : scheme.surfaceContainerHigh,
                      foregroundColor: isSelected
                          ? scheme.onPrimary
                          : (isFuture
                              ? scheme.onSurface.withValues(alpha: 0.3)
                              : scheme.onSurface),
                      padding: EdgeInsets.zero,
                    ),
                    onPressed: isFuture
                        ? null
                        : () => Navigator.of(ctx)
                            .pop(DateTime(pickerYear, monthNum, 1)),
                    child: Text(
                      label,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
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
    final isCurrentOrFuture =
        activeMonth.year > now.year ||
        (activeMonth.year == now.year && activeMonth.month >= now.month);
    final isActive = selectedMonth != null;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: isActive
            ? scheme.primaryContainer.withValues(alpha: 0.65)
            : (Theme.of(context).cardTheme.color ?? scheme.surface),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isActive
              ? scheme.primary.withValues(alpha: 0.6)
              : scheme.outlineVariant.withValues(alpha: 0.45),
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
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => _openMonthYearPicker(context),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.calendar_month_outlined,
                      size: 17,
                      color: isActive
                          ? scheme.onPrimaryContainer
                          : scheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        isActive
                            ? DateFormat('MMMM yyyy').format(activeMonth)
                            : 'Inspect specific month (${DateFormat('MMM yyyy').format(activeMonth)})',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                          color: isActive
                              ? scheme.onPrimaryContainer
                              : scheme.onSurface,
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
                Icons.close_rounded,
                size: 18,
                color: scheme.onPrimaryContainer,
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
            icon: const Icon(Icons.chevron_right_rounded),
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
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Monthly Cash Flow',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _LegendDot(color: finance.income, label: 'Income'),
                    const SizedBox(width: 10),
                    _LegendDot(color: finance.expense, label: 'Expense'),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 18),
            if (items.isEmpty)
              const SizedBox(
                height: 200,
                child: Center(
                  child: Text('No income or expense data in this period.'),
                ),
              )
            else ...[
              LayoutBuilder(
                builder: (context, constraints) {
                  // Reserve space for fixed Y-axis labels, then allow horizontal
                  // scrolling for the bars when there are too many months for mobile.
                  const leftAxisWidth = 52.0;
                  final plotAvailable =
                      math.max(180.0, constraints.maxWidth - leftAxisWidth);
                  final perMonthWidth = items.length <= 4
                      ? plotAvailable / math.max(1, items.length)
                      : math.max(58.0, plotAvailable / items.length);
                  final chartWidth = math.max(
                    plotAvailable,
                    items.length * perMonthWidth,
                  );
                  final needsScroll = chartWidth > plotAvailable + 1;
                  final barWidth = (perMonthWidth * 0.28).clamp(9.0, 18.0);

                  final barChart = SizedBox(
                    width: chartWidth + leftAxisWidth,
                    height: 260,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 10, right: 10),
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
                              color: scheme.outlineVariant.withValues(alpha: 0.35),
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
                                            color: scheme.onSurfaceVariant,
                                          ),
                                    ),
                                  );
                                },
                              ),
                            ),
                            bottomTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                reservedSize: showYear ? 38 : 28,
                                getTitlesWidget: (val, meta) {
                                  final idx = val.toInt();
                                  if (idx < 0 || idx >= items.length) {
                                    return const SizedBox.shrink();
                                  }
                                  final dt = _parseMonthKey(items[idx].monthKey);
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
                                            fontSize: 11,
                                            height: 1.1,
                                            fontWeight: isSelected
                                                ? FontWeight.w800
                                                : FontWeight.w600,
                                            color: isSelected
                                                ? scheme.primary
                                                : scheme.onSurfaceVariant,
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
                              tooltipRoundedRadius: 10,
                              getTooltipItem: (group, groupIdx, rod, rodIdx) {
                                final dt = _parseMonthKey(
                                  items[groupIdx].monthKey,
                                );
                                final label = rodIdx == 0 ? 'Income' : 'Expense';
                                return BarTooltipItem(
                                  '${DateFormat('MMM yyyy').format(dt)}\n$label: ${CurrencyFormatter.format(rod.toY)}',
                                  TextStyle(
                                    color: scheme.onInverseSurface,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 11.5,
                                  ),
                                );
                              },
                            ),
                          ),
                          barGroups: [
                            for (var i = 0; i < items.length; i++)
                              BarChartGroupData(
                                x: i,
                                barsSpace: 4,
                                barRods: [
                                  BarChartRodData(
                                    toY: items[i].income,
                                    color: finance.income,
                                    width: barWidth,
                                    borderRadius: const BorderRadius.vertical(
                                      top: Radius.circular(5),
                                    ),
                                  ),
                                  BarChartRodData(
                                    toY: items[i].expense,
                                    color: finance.expense,
                                    width: barWidth,
                                    borderRadius: const BorderRadius.vertical(
                                      top: Radius.circular(5),
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ),
                  );

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (needsScroll)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(
                            'Swipe horizontally to see all months · Tap a bar or row to inspect',
                            style: Theme.of(context)
                                .textTheme
                                .labelSmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ),
                      if (needsScroll)
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          reverse: true,
                          child: barChart,
                        )
                      else
                        barChart,
                    ],
                  );
                },
              ),

              const SizedBox(height: 16),
              const Divider(height: 1),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Month-wise Split',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: scheme.onSurfaceVariant,
                        ),
                  ),
                  Text(
                    'Tap a month to inspect',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              for (final m in newestFirst) ...[
                Builder(
                  builder: (context) {
                    final dt = _parseMonthKey(m.monthKey);
                    final isSelected = selectedMonth != null &&
                        selectedMonth!.year == dt.year &&
                        selectedMonth!.month == dt.month;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Material(
                        color: isSelected
                            ? scheme.primaryContainer.withValues(alpha: 0.55)
                            : scheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(12),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () =>
                              onSelectMonth(isSelected ? null : dt),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isSelected
                                    ? scheme.primary
                                    : scheme.outlineVariant
                                        .withValues(alpha: 0.35),
                                width: isSelected ? 1.5 : 1,
                              ),
                            ),
                            child: Column(
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          DateFormat('MMM yyyy').format(dt),
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 13.5,
                                          ),
                                        ),
                                        if (isSelected) ...[
                                          const SizedBox(width: 6),
                                          Icon(
                                            Icons.check_circle_rounded,
                                            size: 15,
                                            color: scheme.primary,
                                          ),
                                        ],
                                      ],
                                    ),
                                    Text(
                                      'Net ${CurrencyFormatter.formatCompact(m.net)}',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 12.5,
                                        color: m.net >= 0
                                            ? finance.income
                                            : finance.expense,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 5),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        'In: ${CurrencyFormatter.format(m.income)}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: finance.income,
                                          fontWeight: FontWeight.w600,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Out: ${CurrencyFormatter.format(m.expense)}',
                                        textAlign: TextAlign.end,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: finance.expense,
                                          fontWeight: FontWeight.w600,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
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
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Net Worth Trend',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 18),
            if (points.length < 2)
              SizedBox(
                height: 160,
                child: Center(
                  child: Text(
                    points.isEmpty
                        ? 'No balance history yet.'
                        : 'Current balance: ${CurrencyFormatter.format(points.first.balance)} (add records across dates to see trend line).',
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            else
              SizedBox(
                height: 240,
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
                        color: scheme.outlineVariant.withValues(alpha: 0.35),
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
                          reservedSize: 54,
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
                                    color: scheme.onSurfaceVariant,
                                  ),
                            ),
                          ),
                        ),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 30,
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
                                      color: scheme.onSurfaceVariant,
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
                        isCurved: true,
                        preventCurveOverShooting: true,
                        color: scheme.primary,
                        barWidth: 3,
                        dotData: FlDotData(show: points.length <= 20),
                        belowBarData: BarAreaData(
                          show: true,
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              scheme.primary.withValues(alpha: 0.25),
                              scheme.primary.withValues(alpha: 0.0),
                            ],
                          ),
                        ),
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
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(label, style: Theme.of(context).textTheme.labelSmall),
      ],
    );
  }
}
