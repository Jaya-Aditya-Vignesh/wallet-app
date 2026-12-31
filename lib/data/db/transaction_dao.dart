import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../models/delta_event.dart';
import '../models/transaction_record.dart';
import 'app_database.dart';
import 'delta_log_writer.dart';

@immutable
class TransactionFilter {
  const TransactionFilter({
    this.search = '',
    this.accountId,
    this.categoryId,
    this.type, // expense | income | transfer | transfer_out | transfer_in
    this.label,
    this.startDateMs,
    this.endDateMs,
    this.limit,
  });

  final String search;
  final String? accountId;
  final String? categoryId;
  final String? type;
  final String? label;
  final int? startDateMs;
  final int? endDateMs;
  final int? limit;

  bool get hasActiveFilters =>
      search.trim().isNotEmpty ||
      accountId != null ||
      categoryId != null ||
      type != null ||
      label != null ||
      startDateMs != null ||
      endDateMs != null;

  TransactionFilter copyWith({
    String? search,
    String? accountId,
    bool clearAccountId = false,
    String? categoryId,
    bool clearCategoryId = false,
    String? type,
    bool clearType = false,
    String? label,
    bool clearLabel = false,
    int? startDateMs,
    bool clearStartDate = false,
    int? endDateMs,
    bool clearEndDate = false,
    int? limit,
    bool clearLimit = false,
  }) {
    return TransactionFilter(
      search: search ?? this.search,
      accountId: clearAccountId ? null : (accountId ?? this.accountId),
      categoryId: clearCategoryId ? null : (categoryId ?? this.categoryId),
      type: clearType ? null : (type ?? this.type),
      label: clearLabel ? null : (label ?? this.label),
      startDateMs: clearStartDate ? null : (startDateMs ?? this.startDateMs),
      endDateMs: clearEndDate ? null : (endDateMs ?? this.endDateMs),
      limit: clearLimit ? null : (limit ?? this.limit),
    );
  }
}

@immutable
class CategorySpending {
  const CategorySpending({
    required this.categoryId,
    required this.categoryName,
    required this.colorHex,
    required this.iconKey,
    required this.total,
    required this.count,
    this.subcategoryCount = 0,
  });

  final String? categoryId;
  final String categoryName;
  final String? colorHex;
  final String? iconKey;
  final double total;
  final int count;
  final int subcategoryCount;
}

@immutable
class MonthlyCashFlow {
  const MonthlyCashFlow({
    required this.monthKey, // YYYY-MM
    required this.income,
    required this.expense,
  });

  final String monthKey;
  final double income;
  final double expense;

  double get net => income - expense;
}

@immutable
class BalanceTrendPoint {
  const BalanceTrendPoint({
    required this.dateMs,
    required this.balance,
  });

  final int dateMs;
  final double balance;
}

@immutable
class PeriodSummary {
  const PeriodSummary({
    required this.income,
    required this.expense,
  });

  final double income;
  final double expense;

  double get net => income - expense;
}

