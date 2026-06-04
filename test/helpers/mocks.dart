// Shared mocks + fallback values for the cubit/widget specs (test-specs §1.2).
//
// Cubit tests mock the REPOSITORY only; reactive sources are simulated with
// test-owned StreamControllers so live updates and re-subscription are
// deterministic.
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/utils/date_range.dart';
import 'package:read_log/features/backup/data/backup_service.dart';
import 'package:read_log/features/books/domain/book.dart';
import 'package:read_log/features/books/domain/book_repository.dart';
import 'package:read_log/features/statistics/domain/statistics_repository.dart';

/// Mock of the books data contract for cubit/widget specs.
class MockBookRepository extends Mock implements BookRepository {}

/// Mock of the backup service for the [BackupCubit] specs (so the cubit's
/// state mapping is tested without real file/DB I/O).
class MockBackupService extends Mock implements BackupService {}

/// Mock of the statistics data contract for the statistics cubit specs
/// (today-total + statistics). Reactive sources are simulated with test-owned
/// `StreamController`s the specs push into.
class MockStatisticsRepository extends Mock implements StatisticsRepository {}

/// Registers fallback values for any custom types passed to `any()` in the
/// cubit specs (mocktail requirement). Call once in `setUpAll`.
void registerCommonFallbacks() {
  registerFallbackValue(
    Book(
      id: 0,
      title: '',
      author: '',
      totalPages: 1,
      startPage: 0,
      currentPage: 0,
      createdAt: DateTime(2026, 1, 1),
    ),
  );
  registerFallbackValue(DateTime(2026, 1, 1));
  registerFallbackValue(Period.day);
}
