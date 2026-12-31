import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../core/constants.dart';
import '../../core/device_id_service.dart';

class AppDatabase {
  AppDatabase._(this.db);

  final Database db;
  static bool _ffiInitialized = false;

  static void ensurePlatformInitialized() {
    if (kIsWeb) {
      throw UnsupportedError('Web platform is not supported.');
    }
    if ((Platform.isWindows || Platform.isLinux || Platform.isMacOS) &&
        !_ffiInitialized) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      _ffiInitialized = true;
    }
  }

  static Future<AppDatabase> open({
    DeviceIdService? deviceIdService,
    String? overridePath,
  }) async {
    ensurePlatformInitialized();
    final dbPath = overridePath ??
        await (deviceIdService ?? DeviceIdService()).getDatabasePath();

    final db = await databaseFactory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: AppConstants.databaseVersion,
        onConfigure: (database) async {
          await database.execute('PRAGMA foreign_keys = OFF');
        },
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      ),
    );
    return AppDatabase._(db);
  }

  /// Opens an isolated in-memory database for unit tests.
  static Future<AppDatabase> openInMemory() async {
    ensurePlatformInitialized();
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: AppConstants.databaseVersion,
        singleInstance: false,
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      ),
    );
    return AppDatabase._(db);
  }

  static Future<void> _onCreate(Database db, int version) async {
    final batch = db.batch();

    batch.execute('''
      CREATE TABLE accounts (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        type TEXT NOT NULL,
        currency TEXT NOT NULL DEFAULT 'INR',
        initial_balance REAL NOT NULL DEFAULT 0.0,
        updated_at INTEGER NOT NULL,
        is_deleted INTEGER NOT NULL DEFAULT 0
      )
    ''');

    batch.execute('''
      CREATE TABLE categories (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        parent_id TEXT,
        type TEXT NOT NULL,
        color TEXT,
        icon TEXT,
        updated_at INTEGER NOT NULL,
        is_deleted INTEGER NOT NULL DEFAULT 0
      )
    ''');

    batch.execute('''
      CREATE TABLE transactions (
        id TEXT PRIMARY KEY,
        external_id TEXT UNIQUE,
        account_id TEXT NOT NULL,
        category_id TEXT,
        amount REAL NOT NULL,
        type TEXT NOT NULL,
        payment_type TEXT,
        payee TEXT,
        note TEXT,
        labels TEXT,
        date INTEGER NOT NULL,
        transfer_pair_id TEXT,
        updated_at INTEGER NOT NULL,
        is_deleted INTEGER NOT NULL DEFAULT 0
      )
    ''');

    batch.execute('''
      CREATE TABLE sync_meta (
        device_id TEXT PRIMARY KEY,
        last_processed_line INTEGER NOT NULL DEFAULT 0,
        last_synced_at INTEGER NOT NULL DEFAULT 0
      )
    ''');

    batch.execute(
      'CREATE INDEX idx_transactions_date ON transactions(date DESC)',
    );
    batch.execute(
      'CREATE INDEX idx_transactions_account_id ON transactions(account_id)',
    );
    batch.execute(
      'CREATE INDEX idx_transactions_category_id ON transactions(category_id)',
    );
    batch.execute(
      'CREATE INDEX idx_transactions_transfer_pair ON transactions(transfer_pair_id)',
    );
    batch.execute(
      'CREATE INDEX idx_transactions_type_deleted ON transactions(type, is_deleted)',
    );
    batch.execute(
      'CREATE INDEX idx_accounts_deleted ON accounts(is_deleted)',
    );
    batch.execute(
      'CREATE INDEX idx_categories_deleted ON categories(is_deleted)',
    );

    await batch.commit(noResult: true);
  }

  static Future<void> _onUpgrade(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    // Future schema migrations go here.
  }

  Future<void> close() => db.close();
}
