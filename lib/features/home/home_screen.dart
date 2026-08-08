import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart' as fp;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/constants/app_constants.dart';
import '../../models/print_job.dart';
import '../../models/printer_config.dart';
import '../../shared/widgets/connection_status_dot.dart';
import '../preview/print_preview_screen.dart';
import 'home_provider.dart';

class HomeScreen extends ConsumerWidget {
  /// Callback untuk pindah tab. Gunakan index:
  /// 0 = Home, 1 = Printers, 2 = History, 3 = Settings
  final ValueChanged<int> onTabChange;

  const HomeScreen({super.key, required this.onTabChange});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final defaultPrinterAsync = ref.watch(homeDefaultPrinterProvider);
    final lastJobAsync = ref.watch(lastPrintJobProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('POS Printer App')),
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          // ─── Default Printer Section ────────────────────────────────────
          Text(
            'Printer Default',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          defaultPrinterAsync.when(
            loading: () => const Card(
              child: Padding(
                padding: EdgeInsets.all(24.0),
                child: Center(child: CircularProgressIndicator()),
              ),
            ),
            error: (error, _) => Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Text(
                  'Gagal memuat printer: $error',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ),
            data: (printer) {
              if (printer == null) {
                return _NoPrinterCard(onTabChange: onTabChange);
              }
              return _PrinterStatusCard(printer: printer);
            },
          ),

          const SizedBox(height: 12),

          // ─── Pilih File untuk Dicetak ─────────────────────────────────────
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => _pickAndPreviewFile(context),
              icon: const Icon(Icons.folder_open),
              label: const Text('Pilih File untuk Dicetak'),
            ),
          ),

          const SizedBox(height: 24),

          // ─── Last Print Job Section ──────────────────────────────────────
          Text(
            'Print Job Terakhir',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          lastJobAsync.when(
            loading: () => const Card(
              child: Padding(
                padding: EdgeInsets.all(24.0),
                child: Center(child: CircularProgressIndicator()),
              ),
            ),
            error: (error, _) => Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Text(
                  'Gagal memuat riwayat: $error',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ),
            data: (job) {
              if (job == null) {
                return const _NoHistoryCard();
              }
              return _LastPrintJobCard(job: job);
            },
          ),

          const SizedBox(height: 8),

          // ─── Lihat Semua Riwayat button ──────────────────────────────────
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => onTabChange(2),
              child: const Text('Lihat Semua Riwayat →'),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // File picker → Print Preview
  // ---------------------------------------------------------------------------

  /// Buka file picker untuk PDF/JPEG/PNG/GIF, lalu arahkan ke
  /// [PrintPreviewScreen] — jalur masuk dokumen selain deep link.
  Future<void> _pickAndPreviewFile(BuildContext context) async {
    fp.FilePickerResult? result;
    try {
      result = await fp.FilePicker.pickFiles(
        type: fp.FileType.custom,
        allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png', 'gif'],
        withData: true,
      );
    } catch (e) {
      if (!context.mounted) return;
      _showSnackBar(context, 'Gagal membuka file picker: $e', isError: true);
      return;
    }

    if (result == null || result.files.isEmpty) {
      // Pengguna membatalkan pemilihan — tidak perlu pesan apa pun.
      return;
    }

    final picked = result.files.single;

    // `withData: true` biasanya sudah menyertakan bytes, tapi beberapa
    // platform/file provider hanya mengembalikan path. Baca dari path
    // sebagai fallback.
    Uint8List? bytes = picked.bytes;
    if (bytes == null && picked.path != null) {
      try {
        bytes = await File(picked.path!).readAsBytes();
      } catch (e) {
        if (!context.mounted) return;
        _showSnackBar(context, 'Gagal membaca file: $e', isError: true);
        return;
      }
    }

    if (!context.mounted) return;

    if (bytes == null) {
      _showSnackBar(context, 'File tidak dapat dibaca', isError: true);
      return;
    }

    // Requirement 4.9: dukung Print_Bytes hingga 10MB.
    if (bytes.length > AppConstants.kMaxFileSizeBytes) {
      _showSnackBar(
        context,
        'Ukuran file melebihi batas maksimum 10MB',
        isError: true,
      );
      return;
    }

    final fileType = FileTypeLabel.detectFromBytes(bytes);

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PrintPreviewScreen(bytes: bytes!, fileType: fileType),
      ),
    );
  }

  void _showSnackBar(
    BuildContext context,
    String message, {
    bool isError = false,
  }) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : null,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Printer Status Card
// ---------------------------------------------------------------------------

class _PrinterStatusCard extends StatelessWidget {
  final PrinterConfig printer;

  const _PrinterStatusCard({required this.printer});

  String get _connectionLabel {
    switch (printer.connectionType) {
      case ConnectionType.network:
        final host = printer.ipAddress ?? '-';
        final port = printer.port ?? 9100;
        return '🌐 $host:$port';
      case ConnectionType.bluetooth:
        return '🔵 ${printer.macAddress ?? '-'}';
      case ConnectionType.usb:
        return '🔌 ${printer.usbVendorId ?? '-'}:${printer.usbProductId ?? '-'}';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text('🖨️ ', style: TextStyle(fontSize: 18)),
                Expanded(
                  child: Text(
                    printer.name,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              _connectionLabel,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Text(
                  'Paper: ${printer.paperSize.label}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const Spacer(),
                // Always grey/unknown on load — no live ping needed
                const ConnectionStatusDot(isConnected: false),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// No Printer Card
// ---------------------------------------------------------------------------

class _NoPrinterCard extends StatelessWidget {
  final ValueChanged<int> onTabChange;

  const _NoPrinterCard({required this.onTabChange});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            const Text('Belum ada printer dikonfigurasi'),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: () => onTabChange(1),
              child: const Text('Konfigurasi Printer'),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Last Print Job Card
// ---------------------------------------------------------------------------

class _LastPrintJobCard extends StatelessWidget {
  final PrintJob job;

  const _LastPrintJobCard({required this.job});

  String get _formattedSize {
    final kb = job.fileSizeBytes / 1024;
    return '${kb.toStringAsFixed(1)} KB';
  }

  String get _formattedTimestamp {
    return DateFormat('dd MMM yyyy HH:mm').format(job.timestamp);
  }

  Widget _statusIcon(BuildContext context) {
    switch (job.status) {
      case PrintJobStatus.success:
        return const Icon(Icons.check_circle, color: Colors.green, size: 16);
      case PrintJobStatus.failed:
        return const Icon(Icons.cancel, color: Colors.red, size: 16);
      case PrintJobStatus.printing:
        return const Icon(Icons.print, color: Colors.blue, size: 16);
      case PrintJobStatus.queued:
        return const Icon(Icons.schedule, color: Colors.orange, size: 16);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _statusIcon(context),
                const SizedBox(width: 6),
                Text(
                  job.fileType.label,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.bold),
                ),
                const Text('  •  '),
                Text(
                  _formattedSize,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              _formattedTimestamp,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// No History Card
// ---------------------------------------------------------------------------

class _NoHistoryCard extends StatelessWidget {
  const _NoHistoryCard();

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: Padding(
        padding: EdgeInsets.all(16.0),
        child: Text('Belum ada riwayat cetak'),
      ),
    );
  }
}
