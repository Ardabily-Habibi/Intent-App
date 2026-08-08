# Requirements Document

## Introduction

POS Printer App adalah aplikasi Android berbasis Flutter yang berfungsi sebagai printer client untuk sistem Odoo POS. Aplikasi menerima data receipt melalui deep link (`posprint://`) yang membawa payload **binary file (PDF atau gambar) yang di-encode Base64**. Setelah di-decode, file binary tersebut langsung dikirim ke thermal printer melalui koneksi Network (TCP/IP) atau Bluetooth tanpa perlu parsing JSON atau template rendering. Aplikasi juga menyediakan manajemen printer, print preview, riwayat print job, dan konfigurasi global.

## Glossary

- **App**: Aplikasi Flutter POS Printer yang berjalan di Android.
- **Deep_Link_Handler**: Komponen yang menangani URI masuk dengan skema `posprint://`.
- **Payload**: String Base64 yang membawa binary file (PDF, JPEG, PNG) dari Odoo POS.
- **Print_Bytes**: Binary bytes hasil decode Payload — bisa berupa PDF, JPEG, atau PNG.
- **File_Type**: Tipe file yang dideteksi dari magic bytes Print_Bytes (PDF / JPEG / PNG / GIF).
- **Print_Preview**: Tampilan visual Print_Bytes sebelum dicetak — render gambar untuk JPEG/PNG, atau render PDF untuk file PDF.
- **Printer_Config**: Konfigurasi sebuah printer: nama, tipe koneksi (Network/Bluetooth), alamat (IP:port atau MAC address), paper size, dan status default.
- **Print_Job**: Satu permintaan cetak beserta status (queued, printing, success, failed), timestamp, file type, dan ukuran bytes.
- **Print_History**: Daftar semua Print_Job yang pernah dieksekusi, disimpan secara lokal.
- **Network_Printer**: Printer yang terhubung melalui TCP/IP (host + port).
- **Bluetooth_Printer**: Printer yang terhubung melalui Bluetooth Classic (MAC address).
- **Paper_Size**: Lebar kertas thermal; nilai yang didukung: `58mm` dan `80mm`.
- **Auto_Print_Mode**: Mode di mana App langsung mencetak tanpa menampilkan Print_Preview saat deep link diterima.
- **Connection_Timeout**: Durasi maksimal menunggu koneksi ke printer sebelum dinyatakan gagal.

---

## Requirements

### Requirement 1: Deep Link Handling

**User Story:** Sebagai operator kasir, saya ingin aplikasi terbuka otomatis dan siap mencetak saat Odoo mengirim `posprint://` deep link, supaya proses cetak bisa segera dilakukan tanpa input manual.

#### Acceptance Criteria

1. WHEN App menerima URI dengan skema `posprint://` saat aplikasi tertutup, THE Deep_Link_Handler SHALL membuka App dan memproses URI tersebut.
2. WHEN App menerima URI dengan skema `posprint://` saat aplikasi berjalan di background, THE Deep_Link_Handler SHALL memproses URI tersebut tanpa me-restart App.
3. WHEN Deep_Link_Handler menerima URI `posprint://`, THE Deep_Link_Handler SHALL mengekstrak string Base64 dari query parameter `data` pada URI.
4. WHEN Deep_Link_Handler berhasil mengekstrak string Base64, THE Deep_Link_Handler SHALL mendekode string tersebut menjadi Print_Bytes menggunakan `base64Decode`.
5. WHEN Print_Bytes berhasil di-decode, THE Deep_Link_Handler SHALL mendeteksi File_Type dari magic bytes Print_Bytes (PDF: `0x25 0x50 0x44 0x46`; JPEG: `0xFF 0xD8 0xFF`; PNG: `0x89 0x50 0x4E 0x47`).
6. WHEN Print_Bytes berhasil di-decode dan File_Type terdeteksi, THE Deep_Link_Handler SHALL meneruskan Print_Bytes ke Print_Preview dalam waktu kurang dari 500ms sejak URI diterima.
7. IF string Base64 tidak dapat didekode, THEN THE Deep_Link_Handler SHALL menampilkan pesan error "Payload tidak valid: data bukan Base64 yang valid" tanpa crash.
8. IF File_Type tidak dapat dikenali dari magic bytes, THEN THE Deep_Link_Handler SHALL tetap meneruskan Print_Bytes ke Print_Preview dengan File_Type "unknown" dan menampilkan peringatan kepada pengguna.
9. WHILE Auto_Print_Mode aktif, THE Deep_Link_Handler SHALL langsung mengeksekusi Print_Job ke printer default tanpa menampilkan Print_Preview.
10. THE Deep_Link_Handler SHALL mendukung URI format `posprint://?data=<base64>` dan `posprint://print?data=<base64>` sebagai format yang ekuivalen.
11. THE Deep_Link_Handler SHALL mendukung payload Base64 raw (tanpa query parameter) sebagai fallback, di mana seluruh URI path atau host diinterpretasikan sebagai Base64.

