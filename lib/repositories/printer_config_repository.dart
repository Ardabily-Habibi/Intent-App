import '../models/printer_config.dart';
import '../services/storage_service.dart';

/// Abstract contract for persisting and querying [PrinterConfig] entries.
abstract class PrinterConfigRepository {
  /// Returns all stored printer configurations.
  Future<List<PrinterConfig>> getAll();

  /// Returns the configuration marked as default, or `null` if none exists.
  Future<PrinterConfig?> getDefault();

  /// Inserts or updates a [PrinterConfig] by its [PrinterConfig.id].
  ///
  /// If [config] has [PrinterConfig.isDefault] == `true`, all other entries
  /// have their `isDefault` flag cleared to maintain the single-default
  /// invariant.
  Future<void> save(PrinterConfig config);

  /// Removes the configuration with the given [id].
  ///
  /// If the deleted entry was the default and the remaining list is not empty,
  /// the first remaining entry is promoted to default.
  Future<void> delete(String id);

  /// Sets the configuration identified by [id] as the default, clearing the
  /// default flag on all other entries.
  Future<void> setDefault(String id);
}

/// Concrete implementation of [PrinterConfigRepository] backed by a
/// [StorageService].
class PrinterConfigRepositoryImpl implements PrinterConfigRepository {
  PrinterConfigRepositoryImpl(this._storage);

  final StorageService _storage;

  static const String _key = 'printer_configs';

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  Future<List<PrinterConfig>> _load() async {
    final raw = await _storage.loadJsonList(_key);
    return raw.map(PrinterConfig.fromJson).toList();
  }

  Future<void> _save(List<PrinterConfig> configs) async {
    await _storage.saveJsonList(_key, configs.map((c) => c.toJson()).toList());
  }

  // ---------------------------------------------------------------------------
  // Interface implementation
  // ---------------------------------------------------------------------------

  @override
  Future<List<PrinterConfig>> getAll() => _load();

  @override
  Future<PrinterConfig?> getDefault() async {
    final configs = await _load();
    try {
      return configs.firstWhere((c) => c.isDefault);
    } on StateError {
      return null;
    }
  }

  @override
  Future<void> save(PrinterConfig config) async {
    final configs = await _load();

    List<PrinterConfig> updated;

    if (config.isDefault) {
      // Clear isDefault on all OTHER entries to maintain the single-default invariant.
      updated = configs.map((c) => c.id == config.id ? c : c.copyWith(isDefault: false)).toList();
    } else {
      updated = List.of(configs);
    }

    final existingIndex = updated.indexWhere((c) => c.id == config.id);
    if (existingIndex >= 0) {
      updated[existingIndex] = config;
    } else {
      updated.add(config);
    }

    await _save(updated);
  }

  @override
  Future<void> delete(String id) async {
    var configs = await _load();

    final target = configs.firstWhere(
      (c) => c.id == id,
      orElse: () => throw StateError('PrinterConfig with id "$id" not found'),
    );

    configs = configs.where((c) => c.id != id).toList();

    // If the deleted entry was the default and the list still has entries,
    // promote the first remaining entry to default.
    if (target.isDefault && configs.isNotEmpty) {
      configs[0] = configs[0].copyWith(isDefault: true);
    }

    await _save(configs);
  }

  @override
  Future<void> setDefault(String id) async {
    final configs = await _load();

    final updated = configs.map((c) {
      return c.copyWith(isDefault: c.id == id);
    }).toList();

    await _save(updated);
  }
}
