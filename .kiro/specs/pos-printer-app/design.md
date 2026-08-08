# Design Document — POS Printer App

## Overview

POS Printer App adalah Flutter Android application yang berfungsi sebagai printer client untuk sistem Odoo POS. Aplikasi menerima binary file (PDF/gambar) yang di-encode Base64 melalui deep link `posprint://`, menampilkan print preview, lalu mengirim raw bytes langsung ke thermal printer melalui Network (TCP/IP) atau Bluetooth Classic.

**Tidak ada JSON parsing, template engine, atau ESC/POS generation** — Print_Bytes dikirim langsung ke printer apa adanya.

**Tech Stack:**
- Flutter (Dart SDK ^3.11.5), target Android
- State management: flutter_riverpod
- Storage: SharedPreferences (settings & printer config), path_provider (print history)
- Koneksi: TCP socket (`dart:io`) + flutter_blue_plus (Bluetooth Classic)
- Deep link: app_links (sudah ada)
- Preview: `Image.memory` untuk JPEG/PNG, webview_flutter untuk PDF

---

## Architecture

Arsitektur 3-layer yang disederhanakan karena tidak ada template/ESC-POS layer:

```
┌─────────────────────────────────────────────────────────────┐
│                        UI Layer                             │
│  (Screens, Widgets, Riverpod Providers)                     │
├─────────────────────────────────────────────────────────────┤
│                      Service Layer                          │
│  (DeepLinkService, PrintService, StorageService)            │
├─────────────────────────────────────────────────────────────┤
│                       Data Layer                            │
│  (Models, Repositories, SharedPreferences, File System)     │
└─────────────────────────────────────────────────────────────┘
```

### Component Diagram

```mermaid
graph TD
    subgraph UI["UI Layer"]
        Home[HomeScreen]
        Preview[PrintPreviewScreen]
        PrinterList[PrinterListScreen]
        PrinterForm[PrinterFormScreen]
        History[PrintHistoryScreen]
        Settings[SettingsScreen]
    end

    subgraph Services["Service Layer"]
        DLS[DeepLinkService]
        PS[PrintService]
        SS[StorageService]
    end

    subgraph Data["Data Layer"]
        PrinterRepo[PrinterConfigRepository]
        HistoryRepo[PrintHistoryRepository]
        SettingsRepo[SettingsRepository]
    end

    subgraph External["External"]
        Network[TCP Socket dart:io]
        BT[Bluetooth Classic flutter_blue_plus]
        SP[SharedPreferences]
        FS[File System path_provider]
    end

    DLS -->|Print_Bytes + File_Type| Preview
    DLS -->|Auto Print| PS
    Preview --> PS
    PS --> PrinterRepo
    PS --> HistoryRepo
    PS --> Network
    PS --> BT
    SS --> SP
    SS --> FS
    PrinterRepo --> SS
    HistoryRepo --> SS
    SettingsRepo --> SS
```

---

## Navigation Structure

`BottomNavigationBar` dengan 4 tab (Layout Config dihapus karena tidak relevan):

```
┌──────────────────────────────────────────┐
│          POS Printer App                 │
│  ┌──────────────────────────────────┐    │
│  │          Screen Content          │    │
│  └──────────────────────────────────┘    │
│  ┌──────┬──────────┬──────────┬──────┐  │
│  │ Home │ Printers │ History  │ Set. │  │
│  │  🏠  │   🖨️    │   📋     │  ⚙️  │  │
│  └──────┴──────────┴──────────┴──────┘  │
└──────────────────────────────────────────┘
```

**Screen Map:**

```mermaid
graph TD
    App[App Start] --> |deep link| Preview[PrintPreviewScreen]
    App --> |manual launch| Home[HomeScreen]
    Home -->|bottom nav| Printers[PrinterListScreen]
    Home -->|bottom nav| History[PrintHistoryScreen]
    Home -->|bottom nav| Settings[SettingsScreen]
    Printers --> PrinterForm[PrinterFormScreen - Add/Edit]
    Preview -->|pilih printer| PrinterSheet[PrinterSelectionBottomSheet]
    History -->|tap failed job| ReprintDialog[Reprint Confirm Dialog]
```

---

## Deep Link Flow