---

### Requirement 2: Print Preview

**User Story:** Sebagai operator kasir, saya ingin melihat preview file yang akan dicetak sebelum mencetak, supaya saya dapat memastikan dokumen yang benar sebelum kertas terpakai.

#### Acceptance Criteria

1. WHEN Print_Bytes tersedia dengan File_Type JPEG atau PNG, THE Print_Preview SHALL menampilkan gambar menggunakan `Image.memory(bytes)`.
2. WHEN Print_Bytes tersedia dengan File_Type PDF, THE Print_Preview SHALL menampilkan PDF menggunakan WebView atau PDF renderer yang sesuai.
3. IF File_Type adalah "unknown", THEN THE Print_Preview SHALL menampilkan informasi ukuran file dan peringatan "Tipe file tidak dikenali, cetak mungkin tidak berhasil".
4. THE Print_Preview SHALL menampilkan informasi File_Type dan ukuran file (dalam KB) di bawah preview.
5. THE Print_Preview SHALL menampilkan tombol "Cetak" yang aktif hanya ketika setidaknya satu Printer_Config telah tersimpan.
6. THE Print_Preview SHALL menampilkan nama printer yang akan digunakan untuk mencetak.
7. THE Print_Preview SHALL menampilkan tombol "Pilih Printer" yang membuka daftar Printer_Config yang tersimpan.
8. IF tidak ada Printer_Config yang tersimpan, THEN THE Print_Preview SHALL menampilkan banner "Belum ada printer dikonfigurasi" dengan tombol navigasi ke halaman Printer Configuration.
9. WHEN pengguna menekan tombol "Cetak", THE Print_Preview SHALL membuat Print_Job dan mengirim Print_Bytes ke printer yang dipilih.
10. WHEN Print_Job berhasil, THE Print_Preview SHALL menampilkan notifikasi sukses dan menawarkan opsi "Cetak Ulang" atau "Kembali".

---

### Requirement 3: Printer Configuration

**User Story:** Sebagai admin, saya ingin mengkonfigurasi satu atau lebih printer dengan tipe koneksi, alamat, dan ukuran kertas, supaya App dapat mengirim perintah cetak ke printer yang tepat.

#### Acceptance Criteria

1. THE App SHALL mendukung penyimpanan lebih dari satu Printer_Config secara bersamaan.
2. WHEN pengguna menambahkan Printer_Config dengan tipe Network, THE App SHALL meminta input: nama printer (wajib), alamat IP atau hostname (wajib), port antara 1–65535 (wajib, default 9100), dan Paper_Size (wajib).
3. WHEN pengguna menambahkan Printer_Config dengan tipe Bluetooth, THE App SHALL meminta input: nama printer (wajib), MAC address perangkat Bluetooth (wajib), dan Paper_Size (wajib).
4. THE App SHALL menandai tepat satu Printer_Config sebagai printer default pada satu waktu.
5. WHEN pengguna mengganti printer default, THE App SHALL segera memperbarui pilihan default dan menyimpannya ke penyimpanan lokal.
6. WHEN pengguna menekan tombol "Test Koneksi" pada Printer_Config bertipe Network, THE App SHALL mencoba membuka koneksi TCP ke IP dan port yang dikonfigurasi dengan Connection_Timeout, lalu menampilkan hasil sukses atau pesan error yang spesifik.
7. WHEN pengguna menekan tombol "Test Koneksi" pada Printer_Config bertipe Bluetooth, THE App SHALL memeriksa apakah perangkat Bluetooth dengan MAC address tersebut tersedia dan dapat dikoneksi, lalu menampilkan hasil sukses atau pesan error yang spesifik.
8. IF IP address yang diinput tidak valid (bukan format IPv4 yang benar atau hostname kosong), THEN THE App SHALL menampilkan pesan validasi "Format IP tidak valid" sebelum menyimpan.
9. IF port yang diinput berada di luar rentang 1–65535, THEN THE App SHALL menampilkan pesan validasi "Port harus antara 1 dan 65535" sebelum menyimpan.
10. WHEN pengguna menghapus Printer_Config yang sedang menjadi default dan masih ada Printer_Config lain, THE App SHALL secara otomatis menetapkan Printer_Config pertama yang tersisa sebagai default.
11. WHEN pengguna menghapus Printer_Config yang sedang menjadi default dan tidak ada Printer_Config lain tersisa, THE App SHALL mengosongkan printer default.
12. THE App SHALL menyimpan semua Printer_Config ke penyimpanan lokal sehingga data tetap ada setelah aplikasi ditutup dan dibuka kembali.

---

### Requirement 4: Print Execution

**User Story:** Sebagai operator kasir, saya ingin App mengirim file receipt ke thermal printer secara andal, supaya receipt tercetak dengan benar.

#### Acceptance Criteria

