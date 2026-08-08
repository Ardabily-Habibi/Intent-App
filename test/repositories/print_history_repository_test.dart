import 'package:flutter_test/flutter_test.dart';
import 'package:intent_app/repositories/print_history_repository.dart';
import 'package:intent_app/models/print_job.dart';
import 'package:intent_app/services/storage_service.dart';
import 'package:intent_app/core/constants/app_constants.dart';

// ---------------------------------------------------------------------------
// Simple in-memory StorageService for testing
// ---------------------------------------------------------------------------

class InMemoryStorageService implements StorageService {
  final Map<String, String> _strings = {};
  final Map<String, List<Map<String, dynamic>>> _lists = {};

  @override
  Future<void> saveString(String key, String value) async =>
      _strings[key] = value;

  @override
  Future<String?> loadString(String key) async => _strings[key];

  @override
  Future<void> saveJsonList(String key, List<Map<String, dynamic>> items) async =>
      _lists[key] = List.from(items);

  @override
  Future<List<Map<String, dynamic>>> loadJsonList(String key) async =>
      List.from(_lists[key] ?? []);

  @override
  Future<void> remove(String key) async {
    _strings.remove(key);
    _lists.remove(key);
  }
}

// ---------------------------------------------------------------------------
// Helper to create test PrintJob
// ---------------------------------------------------------------------------

PrintJob makeJob({
  String? id,
  PrintJobStatus status = PrintJobStatus.success,
  DateTime? timestamp,
  String? bytesFilePath,
}) =>
    PrintJob(
      id: id ?? 'test-${DateTime.now().microsecondsSinceEpoch}',
      printerName: 'Test Printer',
      printerId: 'printer-1',
      status: status,
      timestamp: timestamp ?? DateTime.now(),
      fileType: FileType.pdf,
      fileSizeBytes: 1024,
      bytesFilePath: bytesFilePath,
    );

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

void main() {
  group('PrintHistoryRepository', () {
    late InMemoryStorageService storage;
    late PrintHistoryRepository repository;

    setUp(() {
      storage = InMemoryStorageService();
      repository = PrintHistoryRepositoryImpl(storage);
    });

    test('getAll returns empty list when no history exists', () async {
      final result = await repository.getAll();
      expect(result, isEmpty);
    });

    test('insert + getAll returns inserted job', () async {
      final job = makeJob(id: 'job-1');
      await repository.insert(job);

      final result = await repository.getAll();
      expect(result, hasLength(1));
      expect(result.first.id, 'job-1');
    });

    test('insert ordering - newest first', () async {
      // Insert job A with older timestamp
      final jobA = makeJob(
        id: 'job-a',
        timestamp: DateTime(2024, 1, 1, 10, 0),
      );
      await repository.insert(jobA);

      // Insert job B with newer timestamp
      final jobB = makeJob(
        id: 'job-b',
        timestamp: DateTime(2024, 1, 1, 11, 0),
      );
      await repository.insert(jobB);

      final result = await repository.getAll();
      expect(result, hasLength(2));
      expect(result[0].id, 'job-b'); // Newest first
      expect(result[1].id, 'job-a');
    });

    test('filter by status returns only matching jobs', () async {
      final successJob = makeJob(id: 'success-1', status: PrintJobStatus.success);
      final failedJob = makeJob(id: 'failed-1', status: PrintJobStatus.failed);
      await repository.insert(successJob);
      await repository.insert(failedJob);

      final result = await repository.getFiltered(PrintJobStatus.failed);
      expect(result, hasLength(1));
      expect(result.first.id, 'failed-1');
      expect(result.first.status, PrintJobStatus.failed);
    });

    test('filter with null status returns all jobs', () async {
      final successJob = makeJob(id: 'success-1', status: PrintJobStatus.success);
      final failedJob = makeJob(id: 'failed-1', status: PrintJobStatus.failed);
      await repository.insert(successJob);
      await repository.insert(failedJob);

      final result = await repository.getFiltered(null);
      expect(result, hasLength(2));
    });

    test('delete removes single job', () async {
      final job1 = makeJob(id: 'job-1');
      final job2 = makeJob(id: 'job-2');
      await repository.insert(job1);
      await repository.insert(job2);

      await repository.delete('job-1');

      final result = await repository.getAll();
      expect(result, hasLength(1));
      expect(result.first.id, 'job-2');
    });

    test('deleteAll removes all jobs', () async {
      await repository.insert(makeJob(id: 'job-1'));
      await repository.insert(makeJob(id: 'job-2'));
      await repository.insert(makeJob(id: 'job-3'));

      await repository.deleteAll();

      final result = await repository.getAll();
      expect(result, isEmpty);
    });

    test('200-entry cap - oldest is evicted', () async {
      // Insert 201 jobs with increasing timestamps
      for (int i = 0; i < 201; i++) {
        final job = makeJob(
          id: 'job-$i',
          timestamp: DateTime(2024, 1, 1).add(Duration(minutes: i)),
        );
        await repository.insert(job);
      }

      final result = await repository.getAll();
      expect(result.length, AppConstants.kMaxPrintHistory);
      expect(result.length, 200);

      // The oldest job (job-0) should be evicted
      final ids = result.map((j) => j.id).toList();
      expect(ids, isNot(contains('job-0')));

      // The newest job (job-200) should be present
      expect(ids, contains('job-200'));
    });

    test('getBytesFilePath returns correct path for job', () async {
      final job = makeJob(
        id: 'job-with-file',
        bytesFilePath: '/path/to/file.pdf',
      );
      await repository.insert(job);

      final path = await repository.getBytesFilePath('job-with-file');
      expect(path, '/path/to/file.pdf');
    });

    test('getBytesFilePath returns null for non-existent job', () async {
      final path = await repository.getBytesFilePath('non-existent');
      expect(path, isNull);
    });

    test('getBytesFilePath returns null for job without file', () async {
      final job = makeJob(id: 'job-no-file', bytesFilePath: null);
      await repository.insert(job);

      final path = await repository.getBytesFilePath('job-no-file');
      expect(path, isNull);
    });
  });
}
