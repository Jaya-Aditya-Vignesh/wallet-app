import 'dart:convert';
import 'dart:io';

import 'package:csv/csv.dart';
import 'package:excel/excel.dart' as xl;
import 'package:flutter/foundation.dart' hide Category;
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../core/constants.dart';
import '../db/account_dao.dart';
import '../db/app_database.dart';
import '../db/category_dao.dart';
import '../db/delta_log_writer.dart';
import '../db/transaction_dao.dart';
import '../models/account.dart';
import '../models/category.dart';
import '../models/delta_event.dart';
import '../models/transaction_record.dart';
import '../models/wallet_category_taxonomy.dart';

@immutable
class ImportRowError {
  const ImportRowError({
    required this.rowNumber,
    required this.message,
  });

  final int rowNumber; // 1-indexed spreadsheet/CSV row (header is row 1)
  final String message;
}

@immutable
class ProjectedAccountBalance {
  const ProjectedAccountBalance({
    required this.accountName,
    required this.currency,
    required this.currentBalance,
    required this.projectedBalance,
    required this.isNew,
  });

  final String accountName;
  final String currency;
  final double currentBalance;
  final double projectedBalance;
  final bool isNew;

  double get delta => projectedBalance - currentBalance;
}

@immutable
class WalletImportPreview {
  const WalletImportPreview({
    required this.sourceFileName,
    required this.totalRows,
    required this.newAccounts,
    required this.newCategories,
    required this.newTransactions,
    required this.duplicatesSkipped,
    required this.transfersPaired,
    required this.errors,
    required this.projectedBalances,
  });

  final String sourceFileName;
  final int totalRows;
  final List<Account> newAccounts;
  final List<Category> newCategories;
  final List<TransactionRecord> newTransactions;
  final int duplicatesSkipped;
  final int transfersPaired;
  final List<ImportRowError> errors;
  final List<ProjectedAccountBalance> projectedBalances;

  bool get hasChanges =>
      newAccounts.isNotEmpty ||
      newCategories.isNotEmpty ||
      newTransactions.isNotEmpty;
}

@immutable
class WalletImportResult {
  const WalletImportResult({
    required this.accountsCreated,
    required this.categoriesCreated,
    required this.transactionsImported,
    required this.duplicatesSkipped,
    required this.transfersPaired,
    required this.deltaEventsAppended,
  });

  final int accountsCreated;
  final int categoriesCreated;
  final int transactionsImported;
  final int duplicatesSkipped;
  final int transfersPaired;
  final int deltaEventsAppended;
}

/// Ingests Wallet by BudgetBakers exported CSV/XLSX files matching the exact
/// 10-column schema:
/// `id`, `date`, `account`, `category`, `type`, `transfer`, `amount`,
/// `payment_type`, `note`, `labels`.
class WalletImporter {
  WalletImporter({
    required AppDatabase database,
    required DeltaLogWriter deltaLog,
    required AccountDao accountDao,
    required CategoryDao categoryDao,
    required TransactionDao transactionDao,
    Uuid? uuid,
    int Function()? clockMs,
  })  : _database = database,
        _deltaLog = deltaLog,
        _accountDao = accountDao,
        _categoryDao = categoryDao,
        _transactionDao = transactionDao,
        _uuid = uuid ?? const Uuid(),
        _clockMs = clockMs ?? (() => DateTime.now().toUtc().millisecondsSinceEpoch);

  static const List<String> requiredColumns = [
    'id',
    'date',
    'account',
    'category',
    'type',
    'transfer',
    'amount',
    'payment_type',
    'note',
    'labels',
  ];

  static const int _transferPairWindowMs = 60 * 1000; // ±60 seconds

  final AppDatabase _database;
  final DeltaLogWriter _deltaLog;
  final AccountDao _accountDao;
  final CategoryDao _categoryDao;
  final TransactionDao _transactionDao;
  final Uuid _uuid;
  final int Function() _clockMs;

  Future<WalletImportPreview> previewFile(File file) async {
    final bytes = await file.readAsBytes();
    final name = file.uri.pathSegments.isNotEmpty
        ? file.uri.pathSegments.last
        : file.path;
    return previewBytes(fileName: name, bytes: bytes);
  }

