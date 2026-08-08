/// Kumpulan fungsi validasi pure untuk input konfigurasi printer dan pengaturan.
library;

/// Memvalidasi nomor port TCP.
///
/// Mengembalikan `true` jika [port] berada dalam rentang valid 1–65535,
/// sesuai dengan standar TCP/IP.
bool validatePort(int port) {
  return port >= 1 && port <= 65535;
}

/// Memvalidasi nilai timeout koneksi dalam detik.
///
/// Mengembalikan `true` jika [seconds] berada dalam rentang 3–30 detik,
/// sesuai dengan batas yang diperbolehkan pada pengaturan aplikasi.
bool validateTimeout(int seconds) {
  return seconds >= 3 && seconds <= 30;
}

/// Memvalidasi alamat IP atau hostname printer jaringan.
///
/// Mengembalikan `true` jika [ip] adalah:
/// - Format IPv4 valid: empat oktet 0–255 dipisahkan titik (e.g. `192.168.1.100`), atau
/// - Hostname non-empty yang tidak hanya berisi whitespace dan tidak terlihat
///   seperti alamat IPv4 yang salah format (e.g. `printer.local`, `my-printer`).
bool validateIpAddress(String ip) {
  final trimmed = ip.trim();
  if (trimmed.isEmpty) return false;

  // Cek format IPv4: empat bagian angka 0–255 dipisahkan titik.
  final ipv4Pattern = RegExp(
    r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$',
  );
  final match = ipv4Pattern.firstMatch(trimmed);
  if (match != null) {
    for (int i = 1; i <= 4; i++) {
      final octet = int.tryParse(match.group(i)!);
      if (octet == null || octet < 0 || octet > 255) return false;
    }
    return true;
  }

  // Jika input terlihat seperti IPv4 yang salah format (hanya angka dan titik),
  // tolak supaya '192.168.1' atau '192.168.1.1.1' tidak lolos sebagai hostname.
  final looksLikeIpAttempt = RegExp(r'^[\d.]+$');
  if (looksLikeIpAttempt.hasMatch(trimmed)) return false;

  // Fallback: terima sebagai hostname asalkan non-empty dan tidak hanya whitespace.
  return true;
}

/// Memvalidasi MAC address Bluetooth dalam format `AA:BB:CC:DD:EE:FF`.
///
/// Mengembalikan `true` hanya jika [mac] terdiri dari tepat enam
/// kelompok dua digit hexadecimal (case-insensitive) yang dipisahkan tanda titik dua.
bool validateMacAddress(String mac) {
  final macPattern = RegExp(
    r'^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$',
  );
  return macPattern.hasMatch(mac.trim());
}
