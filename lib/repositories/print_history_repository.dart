import '../core/constants/app_constants.dart';
import '../models/print_job.dart';
import '../services/storage_service.dart';

/// Storage key for print history JSON list.
const _kPrintHistoryKey = 'print_history';

// ---------------------------------------------------------------------------
// Abstract interface
// ---------------------------------------------------------------------------

/// Repository untuk membaca dan menulis riwayat print job.
abstract class PrintHistoryRepository {
  /// Mengembalikan semua print job, diurutkan dari terbaru ke terlama.
  Future<List<PrintJob>> getAll();

  /// Mengembalikan print job yang difilter berdasarkan [status].
  ///
  /// Jika [status] null, mengembalikan semua job (sama dengan [getAll]).
  Future<List<PrintJob>> getFiltered(PrintJobStatus? status);

  /// Menyimpan [job] baru ke dalam riwayat.
  Future<void> insert(PrintJob job);

  /// Menghapus satu print job berdasarkan [id].
  Future<void> delete(String id);

  /// Menghapus seluruh riwayat print job.
  Future<void> deleteAll();

  /// Mengembalikan path file bytes untuk job dengan [jobId], atau null
  /// jika job tidak ditemukan atau tidak memiliki file bytes.
  Future<String?> getBytesFilePath(String jobId);
}

// ---------------------------------------------------------------------------
// Implementation
// ---------------------------------------------------------------------------

/// Implementasi [PrintHistoryRepository] yang menyimpan data via [StorageService].
class PrintHistoryRepositoryImpl implements PrintHistoryRepository {
  final StorageService _storage;

  PrintHistoryRepositoryImpl(StorageService storage) : _storage = storage;

  // -------------------------------------------------------------------------
  // Helpers
  // -------------------------------------------------------------------------

  /// Memuat list print job dari storage, diurutkan descending by timestamp.
  Future<List<PrintJob>> _load() async {
    final raw = await _storage.loadJsonList(_kPrintHistoryKey);
    final jobs = raw.map(PrintJob.fromJson).toList();
    jobs.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return jobs;
  }

  /// Menyimpan [jobs] ke storage sebagai JSON list.
  Future<void> _save(List<PrintJob> jobs) async {
    await _storage.saveJsonList(
      _kPrintHistoryKey,
      jobs.map((j) => j.toJson()).toList(),
    );
  }

  // -------------------------------------------------------------------------
  // Interface implementation
  // -------------------------------------------------------------------------

  @override
  Future<List<PrintJob>> getAll() => _load();

  @override
  Future<List<PrintJob>> getFiltered(PrintJobStatus? status) async {
    final all = await getAll();
    if (status == null) return all;
    return all.where((job) => job.status == status).toList();
  }

  @override
  Future<void> insert(PrintJob job) async {
    final jobs = await _load();
    // Prepend — newest first
    jobs.insert(0, job);
    // Enforce 200-entry cap: remove oldest entries from the end
    while (jobs.length > AppConstants.kMaxPrintHistory) {
      jobs.removeLast();
    }
    await _save(jobs);
  }

  @override
  Future<void> delete(String id) async {
    final jobs = await _load();
    jobs.removeWhere((job) => job.id == id);
    await _save(jobs);
  }

  @override
  Future<void> deleteAll() async {
    await _storage.saveJsonList(_kPrintHistoryKey, []);
  }

  @override
  Future<String?> getBytesFilePath(String jobId) async {
    final all = await getAll();
    try {
      final job = all.firstWhere((j) => j.id == jobId);
      return job.bytesFilePath;
    } on StateError {
      return null;
    }
  }
}
