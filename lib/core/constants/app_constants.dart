/// Konstanta global untuk konfigurasi aplikasi POS Printer.
class AppConstants {
  AppConstants._();

  /// Timeout koneksi ke printer dalam detik.
  static const int kConnectionTimeoutSec = 5;

  /// Maksimum entri Print_History yang disimpan.
  static const int kMaxPrintHistory = 200;

  /// Maksimum percobaan ulang saat koneksi ke printer gagal.
  static const int kMaxRetryCount = 3;

  /// Interval antar percobaan ulang dalam detik.
  static const int kRetryIntervalSec = 2;

  /// Ukuran maksimum file yang didukung (Requirement 4.9): 10MB.
  static const int kMaxFileSizeBytes = 10 * 1024 * 1024;
}
