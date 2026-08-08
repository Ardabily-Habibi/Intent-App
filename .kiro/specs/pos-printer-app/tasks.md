# Implementation Plan: POS Printer App

## Overview

Rebuild aplikasi Flutter proof-of-concept menjadi printer client yang proper untuk Odoo POS. Flow utama: `posprint://` deep link → decode Base64 → binary bytes (PDF/gambar) → kirim langsung ke thermal printer via TCP atau Bluetooth.

**Tidak ada** JSON parsing dari deep link, template engine, atau ESC/POS generation. Print_Bytes dikirim raw ke printer.

Architecture: Feature-Sliced layered (UI / Service / Data), state management flutter_riverpod.

Files lama yang diganti: `deep_link.dart`, `main.dart`, `html_view.dart`, `receipt_config_page.dart`, `view.dart`, `web_view.dart`, `models/receipt_model.dart`.

---

## Tasks

- [x] 1. Project Setup & Foundation
  - [x] 1.1 Update pubspec.yaml
    - Tambah dependencies baru: `flutter_blue_plus: ^1.35.5`, `flutter_riverpod: ^2.6.1`, `uuid: ^4.5.1`, `intl: ^0.20.2`, `path_provider: ^2.1.5`
    - Tambah dev dependency: `fast_check: ^0.2.0`
    - Pertahankan: `app_links`, `shared_preferences`
    - Hapus: `flutter_sharing_intent`, `http`, `webview_flutter` (opsional, hanya perlu untuk PDF preview)
    - _Requirements: Design — Package Recommendations_

  - [x] 1.2 Buat core constants dan utilities
    - Buat `lib/core/constants/app_constants.dart` — `kConnectionTimeoutSec = 5`, `kMaxPrintHistory = 200`, `kMaxRetryCount = 3`, `kRetryIntervalSec = 2`
    - Buat `lib/core/errors/app_exceptions.dart` — `DeepLinkException`, `PrintException`, `StorageException` dengan pesan yang deskriptif
    - Buat `lib/core/utils/validators.dart` — fungsi pure: `validatePort(int)` → bool, `validateTimeout(int)` → bool, `validateIpAddress(String)` → bool, `validateMacAddress(String)` → bool
    - _Requirements: 3.8, 3.9, 6.4_

  - [x] 1.3 Bersihkan file lama dan scaffold struktur folder
    - Hapus `lib/view.dart`, `lib/web_view.dart`, `lib/html_view.dart`, `lib/receipt_config_page.dart`, `lib/models/receipt_model.dart`
    - Buat direktori kosong: `lib/core/`, `lib/models/`, `lib/services/`, `lib/repositories/`, `lib/features/`, `lib/shared/widgets/`
    - _Requirements: Design — File/Folder Structure_


- [x] 2. Data Models
  - [x] 2.1 Implement PrinterConfig model
    - Buat `lib/models/printer_config.dart`
    - `PrinterConfig`: `id` (UUID), `name`, `connectionType` (enum), `ipAddress`, `port`, `macAddress`, `paperSize` (enum), `isDefault`, `createdAt`
    - `enum ConnectionType { network, bluetooth }`
    - `enum PaperSize { mm58, mm80 }` + extension `PaperSizeExt` dengan `widthMm`, `previewWidthPx`, `label`
    - Implement `fromJson()`, `toJson()`, `copyWith()`
    - _Requirements: 3.2, 3.3_

  - [x] 2.2 Implement PrintJob dan FileType
    - Buat `lib/models/print_job.dart`
    - `enum FileType { pdf, jpeg, png, gif, unknown }` dengan helper `detectFromBytes(Uint8List bytes)` menggunakan magic byte detection
    - `PrintJob`: `id` (UUID), `printerName`, `printerId`, `status` (`PrintJobStatus` enum), `timestamp`, `fileType`, `fileSizeBytes`, `errorMessage`, `bytesFilePath` (nullable, untuk reprint)
    - `enum PrintJobStatus { queued, printing, success, failed }`
    - Implement `fromJson()`, `toJson()`
    - _Requirements: 1.5, 4.6, 5.1, 5.3_

  - [x] 2.3 Implement AppSettings model
    - Buat `lib/models/app_settings.dart`
    - `AppSettings`: `autoPrintMode` (default false), `connectionTimeoutSec` (default 5)
    - Tambahkan `const AppSettings.defaults()`
    - Implement `fromJson()`, `toJson()`, `copyWith()`
    - _Requirements: 6.2, 6.3, 6.6_


