import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:intent_app/core/errors/app_exceptions.dart';
import 'package:intent_app/services/bluetooth_transport.dart';
import 'package:intent_app/services/print_service.dart';
import 'package:intent_app/services/usb_transport.dart';
import 'package:intent_app/models/print_job.dart';
import 'package:intent_app/models/printer_config.dart';

/// Test double untuk [BluetoothTransport] — merekam pemanggilan dan
/// dapat dikonfigurasi untuk melempar error.
class FakeBluetoothTransport implements BluetoothTransport {
  FakeBluetoothTransport({this.sendError, this.probeError});

  final Object? sendError;
  final Object? probeError;

  int sendCallCount = 0;
  int probeCallCount = 0;
  Uint8List? sentBytes;
  String? lastMacAddress;
  Duration? lastTimeout;

  @override
  Future<void> send({
    required String macAddress,
    required Uint8List bytes,
    required Duration timeout,
  }) async {
    sendCallCount++;
    lastMacAddress = macAddress;
    lastTimeout = timeout;
    if (sendError != null) throw sendError!;
    sentBytes = bytes;
  }

  @override
  Future<void> probe({
    required String macAddress,
    required Duration timeout,
  }) async {
    probeCallCount++;
    lastMacAddress = macAddress;
    lastTimeout = timeout;
    if (probeError != null) throw probeError!;
  }
}

/// Test double untuk [UsbTransport] — merekam pemanggilan dan
/// dapat dikonfigurasi untuk melempar error.
class FakeUsbTransport implements UsbTransport {
  FakeUsbTransport({this.sendError, this.probeError});

  final Object? sendError;
  final Object? probeError;

  int sendCallCount = 0;
  int probeCallCount = 0;
  Uint8List? sentBytes;
  String? lastVendorId;
  String? lastProductId;
  Duration? lastTimeout;

  @override
  Future<void> send({
    required String vendorId,
    required String productId,
    required Uint8List bytes,
    required Duration timeout,
  }) async {
    sendCallCount++;
    lastVendorId = vendorId;
    lastProductId = productId;
    lastTimeout = timeout;
    if (sendError != null) throw sendError!;
    sentBytes = bytes;
  }

  @override
  Future<void> probe({
    required String vendorId,
    required String productId,
    required Duration timeout,
  }) async {
    probeCallCount++;
    lastVendorId = vendorId;
    lastProductId = productId;
    lastTimeout = timeout;
    if (probeError != null) throw probeError!;
  }
}

