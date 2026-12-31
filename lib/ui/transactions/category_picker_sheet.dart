import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants.dart';
import '../../data/models/category.dart';
import '../../providers/app_providers.dart';

/// Result returned by [showCategoryPickerModal].
/// Distinguishes dismissing the sheet (`null` return) from explicitly selecting
/// Uncategorized / All (`CategoryPickResult(categoryId: null)`).
@immutable
class CategoryPickResult {
  const CategoryPickResult(this.categoryId);

  final String? categoryId;
}

/// Formats a category display label with parent context when applicable.
String formatCategoryBreadcrumb(
  Category category,
  Map<String, Category> categoriesById,
) {
  if (category.parentId != null) {
    final parent = categoriesById[category.parentId!];
    if (parent != null) {
      return '${parent.name} › ${category.name}';
    }
  }
  return category.name;
}

/// Opens a friendly two-step searchable Category & Subcategory picker modal.
///
/// - When [type] is `'expense'` or `'income'`, shows only categories of that type.
/// - When [type] is `null`, shows categories of all types (for Dashboard filter).
/// - When [allowQuickCreate] is true, users can create a new category or
///   subcategory without leaving the transaction form.
Future<CategoryPickResult?> showCategoryPickerModal(
  BuildContext context, {
  required String? type,
  String? selectedCategoryId,
  String emptyOptionLabel = 'Uncategorized',
  String title = 'Select Category',
  bool allowQuickCreate = true,
}) async {
  final isWide = MediaQuery.sizeOf(context).width >= 680;
  final body = _CategoryPickerSheet(
    type: type,
    selectedCategoryId: selectedCategoryId,
    emptyOptionLabel: emptyOptionLabel,
    title: title,
    allowQuickCreate: allowQuickCreate,
    isDialog: isWide,
  );

  if (isWide) {
    return showDialog<CategoryPickResult>(
      context: context,
      builder: (_) => Dialog(
        insetPadding: const EdgeInsets.all(24),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520, maxHeight: 680),
          child: body,
        ),
      ),
    );
  }

  return showModalBottomSheet<CategoryPickResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    clipBehavior: Clip.antiAlias,
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.85,
      child: body,
    ),
  );
}

class _CategoryPickerSheet extends ConsumerStatefulWidget {
  const _CategoryPickerSheet({
    required this.type,
    required this.selectedCategoryId,
    required this.emptyOptionLabel,
    required this.title,
    required this.allowQuickCreate,
    required this.isDialog,
  });

  final String? type;
  final String? selectedCategoryId;
  final String emptyOptionLabel;
  final String title;
  final bool allowQuickCreate;
  final bool isDialog;

  @override
  ConsumerState<_CategoryPickerSheet> createState() =>
      _CategoryPickerSheetState();
}

class _CategoryPickerSheetState extends ConsumerState<_CategoryPickerSheet> {
  final _searchController = TextEditingController();
  String _query = '';
  String? _activeParentId;
  bool _initializedParent = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _initParentIfNeeded(
    List<Category> categories,
    Map<String, Category> byId,
  ) {
    if (_initializedParent) return;
    _initializedParent = true;
    final selId = widget.selectedCategoryId;
    if (selId == null) return;
    final sel = byId[selId];
    if (sel != null && sel.parentId != null && byId.containsKey(sel.parentId)) {
      _activeParentId = sel.parentId;
    }
  }

