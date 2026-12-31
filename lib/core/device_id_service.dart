import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import 'constants.dart';

class DeviceIdService {
  DeviceIdService({Directory? supportDirectory, Uuid? uuid})
      : _overrideSupportDirectory = supportDirectory,
        _uuid = uuid ?? const Uuid();

  final Directory? _overrideSupportDirectory;
  final Uuid _uuid;
  String? _cachedDeviceId;

  Future<Directory> getSupportDirectory() async {
    final dir = _overrideSupportDirectory ?? await getApplicationSupportDirectory();
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// Returns the permanent UUID v4 for this installation, generating & persisting
  /// it on first launch.
  Future<String> getOrCreateDeviceId() async {
    if (_cachedDeviceId != null) return _cachedDeviceId!;

    final supportDir = await getSupportDirectory();
    final file = File(p.join(supportDir.path, AppConstants.deviceIdFileName));

    if (await file.exists()) {
      final existing = (await file.readAsString()).trim();
      if (existing.isNotEmpty) {
        _cachedDeviceId = existing;
        return existing;
      }
    }

    final generated = _uuid.v4();
    final tempFile = File('${file.path}.tmp');
    await tempFile.writeAsString('$generated\n', flush: true);
    if (await file.exists()) {
      await file.delete();
    }
    await tempFile.rename(file.path);

    _cachedDeviceId = generated;
    return generated;
  }

  Future<File> getLocalDeltaLogFile({String? deviceId}) async {
    final id = deviceId ?? await getOrCreateDeviceId();
    final supportDir = await getSupportDirectory();
    final deltaDir = Directory(p.join(supportDir.path, AppConstants.deltaDirectoryName));
    if (!await deltaDir.exists()) {
      await deltaDir.create(recursive: true);
    }
    return File(p.join(deltaDir.path, AppConstants.deltaFileNameForDevice(id)));
  }

  Future<String> getDatabasePath() async {
    final supportDir = await getSupportDirectory();
    return p.join(supportDir.path, AppConstants.databaseName);
  }
}
