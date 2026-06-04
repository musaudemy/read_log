// DI specs (test-specs §11 TC-NF-002 / SP-03 AC5): get_it resolves the DB,
// DAOs and repositories as singletons over one in-memory database.
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/database/app_database.dart';
import 'package:read_log/core/database/daos/book_dao.dart';
import 'package:read_log/core/database/daos/reading_entry_dao.dart';
import 'package:read_log/core/di/locator.dart';
import 'package:read_log/features/books/domain/book_repository.dart';
import 'package:read_log/features/statistics/domain/statistics_repository.dart';

import '../../helpers/db_harness.dart';

void main() {
  late AppDatabase db;

  setUp(() async {
    db = newTestDatabase();
    await getIt.reset();
    // Inject the in-memory DB so we exercise registration without path_provider.
    await configureDependencies(database: db);
  });

  tearDown(() async {
    await getIt.reset();
    await db.close();
  });

  test('TC-NF-002 resolves DB, DAOs, repositories', () {
    expect(getIt<AppDatabase>(), isNotNull);
    expect(getIt<BookDao>(), isNotNull);
    expect(getIt<ReadingEntryDao>(), isNotNull);
    expect(getIt<BookRepository>(), isNotNull);
    expect(getIt<StatisticsRepository>(), isNotNull);
  });

  test('TC-NF-002 repositories + DB are singletons (identical on re-resolve)',
      () {
    expect(identical(getIt<AppDatabase>(), getIt<AppDatabase>()), isTrue);
    expect(identical(getIt<BookRepository>(), getIt<BookRepository>()), isTrue);
    expect(
      identical(getIt<StatisticsRepository>(), getIt<StatisticsRepository>()),
      isTrue,
    );
    // DAOs come from the same DB instance.
    expect(identical(getIt<AppDatabase>(), db), isTrue);
  });
}