  Future<void> _quickCreateCategory({
    String? parentId,
    required String defaultType,
  }) async {
    final nameCtrl = TextEditingController();
    final created = await showDialog<Category>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(parentId == null ? 'New Category' : 'New Subcategory'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: TextField(
            controller: nameCtrl,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              labelText: 'Name',
              hintText:
                  parentId == null ? 'e.g., Hobbies' : 'e.g., Coffee, Metro',
            ),
            onSubmitted: (_) async {
              final name = nameCtrl.text.trim();
              if (name.isEmpty) return;
              final cat = await _persistQuickCategory(
                name: name,
                type: defaultType,
                parentId: parentId,
              );
              if (ctx.mounted) Navigator.of(ctx).pop(cat);
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final name = nameCtrl.text.trim();
              if (name.isEmpty) return;
              final cat = await _persistQuickCategory(
                name: name,
                type: defaultType,
                parentId: parentId,
              );
              if (ctx.mounted) Navigator.of(ctx).pop(cat);
            },
            child: const Text('Create & Select'),
          ),
        ],
      ),
    );
    nameCtrl.dispose();
    if (created != null && mounted) {
      bumpDataRevision(ref);
      Navigator.of(context).pop(CategoryPickResult(created.id));
    }
  }

  Future<Category> _persistQuickCategory({
    required String name,
    required String type,
    String? parentId,
  }) async {
    final dao = ref.read(appServicesProvider).categoryDao;
    final palette = AppConstants.categoryColorHexPalette;
    final existing = ref.read(categoriesProvider).valueOrNull ?? const [];
    final colorHex = parentId != null
        ? (existing
                .firstWhere(
                  (c) => c.id == parentId,
                  orElse: () => existing.first,
                )
                .color ??
            palette.first)
        : palette[existing.length % palette.length];
    final iconKey = AppConstants.suggestCategoryIconKey(name, type);
    return dao.create(
      name: name,
      type: type,
      parentId: parentId,
      color: colorHex,
      icon: iconKey,
    );
  }

  @override
  Widget build(BuildContext context) {
    final categoriesAsync = ref.watch(categoriesProvider);
    final scheme = Theme.of(context).colorScheme;

    return categoriesAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Could not load categories: $e')),
      data: (all) {
        final filtered = widget.type == null
            ? all
            : all.where((c) => c.type == widget.type).toList(growable: false);

        final byId = <String, Category>{for (final c in filtered) c.id: c};
        _initParentIfNeeded(filtered, byId);

        final parents = filtered
            .where((c) => !c.isSubcategory || !byId.containsKey(c.parentId))
            .toList(growable: false)
          ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

        final childrenByParent = <String, List<Category>>{};
        for (final c in filtered) {
          if (c.parentId != null && byId.containsKey(c.parentId)) {
            childrenByParent.putIfAbsent(c.parentId!, () => []).add(c);
          }
        }
        for (final list in childrenByParent.values) {
          list.sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          );
        }

        final activeParent =
            _activeParentId != null ? byId[_activeParentId!] : null;
        final isSearching = _query.trim().isNotEmpty;

        return Column(
          children: [
            // Header
            Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                widget.isDialog ? 16 : 4,
                12,
                10,
              ),
              child: Row(
                children: [
                  if (activeParent != null && !isSearching)
                    IconButton(
                      tooltip: 'Back to all categories',
                      icon: const Icon(Icons.arrow_back_rounded),
                      onPressed: () => setState(() => _activeParentId = null),
                    ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          activeParent != null && !isSearching
                              ? activeParent.name
                              : widget.title,
                          style:
                              Theme.of(context).textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.3,
                                  ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (activeParent != null && !isSearching)
                          Text(
                            'Choose a subcategory or general',
                            style:
                                Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                          ),
                      ],
                    ),
                  ),
                  if (widget.allowQuickCreate && widget.type != null)
                    TextButton.icon(
                      onPressed: () => _quickCreateCategory(
                        parentId: isSearching ? null : activeParent?.id,
                        defaultType: activeParent?.type ?? widget.type!,
                      ),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: Text(
                        activeParent != null && !isSearching
                            ? 'Subcategory'
                            : 'New',
                      ),
                    ),
                  if (widget.isDialog)
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close),
                    ),
                ],
              ),
            ),

            // Search bar
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: TextField(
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
            ),
            const Divider(height: 1),

            // Content body
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: isSearching
                    ? _buildSearchResults(filtered, byId, scheme)
                    : activeParent != null
                        ? _buildSubcategoryView(
                            activeParent,
                            childrenByParent[activeParent.id] ?? const [],
                            scheme,
                          )
                        : _buildParentGrid(parents, childrenByParent, scheme),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildSearchResults(
    List<Category> filtered,
    Map<String, Category> byId,
    ColorScheme scheme,
  ) {
    final needle = _query.trim().toLowerCase();
    final matches = filtered.where((c) {
      if (c.name.toLowerCase().contains(needle)) return true;
      final parent = c.parentId != null ? byId[c.parentId!] : null;
      if (parent != null && parent.name.toLowerCase().contains(needle)) {
        return true;
      }
      return false;
    }).toList(growable: false);

    if (matches.isEmpty) {
      return Center(
        key: const ValueKey('search-empty'),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.search_off_rounded, size: 44, color: scheme.outline),
              const SizedBox(height: 10),
              Text(
                'No matching categories for "${_query.trim()}"',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      key: const ValueKey('search-results'),
      padding: const EdgeInsets.all(14),
      itemCount: matches.length,
      separatorBuilder: (_, __) => const SizedBox(height: 6),
      itemBuilder: (context, idx) {
        final cat = matches[idx];
        final parent = cat.parentId != null ? byId[cat.parentId!] : null;
        final color = AppConstants.parseColorHex(cat.color);
        final selected = widget.selectedCategoryId == cat.id;

        return Material(
          color: selected
              ? color.withValues(alpha: 0.14)
              : scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(14),
          child: ListTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(
                color: selected
                    ? color
                    : scheme.outlineVariant.withValues(alpha: 0.35),
                width: selected ? 1.6 : 1,
              ),
            ),
            onTap: () => Navigator.of(context).pop(CategoryPickResult(cat.id)),
            leading: CircleAvatar(
              backgroundColor: color.withValues(alpha: 0.16),
              foregroundColor: color,
              child: Icon(AppConstants.iconForKey(cat.icon), size: 20),
            ),
            title: Text(
              cat.name,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: parent != null
                ? Text(
                    parent.name,
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  )
                : Text(
                    'Parent category',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
            trailing: selected
                ? Icon(Icons.check_circle_rounded, color: color)
                : const Icon(Icons.chevron_right_rounded, size: 18),
          ),
        );
      },
    );
  }

  Widget _buildParentGrid(
    List<Category> parents,
    Map<String, List<Category>> childrenByParent,
    ColorScheme scheme,
  ) {
    return CustomScrollView(
      key: const ValueKey('parent-grid'),
      slivers: [
        // Optional "Uncategorized" / "All Categories" row
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          sliver: SliverToBoxAdapter(
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () =>
                  Navigator.of(context).pop(const CategoryPickResult(null)),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                decoration: BoxDecoration(
                  color: widget.selectedCategoryId == null
                      ? scheme.primaryContainer.withValues(alpha: 0.65)
                      : scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: widget.selectedCategoryId == null
                        ? scheme.primary
                        : scheme.outlineVariant.withValues(alpha: 0.4),
                    width: widget.selectedCategoryId == null ? 1.5 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 17,
                      backgroundColor: scheme.surfaceContainerHighest,
                      foregroundColor: scheme.onSurfaceVariant,
                      child: const Icon(Icons.layers_clear_outlined, size: 18),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        widget.emptyOptionLabel,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    if (widget.selectedCategoryId == null)
                      Icon(
                        Icons.check_circle_rounded,
                        color: scheme.primary,
                        size: 20,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),

        if (parents.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Text(
                'No categories yet. Tap "New" to add one.',
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
            sliver: SliverLayoutBuilder(
              builder: (context, constraints) {
                final crossAxisCount =
                    constraints.crossAxisExtent >= 420 ? 3 : 2;
                return SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: crossAxisCount,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: crossAxisCount == 3 ? 1.06 : 1.32,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (context, idx) {
                      final parent = parents[idx];
                      final subList =
                          childrenByParent[parent.id] ?? const <Category>[];
                      final color = AppConstants.parseColorHex(parent.color);
                      final isSelected =
                          widget.selectedCategoryId == parent.id ||
                              subList.any(
                                (s) => s.id == widget.selectedCategoryId,
                              );

                      return Material(
                        color: isSelected
                            ? color.withValues(alpha: 0.14)
                            : scheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(16),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () {
                            if (subList.isEmpty) {
                              Navigator.of(context)
                                  .pop(CategoryPickResult(parent.id));
                            } else {
                              setState(() => _activeParentId = parent.id);
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: isSelected
                                    ? color
                                    : scheme.outlineVariant
                                        .withValues(alpha: 0.4),
                                width: isSelected ? 1.8 : 1,
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    CircleAvatar(
                                      radius: 22,
                                      backgroundColor:
                                          color.withValues(alpha: 0.16),
                                      foregroundColor: color,
                                      child: Icon(
                                        AppConstants.iconForKey(parent.icon),
                                        size: 22,
                                      ),
                                    ),
                                    if (subList.isNotEmpty)
                                      Positioned(
                                        right: -5,
                                        bottom: -3,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 5,
                                            vertical: 1.5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: scheme.surface,
                                            borderRadius:
                                                BorderRadius.circular(10),
                                            border: Border.all(
                                              color: color.withValues(
                                                alpha: 0.65,
                                              ),
                                            ),
                                          ),
                                          child: Text(
                                            '${subList.length}',
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w800,
                                              color: color,
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  parent.name,
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12.5,
                                    height: 1.15,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                    childCount: parents.length,
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _buildSubcategoryView(
    Category parent,
    List<Category> subcategories,
    ColorScheme scheme,
  ) {
    final parentColor = AppConstants.parseColorHex(parent.color);
    final parentSelected = widget.selectedCategoryId == parent.id;

    return ListView(
      key: ValueKey('sub-${parent.id}'),
      padding: const EdgeInsets.all(16),
      children: [
        // General parent option
        Material(
          color: parentSelected
              ? parentColor.withValues(alpha: 0.14)
              : scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(16),
          child: ListTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: parentSelected
                    ? parentColor
                    : scheme.outlineVariant.withValues(alpha: 0.4),
                width: parentSelected ? 1.8 : 1,
              ),
            ),
            onTap: () => Navigator.of(context).pop(CategoryPickResult(parent.id)),
            leading: CircleAvatar(
              backgroundColor: parentColor.withValues(alpha: 0.18),
              foregroundColor: parentColor,
              child: Icon(AppConstants.iconForKey(parent.icon), size: 22),
            ),
            title: Text(
              parent.name,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: const Text('General (no specific subcategory)'),
            trailing: parentSelected
                ? Icon(Icons.check_circle_rounded, color: parentColor)
                : const Icon(Icons.chevron_right_rounded),
          ),
        ),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            'Subcategories (${subcategories.length})',
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
          ),
        ),
        for (final sub in subcategories) ...[
          Builder(
            builder: (context) {
              final color = AppConstants.parseColorHex(
                sub.color,
                fallback: parentColor,
              );
              final selected = widget.selectedCategoryId == sub.id;
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Material(
                  color: selected
                      ? color.withValues(alpha: 0.14)
                      : scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(14),
                  child: ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(
                        color: selected
                            ? color
                            : scheme.outlineVariant.withValues(alpha: 0.35),
                        width: selected ? 1.8 : 1,
                      ),
                    ),
                    onTap: () =>
                        Navigator.of(context).pop(CategoryPickResult(sub.id)),
                    leading: CircleAvatar(
                      radius: 18,
                      backgroundColor: color.withValues(alpha: 0.15),
                      foregroundColor: color,
                      child: Icon(AppConstants.iconForKey(sub.icon), size: 19),
                    ),
                    title: Text(
                      sub.name,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    trailing: selected
                        ? Icon(Icons.check_circle_rounded, color: color)
                        : null,
                  ),
                ),
              );
            },
          ),
        ],
      ],
    );
  }
}
