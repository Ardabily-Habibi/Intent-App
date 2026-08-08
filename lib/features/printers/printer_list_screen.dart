import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/printer_config.dart';
import '../../services/print_service.dart';
import '../../shared/widgets/connection_status_dot.dart';
import 'printer_form_screen.dart';
import 'printer_provider.dart';

/// Screen displaying the list of configured printers.
class PrinterListScreen extends ConsumerStatefulWidget {
  const PrinterListScreen({super.key});

  @override
  ConsumerState<PrinterListScreen> createState() => _PrinterListScreenState();
}

class _PrinterListScreenState extends ConsumerState<PrinterListScreen> {
  final Map<String, ConnectionTestResult?> _testResults = {};

  @override
  Widget build(BuildContext context) {
    final printersAsync = ref.watch(printerNotifierProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Printers')),
      body: printersAsync.when(
        data: (printers) {
          if (printers.isEmpty) {
            return const Center(
              child: Text(
                'Belum ada printer dikonfigurasi.\nTekan tombol + untuk menambahkan.',
                textAlign: TextAlign.center,
              ),
            );
          }
          return ListView.builder(
            itemCount: printers.length,
            padding: const EdgeInsets.all(8),
            itemBuilder: (context, index) {
              final printer = printers[index];
              return _PrinterCard(
                printer: printer,
                testResult: _testResults[printer.id],
                onTap: () => _editPrinter(printer),
                onTest: () => _testConnection(printer),
                onSetDefault: () => _setDefault(printer),
                onDelete: () => _deletePrinter(printer),
              );
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => Center(child: Text('Error: $error')),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _addPrinter,
        child: const Icon(Icons.add),
      ),
    );
  }

  void _addPrinter() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => const PrinterFormScreen(printer: null),
      ),
    );
  }

  void _editPrinter(PrinterConfig printer) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => PrinterFormScreen(printer: printer),
      ),
    );
  }

  Future<void> _testConnection(PrinterConfig printer) async {
    setState(() {
      _testResults[printer.id] = null; // Show loading state
    });

    final result = await ref
        .read(printerNotifierProvider.notifier)
        .testConnection(printer);

    if (mounted) {
      setState(() {
        _testResults[printer.id] = result;
      });
    }
  }

  Future<void> _setDefault(PrinterConfig printer) async {
    await ref.read(printerNotifierProvider.notifier).setDefault(printer.id);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${printer.name} dijadikan printer default')),
      );
    }
  }

  Future<void> _deletePrinter(PrinterConfig printer) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus Printer'),
        content: Text('Hapus "${printer.name}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await ref.read(printerNotifierProvider.notifier).delete(printer.id);
      if (mounted) {
        // Clear cached test result
        setState(() {
          _testResults.remove(printer.id);
        });
      }
    }
  }
}

class _PrinterCard extends StatelessWidget {
  const _PrinterCard({
    required this.printer,
    required this.testResult,
    required this.onTap,
    required this.onTest,
    required this.onSetDefault,
    required this.onDelete,
  });

  final PrinterConfig printer;
  final ConnectionTestResult? testResult;
  final VoidCallback onTap;
  final VoidCallback onTest;
  final VoidCallback onSetDefault;
  final VoidCallback onDelete;

  IconData _connectionIcon(ConnectionType type) {
    switch (type) {
      case ConnectionType.network:
        return Icons.wifi;
      case ConnectionType.bluetooth:
        return Icons.bluetooth;
      case ConnectionType.usb:
        return Icons.usb;
    }
  }

  String _connectionLabel(PrinterConfig printer) {
    switch (printer.connectionType) {
      case ConnectionType.network:
        return '${printer.ipAddress}:${printer.port}';
      case ConnectionType.bluetooth:
        return printer.macAddress ?? '';
      case ConnectionType.usb:
        return '${printer.usbVendorId}:${printer.usbProductId}';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dismissible(
      key: Key(printer.id),
      direction: DismissDirection.endToStart,
      confirmDismiss: (direction) async {
        return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Hapus Printer'),
            content: Text('Hapus "${printer.name}"?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Batal'),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Hapus'),
              ),
            ],
          ),
        );
      },
      onDismissed: (direction) => onDelete(),
      background: Container(
        color: Colors.red,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 16),
        child: const Icon(Icons.delete, color: Colors.white),
      ),
      child: Card(
        margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (printer.isDefault)
                      const Icon(Icons.star, color: Colors.amber, size: 20),
                    if (printer.isDefault) const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        printer.isDefault
                            ? '${printer.name} (Default)'
                            : printer.name,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    PopupMenuButton<String>(
                      icon: const Icon(Icons.more_vert),
                      onSelected: (value) {
                        switch (value) {
                          case 'edit':
                            onTap();
                            break;
                          case 'setDefault':
                            onSetDefault();
                            break;
                          case 'delete':
                            onDelete();
                            break;
                        }
                      },
                      itemBuilder: (context) => [
                        const PopupMenuItem(value: 'edit', child: Text('Edit')),
                        if (!printer.isDefault)
                          const PopupMenuItem(
                            value: 'setDefault',
                            child: Text('Set Default'),
                          ),
                        const PopupMenuItem(
                          value: 'delete',
                          child: Text('Delete'),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(
                      _connectionIcon(printer.connectionType),
                      size: 16,
                      color: Colors.grey[600],
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _connectionLabel(printer),
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text(
                      printer.paperSize.label,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const Spacer(),
                    OutlinedButton.icon(
                      onPressed: onTest,
                      icon: testResult == null
                          ? const SizedBox(
                              width: 8,
                              height: 8,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : ConnectionStatusDot(
                              isConnected: testResult!.success,
                            ),
                      label: const Text('Test'),
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  ],
                ),
                if (testResult != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    testResult!.message,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: testResult!.success
                          ? Colors.green[700]
                          : Colors.red[700],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
