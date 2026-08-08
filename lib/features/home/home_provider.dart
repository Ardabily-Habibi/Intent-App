import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/print_job.dart';
import '../../providers.dart';

/// Provider untuk default printer configuration.
/// Re-export dari providers.dart untuk kemudahan akses.
final homeDefaultPrinterProvider = defaultPrinterProvider;

/// Provider untuk last print job (entry pertama dari print history, atau null).
final lastPrintJobProvider = FutureProvider<PrintJob?>((ref) async {
  final history = await ref.watch(printHistoryProvider.future);
  if (history.isEmpty) {
    return null;
  }
  // History sudah diurutkan terbaru di atas, ambil entry pertama
  return history.first;
});

/// Provider untuk count failed jobs.
/// Re-export dari providers.dart untuk kemudahan akses.
final homeFailedJobCountProvider = failedJobCountProvider;
