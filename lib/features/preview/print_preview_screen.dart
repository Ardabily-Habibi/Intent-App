import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';

import '../../models/print_job.dart';
import '../../models/printer_config.dart';
import '../../providers.dart';
import '../../services/print_service.dart';
import 'print_preview_provider.dart';

// ---------------------------------------------------------------------------
// Provider untuk PrintPreviewNotifier
// ---------------------------------------------------------------------------

final printPreviewProvider =
    StateNotifierProvider.autoDispose<PrintPreviewNotifier, PrintPreviewState>(
      (ref) => PrintPreviewNotifier(),
    );

// ---------------------------------------------------------------------------
// PrintPreviewScreen
// ---------------------------------------------------------------------------

/// Screen untuk menampilkan preview file dan tombol cetak.
///
/// Receives bytes via constructor (passed from deep link handler).
class PrintPreviewScreen extends ConsumerStatefulWidget {
  final Uint8List bytes;
  final FileType fileType;

  const PrintPreviewScreen({
    required this.bytes,
    required this.fileType,
    super.key,
  });

  @override
  ConsumerState<PrintPreviewScreen> createState() => _PrintPreviewScreenState();
}

class _PrintPreviewScreenState extends ConsumerState<PrintPreviewScreen> {
  @override
  void initState() {
    super.initState();
    // Auto-select default printer on open
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final defaultPrinterAsync = ref.read(defaultPrinterProvider);
      defaultPrinterAsync.whenData((printer) {
        if (printer != null) {
          ref.read(printPreviewProvider.notifier).setSelectedPrinter(printer);
        }
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(printPreviewProvider);
    final printersAsync = ref.watch(printerConfigsProvider);

    final bool isPrinting = state.printStatus == PrintJobStatus.printing;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Preview'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: Column(
        children: [
          // LinearProgressIndicator saat printing
          if (isPrinting)
            const LinearProgressIndicator()
          else
            const SizedBox(height: 4),

          // Printer dropdown + file info
          printersAsync.when(
            data: (printers) {
              if (printers.isEmpty) {
                return _buildNoPrinterBanner(context);
              }
              return _buildPrinterSelector(context, printers, state);
            },
            loading: () => const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (err, stack) => Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Error: $err',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ),

          const Divider(height: 1),

          // Preview area
          Expanded(child: _buildPreview(context)),

          const Divider(height: 1),

          // Print button
          Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: isPrinting || state.selectedPrinter == null
                    ? null
                    : _onPrintButtonPressed,
                icon: const Icon(Icons.print),
                label: Text(
                  isPrinting ? 'Mengirim ke printer...' : 'CETAK',
                  style: const TextStyle(fontSize: 16),
                ),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // UI Builders
  // ---------------------------------------------------------------------------

  Widget _buildNoPrinterBanner(BuildContext context) {
    return MaterialBanner(
      content: const Text('Belum ada printer dikonfigurasi'),
      actions: [
        TextButton(
          onPressed: () {
            // Tutup preview, lalu arahkan MainShell ke tab Printers (index 1).
            Navigator.of(context).pop();
            ref.read(selectedTabProvider.notifier).state = 1;
          },
          child: const Text('Tambah Printer'),
        ),
      ],
      backgroundColor: Theme.of(context).colorScheme.errorContainer,
    );
  }

  Widget _buildPrinterSelector(
    BuildContext context,
    List<PrinterConfig> printers,
    PrintPreviewState state,
  ) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Printer dropdown
          Row(
            children: [
              const Text(
                'Printer:',
                style: TextStyle(fontWeight: FontWeight.w500),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButton<PrinterConfig>(
                  value: state.selectedPrinter,
                  isExpanded: true,
                  items: printers.map((printer) {
                    return DropdownMenuItem(
                      value: printer,
                      child: Text(printer.name),
                    );
                  }).toList(),
                  onChanged: (printer) {
                    ref
                        .read(printPreviewProvider.notifier)
                        .setSelectedPrinter(printer);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // File info
          Text(
            '${widget.fileType.label} • ${_formatFileSize(widget.bytes.length)}',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPreview(BuildContext context) {
    switch (widget.fileType) {
      case FileType.jpeg:
      case FileType.png:
      case FileType.gif:
        return Center(
          child: Image.memory(
            widget.bytes,
            fit: BoxFit.contain,
            errorBuilder: (context, error, stackTrace) {
              return _buildFileInfoPlaceholder(context);
            },
          ),
        );

      case FileType.pdf:
        // Render PDF sungguhan (Requirement 2.2). Tombol print/share bawaan
        // package `printing` dimatikan karena app punya alur cetak sendiri
        // (kirim ke thermal printer via PrintService, bukan print dialog OS).
        return PdfPreview(
          build: (format) async => widget.bytes,
          useActions: false,
          canChangePageFormat: false,
          canChangeOrientation: false,
          canDebug: false,
          onError: (context, error) =>
              _buildFileInfoPlaceholder(context, showWarning: true),
        );

      case FileType.unknown:
        return _buildFileInfoPlaceholder(context, showWarning: true);
    }
  }

  Widget _buildFileInfoPlaceholder(
    BuildContext context, {
    bool showWarning = false,
  }) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            widget.fileType == FileType.pdf
                ? Icons.picture_as_pdf
                : Icons.insert_drive_file,
            size: 80,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: 16),
          Text(
            '${widget.fileType.label} File',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(
            _formatFileSize(widget.bytes.length),
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          if (showWarning) ...[
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(
                'Tipe file tidak dikenali. Pastikan printer mendukung format ini.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  String _formatFileSize(int bytes) {
    final kb = bytes / 1024;
    return '${kb.toStringAsFixed(1)} KB';
  }

  // ---------------------------------------------------------------------------
  // Print Logic
  // ---------------------------------------------------------------------------

  Future<void> _onPrintButtonPressed() async {
    final state = ref.read(printPreviewProvider);
    final printer = state.selectedPrinter;
    if (printer == null) return;

    final settingsAsync = ref.read(settingsProvider);
    final settings = await settingsAsync.when(
      data: (s) async => s,
      loading: () async {
        // Wait for settings to load
        final completer = ref.read(settingsProvider.future);
        return completer;
      },
      error: (e, st) async {
        return ref.read(settingsProvider.future);
      },
    );

    // Set printing status
    ref.read(printPreviewProvider.notifier).setPrinting();

    // Call PrintService
    final printService = ref.read(printServiceProvider);
    final result = await printService.sendBytes(
      bytes: widget.bytes,
      printer: printer,
      timeoutSec: settings.connectionTimeoutSec,
      fileType: widget.fileType,
      onJobComplete: (job) async {
        // Save to history
        await ref.read(printHistoryRepositoryProvider).insert(job);
        // Invalidate providers to refresh UI
        ref.invalidate(printHistoryProvider);
        ref.invalidate(failedJobCountProvider);
      },
    );

    if (!mounted) return;

    switch (result) {
      case PrintSuccess():
        ref.read(printPreviewProvider.notifier).setSuccess();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Berhasil dicetak'),
            backgroundColor: Theme.of(context).colorScheme.primary,
          ),
        );
        // Navigate back after success
        Navigator.of(context).pop();

      case PrintFailure(:final errorMessage):
        ref.read(printPreviewProvider.notifier).setFailed(errorMessage);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMessage),
            backgroundColor: Theme.of(context).colorScheme.error,
            action: SnackBarAction(
              label: 'Coba Lagi',
              onPressed: () {
                ref.read(printPreviewProvider.notifier).reset();
                _onPrintButtonPressed();
              },
            ),
          ),
        );
    }
  }
}