```mermaid
sequenceDiagram
    participant Odoo as Odoo POS
    participant OS as Android OS
    participant App as POS Printer App
    participant DLS as DeepLinkService
    participant PS as PrintService

    Odoo->>OS: posprint://?data=<base64_binary>
    OS->>App: onNewIntent / onCreate
    App->>DLS: handleUri(uri)
    DLS->>DLS: extractBase64(uri) — cek query param 'data' atau raw path
    DLS->>DLS: base64Decode(base64String) → Uint8List bytes
    DLS->>DLS: detectFileType(bytes) — magic bytes check

    alt Decode berhasil
        alt Auto Print Mode ON
            DLS->>PS: sendBytes(bytes, defaultPrinter)
            PS-->>App: PrintResult (success/failed) → navigate Home
        else Auto Print Mode OFF
            DLS->>App: navigate PrintPreviewScreen(bytes, fileType)
        end
    else Base64 decode gagal
        DLS-->>App: showErrorSnackbar("Payload tidak valid: bukan Base64 valid")
    end
```

---

## Data Flow

```mermaid
flowchart LR
    subgraph Input
        URI["posprint://?data=BASE64"]
    end

    subgraph Decode
        B64["base64Decode() → Uint8List bytes"]
        FT["detectFileType(bytes) → FileType"]
    end

    subgraph Preview
        IMG["Image.memory(bytes) — JPEG/PNG"]
        PDF["WebView PDF — PDF"]
        UNK["Info text — Unknown"]
    end

    subgraph Send
        PC["PrinterConfig (IP:port / MAC)"]
        TCP["Socket.connect → write bytes → close"]
        BLE["BluetoothDevice.write bytes"]
    end

    subgraph Persist
        PJ["PrintJob (status, fileType, size, printerId, timestamp)"]
        HR["PrintHistoryRepository.insert(job)"]
    end

    URI --> B64 --> FT
    FT -->|JPEG/PNG| IMG
    FT -->|PDF| PDF
    FT -->|unknown| UNK
    B64 --> TCP
    B64 --> BLE
    PC --> TCP
    PC --> BLE
    TCP --> PJ --> HR
    BLE --> PJ
```

---

## Service Interfaces

### DeepLinkService

```dart
/// Menangani penerimaan dan decoding deep link posprint://
abstract class DeepLinkService {
  /// Stream yang emit DeepLinkResult setiap kali URI diterima
  Stream<DeepLinkResult> get linkStream;

  /// Handle URI secara manual (initial link saat cold start)
  Future<DeepLinkResult> handleUri(Uri uri);

  void dispose();
}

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
  const DeepLinkError(this.message, this.errorType);
}

enum DeepLinkErrorType { invalidBase64, emptyPayload, unknown }

enum FileType { pdf, jpeg, png, gif, unknown }
```

### PrintService

```dart
/// Mengirim raw bytes ke printer
abstract class PrintService {
  Future<PrintResult> sendBytes({
    required Uint8List bytes,
    required PrinterConfig printer,
    required int timeoutSec,
  });

  Future<ConnectionTestResult> testConnection(
    PrinterConfig printer, {
    required int timeoutSec,
  });
}

sealed class PrintResult {
  final PrintJob job;
  const PrintResult(this.job);
}
class PrintSuccess extends PrintResult {
  const PrintSuccess(super.job);
}
class PrintFailure extends PrintResult {
  final String errorMessage;
  const PrintFailure(super.job, this.errorMessage);
}

class ConnectionTestResult {
  final bool success;
  final String message;    // "Terhubung (120ms)" atau pesan error
  final Duration? latency;
  const ConnectionTestResult({required this.success, required this.message, this.latency});
}
```

### StorageService

```dart
/// Wrapper tipis untuk SharedPreferences + file system
abstract class StorageService {
  Future<void> saveString(String key, String value);
  Future<String?> loadString(String key);
  Future<void> saveJsonList(String key, List<Map<String, dynamic>> items);
  Future<List<Map<String, dynamic>>> loadJsonList(String key);
  Future<void> remove(String key);
}
```

---

## Data Models

### PrinterConfig

```dart
class PrinterConfig {
  final String id;               // UUID v4
  final String name;             // nama tampilan, e.g. "Kasir Utama"
  final ConnectionType connectionType;
  // Network fields
  final String? ipAddress;       // IPv4 atau hostname
  final int? port;               // default 9100
  // Bluetooth fields
  final String? macAddress;      // format AA:BB:CC:DD:EE:FF
  // Common
  final PaperSize paperSize;
  final bool isDefault;
  final DateTime createdAt;
}

enum ConnectionType { network, bluetooth }

enum PaperSize { mm58, mm80 }

extension PaperSizeExt on PaperSize {
  double get widthMm => this == PaperSize.mm58 ? 58.0 : 80.0;
  double get previewWidthPx => this == PaperSize.mm58 ? 220.0 : 302.0;
  String get label => this == PaperSize.mm58 ? '58mm' : '80mm';
}
```

