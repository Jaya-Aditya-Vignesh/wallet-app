import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/constants.dart';
import '../db/app_database.dart';
import '../db/delta_log_writer.dart';
import '../models/delta_event.dart';
import 'drive_client.dart';

@immutable
class SyncMetaRecord {
  const SyncMetaRecord({
    required this.deviceId,
    required this.lastProcessedLine,
    required this.lastSyncedAt,
  });

  final String deviceId;
  final int lastProcessedLine;
  final int lastSyncedAt;
}

@immutable
class SyncReport {
  const SyncReport({
    required this.pushedLocalLog,
    required this.pushedBytes,
    required this.remoteDevicesChecked,
    required this.eventsApplied,
    required this.eventsSkipped,
    required this.warnings,
    required this.syncedAtMs,
  });

  final bool pushedLocalLog;
  final int pushedBytes;
  final int remoteDevicesChecked;
  final int eventsApplied;
  final int eventsSkipped;
  final List<String> warnings;
  final int syncedAtMs;

  DateTime get syncedAt =>
      DateTime.fromMillisecondsSinceEpoch(syncedAtMs, isUtc: true);
}

/// Implements Device-Owned Delta Sync over Google Drive `appDataFolder`.
///
/// Critical invariants:
/// - Never syncs raw SQLite `.db` files.
/// - Each device pushes ONLY `changes_<myDeviceId>.jsonl`.
/// - Pulls & merges all other `changes_<remoteDeviceId>.jsonl` files using
///   Last-Write-Wins (`incoming.updated_at > local.updated_at`).
/// - Batches all writes per remote file in a single SQLite transaction.
/// - Handles `external_id` collisions gracefully if two devices imported the
///   same Wallet export independently before syncing.
class DeltaSyncEngine {
  DeltaSyncEngine({
    required AppDatabase database,
    required DeltaLogWriter localDeltaLog,
    required DriveStorageClient driveClient,
    required String myDeviceId,
    int Function()? clockMs,
  })  : _database = database,
        _localDeltaLog = localDeltaLog,
        _driveClient = driveClient,
        _myDeviceId = myDeviceId,
        _clockMs = clockMs ?? (() => DateTime.now().toUtc().millisecondsSinceEpoch);

  final AppDatabase _database;
  final DeltaLogWriter _localDeltaLog;
  final DriveStorageClient _driveClient;
  final String _myDeviceId;
  final int Function() _clockMs;

  bool _isSyncing = false;

  bool get isSyncing => _isSyncing;

  Database get _db => _database.db;

  Future<SyncMetaRecord> getSyncMeta(String deviceId) async {
    final rows = await _db.query(
      'sync_meta',
      where: 'device_id = ?',
      whereArgs: [deviceId],
      limit: 1,
    );
    if (rows.isEmpty) {
      return SyncMetaRecord(
        deviceId: deviceId,
        lastProcessedLine: 0,
        lastSyncedAt: 0,
      );
    }
    final row = rows.first;
    return SyncMetaRecord(
      deviceId: deviceId,
      lastProcessedLine: (row['last_processed_line'] as num?)?.toInt() ?? 0,
      lastSyncedAt: (row['last_synced_at'] as num?)?.toInt() ?? 0,
    );
  }

  Future<int?> getLastSyncedAt() async {
    final rows = await _db.rawQuery(
      'SELECT MAX(last_synced_at) AS max_ts FROM sync_meta',
    );
    final val = (rows.first['max_ts'] as num?)?.toInt() ?? 0;
    return val > 0 ? val : null;
  }