- [x] 3. Services
  - [x] 3.1 Implement StorageService
    - Buat `lib/services/storage_service.dart` — abstract interface + implementasi `SharedPreferencesStorageService`
    - `saveString(key, value)`, `loadString(key)` — untuk config JSON serialized
    - `saveJsonList(key, items)`, `loadJsonList(key)` — via `path_provider` + `dart:io` untuk print history
    - `remove(key)` — hapus entry
    - _Requirements: 3.12, 5.1, 6.5_

  - [x] 3.2 Implement DeepLinkService
    - Buat `lib/services/deep_link_service.dart` — abstract interface + `DeepLinkServiceImpl`
    - Definisikan `DeepLinkResult` (sealed), `DeepLinkSuccess` (bytes + fileType), `DeepLinkError` (message + errorType)
    - `enum DeepLinkErrorType { invalidBase64, emptyPayload, unknown }`
    - Implementasi: listen `app_links.uriLinkStream` + handle `getInitialLink()` pada init
    - Extract Base64 dari query param `data` (`posprint://?data=` dan `posprint://print?data=`) — jika tidak ada query param, coba raw path/host sebagai fallback
    - `base64Decode` → `Uint8List`, lalu `FileType.detectFromBytes(bytes)` untuk deteksi tipe
    - Catch `FormatException` → `DeepLinkError(errorType: invalidBase64)`
    - Ganti logika `lib/deep_link.dart` yang lama
    - _Requirements: 1.1–1.11_

  - [x] 3.3 Implement PrintService
    - Buat `lib/services/print_service.dart` — abstract interface + `PrintServiceImpl`
    - `sendBytes({required Uint8List bytes, required PrinterConfig printer, required int timeoutSec})` → `Future<PrintResult>`
    - Network: `Socket.connect(ip, port, timeout: Duration(seconds: timeoutSec))` → `socket.add(bytes)` → `socket.close()`; retry 3x interval 2s sebelum `PrintFailure`
    - Bluetooth: gunakan `flutter_blue_plus` untuk scan+connect by MAC, write bytes via characteristic/SPP
    - `testConnection(PrinterConfig, {timeoutSec})`: TCP connect-and-close, ukur latency; BT: cek device available
    - Simpan `PrintJob` ke `PrintHistoryRepository` pada success/failure
    - Simpan bytes ke file (via `path_provider`) untuk reprint, set `bytesFilePath` di `PrintJob`
    - _Requirements: 4.1–4.9_


- [x] 4. Repositories
  - [x] 4.1 Implement SettingsRepository
    - Buat `lib/repositories/settings_repository.dart`
    - `loadSettings()` → `AppSettings` (fallback ke `AppSettings.defaults`)
    - `saveSettings(AppSettings)` — serialize ke JSON string, simpan via `StorageService`
    - _Requirements: 6.5, 6.6_

  - [x] 4.2 Implement PrinterConfigRepository
    - Buat `lib/repositories/printer_config_repository.dart`
    - CRUD: `getAll()`, `getDefault()`, `save(PrinterConfig)`, `delete(id)`, `setDefault(id)`
    - Enforce single-default invariant: saat `setDefault(id)`, set semua lainnya `isDefault = false`; saat `delete(id)` dari default, promote entry pertama yang tersisa (atau kosongkan jika list jadi empty)
    - Persist sebagai JSON list via `StorageService`
    - _Requirements: 3.1, 3.4, 3.5, 3.10, 3.11, 3.12_

  - [x] 4.3 Implement PrintHistoryRepository
    - Buat `lib/repositories/print_history_repository.dart`
    - `getAll()`, `getFiltered(PrintJobStatus? status)`, `insert(PrintJob)`, `delete(id)`, `deleteAll()`
    - `getBytesFilePath(jobId)` → nullable String path ke file bytes untuk reprint
    - Enforce 200-entry cap: setelah insert, jika count > 200 hapus entry tertua berdasarkan timestamp; hapus juga file bytes-nya
    - Simpan sebagai JSON file via `StorageService` (path_provider documents dir)
    - _Requirements: 5.1–5.10_