void main() {
  group('PrintServiceImpl', () {
    late PrintServiceImpl printService;

    setUp(() {
      printService = PrintServiceImpl(
        bytesStorageDir: Directory.systemTemp.path,
      );
    });

    // Helper to create a network printer config
    PrinterConfig makeNetworkPrinter(String ip, int port) =>
        PrinterConfig.create(
          name: 'Test Printer',
          connectionType: ConnectionType.network,
          ipAddress: ip,
          port: port,
          paperSize: PaperSize.mm80,
        );

    test('successful TCP send', () async {
      // Start a real ServerSocket on localhost with OS-assigned port
      final server = await ServerSocket.bind('127.0.0.1', 0);
      final serverPort = server.port;

      // Track received bytes
      final receivedBytes = <int>[];
      server.listen((Socket client) {
        client.listen((data) {
          receivedBytes.addAll(data);
        });
      });

      // Create test data
      final testBytes = Uint8List.fromList([
        0x1B,
        0x40,
        0x48,
        0x65,
        0x6C,
        0x6C,
        0x6F,
      ]); // ESC @ Hello
      final printer = makeNetworkPrinter('127.0.0.1', serverPort);

      // Call sendBytes
      final result = await printService.sendBytes(
        bytes: testBytes,
        printer: printer,
        timeoutSec: 5,
        fileType: FileType.unknown,
      );

      // Verify result is success
      expect(result, isA<PrintSuccess>());
      expect(result.job.status, PrintJobStatus.success);
      expect(result.job.printerName, 'Test Printer');
      expect(result.job.fileType, FileType.unknown);
      expect(result.job.fileSizeBytes, testBytes.length);

      // Give server time to receive all bytes
      await Future.delayed(const Duration(milliseconds: 100));

      // Verify all bytes were received by the server
      expect(receivedBytes, equals(testBytes));

      // Cleanup
      await server.close();
    });

    test('connection refused - retry logic', () async {
      // Bind a port then immediately close it to ensure nothing is listening
      final tempServer = await ServerSocket.bind('127.0.0.1', 0);
      final closedPort = tempServer.port;
      await tempServer.close();

      final testBytes = Uint8List.fromList([0x1B, 0x40]);
      final printer = makeNetworkPrinter('127.0.0.1', closedPort);

      // Use shorter timeout to speed up test (1 sec instead of default 5)
      // With 3 retries and 2s interval: ~6+ seconds total
      final stopwatch = Stopwatch()..start();

      final result = await printService.sendBytes(
        bytes: testBytes,
        printer: printer,
        timeoutSec: 1,
        fileType: FileType.unknown,
      );

      stopwatch.stop();

      // Verify result is failure after retries
      expect(result, isA<PrintFailure>());
      expect(result.job.status, PrintJobStatus.failed);
      expect((result as PrintFailure).errorMessage, isNotEmpty);

      // Verify retry logic took significant time (at least 2 retry intervals = 4 seconds)
      // Allow some buffer for execution overhead
      expect(stopwatch.elapsed.inSeconds, greaterThanOrEqualTo(3));

      print(
        'Connection refused test took ${stopwatch.elapsed.inSeconds}s (expected ~4-6s for 3 retries with 2s interval)',
      );
    });

    test('testConnection success', () async {
      // Start a ServerSocket
      final server = await ServerSocket.bind('127.0.0.1', 0);
      final serverPort = server.port;

      // Accept connections (but don't need to do anything with them)
      server.listen((Socket client) {
        client.destroy();
      });

      final printer = makeNetworkPrinter('127.0.0.1', serverPort);

      // Test connection
      final result = await printService.testConnection(printer, timeoutSec: 5);

      // Verify success
      expect(result.success, isTrue);
      expect(result.message, contains('Terhubung'));
      expect(result.latency, isNotNull);
      // Latency can be 0ms on localhost (measured by Stopwatch precision), so just check non-negative
      expect(result.latency!.inMilliseconds, greaterThanOrEqualTo(0));

      print('Connection test latency: ${result.latency!.inMilliseconds}ms');

      // Cleanup
      await server.close();
    });

    test('testConnection failure', () async {
      // Use a port with nothing listening
      final tempServer = await ServerSocket.bind('127.0.0.1', 0);
      final closedPort = tempServer.port;
      await tempServer.close();

      final printer = makeNetworkPrinter('127.0.0.1', closedPort);

      // Test connection
      final result = await printService.testConnection(printer, timeoutSec: 1);

      // Verify failure
      expect(result.success, isFalse);
      expect(result.message, isNotEmpty);
      expect(result.latency, isNull);
    });

    // Helper to create a bluetooth printer config
    PrinterConfig makeBluetoothPrinter({String? mac = '00:11:22:33:44:55'}) =>
        PrinterConfig.create(
          name: 'Bluetooth Printer',
          connectionType: ConnectionType.bluetooth,
          macAddress: mac,
          paperSize: PaperSize.mm80,
        );

    test('Bluetooth send delegates bytes to transport', () async {
      final transport = FakeBluetoothTransport();
      final service = PrintServiceImpl(
        bytesStorageDir: Directory.systemTemp.path,
        bluetoothTransport: transport,
      );

      final testBytes = Uint8List.fromList([0x1B, 0x40, 0x41, 0x42]);

      final result = await service.sendBytes(
        bytes: testBytes,
        printer: makeBluetoothPrinter(),
        timeoutSec: 7,
        fileType: FileType.pdf,
      );

      expect(result, isA<PrintSuccess>());
      expect(result.job.status, PrintJobStatus.success);

      // Bytes must reach the transport unmodified
      expect(transport.sentBytes, equals(testBytes));
      expect(transport.lastMacAddress, '00:11:22:33:44:55');
      expect(transport.lastTimeout, const Duration(seconds: 7));
      expect(transport.sendCallCount, 1);
    });

    test('Bluetooth send retries on transport failure', () async {
      final transport = FakeBluetoothTransport(
        sendError: const PrintException('Bluetooth tidak aktif'),
      );
      final service = PrintServiceImpl(
        bytesStorageDir: Directory.systemTemp.path,
        bluetoothTransport: transport,
      );

      final result = await service.sendBytes(
        bytes: Uint8List.fromList([0x1B, 0x40]),
        printer: makeBluetoothPrinter(),
        timeoutSec: 1,
        fileType: FileType.unknown,
      );

      expect(result, isA<PrintFailure>());
      expect((result as PrintFailure).errorMessage, 'Bluetooth tidak aktif');
      // Requirement 4.5: 3 attempts before marking as failed
      expect(transport.sendCallCount, 3);
    });

    test('Bluetooth send fails fast when MAC address is missing', () async {
      final transport = FakeBluetoothTransport();
      final service = PrintServiceImpl(
        bytesStorageDir: Directory.systemTemp.path,
        bluetoothTransport: transport,
      );

      final result = await service.sendBytes(
        bytes: Uint8List.fromList([0x1B, 0x40]),
        printer: makeBluetoothPrinter(mac: null),
        timeoutSec: 5,
        fileType: FileType.unknown,
      );

      expect(result, isA<PrintFailure>());
      expect(
        (result as PrintFailure).errorMessage,
        contains('MAC address printer belum diatur'),
      );
      // No retry, no transport call
      expect(transport.sendCallCount, 0);
    });

    test('Bluetooth testConnection reports success via transport', () async {
      final transport = FakeBluetoothTransport();
      final service = PrintServiceImpl(
        bytesStorageDir: Directory.systemTemp.path,
        bluetoothTransport: transport,
      );

      final result = await service.testConnection(
        makeBluetoothPrinter(),
        timeoutSec: 5,
      );

      expect(result.success, isTrue);
      expect(result.message, contains('Terhubung'));
      expect(result.latency, isNotNull);
      expect(transport.probeCallCount, 1);
    });

    test('Bluetooth testConnection surfaces transport error', () async {
      final transport = FakeBluetoothTransport(
        probeError: const PrintException('Bluetooth tidak didukung'),
      );
      final service = PrintServiceImpl(
        bytesStorageDir: Directory.systemTemp.path,
        bluetoothTransport: transport,
      );

      final result = await service.testConnection(
        makeBluetoothPrinter(),
        timeoutSec: 5,
      );

      expect(result.success, isFalse);
      expect(result.message, 'Bluetooth tidak didukung');
      expect(result.latency, isNull);
    });

    // Helper to create a USB printer config
    PrinterConfig makeUsbPrinter({
      String? vendorId = '1234',
      String? productId = '5678',
    }) => PrinterConfig.create(
      name: 'USB Printer',
      connectionType: ConnectionType.usb,
      usbVendorId: vendorId,
      usbProductId: productId,
      paperSize: PaperSize.mm80,
    );

    test('USB send delegates bytes to transport', () async {
      final transport = FakeUsbTransport();
      final service = PrintServiceImpl(
        bytesStorageDir: Directory.systemTemp.path,
        usbTransport: transport,
      );

      final testBytes = Uint8List.fromList([0x1B, 0x40, 0x41, 0x42]);

      final result = await service.sendBytes(
        bytes: testBytes,
        printer: makeUsbPrinter(),
        timeoutSec: 7,
        fileType: FileType.pdf,
      );

      expect(result, isA<PrintSuccess>());
      expect(result.job.status, PrintJobStatus.success);

      expect(transport.sentBytes, equals(testBytes));
      expect(transport.lastVendorId, '1234');
      expect(transport.lastProductId, '5678');
      expect(transport.lastTimeout, const Duration(seconds: 7));
      expect(transport.sendCallCount, 1);
    });

    test('USB send retries on transport failure', () async {
      final transport = FakeUsbTransport(
        sendError: const PrintException('USB tidak terhubung'),
      );
      final service = PrintServiceImpl(
        bytesStorageDir: Directory.systemTemp.path,
        usbTransport: transport,
      );

      final result = await service.sendBytes(
        bytes: Uint8List.fromList([0x1B, 0x40]),
        printer: makeUsbPrinter(),
        timeoutSec: 1,
        fileType: FileType.unknown,
      );

      expect(result, isA<PrintFailure>());
      expect((result as PrintFailure).errorMessage, 'USB tidak terhubung');
      // Requirement 4.5: 3 attempts before marking as failed
      expect(transport.sendCallCount, 3);
    });

    test('USB send fails fast when vendorId/productId is missing', () async {
      final transport = FakeUsbTransport();
      final service = PrintServiceImpl(
        bytesStorageDir: Directory.systemTemp.path,
        usbTransport: transport,
      );

      final result = await service.sendBytes(
        bytes: Uint8List.fromList([0x1B, 0x40]),
        printer: makeUsbPrinter(vendorId: null),
        timeoutSec: 5,
        fileType: FileType.unknown,
      );

      expect(result, isA<PrintFailure>());
      expect(
        (result as PrintFailure).errorMessage,
        contains('Vendor ID printer USB belum diatur'),
      );
      expect(transport.sendCallCount, 0);
    });

    test('USB testConnection reports success via transport', () async {
      final transport = FakeUsbTransport();
      final service = PrintServiceImpl(
        bytesStorageDir: Directory.systemTemp.path,
        usbTransport: transport,
      );

      final result = await service.testConnection(
        makeUsbPrinter(),
        timeoutSec: 5,
      );

      expect(result.success, isTrue);
      expect(result.message, contains('Terhubung'));
      expect(result.latency, isNotNull);
      expect(transport.probeCallCount, 1);
    });

    test('USB testConnection surfaces transport error', () async {
      final transport = FakeUsbTransport(
        probeError: const PrintException('USB: gagal terhubung ke printer'),
      );
      final service = PrintServiceImpl(
        bytesStorageDir: Directory.systemTemp.path,
        usbTransport: transport,
      );

      final result = await service.testConnection(
        makeUsbPrinter(),
        timeoutSec: 5,
      );

      expect(result.success, isFalse);
      expect(result.message, 'USB: gagal terhubung ke printer');
      expect(result.latency, isNull);
    });

    test('onJobComplete callback is called with final job', () async {
      // Start a real ServerSocket
      final server = await ServerSocket.bind('127.0.0.1', 0);
      final serverPort = server.port;

      server.listen((Socket client) {
        client.listen((_) {});
      });

      final testBytes = Uint8List.fromList([0x1B, 0x40]);
      final printer = makeNetworkPrinter('127.0.0.1', serverPort);

      // Track callback invocation
      PrintJob? callbackJob;

      final result = await printService.sendBytes(
        bytes: testBytes,
        printer: printer,
        timeoutSec: 5,
        fileType: FileType.pdf,
        onJobComplete: (job) async {
          callbackJob = job;
        },
      );

      // Verify callback was called
      expect(callbackJob, isNotNull);
      expect(callbackJob!.status, PrintJobStatus.success);
      expect(callbackJob!.id, equals(result.job.id));
      expect(callbackJob!.fileType, FileType.pdf);
      expect(callbackJob!.printerName, 'Test Printer');

      // Cleanup
      await server.close();
    });

    test('onJobComplete callback is called on failure', () async {
      // Use a closed port to trigger failure
      final tempServer = await ServerSocket.bind('127.0.0.1', 0);
      final closedPort = tempServer.port;
      await tempServer.close();

      final testBytes = Uint8List.fromList([0x1B, 0x40]);
      final printer = makeNetworkPrinter('127.0.0.1', closedPort);

      // Track callback invocation
      PrintJob? callbackJob;

      final result = await printService.sendBytes(
        bytes: testBytes,
        printer: printer,
        timeoutSec: 1,
        fileType: FileType.jpeg,
        onJobComplete: (job) async {
          callbackJob = job;
        },
      );

      // Verify callback was called with failed job
      expect(callbackJob, isNotNull);
      expect(callbackJob!.status, PrintJobStatus.failed);
      expect(callbackJob!.id, equals(result.job.id));
      expect(callbackJob!.errorMessage, isNotEmpty);
    });
  });
}
