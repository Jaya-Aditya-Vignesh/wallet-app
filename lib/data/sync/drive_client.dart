import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:googleapis/drive/v3.dart' as drive;

import '../../core/constants.dart';
import 'drive_auth_service.dart';

@immutable
class RemoteDeltaFile {
  const RemoteDeltaFile({
    required this.id,
    required this.name,
    this.modifiedTime,
    this.sizeBytes,
  });

  final String id;
  final String name;
  final DateTime? modifiedTime;
  final int? sizeBytes;
}

/// Abstract storage layer over Google Drive `appDataFolder` so the sync engine
/// can be thoroughly unit-tested without network calls.
abstract class DriveStorageClient {
  Future<List<RemoteDeltaFile>> listDeltaFiles();
  Future<String> downloadFileContent(String fileId);
  Future<RemoteDeltaFile> uploadOrUpdateFile({
    required String fileName,
    required String content,
  });
}

class GoogleDriveClient implements DriveStorageClient {
  GoogleDriveClient(this._authService);

  final DriveAuthService _authService;

  Future<T> _withDriveApi<T>(Future<T> Function(drive.DriveApi api) action) async {
    final auth = await _authService.getAuthenticatedClient();
    try {
      final api = drive.DriveApi(auth.client);
      return await action(api);
    } finally {
      if (auth.shouldClose) {
        auth.client.close();
      }
    }
  }

  @override
  Future<List<RemoteDeltaFile>> listDeltaFiles() {
    return _withDriveApi((api) async {
      final files = <RemoteDeltaFile>[];
      String? pageToken;
      do {
        final response = await api.files.list(
          spaces: 'appDataFolder',
          q: "name contains '${AppConstants.deltaFilePrefix}' and trashed = false",
          $fields: 'nextPageToken, files(id, name, modifiedTime, size)',
          pageSize: 100,
          pageToken: pageToken,
        );
        for (final f in response.files ?? const <drive.File>[]) {
          final id = f.id;
          final name = f.name;
          if (id == null || name == null) continue;
          if (!name.startsWith(AppConstants.deltaFilePrefix) ||
              !name.endsWith(AppConstants.deltaFileSuffix)) {
            continue;
          }
          files.add(
            RemoteDeltaFile(
              id: id,
              name: name,
              modifiedTime: f.modifiedTime,
              sizeBytes: f.size != null ? int.tryParse(f.size!) : null,
            ),
          );
        }
        pageToken = response.nextPageToken;
      } while (pageToken != null && pageToken.isNotEmpty);

      // Deduplicate by filename, preferring the most recently modified file.
      final byName = <String, RemoteDeltaFile>{};
      for (final file in files) {
        final existing = byName[file.name];
        if (existing == null) {
          byName[file.name] = file;
        } else {
          final existingTime =
              existing.modifiedTime ?? DateTime.fromMillisecondsSinceEpoch(0);
          final candidateTime =
              file.modifiedTime ?? DateTime.fromMillisecondsSinceEpoch(0);
          if (candidateTime.isAfter(existingTime)) {
            byName[file.name] = file;
          }
        }
      }
      return byName.values.toList(growable: false);
    });
  }

  @override
  Future<String> downloadFileContent(String fileId) {
    return _withDriveApi((api) async {
      final media = await api.files.get(
        fileId,
        downloadOptions: drive.DownloadOptions.fullMedia,
      );
      if (media is! drive.Media) {
        throw StateError('Unexpected Drive download response for $fileId');
      }
      final bytes = <int>[];
      await for (final chunk in media.stream) {
        bytes.addAll(chunk);
      }
      return utf8.decode(bytes);
    });
  }

  @override
  Future<RemoteDeltaFile> uploadOrUpdateFile({
    required String fileName,
    required String content,
  }) {
    return _withDriveApi((api) async {
      final existingList = await api.files.list(
        spaces: 'appDataFolder',
        q: "name = '$fileName' and trashed = false",
        $fields: 'files(id, name, modifiedTime, size)',
        orderBy: 'modifiedTime desc',
        pageSize: 10,
      );

      final bytes = utf8.encode(content);
      final media = drive.Media(Stream.value(bytes), bytes.length);

      drive.File result;
      final existingFiles = existingList.files ?? const <drive.File>[];
      if (existingFiles.isNotEmpty && existingFiles.first.id != null) {
        final existingId = existingFiles.first.id!;
        result = await api.files.update(
          drive.File(name: fileName),
          existingId,
          uploadMedia: media,
          $fields: 'id, name, modifiedTime, size',
        );
      } else {
        result = await api.files.create(
          drive.File(
            name: fileName,
            parents: ['appDataFolder'],
            mimeType: 'application/x-ndjson',
          ),
          uploadMedia: media,
          $fields: 'id, name, modifiedTime, size',
        );
      }

      return RemoteDeltaFile(
        id: result.id ?? '',
        name: result.name ?? fileName,
        modifiedTime: result.modifiedTime,
        sizeBytes: result.size != null ? int.tryParse(result.size!) : bytes.length,
      );
    });
  }
}
