import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../models/category.dart';
import '../models/delta_event.dart';
import '../models/wallet_category_taxonomy.dart';
import 'app_database.dart';
import 'delta_log_writer.dart';

class CategoryDao {
  CategoryDao({
    required AppDatabase database,
    required DeltaLogWriter deltaLog,
    Uuid? uuid,
    int Function()? clockMs,
  })  : _database = database,
        _deltaLog = deltaLog,
        _uuid = uuid ?? const Uuid(),
        _clockMs = clockMs ?? (() => DateTime.now().toUtc().millisecondsSinceEpoch);

  final AppDatabase _database;
  final DeltaLogWriter _deltaLog;
  final Uuid _uuid;
  final int Function() _clockMs;

  Database get _db => _database.db;

  Future<List<Category>> getAll({
    String? type,
    bool includeDeleted = false,
  }) async {
    final whereParts = <String>[];
    final args = <Object?>[];

    if (!includeDeleted) {
      whereParts.add('is_deleted = 0');
    }
    if (type != null && type.isNotEmpty) {
      whereParts.add('type = ?');
      args.add(type);
    }

    final rows = await _db.query(
      'categories',
      where: whereParts.isEmpty ? null : whereParts.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'LOWER(name) ASC',
    );
    return rows.map(Category.fromMap).toList(growable: false);
  }

