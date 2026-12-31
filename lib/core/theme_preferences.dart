import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'device_id_service.dart';
import 'theme.dart';

/// Stores lightweight local UI preferences (such as theme mode and palette)
/// alongside app support files without altering the SQLite schema or sync logs.
class ThemePreferencesService {
  ThemePreferencesService({DeviceIdService? deviceIdService})
      : _deviceIdService = deviceIdService ?? DeviceIdService();

  final DeviceIdService _deviceIdService;
  static const _fileName = 'theme_preferences.json';

  Future<File> _getFile() async {
    final dir = await _deviceIdService.getSupportDirectory();
    return File(p.join(dir.path, _fileName));
  }

  Future<AppThemeSettings> load() async {
    try {
      final file = await _getFile();
      if (!await file.exists()) return const AppThemeSettings();
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return const AppThemeSettings();
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return AppThemeSettings.fromJson(decoded);
      }
      return const AppThemeSettings();
    } catch (_) {
      return const AppThemeSettings();
    }
  }

  Future<void> save(AppThemeSettings settings) async {
    try {
      final file = await _getFile();
      final temp = File('${file.path}.tmp');
      await temp.writeAsString(jsonEncode(settings.toJson()), flush: true);
      if (await file.exists()) {
        await file.delete();
      }
      await temp.rename(file.path);
    } catch (_) {
      // Non-fatal preference write failure.
    }
  }
}
