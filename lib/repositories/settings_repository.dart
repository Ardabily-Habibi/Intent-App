import 'dart:convert';

import '../models/app_settings.dart';
import '../services/storage_service.dart';

/// Abstract repository untuk membaca dan menyimpan [AppSettings].
abstract class SettingsRepository {
  Future<AppSettings> loadSettings();
  Future<void> saveSettings(AppSettings settings);
}

/// Implementasi [SettingsRepository] yang menggunakan [StorageService].
class SettingsRepositoryImpl implements SettingsRepository {
  static const String _key = 'app_settings';

  final StorageService _storage;

  const SettingsRepositoryImpl(StorageService storage) : _storage = storage;

  @override
  Future<AppSettings> loadSettings() async {
    final value = await _storage.loadString(_key);
    if (value == null) return AppSettings.defaults;
    return AppSettings.fromJson(jsonDecode(value) as Map<String, dynamic>);
  }

  @override
  Future<void> saveSettings(AppSettings settings) async {
    await _storage.saveString(_key, jsonEncode(settings.toJson()));
  }
}
