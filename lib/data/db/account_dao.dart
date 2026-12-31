import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../models/account.dart';
import '../models/delta_event.dart';
import 'app_database.dart';
import 'delta_log_writer.dart';

class AccountDao {
  AccountDao({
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

  Future<List<Account>> getAll({bool includeDeleted = false}) async {
    final rows = await _db.query(
      'accounts',
      where: includeDeleted ? null : 'is_deleted = 0',
      orderBy: 'LOWER(name) ASC',
    );
    return rows.map(Account.fromMap).toList(growable: false);
  }

  Future<Account?> getById(String id) async {
    final rows = await _db.query(
      'accounts',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Account.fromMap(rows.first);
  }

  /// Computes live balance per active account using the required rule:
  /// initial_balance + SUM(CASE WHEN type IN ('income', 'transfer_in') THEN amount ELSE -amount END)
  Future<List<AccountWithBalance>> getAccountsWithBalances() async {
    final rows = await _db.rawQuery('''
      SELECT
        a.*,
        a.initial_balance + COALESCE(
          SUM(
            CASE
              WHEN t.id IS NOT NULL AND t.is_deleted = 0 THEN
                CASE WHEN t.type IN ('income', 'transfer_in') THEN t.amount ELSE -t.amount END
              ELSE 0.0
            END
          ),
          0.0
        ) AS computed_balance
      FROM accounts a
      LEFT JOIN transactions t
        ON t.account_id = a.id AND t.is_deleted = 0
      WHERE a.is_deleted = 0
      GROUP BY a.id
      ORDER BY LOWER(a.name) ASC
    ''');

    return rows
        .map(
          (row) => AccountWithBalance(
            account: Account.fromMap(row),
            balance: (row['computed_balance'] as num?)?.toDouble() ?? 0.0,
          ),
        )
        .toList(growable: false);
  }

  Future<double> getAccountBalance(String accountId) async {
    final rows = await _db.rawQuery(
      '''
      SELECT
        a.initial_balance + COALESCE(
          SUM(
            CASE
              WHEN t.type IN ('income', 'transfer_in') THEN t.amount
              ELSE -t.amount
            END
          ),
          0.0
        ) AS computed_balance
      FROM accounts a
      LEFT JOIN transactions t
        ON t.account_id = a.id AND t.is_deleted = 0
      WHERE a.id = ?
      GROUP BY a.id
      ''',
      [accountId],
    );
    if (rows.isEmpty) return 0.0;
    return (rows.first['computed_balance'] as num?)?.toDouble() ?? 0.0;
  }

  Future<Account> create({
    required String name,
    required String type,
    String currency = 'INR',
    double initialBalance = 0.0,
    String? id,
    int? updatedAt,
  }) async {
    final account = Account(
      id: id ?? _uuid.v4(),
      name: name.trim(),
      type: type,
      currency: currency.trim().toUpperCase(),
      initialBalance: initialBalance,
      updatedAt: updatedAt ?? _clockMs(),
      isDeleted: false,
    );
    await upsert(account);
    return account;
  }

  Future<void> upsert(Account account) async {
    final normalized = account.copyWith(updatedAt: account.updatedAt);
    final map = normalized.toMap();
    await _db.insert(
      'accounts',
      map,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await _deltaLog.append(
      DeltaEvent.upsert(
        table: 'accounts',
        updatedAt: normalized.updatedAt,
        data: map,
      ),
    );
  }

  Future<Account> update(Account account) async {
    final updated = account.copyWith(
      name: account.name.trim(),
      currency: account.currency.trim().toUpperCase(),
      updatedAt: _nextTimestamp(account.updatedAt),
    );
    await upsert(updated);
    return updated;
  }

  Future<void> softDelete(String accountId) async {
    final existing = await getById(accountId);
    if (existing == null || existing.isDeleted) return;
    final deleted = existing.copyWith(
      isDeleted: true,
      updatedAt: _nextTimestamp(existing.updatedAt),
    );
    await upsert(deleted);
  }

  int _nextTimestamp(int previous) {
    final now = _clockMs();
    return now > previous ? now : previous + 1;
  }
}
