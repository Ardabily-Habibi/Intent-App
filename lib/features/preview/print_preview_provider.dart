import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/print_job.dart';
import '../../models/printer_config.dart';

// ---------------------------------------------------------------------------
// PrintPreviewState
// ---------------------------------------------------------------------------

/// State untuk print preview screen.
class PrintPreviewState {
  final PrinterConfig? selectedPrinter;
  final PrintJobStatus? printStatus; // null = idle, printing, success, failed
  final String? errorMessage;

  const PrintPreviewState({
    this.selectedPrinter,
    this.printStatus,
    this.errorMessage,
  });

  PrintPreviewState copyWith({
    PrinterConfig? selectedPrinter,
    PrintJobStatus? printStatus,
    String? errorMessage,
    bool clearSelectedPrinter = false,
    bool clearPrintStatus = false,
    bool clearErrorMessage = false,
  }) {
    return PrintPreviewState(
      selectedPrinter: clearSelectedPrinter
          ? null
          : (selectedPrinter ?? this.selectedPrinter),
      printStatus:
          clearPrintStatus ? null : (printStatus ?? this.printStatus),
      errorMessage:
          clearErrorMessage ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PrintPreviewState &&
          runtimeType == other.runtimeType &&
          selectedPrinter == other.selectedPrinter &&
          printStatus == other.printStatus &&
          errorMessage == other.errorMessage;

  @override
  int get hashCode =>
      selectedPrinter.hashCode ^ printStatus.hashCode ^ errorMessage.hashCode;

  @override
  String toString() =>
      'PrintPreviewState(selectedPrinter: $selectedPrinter, '
      'printStatus: $printStatus, errorMessage: $errorMessage)';
}

// ---------------------------------------------------------------------------
// PrintPreviewNotifier
// ---------------------------------------------------------------------------

/// Notifier yang mengelola state untuk print preview screen.
class PrintPreviewNotifier extends StateNotifier<PrintPreviewState> {
  PrintPreviewNotifier() : super(const PrintPreviewState());

  /// Set printer yang dipilih user dari dropdown.
  void setSelectedPrinter(PrinterConfig? printer) {
    state = state.copyWith(
      selectedPrinter: printer,
      clearPrintStatus: true,
      clearErrorMessage: true,
    );
  }

  /// Set status print ke [PrintJobStatus.printing] saat mulai print.
  void setPrinting() {
    state = state.copyWith(
      printStatus: PrintJobStatus.printing,
      clearErrorMessage: true,
    );
  }

  /// Set status ke [PrintJobStatus.success] setelah print berhasil.
  void setSuccess() {
    state = state.copyWith(
      printStatus: PrintJobStatus.success,
      clearErrorMessage: true,
    );
  }

  /// Set status ke [PrintJobStatus.failed] dengan [error] message.
  void setFailed(String error) {
    state = state.copyWith(
      printStatus: PrintJobStatus.failed,
      errorMessage: error,
    );
  }

  /// Reset state ke idle (untuk retry).
  void reset() {
    state = state.copyWith(
      clearPrintStatus: true,
      clearErrorMessage: true,
    );
  }
}