- [x] 5. Checkpoint — Compile check
  - Jalankan `flutter analyze` pada semua file di `lib/`. Perbaiki type errors dan warnings. Pastikan semua model, services, dan repositories compile bersih.


- [x] 6. App Shell & Navigation
  - [x] 6.1 Buat Riverpod providers
    - Buat provider files: `storage_service_provider`, `settings_repository_provider`, `printer_config_repository_provider`, `print_history_repository_provider`, `print_service_provider`, `deep_link_service_provider`
    - Gunakan `Provider` untuk singleton service, `AsyncNotifierProvider` untuk repositories
    - _Requirements: Design — Architecture_

  - [x] 6.2 Buat app.dart dan refactor main.dart
    - Buat `lib/app.dart` — `PosApp` widget dengan `MaterialApp` + `Scaffold` berisi `BottomNavigationBar` (4 tab: Home, Printers, History, Settings)
    - Wire `DeepLinkService.linkStream` di app.dart: on `DeepLinkSuccess` → push `PrintPreviewScreen(bytes, fileType)`; on `DeepLinkError` → tampilkan `SnackBar` error
    - Handle Auto Print Mode: on `DeepLinkSuccess` + `autoPrintMode == true` → langsung panggil `PrintService.sendBytes` dengan printer default, skip preview
    - Refactor `lib/main.dart` — wrap `PosApp` dalam `ProviderScope`, hapus semua import file lama
    - Buat `lib/shared/widgets/status_badge.dart` — badge count overlay untuk nav icon History
    - Buat `lib/shared/widgets/connection_status_dot.dart` — dot hijau/merah
    - _Requirements: 1.1, 1.2, 1.9, 4.8, 5.6_


- [x] 7. Feature Screens
  - [x] 7.1 Implement HomeScreen
    - Buat `lib/features/home/home_provider.dart` — expose: default printer config, last print job, failed job count
    - Buat `lib/features/home/home_screen.dart`:
      - `PrinterStatusCard`: nama printer, alamat, paper size, `ConnectionStatusDot`
      - `LastPrintJobCard`: file type, ukuran, timestamp, status icon
      - `TextButton` "Lihat Semua Riwayat" navigasi ke History tab
    - _Requirements: Design — HomeScreen_

  - [x] 7.2 Implement PrintPreviewScreen
    - Buat `lib/features/preview/print_preview_provider.dart` — manage: selected printer, print state (idle/printing/success/failed)
    - Buat `lib/features/preview/print_preview_screen.dart`:
      - Terima `Uint8List bytes` + `FileType fileType` sebagai parameter
      - Tampilkan `Image.memory(bytes)` untuk JPEG/PNG; tampilkan info teks untuk PDF dan unknown
      - Tampilkan file type label dan ukuran file (KB)
      - Dropdown pemilihan printer (auto-select default)
      - Banner warning jika tidak ada printer tersimpan
      - Tombol "Cetak" → panggil `PrintService.sendBytes` → tampilkan feedback
      - `LinearProgressIndicator` selama printing
    - _Requirements: 2.1–2.10, 4.1–4.5_

  - [x] 7.3 Implement PrinterListScreen dan PrinterFormScreen
    - Buat `lib/features/printers/printer_provider.dart` — `AsyncNotifier` wrapping `PrinterConfigRepository`; expose: add, update, delete, setDefault, testConnection
    - Buat `lib/features/printers/printer_list_screen.dart`:
      - `ListView` printer cards dengan swipe-to-delete
      - Star icon untuk default printer
      - Tombol `[Test]` yang memanggil `PrintService.testConnection` dan tampilkan hasil inline
      - Menu `[⋮]`: Edit / Set Default / Delete
      - FAB untuk tambah printer baru
    - Buat `lib/features/printers/printer_form_screen.dart`:
      - `SegmentedButton` Network/Bluetooth
      - Network fields: IP, Port dengan validasi inline
      - Bluetooth fields: MAC address dengan validasi inline
      - Paper size selector
      - Tombol "Test Koneksi" dengan hasil tampil di bawah tombol
      - Tombol "Simpan" (disabled jika validasi gagal)
    - _Requirements: 3.1–3.12_

  - [x] 7.4 Implement PrintHistoryScreen
    - Buat `lib/features/history/history_provider.dart` — load dari `PrintHistoryRepository`; filter state; failed count untuk badge
    - Buat `lib/features/history/print_history_screen.dart`:
      - Filter bar: status dropdown (All / Success / Failed)
      - `ListView` history cards: file type, ukuran, printer name, timestamp, status icon
      - Tombol `[Cetak Ulang]` pada failed entries → load bytes dari `bytesFilePath` → kirim ulang
      - Swipe-to-delete dengan konfirmasi
      - Icon `[🗑️]` di AppBar untuk hapus semua dengan konfirmasi dialog
    - _Requirements: 5.1–5.9_

  - [x] 7.5 Implement SettingsScreen
    - Buat `lib/features/settings/settings_provider.dart` — `AsyncNotifier` backed by `SettingsRepository`
    - Buat `lib/features/settings/settings_screen.dart`:
      - Toggle Auto Print Mode dengan deskripsi
      - Input Connection Timeout (3–30) dengan inline validation
      - Tombol "Simpan Pengaturan"
      - Versi app (baca dari `package_info_plus` atau hard-coded string)
    - _Requirements: 6.1–6.7_


