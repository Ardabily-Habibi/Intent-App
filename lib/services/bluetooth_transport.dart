import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../core/errors/app_exceptions.dart';

// ---------------------------------------------------------------------------
// Abstraksi transport
// ---------------------------------------------------------------------------

/// Seam untuk pengiriman bytes ke printer Bluetooth.
///
/// Dipisahkan dari [PrintService] supaya:
/// 1. `PrintServiceImpl` tetap dapat di-unit-test tanpa platform channel.
/// 2. Stack Bluetooth dapat ditukar (BLE / Classic SPP) tanpa mengubah
///    logika retry, history, dan penyimpanan bytes di `PrintServiceImpl`.
///
/// Semua kegagalan dilempar sebagai [PrintException] dengan pesan yang
/// layak ditampilkan ke pengguna.
abstract class BluetoothTransport {
  /// Kirim [bytes] ke perangkat dengan alamat [macAddress].
  Future<void> send({
    required String macAddress,
    required Uint8List bytes,
    required Duration timeout,
  });

  /// Cek apakah perangkat dapat dikoneksi dan punya jalur tulis yang valid.
  ///
  /// Tidak mengirim data cetak apa pun.
  Future<void> probe({
    required String macAddress,
    required Duration timeout,
  });
}

// ---------------------------------------------------------------------------
// Implementasi BLE (flutter_blue_plus)
// ---------------------------------------------------------------------------

/// Implementasi [BluetoothTransport] di atas BLE (Bluetooth Low Energy)
/// menggunakan `flutter_blue_plus`.
///
/// PENTING — batasan yang perlu diketahui:
/// `flutter_blue_plus` **tidak mendukung Bluetooth Classic / SPP**. Transport
/// ini hanya bekerja pada printer thermal yang mengekspos layanan GATT dengan
/// characteristic yang writable (umum pada printer BLE modern). Printer yang
/// hanya menyediakan SPP Classic memerlukan implementasi
/// [BluetoothTransport] lain dengan package yang mendukung Classic.
class BleBluetoothTransport implements BluetoothTransport {
  const BleBluetoothTransport();

  /// Batas atas ukuran chunk tulis, menahan payload besar tetap stabil
  /// meski MTU yang dinegosiasikan besar.
  static const int _maxChunkSize = 180;

  /// Fallback ukuran chunk saat MTU tidak diketahui (MTU minimum BLE = 23).
  static const int _minChunkSize = 20;

  @override
  Future<void> send({
    required String macAddress,
    required Uint8List bytes,
    required Duration timeout,
  }) async {
    await _ensureAdapterOn();

    final device = BluetoothDevice.fromId(macAddress);

    try {
      await device.connect(timeout: timeout);

      final characteristic = await _findWritableCharacteristic(device);
      final chunkSize = _resolveChunkSize(device);

      // Tulis berurutan per chunk. `withoutResponse: false` dipakai supaya
      // setiap chunk dikonfirmasi printer dan paket tidak di-drop.
      for (var offset = 0; offset < bytes.length; offset += chunkSize) {
        final end = math.min(offset + chunkSize, bytes.length);
        await characteristic.write(
          bytes.sublist(offset, end),
          withoutResponse: false,
        );
      }
    } on FlutterBluePlusException catch (e) {
      throw PrintException(_describe(e));
    } on TimeoutException {
      throw const PrintException('Bluetooth: koneksi timeout');
    } finally {
      // Selalu lepas koneksi, termasuk saat gagal di tengah pengiriman.
      try {
        await device.disconnect();
      } catch (_) {
        // Disconnect gagal tidak boleh menutupi error aslinya.
      }
    }
  }

  @override
  Future<void> probe({
    required String macAddress,
    required Duration timeout,
  }) async {
    await _ensureAdapterOn();

    final device = BluetoothDevice.fromId(macAddress);

    try {
      await device.connect(timeout: timeout);
      // Pastikan bukan cuma nyambung, tapi memang ada jalur tulis.
      await _findWritableCharacteristic(device);
    } on FlutterBluePlusException catch (e) {
      throw PrintException(_describe(e));
    } on TimeoutException {
      throw const PrintException('Bluetooth: koneksi timeout');
    } finally {
      try {
        await device.disconnect();
      } catch (_) {
        // Diabaikan — hasil probe sudah ditentukan di atas.
      }
    }
  }

  // -------------------------------------------------------------------------
  // Helpers
  // -------------------------------------------------------------------------

  /// Pastikan Bluetooth didukung dan adapter dalam keadaan menyala.
  Future<void> _ensureAdapterOn() async {
    if (!await FlutterBluePlus.isSupported) {
      throw const PrintException(
        'Bluetooth tidak didukung di perangkat ini',
      );
    }

    // `adapterStateNow` bisa bernilai unknown sebelum ada listener,
    // jadi tunggu state pertama yang pasti.
    final state = await FlutterBluePlus.adapterState
        .firstWhere((s) => s != BluetoothAdapterState.unknown)
        .timeout(
          const Duration(seconds: 5),
          onTimeout: () => BluetoothAdapterState.unknown,
        );

    if (state != BluetoothAdapterState.on) {
      throw const PrintException(
        'Bluetooth tidak aktif. Aktifkan Bluetooth lalu coba lagi.',
      );
    }
  }

  /// Cari characteristic pertama yang bisa ditulis pada [device].
  Future<BluetoothCharacteristic> _findWritableCharacteristic(
    BluetoothDevice device,
  ) async {
    final services = await device.discoverServices();

    for (final service in services) {
      for (final characteristic in service.characteristics) {
        final props = characteristic.properties;
        if (props.write || props.writeWithoutResponse) {
          return characteristic;
        }
      }
    }

    throw const PrintException(
      'Printer tidak menyediakan characteristic yang bisa ditulis. '
      'Printer Bluetooth Classic (SPP) tidak didukung.',
    );
  }

  /// Tentukan ukuran chunk dari MTU yang sedang aktif.
  ///
  /// 3 byte disisihkan untuk header ATT.
  int _resolveChunkSize(BluetoothDevice device) {
    final payload = device.mtuNow - 3;
    if (payload < _minChunkSize) return _minChunkSize;
    return math.min(payload, _maxChunkSize);
  }

  /// Ubah [FlutterBluePlusException] menjadi pesan yang ramah pengguna.
  String _describe(FlutterBluePlusException e) {
    final detail = e.description ?? 'kode ${e.code ?? '-'}';
    return 'Bluetooth: gagal pada ${e.function} ($detail)';
  }
}
