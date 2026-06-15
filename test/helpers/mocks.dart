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
import 'package:read_log/features/reader/domain/bookmarks_repository.dart';
import 'package:read_log/features/reader/domain/highlight.dart';
import 'package:read_log/features/reader/domain/reader_action.dart';
import 'package:read_log/features/reader/domain/reader_book.dart';
import 'package:read_log/features/reader/domain/reader_controls_config.dart';
import 'package:read_log/features/reader/domain/reader_controls_store.dart';
import 'package:read_log/features/reader/domain/reader_repository.dart';
import 'package:read_log/features/reader/domain/reader_settings.dart';
import 'package:read_log/features/reader/domain/reader_settings_store.dart';
import 'package:read_log/features/reader/domain/user_bookmark.dart';
import 'package:read_log/features/statistics/domain/statistics_repository.dart';

/// Mock of the books data contract for cubit/widget specs.
///
/// mocktail auto-implements every interface method, so the v3 quick-action
/// additions `markFinished(int, {DateTime now})` and `updateMetadata(int,
/// {title, author, seriesName, seriesIndex})` are mockable with no extra body.
/// `markFinished`'s `now` is matched via `any(named: 'now')` — the `DateTime`
/// fallback is registered in [registerCommonFallbacks]; `updateMetadata`'s
/// args are `int`/`String?` primitives needing no fallback.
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

/// Mock of the reading-controls store (Epic A) — the global controls-config
/// seam, mocked so the dispatcher/volume/brightness specs run without a real
/// DAO. Interface-only (ADR-A2).
class MockReaderControlsStore extends Mock implements ReaderControlsStore {}

/// A [MockReaderControlsStore] pre-stubbed for the common reader-cubit specs:
/// `watch()` yields [config] (default: [ReaderControlsConfig.defaults]) and
/// `save()` is a no-op. Lets the existing reader cubit/widget tests construct a
/// `ReaderCubit` with a working controls seam in one line. Pass [config] (or push
/// onto the returned controller via [MockReaderControlsStore] directly) to drive
/// a non-default brightness / tap map.
MockReaderControlsStore stubbedControlsStore({ReaderControlsConfig? config}) {
  final store = MockReaderControlsStore();
  when(() => store.watch()).thenAnswer(
    (_) => Stream.value(config ?? ReaderControlsConfig.defaults()),
  );
  when(() => store.save(any())).thenAnswer((_) async {});
  return store;
}

/// Mock of the bookmarks + highlights persistence contract (Epic C / ADR-C2/C3)
/// — interface-only: the reader cubit specs verify create/delete/jump without a
/// real DAO. The `watchBookmarks`/`watchHighlights` streams are simulated with
/// test-owned `StreamController`s so live updates + re-subscription are
/// deterministic (mirror `settingsCtrl`).
class MockBookmarksRepository extends Mock implements BookmarksRepository {}

/// A [MockBookmarksRepository] pre-stubbed for the common reader cubit/widget
/// specs: both watch streams yield a single empty list (so a `ReaderLoaded`
/// carries `bookmarks: []` / `highlights: []`) and every write is a no-op. Lets
/// the existing reader tests construct a `ReaderCubit` with a working bookmarks
/// seam in one line. Specs that exercise bookmarks build their own mock with
/// `StreamController`-backed watches.
MockBookmarksRepository stubbedBookmarksRepository() {
  final repo = MockBookmarksRepository();
  when(() => repo.watchBookmarks(any()))
      .thenAnswer((_) => Stream.value(const <UserBookmark>[]));
  when(() => repo.watchHighlights(any()))
      .thenAnswer((_) => Stream.value(const <Highlight>[]));
  when(() => repo.addBookmark(any(), any(), any(), any()))
      .thenAnswer((_) async {});
  when(() => repo.addHighlight(any(), any(), any(), any(), any(), any()))
      .thenAnswer((_) async {});
  when(() => repo.deleteBookmark(any())).thenAnswer((_) async {});
  when(() => repo.deleteHighlight(any())).thenAnswer((_) async {});
  return repo;
}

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
  // Epic A: the controls-config + action types passed via `any()` in the
  // dispatcher/store specs.
  registerFallbackValue(ReaderControlsConfig.defaults());
  registerFallbackValue(ReaderAction.none);
  // Epic C: the bookmark/highlight value objects passed via `any()` in the sheet
  // jump/delete specs (`jumpToBookmark(any())` etc.).
  registerFallbackValue(
    UserBookmark(
      id: 0,
      bookId: 0,
      charOffset: 0,
      title: '',
      createdAt: DateTime(2026, 1, 1),
    ),
  );
  registerFallbackValue(
    Highlight(
      id: 0,
      bookId: 0,
      startOffset: 0,
      endOffset: 1,
      colorId: 0,
      snippet: '',
      createdAt: DateTime(2026, 1, 1),
    ),
  );
}