### PrintJob

```dart
class PrintJob {
  final String id;               // UUID v4
  final String printerName;      // snapshot nama printer saat job dibuat
  final String printerId;        // PrinterConfig.id
  final PrintJobStatus status;
  final DateTime timestamp;
  final FileType fileType;       // PDF, JPEG, PNG, unknown
  final int fileSizeBytes;       // ukuran Print_Bytes
  final String? errorMessage;    // diisi jika status == failed
  // Print_Bytes TIDAK disimpan di model untuk hemat storage
  // Reprint menggunakan file yang disimpan terpisah di file system
  final String? bytesFilePath;   // path ke file bytes tersimpan (untuk reprint)
}

enum PrintJobStatus { queued, printing, success, failed }
```

### AppSettings

```dart
class AppSettings {
  final bool autoPrintMode;
  final int connectionTimeoutSec; // 3–30, default 5

  static const AppSettings defaults = AppSettings(
    autoPrintMode: false,
    connectionTimeoutSec: 5,
  );
}
```

---

## Screen Designs

### 1. HomeScreen

```
┌─────────────────────────────────┐
│  POS Printer App                │
├─────────────────────────────────┤
│  Printer Default                │
│  ┌─────────────────────────┐   │
│  │ 🖨️  Kasir Utama         │   │
│  │ 🌐 192.168.1.100:9100  │   │
│  │ Paper: 80mm         ●  │   │  ← dot: hijau=reachable, merah=not
│  └─────────────────────────┘   │
│                                 │
│  Print Job Terakhir             │
│  ┌─────────────────────────┐   │
│  │ ✓ PDF  •  45.2 KB      │   │
│  │   12 Jan 2025 14:23:10  │   │
│  └─────────────────────────┘   │
│  [Lihat Semua Riwayat →]       │
└─────────────────────────────────┘
```

### 2. PrintPreviewScreen

Muncul otomatis setiap deep link diterima.

```
┌─────────────────────────────────┐
│  ← Preview                      │
├─────────────────────────────────┤
│  Printer: [Kasir Utama ▼]      │ ← dropdown, auto-select default
│  PDF • 45.2 KB                  │ ← file info
├─────────────────────────────────┤
│                                 │
│  ┌─────────────────────────┐   │
│  │                         │   │
│  │   [Preview PDF/Image]   │   │  ← Image.memory atau WebView PDF
│  │                         │   │
│  └─────────────────────────┘   │
│                                 │
├─────────────────────────────────┤
│  [        CETAK 🖨️        ]    │
└─────────────────────────────────┘
```

State:
- Loading: CircularProgressIndicator saat decode
- No printer: banner warning + tombol ke Printers
- Printing: LinearProgressIndicator + "Mengirim ke printer..."
- Success: SnackBar hijau "Berhasil dicetak"
- Failed: SnackBar merah + tombol "Coba Lagi"

### 3. PrinterListScreen

```
┌─────────────────────────────────┐
│  Printers                  [+]  │
├─────────────────────────────────┤
│  ┌─────────────────────────┐   │
│  │ ⭐ Kasir Utama (Default)│   │
│  │ 🌐 192.168.1.100:9100  │   │
│  │ 80mm     [Test ●] [⋮]  │   │
│  └─────────────────────────┘   │
│  ┌─────────────────────────┐   │
│  │    Kasir Mobile         │   │
│  │ 🔵 AA:BB:CC:DD:EE:FF   │   │
│  │ 58mm     [Test ●] [⋮]  │   │
│  └─────────────────────────┘   │
└─────────────────────────────────┘
```

- Swipe-to-delete dengan konfirmasi
- Tap card = buka PrinterFormScreen (edit mode)
- `[⋮]` menu: Edit / Set Default / Delete
- `[Test ●]` : dot berubah hijau/merah setelah test

### 4. PrinterFormScreen

```
┌─────────────────────────────────┐
│  ← Tambah Printer               │
├─────────────────────────────────┤
│  Nama Printer *                 │
│  [Kasir Utama_______________]   │
│                                 │
│  Tipe Koneksi                   │
│  [● Network] [  Bluetooth  ]    │
│                                 │
│  ── Network ──────────────────  │
│  Alamat IP *                    │
│  [192.168.1.100_____________]   │
│  Port *  (default: 9100)        │
│  [9100_]                        │
│                                 │
│  Ukuran Kertas                  │
│  [  58mm  ] [● 80mm  ]         │
│                                 │
│  ┌─────────────────────────┐   │
│  │ [Test Koneksi]          │   │
│  │ ✓ Terhubung (85ms)      │   │
│  └─────────────────────────┘   │
│                                 │
│  [          Simpan          ]   │
└─────────────────────────────────┘
```

