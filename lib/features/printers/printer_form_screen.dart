import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thermal_printer_plus/thermal_printer.dart' as tp;

import '../../core/utils/validators.dart';
import '../../models/printer_config.dart';
import '../../services/print_service.dart';
import '../../shared/widgets/connection_status_dot.dart';
import 'printer_provider.dart';

/// Screen for adding or editing a printer configuration.
class PrinterFormScreen extends ConsumerStatefulWidget {
  const PrinterFormScreen({super.key, required this.printer});

  /// If non-null, the screen operates in edit mode and pre-fills fields.
  final PrinterConfig? printer;

  @override
  ConsumerState<PrinterFormScreen> createState() => _PrinterFormScreenState();
}

class _PrinterFormScreenState extends ConsumerState<PrinterFormScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameController;
  late final TextEditingController _ipController;
  late final TextEditingController _portController;
  late final TextEditingController _macController;

  late ConnectionType _connectionType;
  late PaperSize _paperSize;

  ConnectionTestResult? _testResult;
  bool _isTestingConnection = false;

  // USB
  List<tp.UsbPrinterInfo> _usbDevices = [];
  String? _selectedUsbVendorId;
  String? _selectedUsbProductId;
  bool _isScanningUsb = false;
  String? _usbScanError;

  @override
  void initState() {
    super.initState();

    final printer = widget.printer;

    _nameController = TextEditingController(text: printer?.name ?? '');
    _ipController = TextEditingController(text: printer?.ipAddress ?? '');
    _portController = TextEditingController(
      text: printer?.port?.toString() ?? '9100',
    );
    _macController = TextEditingController(text: printer?.macAddress ?? '');

    _connectionType = printer?.connectionType ?? ConnectionType.network;
    _paperSize = printer?.paperSize ?? PaperSize.mm80;

    _selectedUsbVendorId = printer?.usbVendorId;
    _selectedUsbProductId = printer?.usbProductId;

    if (_connectionType == ConnectionType.usb) {
      // Scan otomatis saat membuka form dalam mode USB (termasuk saat edit).
      WidgetsBinding.instance.addPostFrameCallback((_) => _scanUsbDevices());
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _ipController.dispose();
    _portController.dispose();
    _macController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.printer == null ? 'Tambah Printer' : 'Edit Printer'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: 'Nama Printer *',
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Nama printer harus diisi';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            const Text('Tipe Koneksi'),
            const SizedBox(height: 8),
            SegmentedButton<ConnectionType>(
              segments: const [
                ButtonSegment(
                  value: ConnectionType.network,
                  label: Text('Network'),
                ),
                ButtonSegment(
                  value: ConnectionType.bluetooth,
                  label: Text('Bluetooth'),
                ),
                ButtonSegment(value: ConnectionType.usb, label: Text('USB')),
              ],
              selected: {_connectionType},
              onSelectionChanged: (Set<ConnectionType> selected) {
                setState(() {
                  _connectionType = selected.first;
                  _testResult = null; // Clear previous test result
                });
                if (_connectionType == ConnectionType.usb) {
                  _scanUsbDevices();
                }
              },
            ),
            const SizedBox(height: 16),
            if (_connectionType == ConnectionType.network) ...[
              const Divider(),
              const SizedBox(height: 8),
              const Text(
                'Network',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _ipController,
                decoration: const InputDecoration(
                  labelText: 'Alamat IP *',
                  hintText: '192.168.1.100',
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Alamat IP harus diisi';
                  }
                  if (!validateIpAddress(value)) {
                    return 'Format IP tidak valid';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _portController,
                decoration: const InputDecoration(
                  labelText: 'Port *',
                  hintText: '9100',
                  border: OutlineInputBorder(),
                  helperText: 'Default: 9100',
                ),
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Port harus diisi';
                  }
                  final port = int.tryParse(value);
                  if (port == null) {
                    return 'Port harus berupa angka';
                  }
                  if (!validatePort(port)) {
                    return 'Port harus antara 1 dan 65535';
                  }
                  return null;
                },
              ),
            ] else if (_connectionType == ConnectionType.bluetooth) ...[
              const Divider(),
              const SizedBox(height: 8),
              const Text(
                'Bluetooth',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _macController,
                decoration: const InputDecoration(
                  labelText: 'MAC Address *',
                  hintText: 'AA:BB:CC:DD:EE:FF',
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'MAC address harus diisi';
                  }
                  if (!validateMacAddress(value)) {
                    return 'Format MAC address tidak valid (AA:BB:CC:DD:EE:FF)';
                  }
                  return null;
                },
              ),
            ] else ...[
              const Divider(),
              const SizedBox(height: 8),
              Row(
                children: [
                  const Text(
                    'USB',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: _isScanningUsb ? null : _scanUsbDevices,
                    icon: _isScanningUsb
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh, size: 18),
                    label: const Text('Scan'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _buildUsbDeviceField(),
            ],
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 16),
            const Text('Ukuran Kertas'),
            const SizedBox(height: 8),
            SegmentedButton<PaperSize>(
              segments: const [
                ButtonSegment(value: PaperSize.mm58, label: Text('58mm')),
                ButtonSegment(value: PaperSize.mm80, label: Text('80mm')),
              ],
              selected: {_paperSize},
              onSelectionChanged: (Set<PaperSize> selected) {
                setState(() {
                  _paperSize = selected.first;
                });
              },
            ),
            const SizedBox(height: 24),
            OutlinedButton(
              onPressed: _isTestingConnection ? null : _testConnection,
              child: _isTestingConnection
                  ? const SizedBox(
                      height: 16,
                      width: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Test Koneksi'),
            ),
            if (_testResult != null) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  ConnectionStatusDot(isConnected: _testResult!.success),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _testResult!.message,
                      style: TextStyle(
                        color: _testResult!.success
                            ? Colors.green[700]
                            : Colors.red[700],
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 24),
            FilledButton(onPressed: _savePrinter, child: const Text('Simpan')),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // USB device field
  // ---------------------------------------------------------------------------

  Widget _buildUsbDeviceField() {
    if (_usbScanError != null) {
      return Text(
        _usbScanError!,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      );
    }

    if (_usbDevices.isEmpty) {
      return Text(
        _isScanningUsb
            ? 'Mencari printer USB...'
            : 'Tidak ada printer USB terdeteksi. Sambungkan printer lalu tekan Scan.',
        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
      );
    }

    // Kalau device yang tersimpan (mode edit) tidak lagi terdeteksi di scan
    // saat ini, tetap tampilkan sebagai opsi supaya tidak hilang dari form.
    final hasSelected = _usbDevices.any(
      (d) =>
          d.vendorId == _selectedUsbVendorId &&
          d.productId == _selectedUsbProductId,
    );
    final items = [
      if (_selectedUsbVendorId != null && !hasSelected)
        DropdownMenuItem(
          value: '$_selectedUsbVendorId|$_selectedUsbProductId',
          child: Text(
            'Tersimpan: $_selectedUsbVendorId:$_selectedUsbProductId (tidak terdeteksi)',
          ),
        ),
      ..._usbDevices.map((d) {
        final label = d.product.isNotEmpty ? d.product : d.manufacturer;
        return DropdownMenuItem(
          value: '${d.vendorId}|${d.productId}',
          child: Text('$label (${d.vendorId}:${d.productId})'),
        );
      }),
    ];

    final currentValue = _selectedUsbVendorId != null
        ? '$_selectedUsbVendorId|$_selectedUsbProductId'
        : null;

    return DropdownButtonFormField<String>(
      initialValue: currentValue,
      decoration: const InputDecoration(
        labelText: 'Perangkat USB *',
        border: OutlineInputBorder(),
      ),
      items: items,
      onChanged: (value) {
        if (value == null) return;
        final parts = value.split('|');
        setState(() {
          _selectedUsbVendorId = parts[0];
          _selectedUsbProductId = parts[1];
        });
      },
      validator: (value) {
        if (_connectionType == ConnectionType.usb && value == null) {
          return 'Pilih perangkat USB';
        }
        return null;
      },
    );
  }

  Future<void> _scanUsbDevices() async {
    setState(() {
      _isScanningUsb = true;
      _usbScanError = null;
    });

    try {
      final result = await tp.UsbPrinterConnector.discoverPrinters();
      if (!mounted) return;
      setState(() {
        _usbDevices = result.map((d) => d.detail).toList();
        _isScanningUsb = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _usbScanError = 'Gagal memindai perangkat USB: $e';
        _isScanningUsb = false;
      });
    }
  }

  // ---------------------------------------------------------------------------
  // Test & Save
  // ---------------------------------------------------------------------------

  Future<void> _testConnection() async {
    // Validate form before testing
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isTestingConnection = true;
      _testResult = null;
    });

    final testConfig = _buildConfig(existing: null);

    final result = await ref
        .read(printerNotifierProvider.notifier)
        .testConnection(testConfig);

    if (mounted) {
      setState(() {
        _isTestingConnection = false;
        _testResult = result;
      });
    }
  }

  Future<void> _savePrinter() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final config = _buildConfig(existing: widget.printer);

    await ref.read(printerNotifierProvider.notifier).addOrUpdate(config);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Printer berhasil disimpan')),
      );
      Navigator.of(context).pop();
    }
  }

  /// Bangun [PrinterConfig] dari nilai form saat ini. Jika [existing]
  /// diberikan, field yang tidak berubah dipertahankan (mode edit);
  /// jika `null`, sebuah [PrinterConfig] baru dibuat (mode tambah / test).
  PrinterConfig _buildConfig({required PrinterConfig? existing}) {
    final name = _nameController.text.trim();
    final ipAddress = _connectionType == ConnectionType.network
        ? _ipController.text.trim()
        : null;
    final port = _connectionType == ConnectionType.network
        ? int.parse(_portController.text)
        : null;
    final macAddress = _connectionType == ConnectionType.bluetooth
        ? _macController.text.trim()
        : null;
    final usbVendorId = _connectionType == ConnectionType.usb
        ? _selectedUsbVendorId
        : null;
    final usbProductId = _connectionType == ConnectionType.usb
        ? _selectedUsbProductId
        : null;

    if (existing != null) {
      return existing.copyWith(
        name: name,
        connectionType: _connectionType,
        ipAddress: ipAddress,
        port: port,
        macAddress: macAddress,
        usbVendorId: usbVendorId,
        usbProductId: usbProductId,
        paperSize: _paperSize,
      );
    }

    return PrinterConfig.create(
      name: name,
      connectionType: _connectionType,
      ipAddress: ipAddress,
      port: port,
      macAddress: macAddress,
      usbVendorId: usbVendorId,
      usbProductId: usbProductId,
      paperSize: _paperSize,
      isDefault: false, // Let the user set it as default from the list screen
    );
  }
}
