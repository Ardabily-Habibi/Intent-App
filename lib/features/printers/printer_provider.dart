import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/escpos_test_print.dart';
import '../../models/printer_config.dart';
import '../../providers.dart';
import '../../services/print_service.dart';

/// AsyncNotifier for printer CRUD operations.
class PrinterNotifier extends AsyncNotifier<List<PrinterConfig>> {
  @override
  Future<List<PrinterConfig>> build() async {
    final repo = ref.watch(printerConfigRepositoryProvider);
    return repo.getAll();
  }

  /// Adds a new printer or updates an existing one.
  Future<void> addOrUpdate(PrinterConfig config) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(printerConfigRepositoryProvider);
      await repo.save(config);
      return repo.getAll();
    });
  }

  /// Deletes the printer with the given [id].
  Future<void> delete(String id) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(printerConfigRepositoryProvider);
      await repo.delete(id);
      return repo.getAll();
    });
  }

  /// Sets the printer with the given [id] as the default.
  Future<void> setDefault(String id) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(printerConfigRepositoryProvider);
      await repo.setDefault(id);
      return repo.getAll();
    });
  }

  /// Tests the connection to the given [printer].
  Future<ConnectionTestResult> testConnection(PrinterConfig printer) async {
    final printService = ref.read(printServiceProvider);
    final settings = await ref.read(settingsProvider.future);
    return printService.testConnection(
      printer,
      timeoutSec: settings.connectionTimeoutSec,
    );
  }

  /// Mengirim halaman test print ("Hello World!" + info printer) ke
  /// [printer]. Berbeda dari [testConnection] — ini benar-benar mengirim
  /// data cetak, bukan sekadar cek konektivitas.
  ///
  /// Hasilnya turut disimpan ke history seperti print job biasa.
  Future<PrintResult> testPrint(PrinterConfig printer) async {
    final printService = ref.read(printServiceProvider);
    final historyRepo = ref.read(printHistoryRepositoryProvider);
    final settings = await ref.read(settingsProvider.future);

    final bytes = buildTestPrintBytes(printer);

    final result = await printService.sendBytes(
      bytes: bytes,
      printer: printer,
      timeoutSec: settings.connectionTimeoutSec,
      fileType: FileType.unknown,
      onJobComplete: (job) => historyRepo.insert(job),
    );

    // Refresh provider yang bergantung pada history (badge failed count, dll).
    ref.invalidate(printHistoryProvider);
    ref.invalidate(failedJobCountProvider);

    return result;
  }
}

final printerNotifierProvider =
    AsyncNotifierProvider<PrinterNotifier, List<PrinterConfig>>(
      PrinterNotifier.new,
    );
