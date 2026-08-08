import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:app_links/app_links.dart';

import '../models/print_job.dart';

// ---------------------------------------------------------------------------
// Error types
// ---------------------------------------------------------------------------

enum DeepLinkErrorType { invalidBase64, emptyPayload, unknown }

// ---------------------------------------------------------------------------
// Result sealed classes
// ---------------------------------------------------------------------------

sealed class DeepLinkResult {
  const DeepLinkResult();
}

class DeepLinkSuccess extends DeepLinkResult {
  final Uint8List bytes;
  final FileType fileType;

  const DeepLinkSuccess({required this.bytes, required this.fileType});
}

class DeepLinkError extends DeepLinkResult {
  final String message;
  final DeepLinkErrorType errorType;

  const DeepLinkError({required this.message, required this.errorType});
}

// ---------------------------------------------------------------------------
// Abstract interface
// ---------------------------------------------------------------------------

/// Menangani penerimaan dan decoding deep link `posprint://`.
abstract class DeepLinkService {
  /// Stream yang emit [DeepLinkResult] setiap kali URI deep link diterima.
  Stream<DeepLinkResult> get linkStream;

  /// Handle URI secara manual — dipakai saat cold start (initial link).
  Future<DeepLinkResult> handleUri(Uri uri);

  /// Lepas semua resource (stream subscription + controller).
  void dispose();
}

// ---------------------------------------------------------------------------
// Implementation
// ---------------------------------------------------------------------------

class DeepLinkServiceImpl implements DeepLinkService {
  final AppLinks _appLinks;

  final StreamController<DeepLinkResult> _controller =
      StreamController<DeepLinkResult>.broadcast();

  StreamSubscription<Uri>? _uriSubscription;

  DeepLinkServiceImpl({AppLinks? appLinks})
    : _appLinks = appLinks ?? AppLinks();

  /// Inisialisasi: ambil initial link (cold start) dan mulai subscribe stream.
  ///
  /// Harus dipanggil sekali setelah instance dibuat.
  Future<void> init() async {
    // Cold start: periksa apakah ada initial deep link yang belum diproses.
    final Uri? initialUri = await _appLinks.getInitialLink();
    if (initialUri != null) {
      final result = await handleUri(initialUri);
      _controller.add(result);
    }

    // Hot start / brought-to-foreground: subscribe ke stream URI berikutnya.
    _uriSubscription = _appLinks.uriLinkStream.listen((Uri uri) async {
      final result = await handleUri(uri);
      _controller.add(result);
    });
  }

  // -------------------------------------------------------------------------
  // DeepLinkService interface
  // -------------------------------------------------------------------------

  @override
  Stream<DeepLinkResult> get linkStream => _controller.stream;

  @override
  Future<DeepLinkResult> handleUri(Uri uri) async {
    // 1. Ekstrak Base64: utamakan query parameter 'data'.
    String base64String = uri.queryParameters['data'] ?? '';

    // 2. Fallback: seluruh raw query string sebagai payload.
    //    Menangani `posprint://receipt?<base64>` (tanpa key) dan juga
    //    `?data=<base64>` yang nilainya tidak ter-percent-encode.
    if (base64String.isEmpty && uri.query.isNotEmpty) {
      base64String = uri.query;
    }

    // 3. Fallback: nilai query param lain yang bisa di-decode sebagai Base64.
    if (base64String.isEmpty) {
      base64String = _firstDecodableValue(uri.queryParameters.values) ?? '';
    }

    // 4. Fallback terakhir: raw path.
    //
    // Host sengaja TIDAK dipakai sebagai payload. Pada skema ini host berperan
    // sebagai nama rute (`posprint://receipt`, `posprint://print`), sehingga
    // memperlakukannya sebagai Base64 hanya akan menghasilkan byte sampah
    // alih-alih error yang jujur.
    if (base64String.isEmpty) {
      final rawPath = uri.path;
      // Hapus leading slash jika ada (e.g. "/abc123" → "abc123").
      base64String = rawPath.startsWith('/') ? rawPath.substring(1) : rawPath;
    }

    // 5. Payload masih kosong → error emptyPayload.
    if (base64String.isEmpty) {
      return const DeepLinkError(
        message: 'Tidak ada payload',
        errorType: DeepLinkErrorType.emptyPayload,
      );
    }

    // 6. Coba decode Base64 setelah dinormalisasi.
    Uint8List bytes;
    try {
      bytes = base64Decode(normalizeBase64(base64String));
    } on FormatException {
      return const DeepLinkError(
        message: 'Payload tidak valid: bukan Base64 valid',
        errorType: DeepLinkErrorType.invalidBase64,
      );
    }

    // 7. Deteksi tipe file dari magic bytes.
    final FileType fileType = FileTypeLabel.detectFromBytes(bytes);

    return DeepLinkSuccess(bytes: bytes, fileType: fileType);
  }

  /// Kembalikan nilai pertama dari [values] yang bisa di-decode sebagai Base64,
  /// atau `null` jika tidak ada.
  String? _firstDecodableValue(Iterable<String> values) {
    for (final value in values) {
      if (value.isEmpty) continue;
      try {
        base64Decode(normalizeBase64(value));
        return value;
      } on FormatException {
        continue;
      }
    }
    return null;
  }

  @override
  void dispose() {
    _uriSubscription?.cancel();
    _controller.close();
  }
}

// ---------------------------------------------------------------------------
// Normalisasi Base64
// ---------------------------------------------------------------------------

/// Rapikan [input] menjadi Base64 standar yang siap di-decode.
///
/// Tiga hal yang ditangani:
/// 1. Spasi dikembalikan menjadi `+`. Saat Base64 dikirim di query string tanpa
///    percent-encoding, `+` di-decode menjadi spasi oleh aturan form-decoding,
///    sehingga payload yang sah jadi rusak.
/// 2. Karakter whitespace lain (newline/tab dari pembungkus baris) dibuang.
/// 3. Varian URL-safe (`-` dan `_`) dan padding `=` yang kurang dirapikan oleh
///    [base64.normalize].
///
/// Melempar [FormatException] jika hasilnya tetap bukan Base64 valid.
String normalizeBase64(String input) {
  final restored = input
      .replaceAll(' ', '+')
      .replaceAll(RegExp(r'[\r\n\t]'), '');
  return base64.normalize(restored);
}
