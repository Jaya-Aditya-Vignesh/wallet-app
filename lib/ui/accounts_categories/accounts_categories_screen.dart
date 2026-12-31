import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants.dart';
import '../../core/currency_formatter.dart';
import '../../core/theme.dart';
import '../../data/models/account.dart';
import '../../data/models/category.dart';
import '../../providers/app_providers.dart';

class AccountsCategoriesScreen extends ConsumerStatefulWidget {
  const AccountsCategoriesScreen({super.key});

  @override
  ConsumerState<AccountsCategoriesScreen> createState() =>
      _AccountsCategoriesScreenState();
}

class _AccountsCategoriesScreenState
    extends ConsumerState<AccountsCategoriesScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  String _categoryTypeFilter = 'expense';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _organizeCategories() async {
    final result = await ref
        .read(appServicesProvider)
        .categoryDao
        .organizeIntoWalletHierarchy();
    bumpDataRevision(ref);
    if (!mounted) return;
    final msg = (result.parentsCreated == 0 && result.subcategoriesLinked == 0)
        ? 'Categories are already grouped'
        : 'Grouped ${result.subcategoriesLinked} subcategories into '
            '${result.parentsCreated} parent groups';
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final hPad = AppSpacing.pagePadding(width);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Accounts & Categories'),
        actions: [
          if (_tabController.index == 1)
            TextButton.icon(
              onPressed: _organizeCategories,
              icon: const Icon(Icons.folder_copy_outlined, size: 16),
              label: const Text('Group'),
            ),
          SizedBox(width: hPad),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Accounts', height: 42),
            Tab(text: 'Categories', height: 42),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'mgr-add-fab',
        onPressed: () {
          if (_tabController.index == 0) {
            _showAccountDialog();
          } else {
            _showCategoryDialog(defaultType: _categoryTypeFilter);
          }
        },
        icon: const Icon(Icons.add_outlined, size: 20),
        label: Text(
          _tabController.index == 0 ? 'Add account' : 'Add category',
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _AccountsTab(onEdit: (a) => _showAccountDialog(existing: a)),
          _CategoriesTab(
            typeFilter: _categoryTypeFilter,
            onTypeChanged: (t) => setState(() => _categoryTypeFilter = t),
            onEdit: (c) => _showCategoryDialog(
              existing: c,
              defaultType: _categoryTypeFilter,
            ),
            onAddSubcategory: (parent) => _showCategoryDialog(
              defaultType: parent.type,
              initialParentId: parent.id,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showAccountDialog({Account? existing}) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final initialCtrl = TextEditingController(
      text: existing == null
          ? '0'
          : (existing.initialBalance % 1 == 0
              ? existing.initialBalance.toStringAsFixed(0)
              : existing.initialBalance.toStringAsFixed(2)),
    );
    var type = existing?.type ?? 'bank';
    var currency = existing?.currency ?? AppConstants.defaultCurrency;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'New account' : 'Edit account'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameCtrl,
                    autofocus: true,
                    decoration: const InputDecoration(
                      labelText: 'Name',
                      hintText: 'e.g., Main Bank, Cash',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  DropdownButtonFormField<String>(
                    initialValue: AppConstants.accountTypes.contains(type)
                        ? type
                        : 'bank',
                    decoration: const InputDecoration(labelText: 'Type'),
                    items: [
                      for (final t in AppConstants.accountTypes)
                        DropdownMenuItem(
                          value: t,
                          child: Row(
                            children: [
                              Icon(AppConstants.accountTypeIcons[t], size: 17),
                              const SizedBox(width: AppSpacing.sm),
                              Text(AppConstants.accountTypeLabels[t] ?? t),
                            ],
                          ),
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) setDialogState(() => type = v);
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: AppConstants.supportedCurrencies
                                  .contains(currency)
                              ? currency
                              : AppConstants.defaultCurrency,
                          decoration:
                              const InputDecoration(labelText: 'Currency'),
                          items: [
                            for (final c in AppConstants.supportedCurrencies)
                              DropdownMenuItem(value: c, child: Text(c)),
                          ],
                          onChanged: (v) {
                            if (v != null) setDialogState(() => currency = v);
                          },
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: TextField(
                          controller: initialCtrl,
                          textAlign: TextAlign.right,
                          style: const TextStyle(fontFeatures: kTabularFigures),
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                            signed: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Opening balance',
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          actions: [
            if (existing != null)
              TextButton(
                onPressed: () async {
                  await ref
                      .read(appServicesProvider)
                      .accountDao
                      .softDelete(existing.id);
                  bumpDataRevision(ref);
                  if (ctx.mounted) Navigator.of(ctx).pop(false);
                },
                style: TextButton.styleFrom(
                  foregroundColor: Theme.of(ctx).colorScheme.error,
                ),
                child: const Text('Delete'),
              ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (nameCtrl.text.trim().isEmpty) return;
                Navigator.of(ctx).pop(true);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    if (saved == true) {
      final dao = ref.read(appServicesProvider).accountDao;
      final initBal =
          double.tryParse(initialCtrl.text.replaceAll(',', '').trim()) ?? 0.0;
      if (existing == null) {
        await dao.create(
          name: nameCtrl.text,
          type: type,
          currency: currency,
          initialBalance: initBal,
        );
      } else {
        await dao.update(
          existing.copyWith(
            name: nameCtrl.text,
            type: type,
            currency: currency,
            initialBalance: initBal,
          ),
        );
      }
      bumpDataRevision(ref);
    }

    nameCtrl.dispose();
    initialCtrl.dispose();
  }

  Future<void> _showCategoryDialog({
    Category? existing,
    required String defaultType,
    String? initialParentId,
  }) async {
    final allCategories = ref.read(categoriesProvider).valueOrNull ?? const [];
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    var type = existing?.type ?? defaultType;
    var parentId = existing?.parentId ?? initialParentId;
    var colorHex =
        existing?.color ?? AppConstants.categoryColorHexPalette.first;
    var iconKey = existing?.icon ?? 'other';

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final scheme = Theme.of(ctx).colorScheme;
          final possibleParents = allCategories
              .where((c) =>
                  c.type == type && !c.isSubcategory && c.id != existing?.id)
              .toList();
          if (parentId != null &&
              !possibleParents.any((p) => p.id == parentId)) {
            parentId = null;
          }

          return AlertDialog(
            title: Text(existing == null ? 'New category' : 'Edit category'),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'expense', label: Text('Expense')),
                        ButtonSegment(value: 'income', label: Text('Income')),
                      ],
                      showSelectedIcon: false,
                      selected: {type},
                      onSelectionChanged: (s) => setDialogState(() {
                        type = s.first;
                        parentId = null;
                      }),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextField(
                      controller: nameCtrl,
                      autofocus: true,
                      decoration: const InputDecoration(
                        labelText: 'Name',
                        hintText: 'e.g., Groceries, Salary',
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    DropdownButtonFormField<String?>(
                      key: ValueKey('parent-$type-${parentId ?? 'none'}'),
                      initialValue: parentId,
                      decoration: const InputDecoration(
                        labelText: 'Parent category',
                      ),
                      items: [
                        const DropdownMenuItem(
                          value: null,
                          child: Text('None (top-level)'),
                        ),
                        for (final p in possibleParents)
                          DropdownMenuItem(value: p.id, child: Text(p.name)),
                      ],
                      onChanged: (v) => setDialogState(() => parentId = v),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      'Color',
                      style: Theme.of(ctx).textTheme.labelLarge,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.sm,
                      children: [
                        for (final hex in AppConstants.categoryColorHexPalette)
                          InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => setDialogState(() => colorHex = hex),
                            child: Container(
                              width: 26,
                              height: 26,
                              decoration: BoxDecoration(
                                color: AppConstants.parseColorHex(hex),
                                shape: BoxShape.circle,
                                border: colorHex == hex
                                    ? Border.all(
                                        color: scheme.onSurface,
                                        width: 2,
                                      )
                                    : null,
                              ),
                              child: colorHex == hex
                                  ? const Icon(
                                      Icons.check_outlined,
                                      color: Colors.white,
                                      size: 14,
                                    )
                                  : null,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      'Icon',
                      style: Theme.of(ctx).textTheme.labelLarge,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Wrap(
                      spacing: AppSpacing.xs + 2,
                      runSpacing: AppSpacing.xs + 2,
                      children: [
                        for (final entry in AppConstants.categoryIcons.entries)
                          Tooltip(
                            message: entry.key[0].toUpperCase() +
                                entry.key.substring(1),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(AppRadii.sm),
                              onTap: () =>
                                  setDialogState(() => iconKey = entry.key),
                              child: Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: iconKey == entry.key
                                      ? scheme.primaryContainer
                                      : scheme.surfaceContainerLow,
                                  borderRadius:
                                      BorderRadius.circular(AppRadii.sm),
                                  border: Border.all(
                                    color: iconKey == entry.key
                                        ? scheme.primary
                                        : scheme.outlineVariant,
                                  ),
                                ),
                                child: Icon(
                                  entry.value,
                                  size: 18,
                                  color: iconKey == entry.key
                                      ? scheme.primary
                                      : scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              if (existing != null)
                TextButton(
                  onPressed: () async {
                    await ref
                        .read(appServicesProvider)
                        .categoryDao
                        .softDelete(existing.id);
                    bumpDataRevision(ref);
                    if (ctx.mounted) Navigator.of(ctx).pop(false);
                  },
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(ctx).colorScheme.error,
                  ),
                  child: const Text('Delete'),
                ),
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  if (nameCtrl.text.trim().isEmpty) return;
                  Navigator.of(ctx).pop(true);
                },
                child: const Text('Save'),
              ),
            ],
          );
        },
      ),
    );

    if (saved == true) {
      final dao = ref.read(appServicesProvider).categoryDao;
      if (existing == null) {
        await dao.create(
          name: nameCtrl.text,
          type: type,
          parentId: parentId,
          color: colorHex,
          icon: iconKey,
        );
      } else {
        await dao.update(
          existing.copyWith(
            name: nameCtrl.text,
            type: type,
            parentId: parentId,
            clearParentId: parentId == null,
            color: colorHex,
            icon: iconKey,
          ),
        );
      }
      bumpDataRevision(ref);
    }

    nameCtrl.dispose();
  }
}

class _AccountsTab extends ConsumerWidget {
  const _AccountsTab({required this.onEdit});

  final ValueChanged<Account> onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accountsAsync = ref.watch(accountsWithBalancesProvider);
    final scheme = Theme.of(context).colorScheme;
    final hPad = AppSpacing.pagePadding(MediaQuery.sizeOf(context).width);

    return accountsAsync.when(
      loading: () => const Center(
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
      error: (e, _) => Center(child: Text('Error: $e')),
      data: (items) {
        if (items.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xxl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.account_balance_outlined,
                    size: 36,
                    color: scheme.outline,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    'No accounts yet',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ],
              ),
            ),
          );
        }

        final totalBalance =
            items.fold<double>(0.0, (sum, item) => sum + item.balance);

        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints:
                const BoxConstraints(maxWidth: AppSpacing.maxListWidth),
            child: ListView(
              padding: EdgeInsets.fromLTRB(hPad, AppSpacing.lg, hPad, 96),
              children: [
                // Flat summary card matching Dashboard signature style.
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Combined balance',
                                style: Theme.of(context).textTheme.labelLarge,
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                CurrencyFormatter.format(totalBalance),
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineMedium
                                    ?.copyWith(fontFeatures: kTabularFigures),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '${items.length} ${items.length == 1 ? 'account' : 'accounts'}',
                          style:
                              Theme.of(context).textTheme.labelMedium?.copyWith(
                                    fontFeatures: kTabularFigures,
                                  ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                // Grouped ledger list card instead of separate stacked cards.
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (var i = 0; i < items.length; i++) ...[
                        Builder(
                          builder: (context) {
                            final item = items[i];
                            final acc = item.account;
                            final icon = AppConstants.accountTypeIcons[acc.type] ??
                                Icons.wallet_outlined;
                            final typeLabel =
                                AppConstants.accountTypeLabels[acc.type] ??
                                    acc.type;

                            return InkWell(
                              onTap: () => onEdit(acc),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.lg,
                                  vertical: AppSpacing.md + 2,
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 32,
                                      height: 32,
                                      decoration: BoxDecoration(
                                        color: scheme.surfaceContainerLow,
                                        borderRadius:
                                            BorderRadius.circular(AppRadii.sm),
                                      ),
                                      child: Icon(
                                        icon,
                                        size: 17,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.md),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            acc.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodyMedium
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w500,
                                                ),
                                          ),
                                          const SizedBox(height: AppSpacing.xxs),
                                          Text(
                                            '$typeLabel · Open ${CurrencyFormatter.format(acc.initialBalance, currency: acc.currency)}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelSmall
                                                ?.copyWith(
                                                  fontFeatures: kTabularFigures,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.md),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          CurrencyFormatter.format(
                                            item.balance,
                                            currency: acc.currency,
                                          ),
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w600,
                                                color: item.balance < 0
                                                    ? context
                                                        .financeColors.expense
                                                    : scheme.onSurface,
                                                fontFeatures: kTabularFigures,
                                              ),
                                        ),
                                        const SizedBox(height: AppSpacing.xxs),
                                        Text(
                                          acc.currency,
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelSmall,
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                        if (i < items.length - 1)
                          const Divider(height: 1, indent: 60),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _CategoriesTab extends ConsumerStatefulWidget {
  const _CategoriesTab({
    required this.typeFilter,
    required this.onTypeChanged,
    required this.onEdit,
    required this.onAddSubcategory,
  });

  final String typeFilter;
  final ValueChanged<String> onTypeChanged;
  final ValueChanged<Category> onEdit;
  final ValueChanged<Category> onAddSubcategory;

  @override
  ConsumerState<_CategoriesTab> createState() => _CategoriesTabState();
}

class _CategoriesTabState extends ConsumerState<_CategoriesTab> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final categoriesAsync = ref.watch(categoriesProvider);
    final scheme = Theme.of(context).colorScheme;
    final hPad = AppSpacing.pagePadding(MediaQuery.sizeOf(context).width);

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppSpacing.maxListWidth),
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                hPad,
                AppSpacing.lg,
                hPad,
                AppSpacing.sm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'expense', label: Text('Expense')),
                      ButtonSegment(value: 'income', label: Text('Income')),
                    ],
                    showSelectedIcon: false,
                    selected: {widget.typeFilter},
                    onSelectionChanged: (s) => widget.onTypeChanged(s.first),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    controller: _searchController,
                    onChanged: (v) => setState(() => _query = v),
                    decoration: InputDecoration(
                      hintText: 'Search categories…',
                      prefixIcon: const Icon(Icons.search_outlined, size: 18),
                      suffixIcon: _query.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.close_outlined, size: 18),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _query = '');
                              },
                            )
                          : null,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: categoriesAsync.when(
                loading: () => const Center(
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                error: (e, _) => Center(child: Text('Error: $e')),
                data: (all) {
                  final filtered = all
                      .where((c) => c.type == widget.typeFilter)
                      .toList(growable: false);
                  if (filtered.isEmpty) {
                    return Center(
                      child: Text(
                        'No ${widget.typeFilter} categories yet',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    );
                  }
                  final parents = filtered
                      .where((c) => !c.isSubcategory)
                      .toList(growable: false);
                  final childrenByParent = <String, List<Category>>{};
                  for (final c in filtered.where((c) => c.isSubcategory)) {
                    childrenByParent.putIfAbsent(c.parentId!, () => []).add(c);
                  }

                  final needle = _query.trim().toLowerCase();
                  final visibleParents = needle.isEmpty
                      ? parents
                      : parents.where((p) {
                          if (p.name.toLowerCase().contains(needle)) {
                            return true;
                          }
                          final children =
                              childrenByParent[p.id] ?? const <Category>[];
                          return children.any(
                            (ch) => ch.name.toLowerCase().contains(needle),
                          );
                        }).toList(growable: false);

                  if (visibleParents.isEmpty) {
                    return Center(
                      child: Text(
                        'No categories matching "${_query.trim()}"',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    );
                  }

                  return ListView(
                    padding: EdgeInsets.fromLTRB(hPad, AppSpacing.sm, hPad, 96),
                    children: [
                      Card(
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: [
                            for (var idx = 0;
                                idx < visibleParents.length;
                                idx++) ...[
                              Builder(
                                builder: (context) {
                                  final parent = visibleParents[idx];
                                  final allChildren =
                                      childrenByParent[parent.id] ??
                                          const <Category>[];
                                  final children = needle.isEmpty ||
                                          parent.name
                                              .toLowerCase()
                                              .contains(needle)
                                      ? allChildren
                                      : allChildren
                                          .where(
                                            (ch) => ch.name
                                                .toLowerCase()
                                                .contains(needle),
                                          )
                                          .toList(growable: false);
                                  final color =
                                      AppConstants.parseColorHex(parent.color);

                                  return Theme(
                                    data: Theme.of(context).copyWith(
                                      dividerColor: Colors.transparent,
                                    ),
                                    child: ExpansionTile(
                                      initiallyExpanded: needle.isNotEmpty,
                                      tilePadding: const EdgeInsets.symmetric(
                                        horizontal: AppSpacing.lg,
                                        vertical: AppSpacing.xxs,
                                      ),
                                      leading: Stack(
                                        clipBehavior: Clip.none,
                                        children: [
                                          Container(
                                            width: 30,
                                            height: 30,
                                            decoration: BoxDecoration(
                                              color: scheme.surfaceContainerLow,
                                              borderRadius:
                                                  BorderRadius.circular(
                                                AppRadii.sm,
                                              ),
                                            ),
                                            child: Icon(
                                              AppConstants.iconForKey(
                                                parent.icon,
                                              ),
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
                                      title: Text(
                                        parent.name,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodyMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w500,
                                            ),
                                      ),
                                      subtitle: Text(
                                        allChildren.isEmpty
                                            ? 'No subcategories'
                                            : '${allChildren.length} ${allChildren.length == 1 ? 'subcategory' : 'subcategories'}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall
                                            ?.copyWith(
                                              fontFeatures: kTabularFigures,
                                            ),
                                      ),
                                      trailing: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          IconButton(
                                            tooltip: 'Edit category',
                                            visualDensity:
                                                VisualDensity.compact,
                                            onPressed: () =>
                                                widget.onEdit(parent),
                                            icon: const Icon(
                                              Icons.edit_outlined,
                                              size: 17,
                                            ),
                                          ),
                                          const Icon(
                                            Icons.expand_more_outlined,
                                            size: 18,
                                          ),
                                        ],
                                      ),
                                      children: [
                                        Padding(
                                          padding: const EdgeInsets.fromLTRB(
                                            58,
                                            0,
                                            AppSpacing.lg,
                                            AppSpacing.md,
                                          ),
                                          child: Align(
                                            alignment: Alignment.centerLeft,
                                            child: Wrap(
                                              spacing: AppSpacing.sm,
                                              runSpacing: AppSpacing.sm,
                                              children: [
                                                for (final child in children)
                                                  ActionChip(
                                                    avatar: Container(
                                                      width: 7,
                                                      height: 7,
                                                      decoration: BoxDecoration(
                                                        color: AppConstants
                                                            .parseColorHex(
                                                          child.color,
                                                          fallback: color,
                                                        ),
                                                        shape: BoxShape.circle,
                                                      ),
                                                    ),
                                                    label: Text(child.name),
                                                    onPressed: () =>
                                                        widget.onEdit(child),
                                                  ),
                                                ActionChip(
                                                  avatar: Icon(
                                                    Icons.add_outlined,
                                                    size: 15,
                                                    color: scheme.primary,
                                                  ),
                                                  label: Text(
                                                    'Subcategory',
                                                    style: TextStyle(
                                                      color: scheme.primary,
                                                    ),
                                                  ),
                                                  onPressed: () =>
                                                      widget.onAddSubcategory(
                                                    parent,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                              if (idx < visibleParents.length - 1)
                                const Divider(height: 1, indent: 58),
                            ],
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
