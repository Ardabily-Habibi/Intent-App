import 'package:flutter_test/flutter_test.dart';
import 'package:intent_app/models/printer_config.dart';

void main() {
  group('PaperSizeExt', () {
    test('mm58 has correct widthMm', () {
      expect(PaperSize.mm58.widthMm, 58.0);
    });

    test('mm80 has correct widthMm', () {
      expect(PaperSize.mm80.widthMm, 80.0);
    });

    test('mm58 has correct previewWidthPx', () {
      expect(PaperSize.mm58.previewWidthPx, 220.0);
    });

    test('mm80 has correct previewWidthPx', () {
      expect(PaperSize.mm80.previewWidthPx, 302.0);
    });

    test('mm58 label is "58mm"', () {
      expect(PaperSize.mm58.label, '58mm');
    });

    test('mm80 label is "80mm"', () {
      expect(PaperSize.mm80.label, '80mm');
    });
  });

  group('PrinterConfig.fromJson / toJson round-trip', () {
    final now = DateTime.parse('2025-01-12T14:23:10.000Z');

    final networkConfig = PrinterConfig(
      id: 'test-uuid-1234',
      name: 'Kasir Utama',
      connectionType: ConnectionType.network,
      ipAddress: '192.168.1.100',
      port: 9100,
      macAddress: null,
      paperSize: PaperSize.mm80,
      isDefault: true,
      createdAt: now,
    );

    final btConfig = PrinterConfig(
      id: 'test-uuid-5678',
      name: 'Kasir Mobile',
      connectionType: ConnectionType.bluetooth,
      ipAddress: null,
      port: null,
      macAddress: 'AA:BB:CC:DD:EE:FF',
      paperSize: PaperSize.mm58,
      isDefault: false,
      createdAt: now,
    );

    test('network config serializes to JSON correctly', () {
      final json = networkConfig.toJson();
      expect(json['id'], 'test-uuid-1234');
      expect(json['name'], 'Kasir Utama');
      expect(json['connectionType'], 'network');
      expect(json['ipAddress'], '192.168.1.100');
      expect(json['port'], 9100);
      expect(json['macAddress'], isNull);
      expect(json['paperSize'], 'mm80');
      expect(json['isDefault'], true);
      expect(json['createdAt'], '2025-01-12T14:23:10.000Z');
    });

    test('bluetooth config serializes to JSON correctly', () {
      final json = btConfig.toJson();
      expect(json['connectionType'], 'bluetooth');
      expect(json['macAddress'], 'AA:BB:CC:DD:EE:FF');
      expect(json['ipAddress'], isNull);
      expect(json['port'], isNull);
      expect(json['paperSize'], 'mm58');
      expect(json['isDefault'], false);
    });

    test('fromJson produces identical network config', () {
      final restored = PrinterConfig.fromJson(networkConfig.toJson());
      expect(restored.id, networkConfig.id);
      expect(restored.name, networkConfig.name);
      expect(restored.connectionType, networkConfig.connectionType);
      expect(restored.ipAddress, networkConfig.ipAddress);
      expect(restored.port, networkConfig.port);
      expect(restored.macAddress, networkConfig.macAddress);
      expect(restored.paperSize, networkConfig.paperSize);
      expect(restored.isDefault, networkConfig.isDefault);
      expect(restored.createdAt.toIso8601String(),
          networkConfig.createdAt.toIso8601String());
    });

    test('fromJson produces identical bluetooth config', () {
      final restored = PrinterConfig.fromJson(btConfig.toJson());
      expect(restored.id, btConfig.id);
      expect(restored.connectionType, btConfig.connectionType);
      expect(restored.macAddress, btConfig.macAddress);
    });

    test('createdAt is stored as ISO-8601 string', () {
      final json = networkConfig.toJson();
      // Must be parseable back to the same DateTime
      final parsed = DateTime.parse(json['createdAt'] as String);
      expect(parsed.toIso8601String(), now.toIso8601String());
    });
  });

  group('PrinterConfig.copyWith', () {
    final base = PrinterConfig(
      id: 'abc',
      name: 'Original',
      connectionType: ConnectionType.network,
      ipAddress: '10.0.0.1',
      port: 9100,
      macAddress: null,
      paperSize: PaperSize.mm80,
      isDefault: false,
      createdAt: DateTime(2025, 1, 1),
    );

    test('returns new instance with updated name', () {
      final updated = base.copyWith(name: 'Updated');
      expect(updated.name, 'Updated');
      expect(updated.id, base.id); // unchanged
    });

    test('can explicitly set nullable field to null', () {
      final updated = base.copyWith(ipAddress: null);
      expect(updated.ipAddress, isNull);
    });

    test('can change isDefault', () {
      final updated = base.copyWith(isDefault: true);
      expect(updated.isDefault, true);
    });

    test('can change connectionType', () {
      final updated = base.copyWith(
        connectionType: ConnectionType.bluetooth,
        macAddress: 'AA:BB:CC:DD:EE:FF',
        ipAddress: null,
        port: null,
      );
      expect(updated.connectionType, ConnectionType.bluetooth);
      expect(updated.macAddress, 'AA:BB:CC:DD:EE:FF');
      expect(updated.ipAddress, isNull);
    });

    test('unchanged fields are preserved when not specified', () {
      final updated = base.copyWith(name: 'New Name');
      expect(updated.port, base.port);
      expect(updated.paperSize, base.paperSize);
      expect(updated.createdAt, base.createdAt);
    });
  });

  group('PrinterConfig.create', () {
    test('generates a non-empty UUID id', () {
      final config = PrinterConfig.create(
        name: 'Test',
        connectionType: ConnectionType.network,
        ipAddress: '192.168.1.1',
        port: 9100,
        paperSize: PaperSize.mm58,
      );
      expect(config.id, isNotEmpty);
    });

    test('defaults isDefault to false', () {
      final config = PrinterConfig.create(
        name: 'Test',
        connectionType: ConnectionType.bluetooth,
        macAddress: 'AA:BB:CC:DD:EE:FF',
        paperSize: PaperSize.mm58,
      );
      expect(config.isDefault, false);
    });

    test('two configs have different ids', () {
      final a = PrinterConfig.create(
        name: 'A',
        connectionType: ConnectionType.network,
        paperSize: PaperSize.mm80,
      );
      final b = PrinterConfig.create(
        name: 'B',
        connectionType: ConnectionType.network,
        paperSize: PaperSize.mm80,
      );
      expect(a.id, isNot(equals(b.id)));
    });
  });

  group('PrinterConfig equality', () {
    test('two configs with same id are equal', () {
      final a = PrinterConfig(
        id: 'same-id',
        name: 'A',
        connectionType: ConnectionType.network,
        paperSize: PaperSize.mm80,
        isDefault: false,
        createdAt: DateTime(2025),
      );
      final b = PrinterConfig(
        id: 'same-id',
        name: 'B', // different name, same id
        connectionType: ConnectionType.bluetooth,
        paperSize: PaperSize.mm58,
        isDefault: true,
        createdAt: DateTime(2024),
      );
      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
    });

    test('two configs with different ids are not equal', () {
      final a = PrinterConfig(
        id: 'id-1',
        name: 'A',
        connectionType: ConnectionType.network,
        paperSize: PaperSize.mm80,
        isDefault: false,
        createdAt: DateTime(2025),
      );
      final b = PrinterConfig(
        id: 'id-2',
        name: 'A',
        connectionType: ConnectionType.network,
        paperSize: PaperSize.mm80,
        isDefault: false,
        createdAt: DateTime(2025),
      );
      expect(a, isNot(equals(b)));
    });
  });
}
