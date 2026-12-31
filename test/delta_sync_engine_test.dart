import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:wallet_clone/data/db/account_dao.dart';
import 'package:wallet_clone/data/db/app_database.dart';
import 'package:wallet_clone/data/db/delta_log_writer.dart';
import 'package:wallet_clone/data/db/transaction_dao.dart';
import 'package:wallet_clone/data/sync/delta_sync_engine.dart';
import 'package:wallet_clone/data/sync/drive_client.dart';

class FakeDriveClient implements DriveStorageClient {
  final Map<String, ({String id, String name, String content, DateTime modified})>
      _files = {};
  int _nextId = 1;

  @override
  Future<String> downloadFileContent(String fileId) async {
    final match = _files.values.firstWhere((f) => f.id == fileId);
    return match.content;
  }

  @override
  Future<List<RemoteDeltaFile>> listDeltaFiles() async {
    return _files.values
        .map(
          (f) => RemoteDeltaFile(
            id: f.id,
            name: f.name,
            modifiedTime: f.modified,
            sizeBytes: f.content.length,
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<RemoteDeltaFile> uploadOrUpdateFile({
    required String fileName,
    required String content,
  }) async {
    final existing = _files[fileName];
    final id = existing?.id ?? 'drive_${_nextId++}';
    final now = DateTime.now().toUtc();
    _files[fileName] = (id: id, name: fileName, content: content, modified: now);
    return RemoteDeltaFile(
      id: id,
      name: fileName,
      modifiedTime: now,
      sizeBytes: content.length,
    );
  }

  void corruptFile(String fileName, String content) {
    final existing = _files[fileName]!;
    _files[fileName] = (
      id: existing.id,
      name: existing.name,
      content: content,
      modified: DateTime.now().toUtc(),
    );
  }
}

class _SimDevice {
  _SimDevice({
    required this.deviceId,
    required this.db,
    required this.log,
    required this.accountDao,
    required this.txDao,
    required this.engine,
  });

  final String deviceId;
  final AppDatabase db;
  final DeltaLogWriter log;
  final AccountDao accountDao;
  final TransactionDao txDao;
  final DeltaSyncEngine engine;

  static Future<_SimDevice> create({
    required Directory root,
    required String deviceId,
    required FakeDriveClient drive,
    required int Function() clockMs,
  }) async {
    final db = await AppDatabase.openInMemory();
    final logFile = File(p.join(root.path, 'changes_$deviceId.jsonl'));
    final log = DeltaLogWriter.forFile(logFile);
    final accountDao = AccountDao(database: db, deltaLog: log, clockMs: clockMs);
    final txDao = TransactionDao(database: db, deltaLog: log, clockMs: clockMs);
    final engine = DeltaSyncEngine(
      database: db,
      localDeltaLog: log,
      driveClient: drive,
      myDeviceId: deviceId,
      clockMs: clockMs,
    );
    return _SimDevice(
      deviceId: deviceId,
      db: db,
      log: log,
      accountDao: accountDao,
      txDao: txDao,
      engine: engine,
    );
  }

  Future<void> dispose() => db.close();
}

void main() {
  late Directory tempDir;
  late FakeDriveClient drive;
  late _SimDevice android;
  late _SimDevice windows;
  var androidClock = 1000;
  var windowsClock = 1000;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('wallet_sync_test_');
    drive = FakeDriveClient();
    androidClock = 1000;
    windowsClock = 1000;
    android = await _SimDevice.create(
      root: tempDir,
      deviceId: 'android-001',
      drive: drive,
      clockMs: () => androidClock,
    );
    windows = await _SimDevice.create(
      root: tempDir,
      deviceId: 'windows-002',
      drive: drive,
      clockMs: () => windowsClock,
    );
  });

  tearDown(() async {
    await android.dispose();
    await windows.dispose();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('converges across two devices with LWW conflict resolution and soft deletes',
      () async {
    // 1. Android creates account & transaction at t=1000.
    final bank = await android.accountDao.create(
      name: 'ICICI',
      type: 'bank',
      initialBalance: 5000,
    );
    final tx = await android.txDao.create(
      accountId: bank.id,
      amount: 200,
      type: 'expense',
      note: 'Coffee',
      date: 1700000000000,
    );

    await android.engine.sync();
    final winReport1 = await windows.engine.sync();
    expect(winReport1.eventsApplied, equals(2));

    expect(await windows.txDao.getById(tx.id), isNotNull);
    expect(await windows.accountDao.getAccountBalance(bank.id), closeTo(4800, 0.001));

    // 2. Concurrent edits: Android edits at t=1500, Windows edits at t=2000 (Windows wins).
    androidClock = 1500;
    await android.txDao.update(tx.copyWith(amount: 220, note: 'Android edit'));

    windowsClock = 2000;
    await windows.txDao.update(tx.copyWith(amount: 250, note: 'Windows edit'));

    await android.engine.sync();
    await windows.engine.sync();
    // Android pulls Windows' newer t=2000 edit.
    await android.engine.sync();

    final onAndroid = await android.txDao.getById(tx.id);
    final onWindows = await windows.txDao.getById(tx.id);
    expect(onAndroid!.amount, closeTo(250, 0.001));
    expect(onAndroid.note, equals('Windows edit'));
    expect(onWindows!.amount, closeTo(250, 0.001));

    // 3. Delete on Android at t=3000 must NOT be resurrected by older edit.
    androidClock = 3000;
    await android.txDao.softDelete(tx.id);
    await android.engine.sync();
    await windows.engine.sync();

    final deletedOnWindows = await windows.txDao.getById(tx.id);
    expect(deletedOnWindows!.isDeleted, isTrue);
    expect(await windows.accountDao.getAccountBalance(bank.id), closeTo(5000, 0.001));
  });

  test('resolves duplicate external_id imports without UNIQUE constraint crash',
      () async {
    final bankA = await android.accountDao.create(name: 'Bank', type: 'bank');
    final bankW = await windows.accountDao.create(name: 'Bank', type: 'bank');

    // Both devices import the exact same Wallet record independently with different UUIDs.
    androidClock = 1000;
    await android.txDao.create(
      accountId: bankA.id,
      externalId: 'Record_abc123',
      amount: 500,
      type: 'expense',
      note: 'Original import',
      date: 1700000000000,
    );

    windowsClock = 2000;
    await windows.txDao.create(
      accountId: bankW.id,
      externalId: 'Record_abc123',
      amount: 500,
      type: 'expense',
      note: 'Updated on Windows',
      date: 1700000000000,
    );

    await windows.engine.sync();
    final report = await android.engine.sync();
    expect(report.warnings, isEmpty);

    final allAndroidTx = await android.txDao.getAll();
    expect(allAndroidTx, hasLength(1));
    expect(allAndroidTx.first.note, equals('Updated on Windows'));
  });

  test('stops checkpoint before malformed trailing JSON line and recovers on retry',
      () async {
    final acc = await android.accountDao.create(name: 'Cash', type: 'cash');
    await android.engine.sync();

    final goodLines = await android.log.readLines();
    drive.corruptFile(
      'changes_android-001.jsonl',
      '${goodLines.join('\n')}\n{"broken":true',
    );

    final report1 = await windows.engine.sync();
    expect(report1.eventsApplied, equals(1));
    expect(report1.warnings, isNotEmpty);

    final meta1 = await windows.engine.getSyncMeta('android-001');
    expect(meta1.lastProcessedLine, equals(1));
    expect(await windows.accountDao.getById(acc.id), isNotNull);

    // Repair remote log with a valid second record.
    androidClock = 2000;
    await android.txDao.create(
      accountId: acc.id,
      amount: 99,
      type: 'expense',
      date: 1700000000000,
    );
    await android.engine.sync();

    final report2 = await windows.engine.sync();
    expect(report2.warnings, isEmpty);
    expect(report2.eventsApplied, equals(1));
    expect((await windows.engine.getSyncMeta('android-001')).lastProcessedLine, equals(2));
  });
}