1. WHEN pengguna mengkonfirmasi Print_Job dari Print_Preview, THE App SHALL mengirim Print_Bytes langsung ke printer yang dipilih tanpa transformasi tambahan.
2. WHEN Printer_Config bertipe Network dipilih, THE App SHALL membuka koneksi TCP ke IP dan port yang dikonfigurasi, mengirim seluruh Print_Bytes, lalu menutup koneksi.
3. WHEN Printer_Config bertipe Bluetooth dipilih, THE App SHALL mengirim Print_Bytes melalui koneksi Bluetooth Classic (SPP profile) ke MAC address yang dikonfigurasi.
4. THE App SHALL menampilkan indikator loading selama proses pengiriman Print_Bytes berlangsung.
5. IF koneksi ke printer gagal, THEN THE App SHALL mencoba ulang maksimal 3 kali dengan interval 2 detik sebelum menandai Print_Job sebagai failed.
6. WHEN Print_Job berhasil dikirim seluruh Print_Bytes, THE App SHALL menampilkan notifikasi sukses dan menyimpan Print_Job ke Print_History dengan status `success`.
7. WHEN Print_Job gagal setelah semua retry habis, THE App SHALL menampilkan notifikasi error yang menyebutkan penyebab kegagalan dan menyimpan Print_Job ke Print_History dengan status `failed`.
8. IF Auto_Print_Mode aktif dan tidak ada Printer_Config default yang tersedia, THEN THE App SHALL menampilkan notifikasi "Belum ada printer default dikonfigurasi" dan tidak mengirim Print_Job.
9. THE App SHALL mendukung pengiriman Print_Bytes dengan ukuran hingga 10MB tanpa crash atau timeout yang tidak terduga.

---

### Requirement 5: Print History

**User Story:** Sebagai operator kasir, saya ingin melihat riwayat semua print job dan mencetak ulang jika diperlukan, supaya saya dapat melacak dan menangani kegagalan cetak dengan mudah.

#### Acceptance Criteria

1. THE App SHALL menyimpan setiap Print_Job ke Print_History secara persisten di penyimpanan lokal, mencakup: timestamp, status, nama printer, File_Type, dan ukuran bytes.
2. THE App SHALL menampilkan Print_History dalam urutan timestamp terbaru di atas.
3. Setiap entri Print_History SHALL menampilkan: nama printer yang digunakan, timestamp, File_Type, ukuran file, dan status Print_Job (`success` / `failed`).
4. WHEN pengguna menekan entri Print_Job dengan status `failed`, THE App SHALL menampilkan opsi untuk mencetak ulang menggunakan Print_Bytes yang tersimpan.
5. WHEN pengguna memilih cetak ulang, THE App SHALL mengirim ulang Print_Bytes original ke Printer_Config yang sama, atau meminta pengguna memilih printer jika Printer_Config original sudah dihapus.
6. THE App SHALL menampilkan badge dengan jumlah Print_Job berstatus `failed` pada ikon navigasi Print_History; badge hilang ketika semua failed jobs telah dicetak ulang atau dihapus.
7. THE App SHALL menyediakan filter Print_History berdasarkan status (`all`, `success`, `failed`).
8. WHEN pengguna menghapus satu entri Print_History, THE App SHALL menghapus entri tersebut beserta Print_Bytes-nya dari penyimpanan lokal secara permanen.
9. THE App SHALL menyediakan opsi "Hapus Semua Riwayat" yang meminta konfirmasi sebelum menghapus seluruh Print_History.
10. THE App SHALL menyimpan maksimal 200 entri Print_History terbaru; WHEN jumlah entri melebihi 200, THE App SHALL menghapus entri paling lama secara otomatis.

---

### Requirement 6: Global App Settings

**User Story:** Sebagai admin, saya ingin mengkonfigurasi pengaturan global aplikasi, supaya App berperilaku sesuai kebutuhan operasional.

#### Acceptance Criteria

1. THE App SHALL menyediakan halaman Settings yang dapat diakses dari navigasi utama.
2. THE App SHALL menyediakan toggle untuk mengaktifkan atau menonaktifkan Auto_Print_Mode.
3. THE App SHALL menyediakan input untuk mengatur nilai Connection_Timeout dalam rentang 3–30 detik, dengan nilai default 5 detik.
4. IF nilai Connection_Timeout yang diinput berada di luar rentang 3–30 detik, THEN THE App SHALL menampilkan pesan validasi dan mengembalikan nilai ke default 5 detik.
5. THE App SHALL menyimpan semua pengaturan global ke penyimpanan lokal sehingga nilainya tetap ada setelah aplikasi ditutup dan dibuka kembali.
6. WHEN App pertama kali diinstal, THE App SHALL menggunakan nilai default: Auto_Print_Mode nonaktif, Connection_Timeout 5 detik.
7. THE App SHALL menampilkan versi aplikasi pada halaman Settings sebagai informasi baca-saja.