  Future<Category?> getById(String id) async {
    final rows = await _db.query(
      'categories',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Category.fromMap(rows.first);
  }

  Future<Category> create({
    required String name,
    required String type,
    String? parentId,
    String? color,
    String? icon,
    String? id,
    int? updatedAt,
  }) async {
    final category = Category(
      id: id ?? _uuid.v4(),
      name: name.trim(),
      parentId: (parentId != null && parentId.isNotEmpty) ? parentId : null,
      type: type,
      color: color,
      icon: icon,
      updatedAt: updatedAt ?? _clockMs(),
      isDeleted: false,
    );
    await upsert(category);
    return category;
  }

  Future<void> upsert(Category category) async {
    final map = category.toMap();
    await _db.insert(
      'categories',
      map,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await _deltaLog.append(
      DeltaEvent.upsert(
        table: 'categories',
        updatedAt: category.updatedAt,
        data: map,
      ),
    );
  }

  Future<Category> update(Category category) async {
    final updated = category.copyWith(
      name: category.name.trim(),
      updatedAt: _nextTimestamp(category.updatedAt),
    );
    await upsert(updated);
    return updated;
  }

  /// Soft-deletes a category and promotes any active direct subcategories to top-level
  /// so they are never orphaned visually.
  Future<void> softDelete(String categoryId) async {
    final existing = await getById(categoryId);
    if (existing == null || existing.isDeleted) return;

    final ts = _nextTimestamp(existing.updatedAt);
    final events = <DeltaEvent>[];

    await _db.transaction((txn) async {
      final deleted = existing.copyWith(isDeleted: true, updatedAt: ts);
      final deletedMap = deleted.toMap();
      await txn.insert(
        'categories',
        deletedMap,
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      events.add(
        DeltaEvent.upsert(
          table: 'categories',
          updatedAt: deleted.updatedAt,
          data: deletedMap,
        ),
      );

      final childRows = await txn.query(
        'categories',
        where: 'parent_id = ? AND is_deleted = 0',
        whereArgs: [categoryId],
      );
      for (final row in childRows) {
        final child = Category.fromMap(row);
        final promoted = child.copyWith(
          clearParentId: true,
          updatedAt: _nextTimestamp(child.updatedAt > ts ? child.updatedAt : ts),
        );
        final childMap = promoted.toMap();
        await txn.insert(
          'categories',
          childMap,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        events.add(
          DeltaEvent.upsert(
            table: 'categories',
            updatedAt: promoted.updatedAt,
            data: childMap,
          ),
        );
      }
    });

    await _deltaLog.appendAll(events);
  }

  /// Segregates flat categories into the official Wallet category -> subcategory
  /// hierarchy (from Wallet's `cat_group_*` / `cat_sub_group_*` taxonomy).
  ///
  /// - Never deletes categories or changes any transaction's `category_id`.
  /// - Creates missing parent category groups when matching subcategories exist.
  /// - Links unmatched flat subcategories to their parent via `parent_id`.
  /// - Emits JSONL delta events for all created/updated rows so sync stays safe.
  Future<({int parentsCreated, int subcategoriesLinked})>
      organizeIntoWalletHierarchy() async {
    final all = await getAll(includeDeleted: false);
    if (all.isEmpty) return (parentsCreated: 0, subcategoriesLinked: 0);

    final byTypeAndLower = <String, Category>{
      for (final c in all) '${c.type}|${c.name.trim().toLowerCase()}': c,
    };

    var parentsCreated = 0;
    var subcategoriesLinked = 0;
    final events = <DeltaEvent>[];

    await _db.transaction((txn) async {
      Future<Category> ensureParent(WalletCategoryGroupDef group) async {
        final exactKey = '${group.type}|${group.name.toLowerCase()}';
        var parent = byTypeAndLower[exactKey];
        if (parent == null) {
          for (final alias in group.parentAliases) {
            final match = byTypeAndLower['${group.type}|${alias.toLowerCase()}'];
            if (match != null && !match.isSubcategory) {
              parent = match;
              break;
            }
          }
        }
        if (parent != null) {
          // Ensure parent stays top-level.
          if (parent.isSubcategory) {
            final promoted = parent.copyWith(
              clearParentId: true,
              color: parent.color ?? group.colorHex,
              icon: parent.icon ?? group.iconKey,
              updatedAt: _nextTimestamp(parent.updatedAt),
            );
            final map = promoted.toMap();
            await txn.insert(
              'categories',
              map,
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
            events.add(
              DeltaEvent.upsert(
                table: 'categories',
                updatedAt: promoted.updatedAt,
                data: map,
              ),
            );
            byTypeAndLower[exactKey] = promoted;
            return promoted;
          }
          return parent;
        }

        final created = Category(
          id: _uuid.v4(),
          name: group.name,
          type: group.type,
          color: group.colorHex,
          icon: group.iconKey,
          updatedAt: _clockMs(),
          isDeleted: false,
        );
        final map = created.toMap();
        await txn.insert(
          'categories',
          map,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        events.add(
          DeltaEvent.upsert(
            table: 'categories',
            updatedAt: created.updatedAt,
            data: map,
          ),
        );
        byTypeAndLower[exactKey] = created;
        parentsCreated++;
        return created;
      }

      for (final category in all) {
        if (category.isSubcategory) continue;
        final group = WalletCategoryTaxonomy.parentGroupForSubcategory(
          category.name,
          category.type,
        );
        if (group == null) continue;

        final parent = await ensureParent(group);
        if (parent.id == category.id) continue;

        final linked = category.copyWith(
          parentId: parent.id,
          color: category.color ?? group.colorHex,
          updatedAt: _nextTimestamp(
            category.updatedAt > parent.updatedAt
                ? category.updatedAt
                : parent.updatedAt,
          ),
        );
        final map = linked.toMap();
        await txn.insert(
          'categories',
          map,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        events.add(
          DeltaEvent.upsert(
            table: 'categories',
            updatedAt: linked.updatedAt,
            data: map,
          ),
        );
        byTypeAndLower['${linked.type}|${linked.name.trim().toLowerCase()}'] =
            linked;
        subcategoriesLinked++;
      }
    });

    await _deltaLog.appendAll(events);
    return (
      parentsCreated: parentsCreated,
      subcategoriesLinked: subcategoriesLinked,
    );
  }

  int _nextTimestamp(int previous) {
    final now = _clockMs();
    return now > previous ? now : previous + 1;
  }
}
