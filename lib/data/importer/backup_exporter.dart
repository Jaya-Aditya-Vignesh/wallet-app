import 'dart:convert';

import 'package:csv/csv.dart';

import '../db/account_dao.dart';
import '../db/category_dao.dart';
import '../db/transaction_dao.dart';
import 'wallet_importer.dart';

class BackupExporter {
  BackupExporter({
    required AccountDao accountDao,
    required CategoryDao categoryDao,
    required TransactionDao transactionDao,
    required String deviceId,
  })  : _accountDao = accountDao,
        _categoryDao = categoryDao,
        _transactionDao = transactionDao,
        _deviceId = deviceId;

  final AccountDao _accountDao;
  final CategoryDao _categoryDao;
  final TransactionDao _transactionDao;
  final String _deviceId;

  /// Exports active transactions in Wallet's exact 10-column CSV schema so the
  /// backup can also be inspected in Excel or re-imported cleanly.
  Future<String> exportCsv() async {
    final accounts = await _accountDao.getAll(includeDeleted: true);
    final categories = await _categoryDao.getAll(includeDeleted: true);
    final transactions = await _transactionDao.getAll(includeDeleted: false);

    final accountNames = {for (final a in accounts) a.id: a.name};
    final categoryNames = {for (final c in categories) c.id: c.name};

    final rows = <List<dynamic>>[WalletImporter.requiredColumns];
    for (final tx in transactions) {
      final exportType = tx.isTransfer
          ? (tx.isTransferOut ? 'expense' : 'income')
          : tx.type;
      final signedAmount = tx.signedAmount;
      final dateIso = DateTime.fromMillisecondsSinceEpoch(tx.date, isUtc: true)
          .toIso8601String();
      final labelsJoined = tx.labelList.isEmpty ? '' : tx.labelList.join('; ');

      rows.add([
        tx.externalId ?? tx.id,
        dateIso,
        accountNames[tx.accountId] ?? tx.accountId,
        tx.categoryId != null ? (categoryNames[tx.categoryId] ?? '') : '',
        exportType,
        tx.isTransfer ? 'true' : 'false',
        signedAmount,
        tx.paymentType ?? '',
        tx.note ?? '',
        labelsJoined,
      ]);
    }

    return const ListToCsvConverter().convert(rows);
  }

  /// Exports a full JSON backup including all tables (including soft-deleted
  /// records for full sync-safe archival).
  Future<String> exportJson({bool includeDeleted = true}) async {
    final accounts = await _accountDao.getAll(includeDeleted: includeDeleted);
    final categories = await _categoryDao.getAll(includeDeleted: includeDeleted);
    final transactions =
        await _transactionDao.getAll(includeDeleted: includeDeleted);

    final payload = {
      'schema_version': 1,
      'exported_at': DateTime.now().toUtc().toIso8601String(),
      'device_id': _deviceId,
      'accounts': accounts.map((a) => a.toMap()).toList(growable: false),
      'categories': categories.map((c) => c.toMap()).toList(growable: false),
      'transactions': transactions.map((t) => t.toMap()).toList(growable: false),
    };

    return const JsonEncoder.withIndent('  ').convert(payload);
  }
}
