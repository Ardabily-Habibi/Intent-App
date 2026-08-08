import 'package:uuid/uuid.dart';

enum ConnectionType { network, bluetooth, usb }

enum PaperSize { mm58, mm80 }

extension PaperSizeExt on PaperSize {
  double get widthMm => this == PaperSize.mm58 ? 58.0 : 80.0;
  double get previewWidthPx => this == PaperSize.mm58 ? 220.0 : 302.0;
  String get label => this == PaperSize.mm58 ? '58mm' : '80mm';
}

class PrinterConfig {
  final String id;
  final String name;
  final ConnectionType connectionType;
  final String? ipAddress;
  final int? port;
  final String? macAddress;
  final String? usbVendorId;
  final String? usbProductId;
  final PaperSize paperSize;
  final bool isDefault;
  final DateTime createdAt;

  const PrinterConfig({
    required this.id,
    required this.name,
    required this.connectionType,
    this.ipAddress,
    this.port,
    this.macAddress,
    this.usbVendorId,
    this.usbProductId,
    required this.paperSize,
    required this.isDefault,
    required this.createdAt,
  });

  /// Creates a new [PrinterConfig] with a generated UUID id and [createdAt] set to now.
  factory PrinterConfig.create({
    required String name,
    required ConnectionType connectionType,
    String? ipAddress,
    int? port,
    String? macAddress,
    String? usbVendorId,
    String? usbProductId,
    PaperSize paperSize = PaperSize.mm80,
    bool isDefault = false,
  }) {
    return PrinterConfig(
      id: const Uuid().v4(),
      name: name,
      connectionType: connectionType,
      ipAddress: ipAddress,
      port: port,
      macAddress: macAddress,
      usbVendorId: usbVendorId,
      usbProductId: usbProductId,
      paperSize: paperSize,
      isDefault: isDefault,
      createdAt: DateTime.now(),
    );
  }

  factory PrinterConfig.fromJson(Map<String, dynamic> json) {
    return PrinterConfig(
      id: json['id'] as String,
      name: json['name'] as String,
      connectionType: ConnectionType.values.firstWhere(
        (e) => e.name == json['connectionType'],
      ),
      ipAddress: json['ipAddress'] as String?,
      port: json['port'] as int?,
      macAddress: json['macAddress'] as String?,
      usbVendorId: json['usbVendorId'] as String?,
      usbProductId: json['usbProductId'] as String?,
      paperSize: PaperSize.values.firstWhere(
        (e) => e.name == json['paperSize'],
      ),
      isDefault: json['isDefault'] as bool,
      createdAt: DateTime.parse(json['createdAt'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'connectionType': connectionType.name,
      'ipAddress': ipAddress,
      'port': port,
      'macAddress': macAddress,
      'usbVendorId': usbVendorId,
      'usbProductId': usbProductId,
      'paperSize': paperSize.name,
      'isDefault': isDefault,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  PrinterConfig copyWith({
    String? id,
    String? name,
    ConnectionType? connectionType,
    Object? ipAddress = _sentinel,
    Object? port = _sentinel,
    Object? macAddress = _sentinel,
    Object? usbVendorId = _sentinel,
    Object? usbProductId = _sentinel,
    PaperSize? paperSize,
    bool? isDefault,
    DateTime? createdAt,
  }) {
    return PrinterConfig(
      id: id ?? this.id,
      name: name ?? this.name,
      connectionType: connectionType ?? this.connectionType,
      ipAddress: ipAddress == _sentinel ? this.ipAddress : ipAddress as String?,
      port: port == _sentinel ? this.port : port as int?,
      macAddress: macAddress == _sentinel
          ? this.macAddress
          : macAddress as String?,
      usbVendorId: usbVendorId == _sentinel
          ? this.usbVendorId
          : usbVendorId as String?,
      usbProductId: usbProductId == _sentinel
          ? this.usbProductId
          : usbProductId as String?,
      paperSize: paperSize ?? this.paperSize,
      isDefault: isDefault ?? this.isDefault,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is PrinterConfig && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() =>
      'PrinterConfig(id: $id, name: $name, connectionType: $connectionType, '
      'ipAddress: $ipAddress, port: $port, macAddress: $macAddress, '
      'usbVendorId: $usbVendorId, usbProductId: $usbProductId, '
      'paperSize: $paperSize, isDefault: $isDefault, createdAt: $createdAt)';
}

// Sentinel value used by copyWith to distinguish "not provided" from null.
const Object _sentinel = Object();
