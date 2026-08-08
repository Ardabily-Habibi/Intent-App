import 'dart:convert';
import 'dart:typed_data';

import 'package:intl/intl.dart';

import '../../models/printer_config.dart';

/// Builder raw bytes ESC/POS untuk mencetak halaman test print.
///
/// Dipakai oleh tombol "Test Print" di form printer — mengirim teks
/// sederhana ("Hello World!" + info printer) langsung ke printer thermal,
/// tanpa melalui alur PDF/gambar dari deep link.
///
/// Command yang dipakai (standar ESC/POS, didukung mayoritas printer thermal
/// Network/Bluetooth/USB):
/// - `ESC @`   (0x1B 0x40)       — initialize
/// - `ESC a n` (0x1B 0x61 n)     — text alignment (0=left, 1=center, 2=right)
/// - `ESC E n` (0x1B 0x45 n)     — bold on/off
/// - `GS V 0`  (0x1D 0x56 0x00)  — full cut (diabaikan oleh printer yang
///   tidak punya cutter, tidak menyebabkan error)
Uint8List buildTestPrintBytes(PrinterConfig printer) {
  const esc = 0x1B;
  const gs = 0x1D;

  final bytes = <int>[];

  void write(String text) => bytes.addAll(ascii.encode(text));
  void cmd(List<int> codes) => bytes.addAll(codes);
  void align(int n) => cmd([esc, 0x61, n]);
  void bold(bool on) => cmd([esc, 0x45, on ? 1 : 0]);

  final lineWidth = printer.paperSize == PaperSize.mm58 ? 32 : 48;
  final separator = '-' * lineWidth;
  final timestamp = DateFormat('dd/MM/yyyy HH:mm:ss').format(DateTime.now());

  // Initialize printer ke state default.
  cmd([esc, 0x40]);

  align(1); // center
  bold(true);
  write('TEST PRINT\n');
  bold(false);
  write('$separator\n');

  align(0); // left
  write('Printer : ${printer.name}\n');
  write('Koneksi : ${_connectionLabel(printer)}\n');
  write('Waktu   : $timestamp\n');
  write('$separator\n');

  align(1); // center
  write('Hello World!\n');
  write('Jika teks ini tercetak,\n');
  write('printer sudah terhubung dengan benar.\n');

  align(0);
  write('\n\n\n');

  // Full cut. Diabaikan dengan aman oleh printer tanpa cutter.
  cmd([gs, 0x56, 0x00]);

  return Uint8List.fromList(bytes);
}

String _connectionLabel(PrinterConfig printer) {
  switch (printer.connectionType) {
    case ConnectionType.network:
      return '${printer.ipAddress}:${printer.port}';
    case ConnectionType.bluetooth:
      return printer.macAddress ?? '-';
    case ConnectionType.usb:
      return 'USB ${printer.usbVendorId}:${printer.usbProductId}';
  }
}
