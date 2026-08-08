import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/errors/app_exceptions.dart';

/// Wrapper tipis untuk SharedPreferences + file system.
///
/// String sederhana (settings, config) disimpan di SharedPreferences.
/// List JSON (history, printer list) disimpan sebagai file `.json`
/// di application documents directory.
abstract class StorageService {
  Future<void> saveString(String key, String value);
  Future<String?> loadString(String key);
  Future<void> saveJsonList(String key, List<Map<String, dynamic>> items);
  Future<List<Map<String, dynamic>>> loadJsonList(String key);
  Future<void> remove(String key);
}

/// Implementasi [StorageService] menggunakan SharedPreferences untuk string
/// dan file system (via path_provider) untuk JSON list.
class SharedPreferencesStorageService implements StorageService {
  /// Mendapatkan path file JSON untuk [key].
  Future<File> _jsonFile(String key) async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/$key.json');
  }

  @override
  Future<void> saveString(String key, String value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, value);
    } catch (e) {
      throw StorageException('Gagal menyimpan string untuk key "$key": $e');
    }
  }

  @override
  Future<String?> loadString(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(key);
    } catch (e) {
      throw StorageException('Gagal memuat string untuk key "$key": $e');
    }
  }

  @override
  Future<void> saveJsonList(
    String key,
    List<Map<String, dynamic>> items,
  ) async {
    try {
      final file = await _jsonFile(key);
      final encoded = jsonEncode(items);
      await file.writeAsString(encoded, flush: true);
    } on StorageException {
      rethrow;
    } catch (e) {
      throw StorageException('Gagal menyimpan JSON list untuk key "$key": $e');
    }
  }

  @override
  Future<List<Map<String, dynamic>>> loadJsonList(String key) async {
    try {
      final file = await _jsonFile(key);
      if (!await file.exists()) return [];
      final contents = await file.readAsString();
      final decoded = jsonDecode(contents);
      if (decoded is! List) {
        throw StorageException(
          'Format file tidak valid untuk key "$key": bukan array JSON',
        );
      }
      return decoded.cast<Map<String, dynamic>>();
    } on StorageException {
      rethrow;
    } on FileSystemException catch (e) {
      // File tidak ditemukan atau tidak bisa dibaca → kembalikan list kosong
      if (e.osError?.errorCode == 2 /* ENOENT */) return [];
      throw StorageException(
        'Gagal membaca file JSON untuk key "$key": $e',
      );
    } catch (e) {
      throw StorageException('Gagal memuat JSON list untuk key "$key": $e');
    }
  }

  @override
  Future<void> remove(String key) async {
    // Hapus dari SharedPreferences
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(key);
    } catch (e) {
      throw StorageException(
        'Gagal menghapus SharedPreferences key "$key": $e',
      );
    }

    // Hapus file JSON jika ada
    try {
      final file = await _jsonFile(key);
      if (await file.exists()) {
        await file.delete();
      }
    } on StorageException {
      rethrow;
    } catch (e) {
      throw StorageException('Gagal menghapus file JSON untuk key "$key": $e');
    }
  }
}
