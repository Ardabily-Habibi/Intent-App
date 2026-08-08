import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/print_job.dart';
import '../../models/printer_config.dart';
import '../../providers.dart';
import '../../services/print_service.dart';

/// AsyncNotifier managing print history with filter state.
class HistoryNotifier extends AsyncNotifier<List<PrintJob>> {
  PrintJobStatus? _filter;

  @override
  Future<List<PrintJob>> build() async {
    final repo = ref.watch(printHistoryRepositoryProvider);
    return repo.getFiltered(_filter);
  }

  /// Update filter and reload history.
  Future<void> setFilter(PrintJobStatus? status) async {
    _filter = status;
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(printHistoryRepositoryProvider);
      return repo.getFiltered(_filter);
    });
  }

  /// Delete a single print job by ID.
  Future<void> deleteJob(String id) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(printHistoryRepositoryProvider);
      await repo.delete(id);
      return repo.getFiltered(_filter);
    });
  }

  /// Delete all print jobs.
  Future<void> deleteAll() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(printHistoryRepositoryProvider);
      await repo.deleteAll();
      return repo.getFiltered(_filter);
    });
  }

  /// Reprint a failed job.
  ///
  /// Retrieves saved bytes from file system and sends them to the printer.
  Future<void> reprintJob(
    String jobId,
    PrintService printService,
    int timeoutSec,
  ) async {
    final repo = ref.read(printHistoryRepositoryProvider);
    final printerRepo = ref.read(printerConfigRepositoryProvider);

    // Get the print job
    final job = await _getJobById(jobId);
    if (job == null) {
      throw Exception('Print job tidak ditemukan');
    }

    if (job.bytesFilePath == null || job.bytesFilePath!.isEmpty) {
      throw Exception('File cetak sudah tidak tersedia');
    }

    // Read bytes from file
    final file = File(job.bytesFilePath!);
    if (!await file.exists()) {
      throw Exception('File cetak sudah tidak tersedia');
    }
    final bytes = await file.readAsBytes();

    // Find printer config
    final allPrinters = await printerRepo.getAll();
    PrinterConfig? printer;
    for (final p in allPrinters) {
      if (p.id == job.printerId) {
        printer = p;
        break;
      }
    }
    if (printer == null) {
      throw Exception('Printer tidak ditemukan');
    }

    // Send print job
    final result = await printService.sendBytes(
      bytes: bytes,
      printer: printer,
      timeoutSec: timeoutSec,
      fileType: job.fileType,
      onJobComplete: (completedJob) async {
        await repo.insert(completedJob);
      },
    );

    // Reload history
    state = await AsyncValue.guard(
      () => repo.getFiltered(_filter),
    );

    // Propagate failure as exception
    if (result is PrintFailure) {
      throw Exception(result.errorMessage);
    }
  }

  /// Helper: retrieve a single job by its ID.
  Future<PrintJob?> _getJobById(String jobId) async {
    final repo = ref.read(printHistoryRepositoryProvider);
    final allJobs = await repo.getAll();
    try {
      return allJobs.firstWhere((j) => j.id == jobId);
    } on StateError {
      return null;
    }
  }
}

/// Provider for [HistoryNotifier].
final historyNotifierProvider =
    AsyncNotifierProvider<HistoryNotifier, List<PrintJob>>(
  HistoryNotifier.new,
);