- [x] 8. Checkpoint — UI wiring complete
  - Pastikan semua screens render, navigation berjalan, providers terhubung. Jalankan `flutter analyze`.


- [x] 9. Android Manifest & Permissions
  - Edit `android/app/src/main/AndroidManifest.xml`:
    - Tambah `<intent-filter>` dengan `<data android:scheme="posprint"/>` untuk `ACTION_VIEW` pada main activity
    - Tambah permission: `BLUETOOTH`, `BLUETOOTH_CONNECT`, `BLUETOOTH_SCAN`, `INTERNET`, `ACCESS_NETWORK_STATE`
  - Verifikasi `app_links` sudah dikonfigurasi dengan benar untuk cold-start (`onCreate`) dan warm-start (`onNewIntent`)
  - _Requirements: 1.1, 1.2, 4.3_


- [ ] 10. Property-Based Tests
  - [ ]* 10.1 Property 1: Base64 Round Trip
    - File: `test/services/deep_link_service_test.dart`
    - `base64Decode(base64Encode(bytes)) == bytes` untuk sembarang `Uint8List`
    - `fast_check`, 100 runs
    - Tag: `// Feature: pos-printer-app, Property 1: Base64 Decode Identity`
    - **Validates: Requirement 1.4**

  - [ ]* 10.2 Property 2: File Type Detection Consistency
    - File: `test/models/print_job_test.dart`
    - Untuk sembarang bytes yang diawali magic bytes JPEG/PNG/PDF, `FileType.detectFromBytes` selalu return tipe yang sama
    - **Validates: Requirement 1.5**

  - [ ]* 10.3 Property 3: Invalid Base64 → Error
    - File: `test/services/deep_link_service_test.dart`
    - Untuk sembarang string yang bukan Base64 valid, `handleUri` selalu return `DeepLinkError(invalidBase64)` dan tidak crash
    - **Validates: Requirement 1.7**

  - [ ]* 10.4 Property 4: URI Format Agnosticism
    - File: `test/services/deep_link_service_test.dart`
    - `posprint://?data=X` dan `posprint://print?data=X` menghasilkan bytes yang identik untuk sembarang payload valid X
    - **Validates: Requirement 1.10**

  - [ ]* 10.5 Property 5: Printer Default Invariant
    - File: `test/repositories/printer_config_repo_test.dart`
    - Untuk sembarang sequence add/delete/setDefault, paling banyak satu entry memiliki `isDefault == true`
    - **Validates: Requirements 3.4, 3.5, 3.10, 3.11**

  - [ ]* 10.6 Property 6: Validation Boundary Consistency
    - File: `test/core/validators_test.dart`
    - `validatePort(p) == (1 <= p && p <= 65535)` dan `validateTimeout(t) == (3 <= t && t <= 30)` untuk sembarang integer
    - **Validates: Requirements 3.9, 6.4**

  - [ ]* 10.7 Property 7: History Bounded Capacity
    - File: `test/repositories/print_history_repo_test.dart`
    - Untuk sembarang sequence 1–300 insert, count tidak pernah melebihi 200; oldest entry dibuang saat overflow
    - **Validates: Requirement 5.10**

  - [ ]* 10.8 Property 8: Bytes Integrity
    - File: `test/services/print_service_test.dart`
    - Bytes yang ditulis ke socket == input bytes (tidak ada padding/transformasi)
    - **Validates: Requirement 4.1**