  /// Parses and validates CSV/XLSX bytes without mutating SQLite or the delta log.
  Future<WalletImportPreview> previewBytes({
    required String fileName,
    required Uint8List bytes,
  }) async {
    final lower = fileName.toLowerCase();
    final List<List<dynamic>> rawRows;
    if (lower.endsWith('.xlsx') || lower.endsWith('.xlsm')) {
      rawRows = _readXlsxRows(bytes);
    } else if (lower.endsWith('.csv')) {
      rawRows = _readCsvRows(bytes);
    } else {
      throw FormatException(
        'Unsupported file type "$fileName". Please select a .csv or .xlsx file.',
      );
    }

    if (rawRows.isEmpty) {
      throw const FormatException('The selected file is empty.');
    }

    final headerMap = _parseHeaders(rawRows.first);
    final missing = requiredColumns
        .where((col) => !headerMap.containsKey(col))
        .toList(growable: false);
    if (missing.isNotEmpty) {
      throw FormatException(
        'Missing required columns: ${missing.join(', ')}.\n'
        'Expected: ${requiredColumns.join(', ')}',
      );
    }

    final nowMs = _clockMs();

    // Load current DB state for deduplication & account/category lookup.
    final existingExternalIds = await _transactionDao.getAllExternalIds();
    final seenExternalIds = <String>{...existingExternalIds};

    final existingAccounts = await _accountDao.getAll(includeDeleted: false);
    final accountsByKey = <String, Account>{
      for (final a in existingAccounts) a.name.trim().toLowerCase(): a,
    };
    final existingAccountBalances = <String, double>{
      for (final ab in await _accountDao.getAccountsWithBalances())
        ab.account.id: ab.balance,
    };

    final existingCategories = await _categoryDao.getAll(includeDeleted: false);
    final categoriesByKey = <String, Category>{
      for (final c in existingCategories) _categoryKey(c.name, c.type): c,
    };
    final categoriesByNameOnly = <String, Category>{
      for (final c in existingCategories) c.name.trim().toLowerCase(): c,
    };

    final newAccounts = <Account>[];
    final newCategories = <Category>[];
    final newTransactions = <TransactionRecord>[];
    final errors = <ImportRowError>[];
    var duplicatesSkipped = 0;
    var totalDataRows = 0;
    var colorIndex = 0;

    for (var rowIdx = 1; rowIdx < rawRows.length; rowIdx++) {
      final row = rawRows[rowIdx];
      if (_isRowBlank(row)) continue;
      totalDataRows++;
      final displayRowNum = rowIdx + 1;

      dynamic cell(String col) {
        final idx = headerMap[col]!;
        return idx < row.length ? row[idx] : null;
      }

      // 1. external_id deduplication
      final externalId = _cellToTrimmedString(cell('id'));
      if (externalId != null && seenExternalIds.contains(externalId)) {
        duplicatesSkipped++;
        continue;
      }

      // 2. date -> UTC epoch ms
      final dateMs = _parseDateToUtcMs(cell('date'));
      if (dateMs == null) {
        errors.add(
          ImportRowError(
            rowNumber: displayRowNum,
            message: 'Invalid or missing date: "${cell('date')}"',
          ),
        );
        continue;
      }

      // 3. amount
      final rawAmount = _parseAmount(cell('amount'));
      if (rawAmount == null) {
        errors.add(
          ImportRowError(
            rowNumber: displayRowNum,
            message: 'Invalid or missing amount: "${cell('amount')}"',
          ),
        );
        continue;
      }

      // 4. account
      final accountName = _cellToTrimmedString(cell('account'));
      if (accountName == null) {
        errors.add(
          ImportRowError(
            rowNumber: displayRowNum,
            message: 'Missing account name.',
          ),
        );
        continue;
      }

      final accountKey = accountName.toLowerCase();
      var account = accountsByKey[accountKey];
      if (account == null) {
        account = Account(
          id: _uuid.v4(),
          name: accountName,
          type: accountKey == 'cash' ? 'cash' : 'bank',
          currency: AppConstants.defaultCurrency,
          initialBalance: 0.0,
          updatedAt: nowMs,
          isDeleted: false,
        );
        accountsByKey[accountKey] = account;
        newAccounts.add(account);
      }

      // 5. transfer & type resolution
      final isTransfer = _parseBool(cell('transfer'));
      final rawType = (_cellToTrimmedString(cell('type')) ?? '').toLowerCase();

      String resolvedType;
      if (isTransfer) {
        resolvedType = rawAmount < 0 ? 'transfer_out' : 'transfer_in';
      } else {
        if (rawType == 'expense' || rawType == 'income') {
          resolvedType = rawType;
        } else if (rawType.contains('inc')) {
          resolvedType = 'income';
        } else if (rawType.contains('exp')) {
          resolvedType = 'expense';
        } else {
          resolvedType = rawAmount < 0 ? 'expense' : 'income';
        }
      }

      // 6. category (leave null if blank on transfers)
      final categoryName = _cellToTrimmedString(cell('category'));
      String? categoryId;
      if (categoryName != null) {
        final inferredCatType = isTransfer
            ? (rawAmount < 0 ? 'expense' : 'income')
            : resolvedType;
        final exactKey = _categoryKey(categoryName, inferredCatType);
        final lowerName = categoryName.toLowerCase();
        var category = categoriesByKey[exactKey] ??
            (isTransfer ? categoriesByNameOnly[lowerName] : null);
        if (category == null) {
          // Automatically place imported Wallet subcategories under their parent group.
          String? parentId;
          final parentGroup = WalletCategoryTaxonomy.parentGroupForSubcategory(
            categoryName,
            inferredCatType,
          );
          if (parentGroup != null) {
            final parentKey = _categoryKey(parentGroup.name, parentGroup.type);
            var parentCat = categoriesByKey[parentKey];
            if (parentCat == null) {
              parentCat = Category(
                id: _uuid.v4(),
                name: parentGroup.name,
                type: parentGroup.type,
                color: parentGroup.colorHex,
                icon: parentGroup.iconKey,
                updatedAt: nowMs,
                isDeleted: false,
              );
              categoriesByKey[parentKey] = parentCat;
              categoriesByNameOnly.putIfAbsent(
                parentGroup.name.toLowerCase(),
                () => parentCat!,
              );
              newCategories.add(parentCat);
            }
            parentId = parentCat.id;
          }

          final colorHex = parentGroup?.colorHex ??
              AppConstants.categoryColorHexPalette[
                  colorIndex % AppConstants.categoryColorHexPalette.length];
          colorIndex++;
          category = Category(
            id: _uuid.v4(),
            name: categoryName,
            parentId: parentId,
            type: inferredCatType,
            color: colorHex,
            icon: AppConstants.suggestCategoryIconKey(categoryName, inferredCatType),
            updatedAt: nowMs,
            isDeleted: false,
          );
          categoriesByKey[exactKey] = category;
          categoriesByNameOnly.putIfAbsent(lowerName, () => category!);
          newCategories.add(category);
        }
        categoryId = category.id;
      }

      // 7. payment_type, note, labels
      final paymentType = _cellToTrimmedString(cell('payment_type'));
      final note = _cellToTrimmedString(cell('note'));
      final labelsRaw = _cellToTrimmedString(cell('labels'));
      final encodedLabels = labelsRaw == null
          ? null
          : TransactionRecord.encodeLabels(labelsRaw.split(RegExp(r'[,;]')));

      if (externalId != null) {
        seenExternalIds.add(externalId);
      }

      newTransactions.add(
        TransactionRecord(
          id: _uuid.v4(),
          externalId: externalId,
          accountId: account.id,
          categoryId: categoryId,
          amount: rawAmount.abs(),
          type: resolvedType,
          paymentType: paymentType,
          note: note,
          labels: encodedLabels,
          date: dateMs,
          updatedAt: nowMs,
          isDeleted: false,
        ),
      );
    }

    // 8. Pair matching transfer_out & transfer_in legs within ±60s and equal amount.
    final pairResult = _pairTransfers(newTransactions);

    // 9. Compute projected final balance per account.
    final deltasByAccount = <String, double>{};
    for (final tx in pairResult.transactions) {
      deltasByAccount[tx.accountId] =
          (deltasByAccount[tx.accountId] ?? 0.0) + tx.signedAmount;
    }

    final newAccountIds = newAccounts.map((a) => a.id).toSet();
    final projectedBalances = <ProjectedAccountBalance>[];
    for (final account in [...existingAccounts, ...newAccounts]) {
      final current = existingAccountBalances[account.id] ?? account.initialBalance;
      final delta = deltasByAccount[account.id] ?? 0.0;
      if (newAccountIds.contains(account.id) || delta != 0.0) {
        projectedBalances.add(
          ProjectedAccountBalance(
            accountName: account.name,
            currency: account.currency,
            currentBalance: current,
            projectedBalance: current + delta,
            isNew: newAccountIds.contains(account.id),
          ),
        );
      }
    }
    projectedBalances.sort(
      (a, b) => a.accountName.toLowerCase().compareTo(b.accountName.toLowerCase()),
    );

    return WalletImportPreview(
      sourceFileName: fileName,
      totalRows: totalDataRows,
      newAccounts: newAccounts,
      newCategories: newCategories,
      newTransactions: pairResult.transactions,
      duplicatesSkipped: duplicatesSkipped,
      transfersPaired: pairResult.pairsCount,
      errors: errors,
      projectedBalances: projectedBalances,
    );
  }

