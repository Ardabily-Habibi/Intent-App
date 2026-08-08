import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../models/print_job.dart';
import '../../providers.dart';
import 'history_provider.dart';

class PrintHistoryScreen extends ConsumerStatefulWidget {
  const PrintHistoryScreen({super.key});

  @override
  ConsumerState<PrintHistoryScreen> createState() =>
      _PrintHistoryScreenState();
}

class _PrintHistoryScreenState extends ConsumerState<PrintHistoryScreen> {
  PrintJobStatus? _selectedFilter;

  @override
  Widget build(BuildContext context) {
    final historyAsync = ref.watch(historyNotifierProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Riwayat Print'),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_outline),
            tooltip: 'Hapus Semua',
            onPressed: () => _showDeleteAllDialog(),
          ),
        ],
      ),
      body: Column(
        children: [
          // Filter dropdown
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Row(
              children: [
                const Text('Filter: '),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButton<PrintJobStatus?>(
                    value: _selectedFilter,
                    isExpanded: true,
                    items: [
                      const DropdownMenuItem(
                        value: null,
                        child: Text('All'),
                      ),
                      ...PrintJobStatus.values.map((status) {
                        return DropdownMenuItem(
                          value: status,
                          child: Text(_statusLabel(status)),
                        );
                      }),
                    ],
                    onChanged: (value) {
                      setState(() {
                        _selectedFilter = value;
                      });
                      ref
                          .read(historyNotifierProvider.notifier)
                          .setFilter(value);
                    },
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // History list
          Expanded(
            child: historyAsync.when(
              data: (jobs) {
                if (jobs.isEmpty) {
                  return const Center(
                    child: Text('Belum ada riwayat cetak'),
                  );
                }
                return ListView.separated(
                  itemCount: jobs.length,
                  separatorBuilder: (context, index) =>
                      const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final job = jobs[index];
                    return _buildHistoryCard(job);
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, stack) => Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.error_outline, size: 48),
                    const SizedBox(height: 16),
                    Text('Error: $error'),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryCard(PrintJob job) {
    final isFailed = job.status == PrintJobStatus.failed;

    return Dismissible(
      key: Key(job.id),
      direction: DismissDirection.endToStart,
      confirmDismiss: (direction) => _confirmDelete(job),
      background: Container(
        color: Colors.red,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 16),
        child: const Icon(Icons.delete, color: Colors.white),
      ),
      child: ListTile(
        leading: _buildStatusIcon(job.status),
        title: Row(
          children: [
            Text(
              job.fileType.label,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(width: 8),
            const Text('•'),
            const SizedBox(width: 8),
            Text(_formatFileSize(job.fileSizeBytes)),
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Text(job.printerName),
            const SizedBox(height: 2),
            Text(
              _formatTimestamp(job.timestamp),
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey[600],
              ),
            ),
            if (isFailed && job.errorMessage != null) ...[
              const SizedBox(height: 4),
              Text(
                job.errorMessage!,
                style: const TextStyle(
                  fontSize: 12,
                  color: Colors.red,
                ),
              ),
            ],
            if (isFailed) ...[
              const SizedBox(height: 8),
              ElevatedButton(
                onPressed: () => _handleReprint(job),
                child: const Text('Cetak Ulang'),
              ),
            ],
          ],
        ),
        isThreeLine: true,
      ),
    );
  }

  Widget _buildStatusIcon(PrintJobStatus status) {
    switch (status) {
      case PrintJobStatus.success:
        return const Icon(
          Icons.check_circle,
          color: Colors.green,
          size: 32,
        );
      case PrintJobStatus.failed:
        return const Icon(
          Icons.cancel,
          color: Colors.red,
          size: 32,
        );
      case PrintJobStatus.queued:
      case PrintJobStatus.printing:
        return const Icon(
          Icons.schedule,
          color: Colors.orange,
          size: 32,
        );
    }
  }

  String _statusLabel(PrintJobStatus status) {
    switch (status) {
      case PrintJobStatus.queued:
        return 'Queued';
      case PrintJobStatus.printing:
        return 'Printing';
      case PrintJobStatus.success:
        return 'Success';
      case PrintJobStatus.failed:
        return 'Failed';
    }
  }

  String _formatFileSize(int bytes) {
    final kb = bytes / 1024;
    return '${kb.toStringAsFixed(1)} KB';
  }

  String _formatTimestamp(DateTime timestamp) {
    final formatter = DateFormat('dd MMM yyyy HH:mm', 'id_ID');
    return formatter.format(timestamp);
  }

  Future<bool?> _confirmDelete(PrintJob job) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus Riwayat'),
        content: const Text('Hapus riwayat print ini?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await ref.read(historyNotifierProvider.notifier).deleteJob(job.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Riwayat dihapus')),
        );
      }
    }

    return confirmed;
  }

  Future<void> _showDeleteAllDialog() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus Semua'),
        content: const Text('Hapus seluruh riwayat print?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Hapus Semua'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await ref.read(historyNotifierProvider.notifier).deleteAll();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Semua riwayat dihapus')),
        );
      }
    }
  }

  Future<void> _handleReprint(PrintJob job) async {
    try {
      // Get timeout setting
      final settings = await ref.read(settingsProvider.future);
      final printService = ref.read(printServiceProvider);

      // Show loading
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Mencetak ulang...'),
            duration: Duration(seconds: 2),
          ),
        );
      }

      // Execute reprint
      await ref.read(historyNotifierProvider.notifier).reprintJob(
            job.id,
            printService,
            settings.connectionTimeoutSec,
          );

      // Invalidate failed job count to update badge
      ref.invalidate(failedJobCountProvider);

      // Show success
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Berhasil dicetak ulang'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      // Show error
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal mencetak ulang: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
}
