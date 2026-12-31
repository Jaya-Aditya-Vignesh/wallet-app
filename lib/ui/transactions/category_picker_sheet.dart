import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants.dart';
import '../../core/theme.dart';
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

/// Opens a two-step searchable Category & Subcategory picker modal.
Future<CategoryPickResult?> showCategoryPickerModal(
  BuildContext context, {
  required String? type,
  String? selectedCategoryId,
  String emptyOptionLabel = 'Uncategorized',
  String title = 'Select category',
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
        insetPadding: const EdgeInsets.all(AppSpacing.xxl),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 500, maxHeight: 640),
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
    if (sel != null &&
        sel.parentId != null &&
        byId.containsKey(sel.parentId)) {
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
        title: Text(parentId == null ? 'New category' : 'New subcategory'),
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
            child: const Text('Create'),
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
      loading: () => const Center(
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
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
                AppSpacing.lg,
                widget.isDialog ? AppSpacing.md : AppSpacing.xs,
                AppSpacing.sm,
                AppSpacing.sm,
              ),
              child: Row(
                children: [
                  if (activeParent != null && !isSearching)
                    IconButton(
                      tooltip: 'Back',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.arrow_back_outlined, size: 18),
                      onPressed: () => setState(() => _activeParentId = null),
                    ),
                  Expanded(
                    child: Text(
                      activeParent != null && !isSearching
                          ? activeParent.name
                          : widget.title,
                      style: Theme.of(context).textTheme.titleLarge,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (widget.allowQuickCreate && widget.type != null)
                    TextButton.icon(
                      onPressed: () => _quickCreateCategory(
                        parentId: isSearching ? null : activeParent?.id,
                        defaultType: activeParent?.type ?? widget.type!,
                      ),
                      icon: const Icon(Icons.add_outlined, size: 16),
                      label: Text(
                        activeParent != null && !isSearching
                            ? 'Subcategory'
                            : 'New',
                      ),
                    ),
                  if (widget.isDialog)
                    IconButton(
                      tooltip: 'Close',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_outlined, size: 18),
                    ),
                ],
              ),
            ),

            // Search bar
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                0,
                AppSpacing.lg,
                AppSpacing.md,
              ),
              child: TextField(
                controller: _searchController,
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: 'Search categories…',
                  prefixIcon: const Icon(Icons.search_outlined, size: 18),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close_outlined, size: 16),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                        )
                      : null,
                ),
              ),
            ),
            Divider(height: 1, color: scheme.outlineVariant),

            // Content body
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 160),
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
          padding: const EdgeInsets.all(AppSpacing.xxl),
          child: Text(
            'No categories matching "${_query.trim()}"',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      );
    }

    return ListView.separated(
      key: const ValueKey('search-results'),
      padding: const EdgeInsets.all(AppSpacing.lg),
      itemCount: matches.length,
      separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.xs + 2),
      itemBuilder: (context, idx) {
        final cat = matches[idx];
        final parent = cat.parentId != null ? byId[cat.parentId!] : null;
        final color = AppConstants.parseColorHex(cat.color);
        final selected = widget.selectedCategoryId == cat.id;

        return Material(
          color: selected ? scheme.primaryContainer : scheme.surface,
          borderRadius: BorderRadius.circular(AppRadii.md),
          child: ListTile(
            dense: true,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadii.md),
              side: BorderSide(
                color: selected ? scheme.primary : scheme.outlineVariant,
              ),
            ),
            onTap: () => Navigator.of(context).pop(CategoryPickResult(cat.id)),
            leading: _CategoryIconBadge(iconKey: cat.icon, color: color),
            title: Text(
              cat.name,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
            ),
            subtitle: Text(
              parent != null ? parent.name : 'Category',
              style: Theme.of(context).textTheme.labelSmall,
            ),
            trailing: selected
                ? Icon(Icons.check_outlined, size: 18, color: scheme.primary)
                : Icon(
                    Icons.chevron_right_outlined,
                    size: 16,
                    color: scheme.outline,
                  ),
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
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            AppSpacing.sm,
          ),
          sliver: SliverToBoxAdapter(
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadii.md),
              onTap: () =>
                  Navigator.of(context).pop(const CategoryPickResult(null)),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm + 2,
                ),
                decoration: BoxDecoration(
                  color: widget.selectedCategoryId == null
                      ? scheme.primaryContainer
                      : scheme.surface,
                  borderRadius: BorderRadius.circular(AppRadii.md),
                  border: Border.all(
                    color: widget.selectedCategoryId == null
                        ? scheme.primary
                        : scheme.outlineVariant,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.layers_clear_outlined,
                      size: 17,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Text(
                        widget.emptyOptionLabel,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                      ),
                    ),
                    if (widget.selectedCategoryId == null)
                      Icon(
                        Icons.check_outlined,
                        color: scheme.primary,
                        size: 17,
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
                'No categories yet',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.xs,
              AppSpacing.lg,
              AppSpacing.xl,
            ),
            sliver: SliverLayoutBuilder(
              builder: (context, constraints) {
                final crossAxisCount =
                    constraints.crossAxisExtent >= 400 ? 3 : 2;
                return SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: crossAxisCount,
                    mainAxisSpacing: AppSpacing.sm,
                    crossAxisSpacing: AppSpacing.sm,
                    childAspectRatio: crossAxisCount == 3 ? 1.15 : 1.5,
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
                            ? scheme.primaryContainer
                            : scheme.surface,
                        borderRadius: BorderRadius.circular(AppRadii.lg),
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
                            padding: const EdgeInsets.all(AppSpacing.md),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(AppRadii.lg),
                              border: Border.all(
                                color: isSelected
                                    ? scheme.primary
                                    : scheme.outlineVariant,
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                _CategoryIconBadge(
                                  iconKey: parent.icon,
                                  color: color,
                                ),
                                const SizedBox(height: AppSpacing.sm),
                                Text(
                                  parent.name,
                                  textAlign: TextAlign.center,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(
                                        color: scheme.onSurface,
                                        fontWeight: FontWeight.w500,
                                      ),
                                ),
                                if (subList.isNotEmpty) ...[
                                  const SizedBox(height: AppSpacing.xxs),
                                  Text(
                                    '${subList.length} sub',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(
                                          fontFeatures: kTabularFigures,
                                        ),
                                  ),
                                ],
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
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        Material(
          color: parentSelected ? scheme.primaryContainer : scheme.surface,
          borderRadius: BorderRadius.circular(AppRadii.lg),
          child: ListTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadii.lg),
              side: BorderSide(
                color: parentSelected ? scheme.primary : scheme.outlineVariant,
              ),
            ),
            onTap: () => Navigator.of(context).pop(CategoryPickResult(parent.id)),
            leading: _CategoryIconBadge(
              iconKey: parent.icon,
              color: parentColor,
            ),
            title: Text(
              parent.name,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
            subtitle: const Text('General'),
            trailing: parentSelected
                ? Icon(Icons.check_outlined, size: 18, color: scheme.primary)
                : Icon(
                    Icons.chevron_right_outlined,
                    size: 16,
                    color: scheme.outline,
                  ),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Padding(
          padding: const EdgeInsets.only(
            left: AppSpacing.xs,
            bottom: AppSpacing.sm,
          ),
          child: Text(
            'Subcategories (${subcategories.length})',
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  fontFeatures: kTabularFigures,
                ),
          ),
        ),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < subcategories.length; i++) ...[
                Builder(
                  builder: (context) {
                    final sub = subcategories[i];
                    final color = AppConstants.parseColorHex(
                      sub.color,
                      fallback: parentColor,
                    );
                    final selected = widget.selectedCategoryId == sub.id;
                    return ListTile(
                      dense: true,
                      tileColor:
                          selected ? scheme.primaryContainer : scheme.surface,
                      onTap: () =>
                          Navigator.of(context).pop(CategoryPickResult(sub.id)),
                      leading: _CategoryIconBadge(
                        iconKey: sub.icon,
                        color: color,
                      ),
                      title: Text(
                        sub.name,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                      ),
                      trailing: selected
                          ? Icon(
                              Icons.check_outlined,
                              size: 18,
                              color: scheme.primary,
                            )
                          : null,
                    );
                  },
                ),
                if (i < subcategories.length - 1)
                  const Divider(height: 1, indent: 56),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _CategoryIconBadge extends StatelessWidget {
  const _CategoryIconBadge({required this.iconKey, required this.color});

  final String? iconKey;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Stack(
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
            AppConstants.iconForKey(iconKey),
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
              border: Border.all(color: scheme.surface, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }
}