  /// Runs a full Push -> Pull -> LWW Merge cycle.
  Future<SyncReport> sync() async {
    if (_isSyncing) {
      throw StateError('A sync operation is already in progress.');
    }
    _isSyncing = true;
    try {
      final nowMs = _clockMs();
      final warnings = <String>[];

      // 1. PUSH: upload/overwrite only THIS device's own delta log.
      final localFile = await _localDeltaLog.getLogFile();
      var pushed = false;
      var pushedBytes = 0;
      if (await localFile.exists()) {
        final content = await localFile.readAsString(encoding: utf8);
        if (content.trim().isNotEmpty) {
          final myFileName = AppConstants.deltaFileNameForDevice(_myDeviceId);
          await _driveClient.uploadOrUpdateFile(
            fileName: myFileName,
            content: content,
          );
          pushed = true;
          pushedBytes = utf8.encode(content).length;
        }
      }

      // 2. PULL: list all other devices' `changes_*.jsonl` files.
      final remoteFiles = await _driveClient.listDeltaFiles();
      final myFileName = AppConstants.deltaFileNameForDevice(_myDeviceId);

      var remoteDevicesChecked = 0;
      var totalApplied = 0;
      var totalSkipped = 0;

      for (final file in remoteFiles) {
        if (file.name == myFileName) continue;
        final remoteDeviceId =
            AppConstants.extractDeviceIdFromDeltaFileName(file.name);
        if (remoteDeviceId == null || remoteDeviceId == _myDeviceId) continue;

        remoteDevicesChecked++;
        final content = await _driveClient.downloadFileContent(file.id);
        final mergeResult = await _mergeRemoteLog(
          remoteDeviceId: remoteDeviceId,
          content: content,
          syncTimestampMs: nowMs,
        );
        totalApplied += mergeResult.applied;
        totalSkipped += mergeResult.skipped;
        warnings.addAll(mergeResult.warnings);
      }

      // Record our own last push/sync timestamp in local-only sync_meta.
      final myMeta = await getSyncMeta(_myDeviceId);
      final localLines = pushed ? (await _localDeltaLog.readLines()).length : myMeta.lastProcessedLine;
      await _db.insert(
        'sync_meta',
        {
          'device_id': _myDeviceId,
          'last_processed_line': localLines,
          'last_synced_at': nowMs,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

      return SyncReport(
        pushedLocalLog: pushed,
        pushedBytes: pushedBytes,
        remoteDevicesChecked: remoteDevicesChecked,
        eventsApplied: totalApplied,
        eventsSkipped: totalSkipped,
        warnings: warnings,
        syncedAtMs: nowMs,
      );
    } finally {
      _isSyncing = false;
    }
  }

  Future<({int applied, int skipped, List<String> warnings})> _mergeRemoteLog({
    required String remoteDeviceId,
    required String content,
    required int syncTimestampMs,
  }) async {
    final meta = await getSyncMeta(remoteDeviceId);
    final rawLines = const LineSplitter().convert(content);

    // If a remote log starts after our checkpoint (unlikely unless reset), avoid negative work.
    var processedLine = meta.lastProcessedLine;
    if (processedLine > rawLines.length) {
      processedLine = rawLines.length;
    }

    var applied = 0;
    var skipped = 0;
    final warnings = <String>[];

    await _db.transaction((txn) async {
      var cursor = processedLine;
      for (var i = processedLine; i < rawLines.length; i++) {
        final line = rawLines[i].trim();
        if (line.isEmpty) {
          cursor = i + 1;
          continue;
        }

        final DeltaEvent event;
        try {
          event = DeltaEvent.parseLine(line);
        } catch (e) {
          // Stop advancing checkpoint at malformed line so a truncated upload
          // will be retried on the next sync cycle.
          warnings.add(
            'Stopped merging $remoteDeviceId at line ${i + 1}: $e',
          );
          break;
        }

        final didApply = await _applyEventLww(txn, event);
        if (didApply) {
          applied++;
        } else {
          skipped++;
        }
        cursor = i + 1;
      }

      await txn.insert(
        'sync_meta',
        {
          'device_id': remoteDeviceId,
          'last_processed_line': cursor,
          'last_synced_at': syncTimestampMs,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });

    return (applied: applied, skipped: skipped, warnings: warnings);
  }

  Future<bool> _applyEventLww(Transaction txn, DeltaEvent event) async {
    final table = event.table;
    final incoming = _sanitizeRowForTable(table, event.data, event.updatedAt);
    final id = incoming['id'] as String;
    final incomingUpdatedAt = (incoming['updated_at'] as num).toInt();

    final existingRows = await txn.query(
      table,
      columns: ['id', 'updated_at'],
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );

    if (existingRows.isNotEmpty) {
      final localUpdatedAt = (existingRows.first['updated_at'] as num).toInt();
      if (incomingUpdatedAt > localUpdatedAt) {
        await txn.update(
          table,
          incoming,
          where: 'id = ?',
          whereArgs: [id],
        );
        return true;
      }
      return false;
    }

    // Special guard for transactions.external_id UNIQUE constraint when two
    // devices independently imported the same Wallet export before syncing.
    if (table == 'transactions') {
      final extId = incoming['external_id'] as String?;
      if (extId != null && extId.isNotEmpty) {
        final extRows = await txn.query(
          'transactions',
          columns: ['id', 'updated_at'],
          where: 'external_id = ?',
          whereArgs: [extId],
          limit: 1,
        );
        if (extRows.isNotEmpty) {
          final localId = extRows.first['id'] as String;
          final localUpdatedAt = (extRows.first['updated_at'] as num).toInt();
          if (incomingUpdatedAt > localUpdatedAt) {
            // Preserve local primary key so external_id remains unique and
            // existing references stay intact.
            final merged = Map<String, dynamic>.from(incoming)..['id'] = localId;
            await txn.update(
              'transactions',
              merged,
              where: 'id = ?',
              whereArgs: [localId],
            );
            return true;
          }
          return false;
        }
      }
    }

    await txn.insert(table, incoming);
    return true;
  }

  Map<String, dynamic> _sanitizeRowForTable(
    String table,
    Map<String, dynamic> data,
    int eventUpdatedAt,
  ) {
    final updatedAt = (data['updated_at'] as num?)?.toInt() ?? eventUpdatedAt;
    final isDeleted = ((data['is_deleted'] as num?)?.toInt() ?? 0) != 0 ? 1 : 0;

    switch (table) {
      case 'accounts':
        return {
          'id': data['id'] as String,
          'name': (data['name'] as String?) ?? 'Account',
          'type': (data['type'] as String?) ?? 'bank',
          'currency': (data['currency'] as String?) ?? 'INR',
          'initial_balance': (data['initial_balance'] as num?)?.toDouble() ?? 0.0,
          'updated_at': updatedAt,
          'is_deleted': isDeleted,
        };
      case 'categories':
        return {
          'id': data['id'] as String,
          'name': (data['name'] as String?) ?? 'Category',
          'parent_id': data['parent_id'] as String?,
          'type': (data['type'] as String?) ?? 'expense',
          'color': data['color'] as String?,
          'icon': data['icon'] as String?,
          'updated_at': updatedAt,
          'is_deleted': isDeleted,
        };
      case 'transactions':
        return {
          'id': data['id'] as String,
          'external_id': data['external_id'] as String?,
          'account_id': data['account_id'] as String,
          'category_id': data['category_id'] as String?,
          'amount': ((data['amount'] as num?)?.toDouble() ?? 0.0).abs(),
          'type': (data['type'] as String?) ?? 'expense',
          'payment_type': data['payment_type'] as String?,
          'payee': data['payee'] as String?,
          'note': data['note'] as String?,
          'labels': data['labels'] as String?,
          'date': (data['date'] as num?)?.toInt() ?? updatedAt,
          'transfer_pair_id': data['transfer_pair_id'] as String?,
          'updated_at': updatedAt,
          'is_deleted': isDeleted,
        };
      default:
        throw ArgumentError('Unsupported synced table: $table');
    }
  }
}
