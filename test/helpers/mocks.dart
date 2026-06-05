// Shared mocks + fallback values for the cubit/widget specs (test-specs §1.2).
//
// Cubit tests mock the REPOSITORY only; reactive sources are simulated with
// test-owned StreamControllers so live updates and re-subscription are
// deterministic.
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/database/daos/reading_entry_dao.dart';
import 'package:read_log/core/notifications/reminder_scheduler.dart';
import 'package:read_log/core/utils/date_range.dart';
import 'package:read_log/features/backup/data/backup_service.dart';
import 'package:read_log/features/books/domain/book.dart';
import 'package:read_log/features/books/domain/book_repository.dart';
import 'package:read_log/features/habits/domain/habit.dart';
import 'package:read_log/features/habits/domain/habit_repository.dart';
import 'package:read_log/features/reader/domain/reader_book.dart';
import 'package:read_log/features/reader/domain/reader_repository.dart';
import 'package:read_log/features/reader/domain/reader_settings.dart';
import 'package:read_log/features/reader/domain/reader_settings_store.dart';
import 'package:read_log/features/statistics/domain/statistics_repository.dart';

/// Mock of the books data contract for cubit/widget specs.
class MockBookRepository extends Mock implements BookRepository {}

/// Mock of the per-book notification seam (SP-H4) for the reminder cubit /
/// repository-delete specs — so permission/schedule/cancel calls are verified
/// without the real plugin.
class MockReminderScheduler extends Mock implements ReminderScheduler {}

/// Mock of the habits data contract for the habit cubit/widget specs. Reactive
/// sources are simulated with test-owned `StreamController`s.
class MockHabitRepository extends Mock implements HabitRepository {}

/// Mock of [ReadingEntryDao] so the [HabitsCubit]'s **one** shared per-day
/// totals stream can be driven by a test-owned controller (no real Drift).
class MockReadingEntryDao extends Mock implements ReadingEntryDao {}

/// Mock of the backup service for the [BackupCubit] specs (so the cubit's
/// state mapping is tested without real file/DB I/O).
class MockBackupService extends Mock implements BackupService {}

/// Mock of the statistics data contract for the statistics cubit specs
/// (today-total + statistics). Reactive sources are simulated with test-owned
/// `StreamController`s the specs push into.
class MockStatisticsRepository extends Mock implements StatisticsRepository {}

/// Mock of the reader data contract (sp-r6) — interface-only (AC-R19): the
/// reader cubit specs verify load/read-bytes/bookmark-persist without Drift.
class MockReaderRepository extends Mock implements ReaderRepository {}

/// Mock of the reader-settings store (sp-r6) — the global+per-book settings
/// seam, mocked so settings live/persist specs run without a real DAO.
class MockReaderSettingsStore extends Mock implements ReaderSettingsStore {}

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
  registerFallbackValue(
    DateRange(DateTime(2026, 1, 1), DateTime(2026, 1, 21)),
  );
  registerFallbackValue(HabitType.yesno);
  registerFallbackValue(
    Habit(
      id: 0,
      name: '',
      type: HabitType.yesno,
      createdAt: DateTime(2026, 1, 1),
    ),
  );
  registerFallbackValue(
    const ReaderBook(
      id: 0,
      title: '',
      author: '',
      filePath: 'x.fb2',
      totalChars: 0,
      bookmarkOffset: 0,
    ),
  );
  registerFallbackValue(ReaderSettings.defaults);
}
