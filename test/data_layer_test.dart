import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:wallet_clone/data/db/account_dao.dart';
import 'package:wallet_clone/data/db/app_database.dart';
import 'package:wallet_clone/data/db/category_dao.dart';
import 'package:wallet_clone/data/db/delta_log_writer.dart';
import 'package:wallet_clone/data/db/transaction_dao.dart';
import 'package:wallet_clone/data/models/delta_event.dart';

void main() {
  late Directory tempDir;
  late AppDatabase db;
  late DeltaLogWriter log;
  late AccountDao accountDao;
  late CategoryDao categoryDao;
  late TransactionDao txDao;
  var clock = 1000;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('wallet_data_test_');
    clock = 1000;
    db = await AppDatabase.openInMemory();
    log = DeltaLogWriter.forFile(File(p.join(tempDir.path, 'changes_dev1.jsonl')));
    accountDao = AccountDao(database: db, deltaLog: log, clockMs: () => clock++);
    categoryDao = CategoryDao(database: db, deltaLog: log, clockMs: () => clock++);
    txDao = TransactionDao(database: db, deltaLog: log, clockMs: () => clock++);
  });

  tearDown(() async {
    await db.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('computes account balances and excludes transfers from analytics', () async {
    final bank = await accountDao.create(
      name: 'HDFC Bank',
      type: 'bank',
      initialBalance: 10000,
    );
    final cash = await accountDao.create(
      name: 'Cash',
      type: 'cash',
      initialBalance: 500,
    );
    final food = await categoryDao.create(name: 'Food', type: 'expense');
    final salary = await categoryDao.create(name: 'Salary', type: 'income');

    final tDate = DateTime.utc(2026, 8, 10, 12, 0).millisecondsSinceEpoch;
    await txDao.create(
      accountId: bank.id,
      categoryId: salary.id,
      amount: 50000,
      type: 'income',
      date: tDate,
    );
    await txDao.create(
      accountId: bank.id,
      categoryId: food.id,
      amount: 1200,
      type: 'expense',
      labels: ['lunch', 'work'],
      date: tDate + 1000,
    );
    final pair = await txDao.createTransfer(
      fromAccountId: bank.id,
      toAccountId: cash.id,
      amount: 3000,
      date: tDate + 2000,
      note: 'ATM withdrawal',
    );
    expect(pair.outLeg.transferPairId, isNotNull);
    expect(pair.outLeg.transferPairId, equals(pair.inLeg.transferPairId));

    // Balances reflect transfers accurately.
    expect(await accountDao.getAccountBalance(bank.id), closeTo(55800, 0.001));
    expect(await accountDao.getAccountBalance(cash.id), closeTo(3500, 0.001));

    // Analytics strictly ignore transfers.
    final summary = await txDao.getPeriodSummary();
    expect(summary.income, closeTo(50000, 0.001));
    expect(summary.expense, closeTo(1200, 0.001));

    final breakdown = await txDao.getSpendingByCategory();
    expect(breakdown, hasLength(1));
    expect(breakdown.first.categoryName, equals('Food'));
    expect(breakdown.first.total, closeTo(1200, 0.001));

    // Soft-deleting one leg of a transfer deletes both legs atomically.
    await txDao.softDelete(pair.outLeg.id);
    expect(await accountDao.getAccountBalance(bank.id), closeTo(58800, 0.001));
    expect(await accountDao.getAccountBalance(cash.id), closeTo(500, 0.001));

    // Every mutation emitted a valid JSONL delta event.
    final lines = await log.readLines();
    expect(lines.length, greaterThanOrEqualTo(9));
    for (final line in lines) {
      final event = DeltaEvent.parseLine(line);
      expect(event.op, equals('upsert'));
    }
  });

  test('promotes subcategories when parent category is soft-deleted', () async {
    final parent = await categoryDao.create(name: 'Food', type: 'expense');
    final child = await categoryDao.create(
      name: 'Coffee',
      type: 'expense',
      parentId: parent.id,
    );

    await categoryDao.softDelete(parent.id);

    final updatedChild = await categoryDao.getById(child.id);
    expect(updatedChild, isNotNull);
    expect(updatedChild!.isDeleted, isFalse);
    expect(updatedChild.parentId, isNull);
  });

  test('filters transactions by search text and label', () async {
    final acc = await accountDao.create(name: 'Wallet', type: 'cash');
    final date = DateTime.utc(2026, 8, 12).millisecondsSinceEpoch;
    await txDao.create(
      accountId: acc.id,
      amount: 250,
      type: 'expense',
      payee: 'Blue Tokai',
      note: 'Morning espresso',
      labels: ['coffee', 'work'],
      date: date,
    );
    await txDao.create(
      accountId: acc.id,
      amount: 800,
      type: 'expense',
      payee: 'Metro Card',
      labels: ['commute'],
      date: date + 1000,
    );

    final byLabel = await txDao.queryFiltered(
      const TransactionFilter(label: 'coffee'),
    );
    expect(byLabel, hasLength(1));
    expect(byLabel.first.payee, equals('Blue Tokai'));

    final bySearch = await txDao.queryFiltered(
      const TransactionFilter(search: 'espresso'),
    );
    expect(bySearch, hasLength(1));
    expect(bySearch.first.amount, closeTo(250, 0.001));
  });

  test('organizes flat categories into Wallet hierarchy and drills down analytics',
      () async {
    final bank = await accountDao.create(name: 'Bank', type: 'bank');
    final groceries = await categoryDao.create(name: 'Groceries', type: 'expense');
    final cafe = await categoryDao.create(name: 'Bar, cafe', type: 'expense');
    final fuel = await categoryDao.create(name: 'Fuel', type: 'expense');
    final salary = await categoryDao.create(name: 'Wage, invoices', type: 'income');

    final tDate = DateTime.utc(2026, 8, 10, 12, 0).millisecondsSinceEpoch;
    await txDao.create(
      accountId: bank.id,
      categoryId: groceries.id,
      amount: 1500,
      type: 'expense',
      date: tDate,
    );
    await txDao.create(
      accountId: bank.id,
      categoryId: cafe.id,
      amount: 500,
      type: 'expense',
      date: tDate + 1000,
    );
    await txDao.create(
      accountId: bank.id,
      categoryId: fuel.id,
      amount: 800,
      type: 'expense',
      date: tDate + 2000,
    );
    await txDao.create(
      accountId: bank.id,
      categoryId: salary.id,
      amount: 40000,
      type: 'income',
      date: tDate + 3000,
    );

    final org = await categoryDao.organizeIntoWalletHierarchy();
    expect(org.parentsCreated, equals(3)); // Food & Drinks, Vehicle, Income
    expect(org.subcategoriesLinked, equals(4));

    // Parent-level rollup combines Groceries + Bar, cafe under Food & Drinks.
    final parentBreakdown = await txDao.getSpendingByParentCategory(type: 'expense');
    expect(parentBreakdown, hasLength(2));
    expect(parentBreakdown.first.categoryName, equals('Food & Drinks'));
    expect(parentBreakdown.first.total, closeTo(2000, 0.001));
    expect(parentBreakdown.first.subcategoryCount, equals(2));
    expect(parentBreakdown.last.categoryName, equals('Vehicle'));
    expect(parentBreakdown.last.total, closeTo(800, 0.001));

    // Drill-down inside Food & Drinks returns Groceries and Bar, cafe separately.
    final subBreakdown = await txDao.getSpendingBySubcategory(
      parentCategoryId: parentBreakdown.first.categoryId!,
      type: 'expense',
    );
    expect(subBreakdown, hasLength(2));
    expect(subBreakdown.first.categoryName, equals('Groceries'));
    expect(subBreakdown.first.total, closeTo(1500, 0.001));
    expect(subBreakdown.last.categoryName, equals('Bar, cafe'));
    expect(subBreakdown.last.total, closeTo(500, 0.001));
  });
}
