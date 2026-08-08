/// Exception yang dilempar saat deep link tidak dapat diproses.
///
/// Contoh: payload Base64 tidak valid, URI tidak mengandung parameter `data`.
class DeepLinkException implements Exception {
  final String message;

  const DeepLinkException(this.message);

  @override
  String toString() => 'DeepLinkException: $message';
}

/// Exception yang dilempar saat proses pengiriman data ke printer gagal.
///
/// Contoh: koneksi TCP timeout, Bluetooth tidak tersedia, perangkat tidak ditemukan.
class PrintException implements Exception {
  final String message;

  const PrintException(this.message);

  @override
  String toString() => 'PrintException: $message';
}

/// Exception yang dilempar saat operasi baca/tulis ke penyimpanan lokal gagal.
///
/// Contoh: SharedPreferences tidak dapat diakses, file bytes tidak ditemukan saat reprint.
class StorageException implements Exception {
  final String message;

  const StorageException(this.message);

  @override
  String toString() => 'StorageException: $message';
}