class TransactionDao {
  TransactionDao({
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

  Future<TransactionRecord?> getById(String id) async {
    final rows = await _db.query(
      'transactions',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return TransactionRecord.fromMap(rows.first);
  }

  Future<TransactionRecord?> getByExternalId(String externalId) async {
    final rows = await _db.query(
      'transactions',
      where: 'external_id = ?',
      whereArgs: [externalId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return TransactionRecord.fromMap(rows.first);
  }

  Future<Set<String>> getAllExternalIds() async {
    final rows = await _db.rawQuery(
      'SELECT external_id FROM transactions WHERE external_id IS NOT NULL',
    );
    return rows
        .map((r) => r['external_id'] as String?)
        .whereType<String>()
        .toSet();
  }

  Future<List<TransactionRecord>> getTransferPair(String transferPairId) async {
    final rows = await _db.query(
      'transactions',
      where: 'transfer_pair_id = ? AND is_deleted = 0',
      whereArgs: [transferPairId],
    );
    return rows.map(TransactionRecord.fromMap).toList(growable: false);
  }

  Future<List<TransactionRecord>> getAll({bool includeDeleted = false}) async {
    final rows = await _db.query(
      'transactions',
      where: includeDeleted ? null : 'is_deleted = 0',
      orderBy: 'date DESC, updated_at DESC',
    );
    return rows.map(TransactionRecord.fromMap).toList(growable: false);
  }

  Future<List<TransactionRecord>> queryFiltered(TransactionFilter filter) async {
    final whereParts = <String>['t.is_deleted = 0'];
    final args = <Object?>[];

    if (filter.accountId != null && filter.accountId!.isNotEmpty) {
      whereParts.add('t.account_id = ?');
      args.add(filter.accountId);
    }
    if (filter.categoryId != null && filter.categoryId!.isNotEmpty) {
      whereParts.add('t.category_id = ?');
      args.add(filter.categoryId);
    }
    if (filter.type != null && filter.type!.isNotEmpty) {
      if (filter.type == 'transfer') {
        whereParts.add("t.type IN ('transfer_out', 'transfer_in')");
      } else {
        whereParts.add('t.type = ?');
        args.add(filter.type);
      }
    }
    if (filter.startDateMs != null) {
      whereParts.add('t.date >= ?');
      args.add(filter.startDateMs);
    }
    if (filter.endDateMs != null) {
      whereParts.add('t.date <= ?');
      args.add(filter.endDateMs);
    }
    final search = filter.search.trim().toLowerCase();
    if (search.isNotEmpty) {
      final pattern = '%$search%';
      whereParts.add(
        '('
        'LOWER(COALESCE(t.payee, \'\')) LIKE ? OR '
        'LOWER(COALESCE(t.note, \'\')) LIKE ? OR '
        'LOWER(COALESCE(t.labels, \'\')) LIKE ? OR '
        'LOWER(COALESCE(t.payment_type, \'\')) LIKE ? OR '
        'LOWER(COALESCE(c.name, \'\')) LIKE ? OR '
        'LOWER(COALESCE(a.name, \'\')) LIKE ?'
        ')',
      );
      args.addAll([pattern, pattern, pattern, pattern, pattern, pattern]);
    }
    if (filter.label != null && filter.label!.trim().isNotEmpty) {
      final tag = filter.label!.trim().toLowerCase();
      whereParts.add('LOWER(COALESCE(t.labels, \'\')) LIKE ?');
      args.add('%"$tag"%');
    }

    final limitClause =
        filter.limit != null && filter.limit! > 0 ? 'LIMIT ${filter.limit}' : '';

    final rows = await _db.rawQuery(
      '''
      SELECT t.*
      FROM transactions t
      LEFT JOIN accounts a ON a.id = t.account_id
      LEFT JOIN categories c ON c.id = t.category_id
      WHERE ${whereParts.join(' AND ')}
      ORDER BY t.date DESC, t.updated_at DESC
      $limitClause
      ''',
      args,
    );

    final records = rows.map(TransactionRecord.fromMap).toList(growable: false);
    if (filter.label != null && filter.label!.trim().isNotEmpty) {
      final wanted = filter.label!.trim().toLowerCase();
      return records
          .where((r) => r.labelList.any((l) => l.toLowerCase() == wanted))
          .toList(growable: false);
    }
    return records;
  }

  Future<List<String>> getAllLabels() async {
    final rows = await _db.rawQuery(
      'SELECT labels FROM transactions WHERE is_deleted = 0 AND labels IS NOT NULL',
    );
    final seen = <String>{};
    final result = <String>[];
    for (final row in rows) {
      final raw = row['labels'] as String?;
      for (final tag in TransactionRecord.decodeLabels(raw)) {
        if (seen.add(tag.toLowerCase())) {
          result.add(tag);
        }
      }
    }
    result.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return result;
  }

  Future<TransactionRecord> create({
    required String accountId,
    String? categoryId,
    required double amount,
    required String type,
    String? paymentType,
    String? payee,
    String? note,
    List<String>? labels,
    required int date,
    String? externalId,
    String? transferPairId,
    String? id,
    int? updatedAt,
  }) async {
    final record = TransactionRecord(
      id: id ?? _uuid.v4(),
      externalId: _cleanNullable(externalId),
      accountId: accountId,
      categoryId: _cleanNullable(categoryId),
      amount: amount.abs(),
      type: type,
      paymentType: _cleanNullable(paymentType),
      payee: _cleanNullable(payee),
      note: _cleanNullable(note),
      labels: TransactionRecord.encodeLabels(labels),
      date: date,
      transferPairId: _cleanNullable(transferPairId),
      updatedAt: updatedAt ?? _clockMs(),
      isDeleted: false,
    );
    await upsert(record);
    return record;
  }

  /// Creates both legs of a transfer (`transfer_out` and `transfer_in`) linked
  /// by a shared `transfer_pair_id` in one atomic SQLite transaction.
  Future<({TransactionRecord outLeg, TransactionRecord inLeg})> createTransfer({
    required String fromAccountId,
    required String toAccountId,
    required double amount,
    required int date,
    String? paymentType,
    String? note,
    List<String>? labels,
  }) async {
    if (fromAccountId == toAccountId) {
      throw ArgumentError('Source and destination accounts must be different.');
    }
    final ts = _clockMs();
    final pairId = _uuid.v4();
    final encodedLabels = TransactionRecord.encodeLabels(labels);
    final absAmount = amount.abs();

    final outLeg = TransactionRecord(
      id: _uuid.v4(),
      accountId: fromAccountId,
      amount: absAmount,
      type: 'transfer_out',
      paymentType: _cleanNullable(paymentType),
      note: _cleanNullable(note),
      labels: encodedLabels,
      date: date,
      transferPairId: pairId,
      updatedAt: ts,
      isDeleted: false,
    );
    final inLeg = TransactionRecord(
      id: _uuid.v4(),
      accountId: toAccountId,
      amount: absAmount,
      type: 'transfer_in',
      paymentType: _cleanNullable(paymentType),
      note: _cleanNullable(note),
      labels: encodedLabels,
      date: date,
      transferPairId: pairId,
      updatedAt: ts,
      isDeleted: false,
    );

    await _db.transaction((txn) async {
      await txn.insert(
        'transactions',
        outLeg.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await txn.insert(
        'transactions',
        inLeg.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });

    await _deltaLog.appendAll([
      DeltaEvent.upsert(
        table: 'transactions',
        updatedAt: outLeg.updatedAt,
        data: outLeg.toMap(),
      ),
      DeltaEvent.upsert(
        table: 'transactions',
        updatedAt: inLeg.updatedAt,
        data: inLeg.toMap(),
      ),
    ]);

    return (outLeg: outLeg, inLeg: inLeg);
  }

  /// Updates an existing transfer pair atomically.
  Future<void> updateTransferPair({
    required TransactionRecord outLeg,
    required TransactionRecord inLeg,
    required String fromAccountId,
    required String toAccountId,
    required double amount,
    required int date,
    String? paymentType,
    String? note,
    List<String>? labels,
  }) async {
    if (fromAccountId == toAccountId) {
      throw ArgumentError('Source and destination accounts must be different.');
    }
    final maxPrev =
        outLeg.updatedAt > inLeg.updatedAt ? outLeg.updatedAt : inLeg.updatedAt;
    final ts = _nextTimestamp(maxPrev);
    final encodedLabels = TransactionRecord.encodeLabels(labels);
    final absAmount = amount.abs();
    final pairId = outLeg.transferPairId ?? inLeg.transferPairId ?? _uuid.v4();

    final updatedOut = outLeg.copyWith(
      accountId: fromAccountId,
      clearCategoryId: true,
      amount: absAmount,
      type: 'transfer_out',
      paymentType: _cleanNullable(paymentType),
      clearPaymentType: _cleanNullable(paymentType) == null,
      note: _cleanNullable(note),
      clearNote: _cleanNullable(note) == null,
      labels: encodedLabels,
      clearLabels: encodedLabels == null,
      date: date,
      transferPairId: pairId,
      updatedAt: ts,
    );
    final updatedIn = inLeg.copyWith(
      accountId: toAccountId,
      clearCategoryId: true,
      amount: absAmount,
      type: 'transfer_in',
      paymentType: _cleanNullable(paymentType),
      clearPaymentType: _cleanNullable(paymentType) == null,
      note: _cleanNullable(note),
      clearNote: _cleanNullable(note) == null,
      labels: encodedLabels,
      clearLabels: encodedLabels == null,
      date: date,
      transferPairId: pairId,
      updatedAt: ts,
    );

    await _db.transaction((txn) async {
      await txn.insert(
        'transactions',
        updatedOut.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await txn.insert(
        'transactions',
        updatedIn.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });

    await _deltaLog.appendAll([
      DeltaEvent.upsert(
        table: 'transactions',
        updatedAt: updatedOut.updatedAt,
        data: updatedOut.toMap(),
      ),
      DeltaEvent.upsert(
        table: 'transactions',
        updatedAt: updatedIn.updatedAt,
        data: updatedIn.toMap(),
      ),
    ]);
  }

  Future<void> upsert(TransactionRecord record) async {
    final map = record.toMap();
    await _db.insert(
      'transactions',
      map,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await _deltaLog.append(
      DeltaEvent.upsert(
        table: 'transactions',
        updatedAt: record.updatedAt,
        data: map,
      ),
    );
  }

  Future<TransactionRecord> update(TransactionRecord record) async {
    final updated = record.copyWith(
      amount: record.amount.abs(),
      updatedAt: _nextTimestamp(record.updatedAt),
    );
    await upsert(updated);
    return updated;
  }

  /// Soft-deletes a transaction. If it belongs to a transfer pair, both legs are
  /// soft-deleted atomically so account balances stay balanced.
  Future<void> softDelete(String transactionId, {bool deletePair = true}) async {
    final existing = await getById(transactionId);
    if (existing == null || existing.isDeleted) return;

    final targets = <TransactionRecord>[existing];
    if (deletePair &&
        existing.transferPairId != null &&
        existing.transferPairId!.isNotEmpty) {
      final pair = await getTransferPair(existing.transferPairId!);
      for (final leg in pair) {
        if (leg.id != existing.id && !leg.isDeleted) {
          targets.add(leg);
        }
      }
    }

    final events = <DeltaEvent>[];
    await _db.transaction((txn) async {
      for (final record in targets) {
        final deleted = record.copyWith(
          isDeleted: true,
          updatedAt: _nextTimestamp(record.updatedAt),
        );
        final map = deleted.toMap();
        await txn.insert(
          'transactions',
          map,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        events.add(
          DeltaEvent.upsert(
            table: 'transactions',
            updatedAt: deleted.updatedAt,
            data: map,
          ),
        );
      }
    });

    await _deltaLog.appendAll(events);
  }

  // ---- Analytics Queries (STRICTLY filter type IN ('income', 'expense')) ----

  Future<PeriodSummary> getPeriodSummary({
    int? startDateMs,
    int? endDateMs,
  }) async {
    final whereParts = <String>[
      'is_deleted = 0',
      "type IN ('income', 'expense')",
    ];
    final args = <Object?>[];
    if (startDateMs != null) {
      whereParts.add('date >= ?');
      args.add(startDateMs);
    }
    if (endDateMs != null) {
      whereParts.add('date <= ?');
      args.add(endDateMs);
    }

    final rows = await _db.rawQuery(
      '''
      SELECT
        COALESCE(SUM(CASE WHEN type = 'income' THEN amount ELSE 0 END), 0.0) AS total_income,
        COALESCE(SUM(CASE WHEN type = 'expense' THEN amount ELSE 0 END), 0.0) AS total_expense
      FROM transactions
      WHERE ${whereParts.join(' AND ')}
      ''',
      args,
    );
    final row = rows.first;
    return PeriodSummary(
      income: (row['total_income'] as num?)?.toDouble() ?? 0.0,
      expense: (row['total_expense'] as num?)?.toDouble() ?? 0.0,
    );
  }

  Future<List<CategorySpending>> getSpendingByCategory({
    int? startDateMs,
    int? endDateMs,
    String type = 'expense',
  }) async {
    assert(type == 'expense' || type == 'income');
    final whereParts = <String>[
      't.is_deleted = 0',
      't.type = ?',
    ];
    final args = <Object?>[type];
    if (startDateMs != null) {
      whereParts.add('t.date >= ?');
      args.add(startDateMs);
    }
    if (endDateMs != null) {
      whereParts.add('t.date <= ?');
      args.add(endDateMs);
    }

    final rows = await _db.rawQuery(
      '''
      SELECT
        t.category_id,
        COALESCE(c.name, 'Uncategorized') AS category_name,
        c.color AS color_hex,
        c.icon AS icon_key,
        SUM(t.amount) AS total,
        COUNT(*) AS tx_count
      FROM transactions t
      LEFT JOIN categories c ON c.id = t.category_id
      WHERE ${whereParts.join(' AND ')}
      GROUP BY t.category_id
      ORDER BY total DESC
      ''',
      args,
    );

    return rows
        .map(
          (row) => CategorySpending(
            categoryId: row['category_id'] as String?,
            categoryName: (row['category_name'] as String?) ?? 'Uncategorized',
            colorHex: row['color_hex'] as String?,
            iconKey: row['icon_key'] as String?,
            total: (row['total'] as num?)?.toDouble() ?? 0.0,
            count: (row['tx_count'] as num?)?.toInt() ?? 0,
          ),
        )
        .toList(growable: false);
  }

  /// Rolls up subcategory transactions into their parent category group for
  /// top-level analytics drill-down. Strictly excludes internal transfers.
  Future<List<CategorySpending>> getSpendingByParentCategory({
    int? startDateMs,
    int? endDateMs,
    String type = 'expense',
  }) async {
    assert(type == 'expense' || type == 'income');
    final whereParts = <String>[
      't.is_deleted = 0',
      't.type = ?',
    ];
    final args = <Object?>[type];
    if (startDateMs != null) {
      whereParts.add('t.date >= ?');
      args.add(startDateMs);
    }
    if (endDateMs != null) {
      whereParts.add('t.date <= ?');
      args.add(endDateMs);
    }

    final rows = await _db.rawQuery(
      '''
      SELECT
        COALESCE(p.id, c.id) AS group_id,
        COALESCE(p.name, c.name, 'Uncategorized') AS group_name,
        COALESCE(p.color, c.color) AS color_hex,
        COALESCE(p.icon, c.icon) AS icon_key,
        SUM(t.amount) AS total,
        COUNT(*) AS tx_count,
        COUNT(DISTINCT CASE WHEN p.id IS NOT NULL THEN c.id END) AS sub_count
      FROM transactions t
      LEFT JOIN categories c ON c.id = t.category_id
      LEFT JOIN categories p ON p.id = c.parent_id AND p.is_deleted = 0
      WHERE ${whereParts.join(' AND ')}
      GROUP BY COALESCE(p.id, c.id)
      ORDER BY total DESC
      ''',
      args,
    );

    return rows
        .map(
          (row) => CategorySpending(
            categoryId: row['group_id'] as String?,
            categoryName: (row['group_name'] as String?) ?? 'Uncategorized',
            colorHex: row['color_hex'] as String?,
            iconKey: row['icon_key'] as String?,
            total: (row['total'] as num?)?.toDouble() ?? 0.0,
            count: (row['tx_count'] as num?)?.toInt() ?? 0,
            subcategoryCount: (row['sub_count'] as num?)?.toInt() ?? 0,
          ),
        )
        .toList(growable: false);
  }

  /// Drill-down breakdown showing every subcategory inside [parentCategoryId],
  /// including transactions directly assigned to the parent itself.
  Future<List<CategorySpending>> getSpendingBySubcategory({
    required String parentCategoryId,
    int? startDateMs,
    int? endDateMs,
    String type = 'expense',
  }) async {
    assert(type == 'expense' || type == 'income');
    final whereParts = <String>[
      't.is_deleted = 0',
      't.type = ?',
      '(c.parent_id = ? OR c.id = ?)',
    ];
    final args = <Object?>[type, parentCategoryId, parentCategoryId];
    if (startDateMs != null) {
      whereParts.add('t.date >= ?');
      args.add(startDateMs);
    }
    if (endDateMs != null) {
      whereParts.add('t.date <= ?');
      args.add(endDateMs);
    }

    final rows = await _db.rawQuery(
      '''
      SELECT
        c.id AS category_id,
        CASE
          WHEN c.id = ? THEN c.name || ' (General)'
          ELSE c.name
        END AS category_name,
        c.color AS color_hex,
        c.icon AS icon_key,
        SUM(t.amount) AS total,
        COUNT(*) AS tx_count
      FROM transactions t
      INNER JOIN categories c ON c.id = t.category_id
      WHERE ${whereParts.join(' AND ')}
      GROUP BY c.id
      ORDER BY total DESC
      ''',
      [parentCategoryId, ...args],
    );

    return rows
        .map(
          (row) => CategorySpending(
            categoryId: row['category_id'] as String?,
            categoryName: (row['category_name'] as String?) ?? 'Uncategorized',
            colorHex: row['color_hex'] as String?,
            iconKey: row['icon_key'] as String?,
            total: (row['total'] as num?)?.toDouble() ?? 0.0,
            count: (row['tx_count'] as num?)?.toInt() ?? 0,
          ),
        )
        .toList(growable: false);
  }

  Future<List<MonthlyCashFlow>> getMonthlyCashFlow({
    int? startDateMs,
    int? endDateMs,
  }) async {
    final whereParts = <String>[
      'is_deleted = 0',
      "type IN ('income', 'expense')",
    ];
    final args = <Object?>[];
    if (startDateMs != null) {
      whereParts.add('date >= ?');
      args.add(startDateMs);
    }
    if (endDateMs != null) {
      whereParts.add('date <= ?');
      args.add(endDateMs);
    }

    final rows = await _db.rawQuery(
      '''
      SELECT
        strftime('%Y-%m', date / 1000, 'unixepoch') AS month_key,
        COALESCE(SUM(CASE WHEN type = 'income' THEN amount ELSE 0 END), 0.0) AS income,
        COALESCE(SUM(CASE WHEN type = 'expense' THEN amount ELSE 0 END), 0.0) AS expense
      FROM transactions
      WHERE ${whereParts.join(' AND ')}
      GROUP BY month_key
      ORDER BY month_key ASC
      ''',
      args,
    );

    return rows
        .map(
          (row) => MonthlyCashFlow(
            monthKey: (row['month_key'] as String?) ?? '',
            income: (row['income'] as num?)?.toDouble() ?? 0.0,
            expense: (row['expense'] as num?)?.toDouble() ?? 0.0,
          ),
        )
        .where((e) => e.monthKey.isNotEmpty)
        .toList(growable: false);
  }

  /// Net worth trend across all active accounts, bucketed by day.
  Future<List<BalanceTrendPoint>> getBalanceTrend({
    int? startDateMs,
    int? endDateMs,
  }) async {
    final initialRows = await _db.rawQuery(
      'SELECT COALESCE(SUM(initial_balance), 0.0) AS total_initial FROM accounts WHERE is_deleted = 0',
    );
    var runningBalance =
        (initialRows.first['total_initial'] as num?)?.toDouble() ?? 0.0;

    final txRows = await _db.rawQuery('''
      SELECT t.date, t.type, t.amount
      FROM transactions t
      INNER JOIN accounts a ON a.id = t.account_id AND a.is_deleted = 0
      WHERE t.is_deleted = 0
      ORDER BY t.date ASC
    ''');

    final points = <BalanceTrendPoint>[];
    String? currentDayKey;
    int currentDayMs = 0;

    for (final row in txRows) {
      final dateMs = (row['date'] as num).toInt();
      final type = row['type'] as String;
      final amount = (row['amount'] as num).toDouble();
      final delta = (type == 'income' || type == 'transfer_in') ? amount : -amount;

      if (startDateMs != null && dateMs < startDateMs) {
        runningBalance += delta;
        continue;
      }
      if (endDateMs != null && dateMs > endDateMs) {
        break;
      }

      if (points.isEmpty && startDateMs != null) {
        points.add(BalanceTrendPoint(dateMs: startDateMs, balance: runningBalance));
      }

      final dt = DateTime.fromMillisecondsSinceEpoch(dateMs, isUtc: true);
      final dayKey =
          '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

      runningBalance += delta;

      if (currentDayKey == dayKey && points.isNotEmpty) {
        points[points.length - 1] =
            BalanceTrendPoint(dateMs: currentDayMs, balance: runningBalance);
      } else {
        currentDayKey = dayKey;
        currentDayMs = DateTime.utc(dt.year, dt.month, dt.day).millisecondsSinceEpoch;
        points.add(BalanceTrendPoint(dateMs: currentDayMs, balance: runningBalance));
      }
    }

    if (points.isEmpty) {
      final now = DateTime.now().toUtc().millisecondsSinceEpoch;
      points.add(BalanceTrendPoint(dateMs: endDateMs ?? now, balance: runningBalance));
    }

    return points;
  }

  String? _cleanNullable(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  int _nextTimestamp(int previous) {
    final now = _clockMs();
    return now > previous ? now : previous + 1;
  }
}