  /// Commits a previewed import in one SQLite transaction and batch-appends all
  /// new accounts, categories, and transactions to `changes_<device_id>.jsonl`.
  Future<WalletImportResult> commitPreview(WalletImportPreview preview) async {
    final events = <DeltaEvent>[];

    await _database.db.transaction((txn) async {
      final batch = txn.batch();

      for (final account in preview.newAccounts) {
        final map = account.toMap();
        batch.insert(
          'accounts',
          map,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        events.add(
          DeltaEvent.upsert(
            table: 'accounts',
            updatedAt: account.updatedAt,
            data: map,
          ),
        );
      }

      for (final category in preview.newCategories) {
        final map = category.toMap();
        batch.insert(
          'categories',
          map,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        events.add(
          DeltaEvent.upsert(
            table: 'categories',
            updatedAt: category.updatedAt,
            data: map,
          ),
        );
      }

      for (final record in preview.newTransactions) {
        final map = record.toMap();
        batch.insert(
          'transactions',
          map,
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
        events.add(
          DeltaEvent.upsert(
            table: 'transactions',
            updatedAt: record.updatedAt,
            data: map,
          ),
        );
      }

      await batch.commit(noResult: true);
    });

    await _deltaLog.appendAll(events);

    return WalletImportResult(
      accountsCreated: preview.newAccounts.length,
      categoriesCreated: preview.newCategories.length,
      transactionsImported: preview.newTransactions.length,
      duplicatesSkipped: preview.duplicatesSkipped,
      transfersPaired: preview.transfersPaired,
      deltaEventsAppended: events.length,
    );
  }

  ({List<TransactionRecord> transactions, int pairsCount}) _pairTransfers(
    List<TransactionRecord> records,
  ) {
    final result = List<TransactionRecord>.from(records);
    final usedInIndices = <int>{};
    var pairsCount = 0;

    final inIndices = <int>[];
    for (var i = 0; i < result.length; i++) {
      if (result[i].isTransferIn && result[i].transferPairId == null) {
        inIndices.add(i);
      }
    }

    for (var i = 0; i < result.length; i++) {
      final outTx = result[i];
      if (!outTx.isTransferOut || outTx.transferPairId != null) continue;

      int? bestMatchIdx;
      int bestTimeDiff = _transferPairWindowMs + 1;

      for (final j in inIndices) {
        if (usedInIndices.contains(j)) continue;
        final inTx = result[j];
        if (inTx.accountId == outTx.accountId) continue;
        if ((inTx.amount - outTx.amount).abs() > 1e-6) continue;
        final diff = (inTx.date - outTx.date).abs();
        if (diff <= _transferPairWindowMs && diff < bestTimeDiff) {
          bestTimeDiff = diff;
          bestMatchIdx = j;
        }
      }

      if (bestMatchIdx != null) {
        final pairId = _uuid.v4();
        result[i] = outTx.copyWith(transferPairId: pairId);
        result[bestMatchIdx] = result[bestMatchIdx].copyWith(transferPairId: pairId);
        usedInIndices.add(bestMatchIdx);
        pairsCount++;
      }
    }

    return (transactions: result, pairsCount: pairsCount);
  }

  List<List<dynamic>> _readCsvRows(Uint8List bytes) {
    var content = utf8.decode(bytes, allowMalformed: true);
    if (content.startsWith('\uFEFF')) {
      content = content.substring(1);
    }
    return const CsvToListConverter(
      shouldParseNumbers: false,
      eol: '\n',
    ).convert(content.replaceAll('\r\n', '\n').replaceAll('\r', '\n'));
  }

  List<List<dynamic>> _readXlsxRows(Uint8List bytes) {
    final workbook = xl.Excel.decodeBytes(bytes);
    if (workbook.tables.isEmpty) {
      throw const FormatException('Excel workbook contains no sheets.');
    }
    final firstSheet = workbook.tables.values.first;
    return firstSheet.rows
        .map(
          (row) => row
              .map<dynamic>((cell) => _unwrapExcelCell(cell?.value))
              .toList(growable: false),
        )
        .toList(growable: false);
  }

  dynamic _unwrapExcelCell(xl.CellValue? value) {
    if (value == null) return null;
    if (value is xl.TextCellValue) return value.value.toString();
    if (value is xl.IntCellValue) return value.value;
    if (value is xl.DoubleCellValue) return value.value;
    if (value is xl.BoolCellValue) return value.value;
    if (value is xl.DateTimeCellValue) {
      return DateTime.utc(
        value.year,
        value.month,
        value.day,
        value.hour,
        value.minute,
        value.second,
        value.millisecond,
      );
    }
    if (value is xl.DateCellValue) {
      return DateTime.utc(value.year, value.month, value.day);
    }
    if (value is xl.FormulaCellValue) return value.formula;
    return value.toString();
  }

  Map<String, int> _parseHeaders(List<dynamic> headerRow) {
    final map = <String, int>{};
    for (var i = 0; i < headerRow.length; i++) {
      var raw = _cellToTrimmedString(headerRow[i]);
      if (raw == null) continue;
      if (i == 0 && raw.startsWith('\uFEFF')) {
        raw = raw.substring(1).trim();
      }
      final normalized = raw.toLowerCase();
      map.putIfAbsent(normalized, () => i);
    }
    return map;
  }

  bool _isRowBlank(List<dynamic> row) {
    for (final value in row) {
      if (_cellToTrimmedString(value) != null) return false;
    }
    return true;
  }

  String? _cellToTrimmedString(dynamic value) {
    if (value == null) return null;
    final text = value.toString().trim();
    return text.isEmpty ? null : text;
  }

  double? _parseAmount(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    var text = value.toString().trim();
    if (text.isEmpty) return null;
    // Remove commas, currency symbols, and whitespace while keeping sign and decimal point.
    text = text.replaceAll(RegExp(r'[,\s₹$€£]'), '');
    return double.tryParse(text);
  }

  bool _parseBool(dynamic value) {
    if (value == null) return false;
    if (value is bool) return value;
    if (value is num) return value != 0;
    final text = value.toString().trim().toLowerCase();
    return text == 'true' || text == '1' || text == 'yes';
  }

  int? _parseDateToUtcMs(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) {
      return value.toUtc().millisecondsSinceEpoch;
    }
    if (value is num) {
      // Handle Excel serial date if encountered numerically.
      if (value > 20000 && value < 100000) {
        final excelEpoch = DateTime.utc(1899, 12, 30);
        final ms = (value * Duration.millisecondsPerDay).round();
        return excelEpoch.millisecondsSinceEpoch + ms;
      }
      return value.toInt();
    }
    final text = value.toString().trim();
    if (text.isEmpty) return null;

    // Standard ISO-8601 (handles '2026-08-15', '2026-08-15T14:30:00Z', '2026-08-15 14:30:00').
    final isoCandidate = text.contains(' ') && !text.contains('T')
        ? text.replaceFirst(' ', 'T')
        : text;
    final parsedIso = DateTime.tryParse(isoCandidate);
    if (parsedIso != null) {
      return parsedIso.toUtc().millisecondsSinceEpoch;
    }

    // Fallback for dd/MM/yyyy or yyyy/MM/dd variants.
    final slashMatch = RegExp(r'^(\d{1,4})[/-](\d{1,2})[/-](\d{1,4})(?:\s+(\d{1,2}):(\d{2})(?::(\d{2}))?)?$')
        .firstMatch(text);
    if (slashMatch != null) {
      final p1 = int.parse(slashMatch.group(1)!);
      final p2 = int.parse(slashMatch.group(2)!);
      final p3 = int.parse(slashMatch.group(3)!);
      final hour = int.tryParse(slashMatch.group(4) ?? '0') ?? 0;
      final minute = int.tryParse(slashMatch.group(5) ?? '0') ?? 0;
      final second = int.tryParse(slashMatch.group(6) ?? '0') ?? 0;
      final year = p1 > 100 ? p1 : p3;
      final month = p1 > 100 ? p2 : p2;
      final day = p1 > 100 ? p3 : p1;
      if (month >= 1 && month <= 12 && day >= 1 && day <= 31) {
        return DateTime.utc(year, month, day, hour, minute, second)
            .millisecondsSinceEpoch;
      }
    }

    return null;
  }

  String _categoryKey(String name, String type) =>
      '${name.trim().toLowerCase()}|${type.trim().toLowerCase()}';
}
