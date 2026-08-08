import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import '../core/constants/app_constants.dart';
import '../core/errors/app_exceptions.dart';
import '../models/print_job.dart';
import '../models/printer_config.dart';
import 'bluetooth_transport.dart';
import 'usb_transport.dart';

// ---------------------------------------------------------------------------
// Result types
// ---------------------------------------------------------------------------

sealed class PrintResult {
  final PrintJob job;
  const PrintResult(this.job);
}

class PrintSuccess extends PrintResult {
  const PrintSuccess(super.job);
}

class PrintFailure extends PrintResult {
  final String errorMessage;
  const PrintFailure(super.job, this.errorMessage);
}

class ConnectionTestResult {
  final bool success;
  final String message;
  final Duration? latency;

  const ConnectionTestResult({
    required this.success,
    required this.message,
    this.latency,
  });
}

// ---------------------------------------------------------------------------
// Abstract interface
// ---------------------------------------------------------------------------

abstract class PrintService {
  Future<PrintResult> sendBytes({
    required Uint8List bytes,
    required PrinterConfig printer,
    required int timeoutSec,
    required FileType fileType,
    Future<void> Function(PrintJob)? onJobComplete,
  });

  Future<ConnectionTestResult> testConnection(
    PrinterConfig printer, {
    required int timeoutSec,
  });
}

// ---------------------------------------------------------------------------
// Implementation
// ---------------------------------------------------------------------------

class PrintServiceImpl implements PrintService {
  final String? bytesStorageDir;

  /// Transport untuk printer Bluetooth. Default: BLE via `flutter_blue_plus`.
  /// Dapat di-inject untuk keperluan test atau untuk menukar stack Bluetooth.
  final BluetoothTransport bluetoothTransport;

  /// Transport untuk printer USB. Default: via `thermal_printer_plus`.
  /// Dapat di-inject untuk keperluan test atau untuk menukar stack USB.
  final UsbTransport usbTransport;

  PrintServiceImpl({
    this.bytesStorageDir,
    BluetoothTransport? bluetoothTransport,
    UsbTransport? usbTransport,
  }) : bluetoothTransport = bluetoothTransport ?? const BleBluetoothTransport(),
       usbTransport = usbTransport ?? const ThermalPrinterUsbTransport();

  /// Resolves the directory to use for storing print bytes.
  Future<String> _resolveStorageDir() async {
    if (bytesStorageDir != null) return bytesStorageDir!;
    final dir = await getApplicationDocumentsDirectory();
    return dir.path;
  }

  @override
  Future<PrintResult> sendBytes({
    required Uint8List bytes,
    required PrinterConfig printer,
    required int timeoutSec,
    required FileType fileType,
    Future<void> Function(PrintJob)? onJobComplete,
  }) async {
    // Step a: Create the PrintJob
    PrintJob job = PrintJob.create(
      printerName: printer.name,
      printerId: printer.id,
      fileType: fileType,
      fileSizeBytes: bytes.length,
      status: PrintJobStatus.printing,
    );

    // Step b: Save bytes to file for reprint
    final storageDir = await _resolveStorageDir();
    final file = File('$storageDir/${job.id}');
    String? savedPath;
    try {
      await file.writeAsBytes(bytes, flush: true);
      savedPath = file.path;
    } catch (_) {
      // Non-fatal: proceed even if bytes cannot be saved
    }

    // Step c: Fail fast pada config tidak lengkap — retry tidak akan menolong.
    final configError = _validateConfig(printer);
    if (configError != null) {
      final failedJob = job.copyWith(
        status: PrintJobStatus.failed,
        errorMessage: configError,
        bytesFilePath: savedPath,
      );
      await onJobComplete?.call(failedJob);
      return PrintFailure(failedJob, configError);
    }

    // Step d: Retry loop
    String lastErrorMessage = '';

    for (int attempt = 1; attempt <= AppConstants.kMaxRetryCount; attempt++) {
      try {
        switch (printer.connectionType) {
          case ConnectionType.network:
            final socket = await Socket.connect(
              printer.ipAddress!,
              printer.port!,
              timeout: Duration(seconds: timeoutSec),
            );
            socket.add(bytes);
            await socket.flush();
            socket.destroy();

          case ConnectionType.bluetooth:
            await bluetoothTransport.send(
              macAddress: printer.macAddress!,
              bytes: bytes,
              timeout: Duration(seconds: timeoutSec),
            );

          case ConnectionType.usb:
            await usbTransport.send(
              vendorId: printer.usbVendorId!,
              productId: printer.usbProductId!,
              bytes: bytes,
              timeout: Duration(seconds: timeoutSec),
            );
        }

        // Step e: Success
        final updatedJob = job.copyWith(
          status: PrintJobStatus.success,
          bytesFilePath: savedPath,
        );
        await onJobComplete?.call(updatedJob);
        return PrintSuccess(updatedJob);
      } catch (e) {
        lastErrorMessage = e is PrintException ? e.message : e.toString();

        if (attempt < AppConstants.kMaxRetryCount) {
          await Future<void>.delayed(
            const Duration(seconds: AppConstants.kRetryIntervalSec),
          );
        }
      }
    }

    // Step f: All retries failed
    final failedJob = job.copyWith(
      status: PrintJobStatus.failed,
      errorMessage: lastErrorMessage,
      bytesFilePath: savedPath,
    );
    await onJobComplete?.call(failedJob);
    return PrintFailure(failedJob, lastErrorMessage);
  }