Bluetooth mode: ganti IP+Port dengan MAC address field.

### 5. PrintHistoryScreen

```
┌─────────────────────────────────┐
│  Riwayat Print      [🗑️ Clear] │
├─────────────────────────────────┤
│  Filter: [All ▼]               │
├─────────────────────────────────┤
│  ┌─────────────────────────┐   │
│  │ ✓ PDF  •  45.2 KB       │   │
│  │   Kasir Utama           │   │
│  │   12 Jan 2025 14:23     │   │
│  └─────────────────────────┘   │
│  ┌─────────────────────────┐   │
│  │ ✗ JPEG  •  12.1 KB      │   │
│  │   Kasir 2               │   │
│  │   12 Jan 2025 14:10     │   │
│  │   [Cetak Ulang]         │   │  ← hanya muncul pada failed
│  └─────────────────────────┘   │
└─────────────────────────────────┘
```

### 6. SettingsScreen

```
┌─────────────────────────────────┐
│  Settings                       │
├─────────────────────────────────┤
│  Perilaku Cetak                 │
│  Auto Print Mode  [Toggle OFF]  │
│  (Cetak langsung tanpa preview) │
│                                 │
│  Koneksi                        │
│  Timeout (detik)                │
│  [5___]  (3–30)                 │
│                                 │
│  [     Simpan Pengaturan     ]  │
│                                 │
│  ────────────────────────────   │
│  Versi: 1.0.0+1                 │
└─────────────────────────────────┘
```

---

## File/Folder Structure

```
lib/
├── main.dart                       # ProviderScope + runApp
├── app.dart                        # MaterialApp + BottomNav shell + deep link wiring
│
├── core/
│   ├── constants/
│   │   └── app_constants.dart      # timeout defaults, max history, retry config
│   ├── errors/
│   │   └── app_exceptions.dart     # DeepLinkException, PrintException, StorageException
│   └── utils/
│       └── validators.dart         # validatePort, validateTimeout, validateIpAddress, validateMacAddress
│
├── models/
│   ├── printer_config.dart         # PrinterConfig, ConnectionType, PaperSize
│   ├── print_job.dart              # PrintJob, PrintJobStatus, FileType
│   └── app_settings.dart           # AppSettings
│
├── services/
│   ├── deep_link_service.dart      # DeepLinkService interface + impl (app_links)
│   ├── print_service.dart          # PrintService interface + impl (TCP + BT)
│   └── storage_service.dart        # StorageService interface + impl (SharedPreferences + file)
│
├── repositories/
│   ├── printer_config_repository.dart
│   ├── print_history_repository.dart
│   └── settings_repository.dart
│
├── features/
│   ├── home/
│   │   ├── home_screen.dart
│   │   └── home_provider.dart
│   ├── preview/
│   │   ├── print_preview_screen.dart
│   │   └── print_preview_provider.dart
│   ├── printers/
│   │   ├── printer_list_screen.dart
│   │   ├── printer_form_screen.dart
│   │   └── printer_provider.dart
│   ├── history/
│   │   ├── print_history_screen.dart
│   │   └── history_provider.dart
│   └── settings/
│       ├── settings_screen.dart
│       └── settings_provider.dart
│
└── shared/
    └── widgets/
        ├── status_badge.dart           # badge count overlay pada nav icon
        └── connection_status_dot.dart  # dot hijau/merah koneksi printer
```

---

## Package Recommendations

| Package | Versi | Alasan |
|---------|-------|--------|
| `flutter_blue_plus` | ^1.35.5 | Bluetooth Classic SPP untuk kirim raw bytes ke printer BT. Well-maintained, API async yang bersih. |
| `flutter_riverpod` | ^2.6.1 | State management type-safe untuk async state (print job, connection test). |
| `uuid` | ^4.5.1 | Generate UUID v4 untuk ID PrinterConfig dan PrintJob. |
| `intl` | ^0.20.2 | Format tanggal/waktu di Print_History. |
| `path_provider` | ^2.1.5 | Simpan Print_Bytes ke file system untuk keperluan reprint. |

**Dihapus dari design sebelumnya:**
- ~~`esc_pos_utils_plus`~~ — tidak diperlukan, kita kirim raw bytes
- ~~`fast_check`~~ — disederhanakan
- ~~`http`~~ — tidak ada API call ke Odoo (data sudah dalam deep link)
- ~~`flutter_sharing_intent`~~ — tidak dibutuhkan
- ~~`webview_flutter`~~ — hanya perlu untuk PDF preview, opsional

