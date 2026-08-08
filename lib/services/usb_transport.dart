import 'dart:async';
import 'dart:typed_data';

import 'package:thermal_printer_plus/thermal_printer.dart';

import '../core/errors/app_exceptions.dart';

// ---------------------------------------------------------------------------
// Abstraksi transport
// ---------------------------------------------------------------------------

/// Seam untuk pengiriman bytes ke printer USB.
///
/// Dipisahkan dari [PrintService] supaya:
/// 1. `PrintServiceImpl` tetap dapat di-unit-test tanpa platform channel.
/// 2. Stack USB dapat ditukar tanpa mengubah logika retry, history, dan
///    penyimpanan bytes di `PrintServiceImpl`.
abstract class UsbTransport {
  /// Kirim [bytes] ke printer USB dengan [vendorId]/[productId] yang diberikan.
  Future<void> send({
    required String vendorId,
    required String productId,
    required Uint8List bytes,
    required Duration timeout,
  });

  /// Cek apakah printer USB dengan [vendorId]/[productId] dapat dikoneksi.
  ///
  /// Tidak mengirim data cetak apa pun.
  Future<void> probe({
    required String vendorId,
    required String productId,
    required Duration timeout,
  });
}

// ---------------------------------------------------------------------------
// Implementasi via `thermal_printer_plus`
// ---------------------------------------------------------------------------

/// Implementasi [UsbTransport] di atas `thermal_printer_plus`.
///
/// PENTING — batasan yang perlu diketahui:
/// Native adapter Android package ini menjalankan `bulkTransfer` di background
/// thread dan langsung melaporkan sukses begitu request dikirim ke platform
/// channel — TANPA menunggu hasil transfer USB yang sesungguhnya. Artinya
/// [send] bisa melaporkan sukses meski pengiriman fisik ke printer gagal
/// (misal kabel lepas, printer mati, atau kertas habis di tengah transfer).
///
/// Requirement 4.6/4.7 (App SHALL correctly report success/failure) tidak
/// dapat dipenuhi secara ketat oleh transport ini. Deteksi kegagalan USB yang
/// akurat memerlukan native adapter kustom yang menunggu hasil `bulkTransfer`
/// sebelum melapor ke Flutter.
class ThermalPrinterUsbTransport implements UsbTransport {
  const ThermalPrinterUsbTransport();

  @override
  Future<void> send({
    required String vendorId,
    required String productId,
    required Uint8List bytes,
    required Duration timeout,
  }) async {
    final connector = UsbPrinterConnector.instance;

    bool connected;
    try {
      connected = await connector
          .connect(UsbPrinterInput(vendorId: vendorId, productId: productId))
          .timeout(timeout);
    } on TimeoutException {
      throw const PrintException('USB: koneksi timeout');
    } catch (e) {
      throw PrintException('USB: gagal terhubung ($e)');
    }

    if (!connected) {
      throw const PrintException(
        'USB: gagal terhubung ke printer. Periksa kabel dan izin USB.',
      );
    }

    try {
      final sent = await connector.send(bytes);
      if (!sent) {
        throw const PrintException('USB: gagal mengirim data ke printer');
      }
    } finally {
      // Selalu lepas koneksi, termasuk saat gagal di tengah pengiriman.
      try {
        await connector.disconnect();
      } catch (_) {
        // Disconnect gagal tidak boleh menutupi error aslinya.
      }
    }
  }

  @override
  Future<void> probe({
    required String vendorId,
    required String productId,
    required Duration timeout,
  }) async {
    final connector = UsbPrinterConnector.instance;

    bool connected;
    try {
      connected = await connector
          .connect(UsbPrinterInput(vendorId: vendorId, productId: productId))
          .timeout(timeout);
    } on TimeoutException {
      throw const PrintException('USB: koneksi timeout');
    } catch (e) {
      throw PrintException('USB: gagal terhubung ($e)');
    }

    try {
      if (!connected) {
        throw const PrintException(
          'USB: gagal terhubung ke printer. Periksa kabel dan izin USB.',
        );
      }
    } finally {
      try {
        await connector.disconnect();
      } catch (_) {
        // Diabaikan — hasil probe sudah ditentukan di atas.
      }
    }
  }
}
