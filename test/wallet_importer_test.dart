import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:excel/excel.dart' as xl;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:wallet_clone/data/db/account_dao.dart';
import 'package:wallet_clone/data/db/app_database.dart';
import 'package:wallet_clone/data/db/category_dao.dart';
import 'package:wallet_clone/data/db/delta_log_writer.dart';
import 'package:wallet_clone/data/db/transaction_dao.dart';
import 'package:wallet_clone/data/importer/backup_exporter.dart';
import 'package:wallet_clone/data/importer/wallet_importer.dart';

void main() {
  late Directory tempDir;
  late AppDatabase db;
  late DeltaLogWriter log;
  late AccountDao accountDao;
  late CategoryDao categoryDao;
  late TransactionDao txDao;
  late WalletImporter importer;
  late BackupExporter exporter;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('wallet_import_test_');
    db = await AppDatabase.openInMemory();
    log = DeltaLogWriter.forFile(File(p.join(tempDir.path, 'changes_dev.jsonl')));
    accountDao = AccountDao(database: db, deltaLog: log);
    categoryDao = CategoryDao(database: db, deltaLog: log);
    txDao = TransactionDao(database: db, deltaLog: log);
    importer = WalletImporter(
      database: db,
      deltaLog: log,
      accountDao: accountDao,
      categoryDao: categoryDao,
      transactionDao: txDao,
    );
    exporter = BackupExporter(
      accountDao: accountDao,
      categoryDao: categoryDao,
      transactionDao: txDao,
      deviceId: 'dev-test',
    );
  });

  tearDown(() async {
    await db.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('imports exact 10-column CSV with dry-run purity, pairing, dedupe, and delta emission',
      () async {
    const csvContent = '\uFEFFid,date,account,category,type,transfer,amount,payment_type,note,labels\n'
        'Record_1,2026-08-01T10:00:00Z,HDFC Bank,Salary,income,false,50000,Bank Transfer,Aug salary,"work; income"\n'
        'Record_2,2026-08-02 13:15:00,Cash,Food,expense,FALSE,-250,Cash,Lunch,"food,office"\n'
        'Record_3,2026-08-03T09:00:00Z,HDFC Bank,,expense,true,-3400,UPI,ATM withdrawal,\n'
        'Record_4,2026-08-03T09:00:30Z,Cash,,income,1,3400,UPI,ATM deposit,\n'
        'Record_2,2026-08-02 13:15:00,Cash,Food,expense,FALSE,-250,Cash,Dup row,"food,office"\n'
        'Record_bad,not-a-date,Cash,Food,expense,false,-100,Cash,Bad date,\n';

    final bytes = Uint8List.fromList(utf8.encode(csvContent));
    final preview = await importer.previewBytes(
      fileName: 'wallet_export.csv',
      bytes: bytes,
    );

    expect(preview.totalRows, equals(6));
    expect(preview.newAccounts.map((a) => a.name).toSet(), equals({'HDFC Bank', 'Cash'}));
    expect(preview.newAccounts.firstWhere((a) => a.name == 'Cash').type, equals('cash'));
    expect(preview.newAccounts.firstWhere((a) => a.name == 'HDFC Bank').type, equals('bank'));
    expect(
      preview.newCategories.map((c) => c.name).toSet(),
      equals({'Income', 'Salary', 'Food'}),
    );
    expect(preview.newTransactions, hasLength(4));
    expect(preview.duplicatesSkipped, equals(1));
    expect(preview.transfersPaired, equals(1));
    expect(preview.errors, hasLength(1));

    // Dry-run MUST NOT touch SQLite or the delta log.
    expect(await accountDao.getAll(), isEmpty);
    expect(await txDao.getAll(), isEmpty);
    expect(await log.readLines(), isEmpty);

    // Commit and verify balances + delta log.
    final result = await importer.commitPreview(preview);
    expect(result.accountsCreated, equals(2));
    expect(result.categoriesCreated, equals(3));
    expect(result.transactionsImported, equals(4));
    expect(result.deltaEventsAppended, equals(9));
    expect((await log.readLines()).length, equals(9));

    final balances = await accountDao.getAccountsWithBalances();
    final hdfc = balances.firstWhere((b) => b.account.name == 'HDFC Bank');
    final cash = balances.firstWhere((b) => b.account.name == 'Cash');
    expect(hdfc.balance, closeTo(46600, 0.001));
    expect(cash.balance, closeTo(3150, 0.001));

    // Transfer pair shares transfer_pair_id and leaves category_id null.
    final tOut = await txDao.getByExternalId('Record_3');
    final tIn = await txDao.getByExternalId('Record_4');
    expect(tOut!.type, equals('transfer_out'));
    expect(tIn!.type, equals('transfer_in'));
    expect(tOut.categoryId, isNull);
    expect(tIn.categoryId, isNull);
    expect(tOut.transferPairId, isNotNull);
    expect(tOut.transferPairId, equals(tIn.transferPairId));

    // Labels normalized to JSON array.
    final foodTx = await txDao.getByExternalId('Record_2');
    expect(foodTx!.labelList, equals(['food', 'office']));

    // Re-importing same CSV skips every existing record.
    final secondPreview = await importer.previewBytes(
      fileName: 'wallet_export.csv',
      bytes: bytes,
    );
    expect(secondPreview.newTransactions, isEmpty);
    expect(secondPreview.duplicatesSkipped, equals(5));

    // Export CSV & JSON sanity check.
    final exportedCsv = await exporter.exportCsv();
    expect(exportedCsv, contains('Record_1'));
    expect(exportedCsv, contains('HDFC Bank'));

    final exportedJson = await exporter.exportJson();
    final decoded = jsonDecode(exportedJson) as Map<String, dynamic>;
    expect((decoded['transactions'] as List).length, equals(4));
  });

  test('imports XLSX workbook with typed cells', () async {
    final workbook = xl.Excel.createExcel();
    final sheet = workbook[workbook.getDefaultSheet()!];
    sheet.appendRow(
      WalletImporter.requiredColumns.map((h) => xl.TextCellValue(h)).toList(),
    );
    sheet.appendRow([
      xl.TextCellValue('Record_xlsx_1'),
      xl.DateTimeCellValue(year: 2026, month: 8, day: 15, hour: 18, minute: 30),
      xl.TextCellValue('SBI'),
      xl.TextCellValue('Groceries'),
      xl.TextCellValue('expense'),
      xl.BoolCellValue(false),
      xl.DoubleCellValue(-1234.5),
      xl.TextCellValue('Debit Card'),
      xl.TextCellValue('Supermarket'),
      xl.TextCellValue('home, essentials'),
    ]);
    final encoded = Uint8List.fromList(workbook.encode()!);

    final preview = await importer.previewBytes(
      fileName: 'history.xlsx',
      bytes: encoded,
    );
    expect(preview.errors, isEmpty);
    expect(preview.newTransactions, hasLength(1));
    expect(preview.newTransactions.first.amount, closeTo(1234.5, 0.001));
    expect(preview.newTransactions.first.type, equals('expense'));
    expect(preview.newTransactions.first.labelList, equals(['home', 'essentials']));
  });
}