**Tetap dipakai:**
- `app_links` — deep link handling
- `shared_preferences` — config & settings storage

---

## Error Handling

| Skenario | Handling |
|----------|----------|
| Base64 decode gagal | SnackBar merah: "Payload tidak valid" |
| File type unknown | Warning di preview, tetap bisa cetak |
| Tidak ada printer tersimpan | Banner warning di PreviewScreen |
| TCP connection timeout | Retry 3x dengan interval 2s, lalu PrintFailure |
| Bluetooth device not found | Error dialog: "Perangkat Bluetooth tidak ditemukan" |
| Bluetooth not enabled | Error dialog: "Aktifkan Bluetooth terlebih dahulu" |
| Print_Bytes > 10MB | Warning sebelum cetak: "File besar, mungkin butuh waktu lebih lama" |
| Reprint file sudah dihapus | Error: "File cetak sudah tidak tersedia" + opsi hapus history entry |

---

## Correctness Properties

### Property 1: Base64 Decode Identity
*For any* binary byte sequence, encoding it to Base64 then decoding back SHALL produce the exact same bytes. `base64Decode(base64Encode(bytes)) == bytes` for all valid byte arrays.
**Validates: Requirements 1.4**

### Property 2: File Type Detection Consistency
*For any* byte array starting with known magic bytes, `detectFileType(bytes)` SHALL always return the same `FileType` regardless of array length (as long as length ≥ minimum magic byte count). For JPEG: minimum 3 bytes `[0xFF, 0xD8, 0xFF]`; for PNG: minimum 8 bytes `[0x89, 0x50, 0x4E, 0x47, ...]`; for PDF: minimum 4 bytes `[0x25, 0x50, 0x44, 0x46]`.
**Validates: Requirements 1.5**

### Property 3: Invalid Base64 Always Produces Error
*For any* string that is not valid Base64, `DeepLinkService.handleUri` SHALL return `DeepLinkError(errorType: invalidBase64)` and SHALL never crash or return a `DeepLinkSuccess`.
**Validates: Requirements 1.7**

### Property 4: URI Format Agnosticism
*For any* valid Base64 payload bytes, wrapping as `posprint://?data=<payload>` and as `posprint://print?data=<payload>` SHALL both extract the same Base64 string and produce identical `Print_Bytes`.
**Validates: Requirements 1.10**

### Property 5: Printer Default Invariant
*For any* sequence of add/delete/setDefault operations on `PrinterConfigRepository`, at most one `PrinterConfig` SHALL have `isDefault == true`. If the list is non-empty after the operations, exactly one SHALL be default.
**Validates: Requirements 3.4, 3.5, 3.10, 3.11**

### Property 6: Input Validation Boundary Consistency
`validatePort(p)` returns `true` iff `1 ≤ p ≤ 65535`. `validateTimeout(t)` returns `true` iff `3 ≤ t ≤ 30`. These conditions hold for all integer inputs including boundary values and negative numbers.
**Validates: Requirements 3.9, 6.4**

### Property 7: Print History Bounded Capacity
*For any* sequence of `PrintJob` insertions, the total count in `PrintHistoryRepository` SHALL never exceed 200 entries. On exceeding 200, the oldest entry (lowest timestamp) SHALL be evicted before the new entry is stored.
**Validates: Requirements 5.10**

### Property 8: Print Bytes Integrity During Transmission
*For any* `Uint8List bytes` sent via `PrintService.sendBytes`, the exact bytes written to the TCP socket or Bluetooth channel SHALL be identical to the input `bytes` — no padding, truncation, or transformation applied.
**Validates: Requirements 4.1**

---

## Testing Strategy

**Property-Based Tests** (`fast_check ^0.2.0`, 100 runs each):
- P1: Base64 round-trip
- P2: Magic byte file type detection
- P3: Invalid Base64 → error
- P4: URI format agnosticism
- P5: Printer default invariant
- P6: Validation boundary
- P7: History capacity bound
- P8: Bytes integrity

**Unit Tests** (`flutter_test`):
- `DeepLinkService`: cold-start initial link, auto-print routing, unknown file type warning
- `PrintService`: TCP retry 3x logic, Bluetooth connect failure, no-default-printer auto-print guard
- `PrinterConfigRepository`: CRUD, default invariant on delete
- `PrintHistoryRepository`: 200-entry cap, filter by status, reprint bytes retrieval
- `Validators`: IP validation, port validation, timeout validation
