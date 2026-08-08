import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'models/app_settings.dart';
import 'models/print_job.dart';
import 'models/printer_config.dart';
import 'repositories/print_history_repository.dart';
import 'repositories/printer_config_repository.dart';
import 'repositories/settings_repository.dart';
import 'services/deep_link_service.dart';
import 'services/print_service.dart';
import 'services/storage_service.dart';

// ---------------------------------------------------------------------------
// Service Providers
// ---------------------------------------------------------------------------

/// Provider untuk [StorageService] — singleton shared instance.
final storageServiceProvider = Provider<StorageService>((ref) {
  return SharedPreferencesStorageService();
});

/// Provider untuk [DeepLinkService] — akan di-override di main.dart
/// dengan instance yang sudah di-init.
final deepLinkServiceProvider = Provider<DeepLinkService>((ref) {
  throw UnimplementedError(
    'deepLinkServiceProvider must be overridden in ProviderScope',
  );
});

/// Provider untuk [PrintService].
final printServiceProvider = Provider<PrintService>((ref) {
  return PrintServiceImpl();
});

// ---------------------------------------------------------------------------
// Repository Providers
// ---------------------------------------------------------------------------

/// Provider untuk [SettingsRepository].
final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  final storage = ref.watch(storageServiceProvider);
  return SettingsRepositoryImpl(storage);
});

/// Provider untuk [PrinterConfigRepository].
final printerConfigRepositoryProvider = Provider<PrinterConfigRepository>((
  ref,
) {
  final storage = ref.watch(storageServiceProvider);
  return PrinterConfigRepositoryImpl(storage);
});

/// Provider untuk [PrintHistoryRepository].
final printHistoryRepositoryProvider = Provider<PrintHistoryRepository>((ref) {
  final storage = ref.watch(storageServiceProvider);
  return PrintHistoryRepositoryImpl(storage);
});

// ---------------------------------------------------------------------------
// Data Providers (AsyncValue)
// ---------------------------------------------------------------------------

/// Provider untuk [AppSettings] — auto-refresh dari repository.
final settingsProvider = FutureProvider<AppSettings>((ref) async {
  final repo = ref.watch(settingsRepositoryProvider);
  return repo.loadSettings();
});

/// Provider untuk list semua [PrinterConfig].
final printerConfigsProvider = FutureProvider<List<PrinterConfig>>((ref) async {
  final repo = ref.watch(printerConfigRepositoryProvider);
  return repo.getAll();
});

/// Provider untuk [PrinterConfig] default.
final defaultPrinterProvider = FutureProvider<PrinterConfig?>((ref) async {
  final repo = ref.watch(printerConfigRepositoryProvider);
  return repo.getDefault();
});

/// Provider untuk list semua [PrintJob] history.
final printHistoryProvider = FutureProvider<List<PrintJob>>((ref) async {
  final repo = ref.watch(printHistoryRepositoryProvider);
  return repo.getAll();
});

// ---------------------------------------------------------------------------
// UI State Providers
// ---------------------------------------------------------------------------

/// Index tab aktif pada MainShell.
/// 0 = Home, 1 = Printers, 2 = History, 3 = Settings.
///
/// Dijadikan provider supaya screen yang di-push sebagai route (mis.
/// PrintPreviewScreen) tetap bisa mengarahkan pengguna ke tab tertentu.
final selectedTabProvider = StateProvider<int>((ref) => 0);

/// Provider untuk count job yang failed — untuk badge di History tab.
final failedJobCountProvider = FutureProvider<int>((ref) async {
  final repo = ref.watch(printHistoryRepositoryProvider);
  final failed = await repo.getFiltered(PrintJobStatus.failed);
  return failed.length;
});
