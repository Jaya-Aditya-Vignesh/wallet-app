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
        ? 'Categories are already organized into Wallet groups!'
        : 'Organized ${result.subcategoriesLinked} subcategories into '
            '${result.parentsCreated} new parent groups.';
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Accounts & Categories'),
        actions: [
          if (_tabController.index == 1)
            TextButton.icon(
              onPressed: _organizeCategories,
              icon: const Icon(Icons.auto_fix_high_outlined, size: 18),
              label: const Text('Organize'),
            ),
          const SizedBox(width: 8),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Accounts', icon: Icon(Icons.account_balance_outlined)),
            Tab(text: 'Categories', icon: Icon(Icons.category_outlined)),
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
        icon: const Icon(Icons.add),
        label: Text(_tabController.index == 0 ? 'Add Account' : 'Add Category'),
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
          title: Text(existing == null ? 'New Account' : 'Edit Account'),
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
                      labelText: 'Account Name',
                      hintText: 'e.g., HDFC Bank, Cash, Credit Card',
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: AppConstants.accountTypes.contains(type) ? type : 'bank',
                    decoration: const InputDecoration(labelText: 'Account Type'),
                    items: [
                      for (final t in AppConstants.accountTypes)
                        DropdownMenuItem(
                          value: t,
                          child: Row(
                            children: [
                              Icon(AppConstants.accountTypeIcons[t], size: 18),
                              const SizedBox(width: 8),
                              Text(AppConstants.accountTypeLabels[t] ?? t),
                            ],
                          ),
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) setDialogState(() => type = v);
                    },
                  ),
                  const SizedBox(height: 12),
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
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: initialCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                            signed: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Initial Balance',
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
          final possibleParents = allCategories
              .where((c) =>
                  c.type == type &&
                  !c.isSubcategory &&
                  c.id != existing?.id)
              .toList();
          if (parentId != null &&
              !possibleParents.any((p) => p.id == parentId)) {
            parentId = null;
          }

          return AlertDialog(
            title: Text(existing == null ? 'New Category' : 'Edit Category'),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'expense', label: Text('Expense')),
                        ButtonSegment(value: 'income', label: Text('Income')),
                      ],
                      selected: {type},
                      onSelectionChanged: (s) => setDialogState(() {
                        type = s.first;
                        parentId = null;
                      }),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: nameCtrl,
                      autofocus: true,
                      decoration: const InputDecoration(
                        labelText: 'Category Name',
                        hintText: 'e.g., Groceries, Coffee, Salary',
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String?>(
                      key: ValueKey('parent-$type-${parentId ?? 'none'}'),
                      initialValue: parentId,
                      decoration: const InputDecoration(
                        labelText: 'Parent Category (optional)',
                      ),
                      items: [
                        const DropdownMenuItem(
                          value: null,
                          child: Text('None (top-level category)'),
                        ),
                        for (final p in possibleParents)
                          DropdownMenuItem(value: p.id, child: Text(p.name)),
                      ],
                      onChanged: (v) => setDialogState(() => parentId = v),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Color',
                      style: Theme.of(ctx).textTheme.labelLarge,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final hex in AppConstants.categoryColorHexPalette)
                          InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: () => setDialogState(() => colorHex = hex),
                            child: Container(
                              width: 30,
                              height: 30,
                              decoration: BoxDecoration(
                                color: AppConstants.parseColorHex(hex),
                                shape: BoxShape.circle,
                                border: colorHex == hex
                                    ? Border.all(
                                        color: Theme.of(ctx)
                                            .colorScheme
                                            .onSurface,
                                        width: 2.5,
                                      )
                                    : null,
                              ),
                              child: colorHex == hex
                                  ? const Icon(
                                      Icons.check,
                                      color: Colors.white,
                                      size: 16,
                                    )
                                  : null,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Icon',
                      style: Theme.of(ctx).textTheme.labelLarge,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final entry in AppConstants.categoryIcons.entries)
                          IconButton.filledTonal(
                            isSelected: iconKey == entry.key,
                            tooltip: entry.key,
                            onPressed: () =>
                                setDialogState(() => iconKey = entry.key),
                            icon: Icon(entry.value, size: 20),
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
    final finance = context.financeColors;
    return accountsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e')),
      data: (items) {
        if (items.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.account_balance_outlined,
                    size: 52,
                    color: Theme.of(context).colorScheme.outline,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'No accounts yet. Tap "Add Account" to create one.',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          );
        }
        final totalBalance =
            items.fold<double>(0.0, (sum, item) => sum + item.balance);

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 880),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              children: [
                Container(
                  padding: const EdgeInsets.all(18),
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    gradient: LinearGradient(
                      colors: [finance.heroStart, finance.heroEnd],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Combined Balance',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.85),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              CurrencyFormatter.format(totalBalance),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 26,
                                fontWeight: FontWeight.w800,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '${items.length} ${items.length == 1 ? 'account' : 'accounts'}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                for (var i = 0; i < items.length; i++) ...[
                  Builder(
                    builder: (context) {
                      final item = items[i];
                      final acc = item.account;
                      final icon = AppConstants.accountTypeIcons[acc.type] ??
                          Icons.wallet_outlined;
                      final typeLabel =
                          AppConstants.accountTypeLabels[acc.type] ?? acc.type;

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Card(
                          margin: EdgeInsets.zero,
                          clipBehavior: Clip.antiAlias,
                          child: ListTile(
                            onTap: () => onEdit(acc),
                            leading: CircleAvatar(
                              backgroundColor: Theme.of(context)
                                  .colorScheme
                                  .primaryContainer,
                              foregroundColor: Theme.of(context)
                                  .colorScheme
                                  .onPrimaryContainer,
                              child: Icon(icon),
                            ),
                            title: Text(
                              acc.name,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            subtitle: Text(
                              '$typeLabel · Initial: ${CurrencyFormatter.format(acc.initialBalance, currency: acc.currency)}',
                            ),
                            trailing: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  CurrencyFormatter.format(
                                    item.balance,
                                    currency: acc.currency,
                                  ),
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                    color: item.balance < 0
                                        ? context.financeColors.expense
                                        : Theme.of(context)
                                            .colorScheme
                                            .onSurface,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                                Text(
                                  acc.currency,
                                  style: Theme.of(context).textTheme.labelSmall,
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ],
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

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 880),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'expense', label: Text('Expense')),
                      ButtonSegment(value: 'income', label: Text('Income')),
                    ],
                    selected: {widget.typeFilter},
                    onSelectionChanged: (s) => widget.onTypeChanged(s.first),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _searchController,
                    onChanged: (v) => setState(() => _query = v),
                    decoration: InputDecoration(
                      hintText: 'Search categories or subcategories...',
                      prefixIcon: const Icon(Icons.search_rounded, size: 20),
                      isDense: true,
                      suffixIcon: _query.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.close_rounded, size: 18),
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
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text('Error: $e')),
                data: (all) {
                  final filtered = all
                      .where((c) => c.type == widget.typeFilter)
                      .toList(growable: false);
                  if (filtered.isEmpty) {
                    return Center(
                      child: Text('No ${widget.typeFilter} categories yet.'),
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
                        'No categories matching "${_query.trim()}".',
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    );
                  }

                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                    itemCount: visibleParents.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, idx) {
                      final parent = visibleParents[idx];
                      final allChildren =
                          childrenByParent[parent.id] ?? const <Category>[];
                      final children = needle.isEmpty ||
                              parent.name.toLowerCase().contains(needle)
                          ? allChildren
                          : allChildren
                              .where(
                                (ch) =>
                                    ch.name.toLowerCase().contains(needle),
                              )
                              .toList(growable: false);
                      final color = AppConstants.parseColorHex(parent.color);

                      return Card(
                        margin: EdgeInsets.zero,
                        clipBehavior: Clip.antiAlias,
                        child: Theme(
                          data: Theme.of(context).copyWith(
                            dividerColor: Colors.transparent,
                          ),
                          child: ExpansionTile(
                            initiallyExpanded: needle.isNotEmpty,
                            leading: CircleAvatar(
                              backgroundColor: color.withValues(alpha: 0.16),
                              foregroundColor: color,
                              child: Icon(AppConstants.iconForKey(parent.icon)),
                            ),
                            title: Text(
                              parent.name,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            subtitle: Text(
                              allChildren.isEmpty
                                  ? 'No subcategories'
                                  : '${allChildren.length} ${allChildren.length == 1 ? 'subcategory' : 'subcategories'}',
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'Add subcategory',
                                  onPressed: () =>
                                      widget.onAddSubcategory(parent),
                                  icon: const Icon(
                                    Icons.add_circle_outline,
                                    size: 20,
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Edit category',
                                  onPressed: () => widget.onEdit(parent),
                                  icon: const Icon(
                                    Icons.edit_outlined,
                                    size: 18,
                                  ),
                                ),
                                const Icon(Icons.expand_more),
                              ],
                            ),
                            children: [
                              if (children.isEmpty)
                                Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(72, 0, 16, 12),
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    child: TextButton.icon(
                                      onPressed: () =>
                                          widget.onAddSubcategory(parent),
                                      icon: const Icon(Icons.add, size: 16),
                                      label:
                                          const Text('Add first subcategory'),
                                    ),
                                  ),
                                )
                              else
                                Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(16, 0, 16, 14),
                                  child: Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      for (final child in children)
                                        ActionChip(
                                          avatar: CircleAvatar(
                                            radius: 12,
                                            backgroundColor:
                                                AppConstants.parseColorHex(
                                              child.color,
                                            ).withValues(alpha: 0.16),
                                            foregroundColor:
                                                AppConstants.parseColorHex(
                                              child.color,
                                            ),
                                            child: Icon(
                                              AppConstants.iconForKey(
                                                child.icon,
                                              ),
                                              size: 13,
                                            ),
                                          ),
                                          label: Text(child.name),
                                          onPressed: () => widget.onEdit(child),
                                        ),
                                      ActionChip(
                                        avatar: Icon(
                                          Icons.add_rounded,
                                          size: 16,
                                          color: scheme.primary,
                                        ),
                                        label: Text(
                                          'Add',
                                          style: TextStyle(
                                            color: scheme.primary,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        onPressed: () =>
                                            widget.onAddSubcategory(parent),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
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
