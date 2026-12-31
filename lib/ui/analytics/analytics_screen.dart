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
                          selected: period == p,
                          onSelected: (_) {
                            setState(() => _touchedPieIndex = -1);
                            ref.read(analyticsPeriodProvider.notifier).state = p;
                          },
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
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
                        ),
                      ),
                    ],
                  )
                else ...[
                  categoryCard,
                  const SizedBox(height: 16),
                  _MonthlyCashFlowCard(items: snapshot.monthlyCashFlow),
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
    final title = record.payee?.isNotEmpty == true
        ? record.payee!
        : (record.note?.isNotEmpty == true
            ? record.note!
            : (account?.name ?? 'Transaction'));

    final subtitleParts = <String>[
      DateFormat('d MMM y, HH:mm').format(record.dateTimeLocal),
      if (account != null) account!.name,
      if (record.paymentType != null && record.paymentType!.isNotEmpty)
        record.paymentType!,
      if (record.payee?.isNotEmpty == true &&
          record.note != null &&
          record.note!.isNotEmpty)
        record.note!,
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

class _MonthlyCashFlowCard extends StatelessWidget {
  const _MonthlyCashFlowCard({required this.items});

  final List<MonthlyCashFlow> items;

  @override
  Widget build(BuildContext context) {
    final finance = context.financeColors;
    final maxY = items.fold<double>(
      100,
      (prev, e) => math.max(prev, math.max(e.income, e.expense)),
    );

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Monthly Cash Flow',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                Row(
                  children: [
                    _LegendDot(color: finance.income, label: 'Income'),
                    const SizedBox(width: 10),
                    _LegendDot(color: finance.expense, label: 'Expense'),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 20),
            if (items.isEmpty)
              const SizedBox(
                height: 220,
                child: Center(
                  child: Text('No income or expense data in this period.'),
                ),
              )
            else
              SizedBox(
                height: 260,
                child: BarChart(
                  BarChartData(
                    maxY: maxY * 1.15,
                    gridData: FlGridData(
                      show: true,
                      drawVerticalLine: false,
                      horizontalInterval: maxY / 4,
                      getDrawingHorizontalLine: (_) => FlLine(
                        color: Theme.of(context)
                            .colorScheme
                            .outlineVariant
                            .withValues(alpha: 0.35),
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
                          reservedSize: 58,
                          getTitlesWidget: (val, _) => Text(
                            CurrencyFormatter.formatCompact(val),
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        ),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 28,
                          getTitlesWidget: (val, _) {
                            final idx = val.toInt();
                            if (idx < 0 || idx >= items.length) {
                              return const SizedBox.shrink();
                            }
                            final parts = items[idx].monthKey.split('-');
                            final dt = DateTime(
                              int.parse(parts[0]),
                              int.parse(parts[1]),
                            );
                            return Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                DateFormat('MMM yy').format(dt),
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    barTouchData: BarTouchData(
                      touchTooltipData: BarTouchTooltipData(
                        getTooltipItem: (group, groupIdx, rod, rodIdx) {
                          final label = rodIdx == 0 ? 'Income' : 'Expense';
                          return BarTooltipItem(
                            '$label\n${CurrencyFormatter.format(rod.toY)}',
                            const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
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
                              width: items.length > 8 ? 8 : 14,
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(4),
                              ),
                            ),
                            BarChartRodData(
                              toY: items[i].expense,
                              color: finance.expense,
                              width: items.length > 8 ? 8 : 14,
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(4),
                              ),
                            ),
                          ],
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
                    minY: minY - pad,
                    maxY: maxY + pad,
                    borderData: FlBorderData(show: false),
                    gridData: FlGridData(
                      show: true,
                      drawVerticalLine: false,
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
                          reservedSize: 62,
                          getTitlesWidget: (val, _) => Text(
                            CurrencyFormatter.formatCompact(val),
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        ),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 28,
                          interval: math
                              .max(1, (points.length / 5).floor())
                              .toDouble(),
                          getTitlesWidget: (val, _) {
                            final idx = val.toInt();
                            if (idx < 0 || idx >= points.length) {
                              return const SizedBox.shrink();
                            }
                            final dt = DateTime.fromMillisecondsSinceEpoch(
                              points[idx].dateMs,
                              isUtc: true,
                            ).toLocal();
                            return Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                DateFormat('d MMM').format(dt),
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    lineTouchData: LineTouchData(
                      touchTooltipData: LineTouchTooltipData(
                        getTooltipItems: (spots) => spots.map((s) {
                          final idx = s.x.toInt().clamp(0, points.length - 1);
                          final dt = DateTime.fromMillisecondsSinceEpoch(
                            points[idx].dateMs,
                            isUtc: true,
                          ).toLocal();
                          return LineTooltipItem(
                            '${DateFormat('d MMM y').format(dt)}\n${CurrencyFormatter.format(s.y)}',
                            const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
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
