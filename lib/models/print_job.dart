import 'dart:typed_data';

import 'package:uuid/uuid.dart';

// ---------------------------------------------------------------------------
// FileType
// ---------------------------------------------------------------------------

/// Tipe file yang dikenali dari magic bytes.
enum FileType { pdf, jpeg, png, gif, unknown }

extension FileTypeLabel on FileType {
  /// Label yang ditampilkan di UI.
  String get label {
    switch (this) {
      case FileType.pdf:
        return 'PDF';
      case FileType.jpeg:
        return 'JPEG';
      case FileType.png:
        return 'PNG';
      case FileType.gif:
        return 'GIF';
      case FileType.unknown:
        return 'Unknown';
    }
  }

  /// Deteksi [FileType] dari magic bytes di awal [bytes].
  ///
  /// - PDF  : `%PDF` → `[0x25, 0x50, 0x44, 0x46]` (min 4 bytes)
  /// - JPEG : `[0xFF, 0xD8, 0xFF]`                 (min 3 bytes)
  /// - PNG  : `[0x89, 0x50, 0x4E, 0x47]`           (min 4 bytes)
  /// - GIF  : `GIF`  → `[0x47, 0x49, 0x46]`        (min 3 bytes)
  /// - else : [FileType.unknown]
  static FileType detectFromBytes(Uint8List bytes) {
    // PDF: %PDF
    if (bytes.length >= 4 &&
        bytes[0] == 0x25 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x44 &&
        bytes[3] == 0x46) {
      return FileType.pdf;
    }

    // JPEG: FF D8 FF
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return FileType.jpeg;
    }

    // PNG: 89 50 4E 47
    if (bytes.length >= 4 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return FileType.png;
    }

    // GIF: GIF
    if (bytes.length >= 3 &&
        bytes[0] == 0x47 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46) {
      return FileType.gif;
    }

    return FileType.unknown;
  }
}

// ---------------------------------------------------------------------------
// PrintJobStatus
// ---------------------------------------------------------------------------

/// Status dari sebuah print job.
enum PrintJobStatus { queued, printing, success, failed }

// ---------------------------------------------------------------------------
// PrintJob
// ---------------------------------------------------------------------------

/// Merepresentasikan satu pekerjaan cetak beserta metadata-nya.
///
/// Print bytes TIDAK disimpan di sini untuk menghemat memori —
/// gunakan [bytesFilePath] untuk mengambil ulang file saat reprint.
class PrintJob {
  final String id;
  final String printerName;
  final String printerId;
  final PrintJobStatus status;
  final DateTime timestamp;
  final FileType fileType;
  final int fileSizeBytes;
  final String? errorMessage;
  final String? bytesFilePath;

  const PrintJob({
    required this.id,
    required this.printerName,
    required this.printerId,
    required this.status,
    required this.timestamp,
    required this.fileType,
    required this.fileSizeBytes,
    this.errorMessage,
    this.bytesFilePath,
  });

  /// Buat [PrintJob] baru dengan ID UUID v4 yang di-generate otomatis.
  factory PrintJob.create({
    required String printerName,
    required String printerId,
    required FileType fileType,
    required int fileSizeBytes,
    PrintJobStatus status = PrintJobStatus.queued,
    String? errorMessage,
    String? bytesFilePath,
  }) {
    return PrintJob(
      id: const Uuid().v4(),
      printerName: printerName,
      printerId: printerId,
      status: status,
      timestamp: DateTime.now(),
      fileType: fileType,
      fileSizeBytes: fileSizeBytes,
      errorMessage: errorMessage,
      bytesFilePath: bytesFilePath,
    );
  }

  // -------------------------------------------------------------------------
  // Serialization
  // -------------------------------------------------------------------------

  factory PrintJob.fromJson(Map<String, dynamic> json) {
    return PrintJob(
      id: json['id'] as String,
      printerName: json['printerName'] as String,
      printerId: json['printerId'] as String,
      status: PrintJobStatus.values.byName(json['status'] as String),
      timestamp: DateTime.parse(json['timestamp'] as String),
      fileType: FileType.values.byName(json['fileType'] as String),
      fileSizeBytes: json['fileSizeBytes'] as int,
      errorMessage: json['errorMessage'] as String?,
      bytesFilePath: json['bytesFilePath'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'printerName': printerName,
      'printerId': printerId,
      'status': status.name,
      'timestamp': timestamp.toIso8601String(),
      'fileType': fileType.name,
      'fileSizeBytes': fileSizeBytes,
      if (errorMessage != null) 'errorMessage': errorMessage,
      if (bytesFilePath != null) 'bytesFilePath': bytesFilePath,
    };
  }

  // -------------------------------------------------------------------------
  // copyWith
  // -------------------------------------------------------------------------

  PrintJob copyWith({
    String? id,
    String? printerName,
    String? printerId,
    PrintJobStatus? status,
    DateTime? timestamp,
    FileType? fileType,
    int? fileSizeBytes,
    String? errorMessage,
    String? bytesFilePath,
    bool clearErrorMessage = false,
    bool clearBytesFilePath = false,
  }) {
    return PrintJob(
      id: id ?? this.id,
      printerName: printerName ?? this.printerName,
      printerId: printerId ?? this.printerId,
      status: status ?? this.status,
      timestamp: timestamp ?? this.timestamp,
      fileType: fileType ?? this.fileType,
      fileSizeBytes: fileSizeBytes ?? this.fileSizeBytes,
      errorMessage:
          clearErrorMessage ? null : (errorMessage ?? this.errorMessage),
      bytesFilePath:
          clearBytesFilePath ? null : (bytesFilePath ?? this.bytesFilePath),
    );
  }

  // -------------------------------------------------------------------------
  // Equality / debug
  // -------------------------------------------------------------------------

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PrintJob &&
          runtimeType == other.runtimeType &&
          id == other.id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() =>
      'PrintJob(id: $id, status: $status, fileType: $fileType, '
      'fileSizeBytes: $fileSizeBytes, timestamp: $timestamp)';
}
