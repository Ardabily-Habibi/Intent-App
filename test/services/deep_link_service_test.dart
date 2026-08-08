import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:intent_app/services/deep_link_service.dart';
import 'package:intent_app/models/print_job.dart';

void main() {
  late DeepLinkServiceImpl service;

  setUp(() {
    service = DeepLinkServiceImpl();
  });

  group('DeepLinkServiceImpl.handleUri()', () {
    test(
      'Cold-start / auto-print routing - valid JPEG bytes via posprint://?data=<base64>',
      () async {
        // Create valid JPEG bytes (starts with FF D8 FF)
        final jpegBytes = Uint8List.fromList([
          0xFF,
          0xD8,
          0xFF,
          0x00,
          0x01,
          0x02,
        ]);
        final base64Payload = base64Encode(jpegBytes);
        final uri = Uri.parse('posprint://?data=$base64Payload');

        final result = await service.handleUri(uri);

        expect(result, isA<DeepLinkSuccess>());
        final success = result as DeepLinkSuccess;
        expect(success.bytes, equals(jpegBytes));
        expect(success.fileType, equals(FileType.jpeg));
      },
    );

    test('posprint://print?data=X format - valid JPEG bytes', () async {
      // Same payload via posprint://print?data=<base64>
      final jpegBytes = Uint8List.fromList([
        0xFF,
        0xD8,
        0xFF,
        0xAA,
        0xBB,
        0xCC,
      ]);
      final base64Payload = base64Encode(jpegBytes);
      final uri = Uri.parse('posprint://print?data=$base64Payload');

      final result = await service.handleUri(uri);

      expect(result, isA<DeepLinkSuccess>());
      final success = result as DeepLinkSuccess;
      expect(success.bytes, equals(jpegBytes));
      expect(success.fileType, equals(FileType.jpeg));
    });

    test('Unknown file type - bytes with no matching magic bytes', () async {
      // Create bytes that don't match any known file type
      final unknownBytes = Uint8List.fromList([
        0x00,
        0x01,
        0x02,
        0x03,
        0x04,
        0x05,
      ]);
      final base64Payload = base64Encode(unknownBytes);
      final uri = Uri.parse('posprint://?data=$base64Payload');

      final result = await service.handleUri(uri);

      expect(result, isA<DeepLinkSuccess>());
      final success = result as DeepLinkSuccess;
      expect(success.bytes, equals(unknownBytes));
      expect(success.fileType, equals(FileType.unknown));
    });

    test(
      'Invalid Base64 - non-base64 string returns invalidBase64 error',
      () async {
        // Use characters that are not valid base64
        final invalidBase64 = 'not!valid@base64';
        final uri = Uri.parse('posprint://?data=$invalidBase64');

        final result = await service.handleUri(uri);

        expect(result, isA<DeepLinkError>());
        final error = result as DeepLinkError;
        expect(error.errorType, equals(DeepLinkErrorType.invalidBase64));
      },
    );

    test('Empty payload - URI with no data parameter and empty path', () async {
      final uri = Uri.parse('posprint://');

      final result = await service.handleUri(uri);

      expect(result, isA<DeepLinkError>());
      final error = result as DeepLinkError;
      expect(error.errorType, equals(DeepLinkErrorType.emptyPayload));
    });

    test('PDF detection - bytes starting with %PDF magic bytes', () async {
      // PDF magic bytes: [0x25, 0x50, 0x44, 0x46] = "%PDF"
      final pdfBytes = Uint8List.fromList([
        0x25,
        0x50,
        0x44,
        0x46,
        0x2D,
        0x31,
        0x2E,
        0x34,
      ]);
      final base64Payload = base64Encode(pdfBytes);
      final uri = Uri.parse('posprint://?data=$base64Payload');

      final result = await service.handleUri(uri);

      expect(result, isA<DeepLinkSuccess>());
      final success = result as DeepLinkSuccess;
      expect(success.bytes, equals(pdfBytes));
      expect(success.fileType, equals(FileType.pdf));
    });

    test('PNG detection - bytes starting with PNG magic bytes', () async {
      // PNG magic bytes: [0x89, 0x50, 0x4E, 0x47]
      final pngBytes = Uint8List.fromList([
        0x89,
        0x50,
        0x4E,
        0x47,
        0x0D,
        0x0A,
        0x1A,
        0x0A,
      ]);
      final base64Payload = base64Encode(pngBytes);
      final uri = Uri.parse('posprint://?data=$base64Payload');

      final result = await service.handleUri(uri);

      expect(result, isA<DeepLinkSuccess>());
      final success = result as DeepLinkSuccess;
      expect(success.bytes, equals(pngBytes));
      expect(success.fileType, equals(FileType.png));
    });

    // -----------------------------------------------------------------------
    // Regresi: format yang dikirim Odoo POS
    // -----------------------------------------------------------------------

    test('posprint://receipt?data=<base64 tanpa percent-encoding> — "+" yang '
        'terkonversi spasi oleh form-decoding tetap ter-decode', () async {
      // FF D8 FF FB → "/9j/+w==" — base64-nya memuat karakter '+'.
      final jpegBytes = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xFB]);
      final base64Payload = base64Encode(jpegBytes);
      // Prasyarat test: tanpa '+' kasus ini tidak menguji apa pun.
      expect(base64Payload, contains('+'));

      // Uri.queryParameters akan mengubah '+' menjadi spasi — persis
      // kerusakan yang terjadi di lapangan.
      final uri = Uri.parse('posprint://receipt?data=$base64Payload');
      expect(uri.queryParameters['data'], contains(' '));

      final result = await service.handleUri(uri);

      expect(result, isA<DeepLinkSuccess>());
      final success = result as DeepLinkSuccess;
      expect(success.bytes, equals(jpegBytes));
      expect(success.fileType, equals(FileType.jpeg));
    });

    test('posprint://receipt?data=<base64 ter-percent-encode>', () async {
      final jpegBytes = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xFB]);
      final base64Payload = base64Encode(jpegBytes);

      // Bentuk yang direkomendasikan ke pengirim: nilai di-percent-encode.
      final uri = Uri(
        scheme: 'posprint',
        host: 'receipt',
        queryParameters: {'data': base64Payload},
      );

      final result = await service.handleUri(uri);

      expect(result, isA<DeepLinkSuccess>());
      expect((result as DeepLinkSuccess).bytes, equals(jpegBytes));
    });

    test('posprint://receipt?<base64> — payload mentah tanpa key', () async {
      final jpegBytes = Uint8List.fromList([
        0xFF,
        0xD8,
        0xFF,
        0x11,
        0x22,
        0x33,
      ]);
      final base64Payload = base64Encode(jpegBytes);
      final uri = Uri.parse('posprint://receipt?$base64Payload');

      final result = await service.handleUri(uri);

      expect(result, isA<DeepLinkSuccess>());
      final success = result as DeepLinkSuccess;
      expect(success.bytes, equals(jpegBytes));
      expect(success.fileType, equals(FileType.jpeg));
    });

    test('Base64 varian URL-safe tanpa padding tetap ter-decode', () async {
      // %PDF + FF FF FF → url-safe "JVBERv___w==" (memuat '_' dan padding).
      final pdfBytes = Uint8List.fromList([
        0x25,
        0x50,
        0x44,
        0x46,
        0xFF,
        0xFF,
        0xFF,
      ]);
      final urlSafe = base64Url
          .encode(pdfBytes)
          .replaceAll('=', ''); // buang padding
      // Prasyarat test: harus benar-benar memuat karakter url-safe.
      expect(urlSafe, anyOf(contains('_'), contains('-')));

      final uri = Uri.parse('posprint://receipt?data=$urlSafe');

      final result = await service.handleUri(uri);

      expect(result, isA<DeepLinkSuccess>());
      final success = result as DeepLinkSuccess;
      expect(success.bytes, equals(pdfBytes));
      expect(success.fileType, equals(FileType.pdf));
    });

    test('Host tidak diperlakukan sebagai payload', () async {
      // `posprint://receipt` tanpa query/path harus error, bukan byte sampah.
      final uri = Uri.parse('posprint://receipt');

      final result = await service.handleUri(uri);

      expect(result, isA<DeepLinkError>());
      expect(
        (result as DeepLinkError).errorType,
        equals(DeepLinkErrorType.emptyPayload),
      );
    });

    test('GIF detection - bytes starting with GIF magic bytes', () async {
      // GIF magic bytes: [0x47, 0x49, 0x46] = "GIF"
      final gifBytes = Uint8List.fromList([0x47, 0x49, 0x46, 0x38, 0x39, 0x61]);
      final base64Payload = base64Encode(gifBytes);
      final uri = Uri.parse('posprint://?data=$base64Payload');

      final result = await service.handleUri(uri);

      expect(result, isA<DeepLinkSuccess>());
      final success = result as DeepLinkSuccess;
      expect(success.bytes, equals(gifBytes));
      expect(success.fileType, equals(FileType.gif));
    });
  });
}