  @override
  Future<ConnectionTestResult> testConnection(
    PrinterConfig printer, {
    required int timeoutSec,
  }) async {
    switch (printer.connectionType) {
      case ConnectionType.network:
        final stopwatch = Stopwatch()..start();
        try {
          final socket = await Socket.connect(
            printer.ipAddress!,
            printer.port!,
            timeout: Duration(seconds: timeoutSec),
          );
          stopwatch.stop();
          socket.destroy();

          final ms = stopwatch.elapsedMilliseconds;
          return ConnectionTestResult(
            success: true,
            message: 'Terhubung (${ms}ms)',
            latency: Duration(milliseconds: ms),
          );
        } catch (e) {
          stopwatch.stop();
          return ConnectionTestResult(success: false, message: e.toString());
        }

      case ConnectionType.bluetooth:
        final configError = _validateConfig(printer);
        if (configError != null) {
          return ConnectionTestResult(success: false, message: configError);
        }

        final stopwatch = Stopwatch()..start();
        try {
          await bluetoothTransport.probe(
            macAddress: printer.macAddress!,
            timeout: Duration(seconds: timeoutSec),
          );
          stopwatch.stop();

          final ms = stopwatch.elapsedMilliseconds;
          return ConnectionTestResult(
            success: true,
            message: 'Terhubung (${ms}ms)',
            latency: Duration(milliseconds: ms),
          );
        } catch (e) {
          stopwatch.stop();
          return ConnectionTestResult(
            success: false,
            message: e is PrintException ? e.message : e.toString(),
          );
        }

      case ConnectionType.usb:
        final configError = _validateConfig(printer);
        if (configError != null) {
          return ConnectionTestResult(success: false, message: configError);
        }

        final stopwatch = Stopwatch()..start();
        try {
          await usbTransport.probe(
            vendorId: printer.usbVendorId!,
            productId: printer.usbProductId!,
            timeout: Duration(seconds: timeoutSec),
          );
          stopwatch.stop();

          final ms = stopwatch.elapsedMilliseconds;
          return ConnectionTestResult(
            success: true,
            message: 'Terhubung (${ms}ms)',
            latency: Duration(milliseconds: ms),
          );
        } catch (e) {
          stopwatch.stop();
          return ConnectionTestResult(
            success: false,
            message: e is PrintException ? e.message : e.toString(),
          );
        }
    }
  }

  // -------------------------------------------------------------------------
  // Validasi config
  // -------------------------------------------------------------------------

  /// Kembalikan pesan error jika [printer] tidak punya data koneksi yang cukup,
  /// atau `null` jika config valid.
  String? _validateConfig(PrinterConfig printer) {
    switch (printer.connectionType) {
      case ConnectionType.network:
        final ip = printer.ipAddress;
        if (ip == null || ip.trim().isEmpty) {
          return 'Alamat IP printer belum diatur';
        }
        if (printer.port == null) {
          return 'Port printer belum diatur';
        }
        return null;

      case ConnectionType.bluetooth:
        final mac = printer.macAddress;
        if (mac == null || mac.trim().isEmpty) {
          return 'MAC address printer belum diatur';
        }
        return null;

      case ConnectionType.usb:
        final vendorId = printer.usbVendorId;
        final productId = printer.usbProductId;
        if (vendorId == null || vendorId.trim().isEmpty) {
          return 'Vendor ID printer USB belum diatur';
        }
        if (productId == null || productId.trim().isEmpty) {
          return 'Product ID printer USB belum diatur';
        }
        return null;
    }
  }
}