- [x] 11. Unit Tests
  - [x] 11.1 DeepLinkService unit tests
    - Cold-start: `getInitialLink()` diproses dengan benar saat app baru dibuka
    - Auto Print Mode: `DeepLinkSuccess` langsung ke `PrintService`, bukan ke Preview
    - Unknown file type: `DeepLinkSuccess` tetap di-emit dengan `fileType: FileType.unknown`
    - _Requirements: 1.9, 1.8_

  - [x] 11.2 PrintService unit tests (dengan mock socket)
    - Retry logic: 3 attempts, 2s interval; success pada attempt ke-2 tidak trigger attempt ke-3
    - No-default-printer + auto print: `PrintFailure` dengan pesan "Belum ada printer default"
    - Bytes yang dikirim ke mock socket identik dengan input bytes
    - _Requirements: 4.5, 4.8_

  - [x] 11.3 PrintHistoryRepository unit tests
    - Filter by status: hanya return entries dengan status yang sesuai
    - Reprint bytes retrieval: `getBytesFilePath` return path yang valid untuk job dengan bytes tersimpan
    - Eviction: setelah 201 insert, count tetap 200 dan entry tertua hilang
    - _Requirements: 5.4, 5.7, 5.10_


- [x] 12. Final Checkpoint
  - Jalankan `flutter test` — semua test harus pass
  - Jalankan `flutter analyze` — tidak ada warnings atau errors
  - Perbaiki masalah yang ditemukan


## Notes

- Tasks dengan `*` adalah opsional (property tests) — bisa di-skip untuk MVP
- `lib/deep_link.dart` digantikan sepenuhnya oleh `DeepLinkService` + wiring di `app.dart`
- `lib/models/receipt_model.dart` dihapus (tidak diperlukan — tidak ada JSON parsing dari deep link)
- `lib/receipt_config_page.dart` dihapus (tidak ada template config dalam flow ini)
- `lib/html_view.dart` digantikan oleh `PrintPreviewScreen`
- Reprint menyimpan bytes ke file system (path_provider), bukan di memory/SharedPreferences
- PDF preview di `PrintPreviewScreen` memerlukan `webview_flutter` atau `syncfusion_flutter_pdfviewer`; untuk MVP bisa tampilkan teks info saja

## Task Dependency Graph

```json
{
  "waves": [
    {
      "id": 0,
      "tasks": ["1.1", "1.2", "1.3"]
    },
    {
      "id": 1,
      "tasks": ["2.1", "2.2", "2.3"]
    },
    {
      "id": 2,
      "tasks": ["3.1", "3.2", "3.3"]
    },
    {
      "id": 3,
      "tasks": ["4.1", "4.2", "4.3"]
    },
    {
      "id": 4,
      "tasks": ["5"]
    },
    {
      "id": 5,
      "tasks": ["6.1", "6.2"]
    },
    {
      "id": 6,
      "tasks": ["7.1", "7.2", "7.3", "7.4", "7.5"]
    },
    {
      "id": 7,
      "tasks": ["8", "9"]
    },
    {
      "id": 8,
      "tasks": ["10.6"]
    },
    {
      "id": 9,
      "tasks": ["10.1", "10.2", "10.3", "10.4", "10.5", "10.7", "10.8", "11.1", "11.2", "11.3"]
    },
    {
      "id": 10,
      "tasks": ["12"]
    }
  ]
}
```
