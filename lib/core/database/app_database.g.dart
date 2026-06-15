// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $BooksTable extends Books with TableInfo<$BooksTable, BookRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $BooksTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
      'id', aliasedName, false,
      hasAutoIncrement: true,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'));
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
      'title', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _authorMeta = const VerificationMeta('author');
  @override
  late final GeneratedColumn<String> author = GeneratedColumn<String>(
      'author', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultValue: const Constant(''));
  static const VerificationMeta _totalPagesMeta =
      const VerificationMeta('totalPages');
  @override
  late final GeneratedColumn<int> totalPages = GeneratedColumn<int>(
      'total_pages', aliasedName, false,
      type: DriftSqlType.int, requiredDuringInsert: true);
  static const VerificationMeta _startPageMeta =
      const VerificationMeta('startPage');
  @override
  late final GeneratedColumn<int> startPage = GeneratedColumn<int>(
      'start_page', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultValue: const Constant(0));
  static const VerificationMeta _currentPageMeta =
      const VerificationMeta('currentPage');
  @override
  late final GeneratedColumn<int> currentPage = GeneratedColumn<int>(
      'current_page', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultValue: const Constant(0));
  static const VerificationMeta _createdAtMeta =
      const VerificationMeta('createdAt');
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
      'created_at', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  static const VerificationMeta _finishedAtMeta =
      const VerificationMeta('finishedAt');
  @override
  late final GeneratedColumn<DateTime> finishedAt = GeneratedColumn<DateTime>(
      'finished_at', aliasedName, true,
      type: DriftSqlType.dateTime, requiredDuringInsert: false);
  static const VerificationMeta _categoryIdMeta =
      const VerificationMeta('categoryId');
  @override
  late final GeneratedColumn<int> categoryId = GeneratedColumn<int>(
      'category_id', aliasedName, true,
      type: DriftSqlType.int, requiredDuringInsert: false);
  static const VerificationMeta _reminderEnabledMeta =
      const VerificationMeta('reminderEnabled');
  @override
  late final GeneratedColumn<bool> reminderEnabled = GeneratedColumn<bool>(
      'reminder_enabled', aliasedName, false,
      type: DriftSqlType.bool,
      requiredDuringInsert: false,
      defaultConstraints: GeneratedColumn.constraintIsAlways(
          'CHECK ("reminder_enabled" IN (0, 1))'),
      defaultValue: const Constant(false));
  static const VerificationMeta _reminderTimeMeta =
      const VerificationMeta('reminderTime');
  @override
  late final GeneratedColumn<String> reminderTime = GeneratedColumn<String>(
      'reminder_time', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _uuidMeta = const VerificationMeta('uuid');
  @override
  late final GeneratedColumn<String> uuid = GeneratedColumn<String>(
      'uuid', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _formatMeta = const VerificationMeta('format');
  @override
  late final GeneratedColumn<String> format = GeneratedColumn<String>(
      'format', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultValue: const Constant('fb2'));
  static const VerificationMeta _filePathMeta =
      const VerificationMeta('filePath');
  @override
  late final GeneratedColumn<String> filePath = GeneratedColumn<String>(
      'file_path', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _fileHashMeta =
      const VerificationMeta('fileHash');
  @override
  late final GeneratedColumn<String> fileHash = GeneratedColumn<String>(
      'file_hash', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _totalCharsMeta =
      const VerificationMeta('totalChars');
  @override
  late final GeneratedColumn<int> totalChars = GeneratedColumn<int>(
      'total_chars', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultValue: const Constant(0));
  static const VerificationMeta _seriesNameMeta =
      const VerificationMeta('seriesName');
  @override
  late final GeneratedColumn<String> seriesName = GeneratedColumn<String>(
      'series_name', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _seriesIndexMeta =
      const VerificationMeta('seriesIndex');
  @override
  late final GeneratedColumn<String> seriesIndex = GeneratedColumn<String>(
      'series_index', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _bookmarkOffsetMeta =
      const VerificationMeta('bookmarkOffset');
  @override
  late final GeneratedColumn<int> bookmarkOffset = GeneratedColumn<int>(
      'bookmark_offset', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultValue: const Constant(0));
  static const VerificationMeta _confirmedOffsetMeta =
      const VerificationMeta('confirmedOffset');
  @override
  late final GeneratedColumn<int> confirmedOffset = GeneratedColumn<int>(
      'confirmed_offset', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultValue: const Constant(0));
  @override
  List<GeneratedColumn> get $columns => [
        id,
        title,
        author,
        totalPages,
        startPage,
        currentPage,
        createdAt,
        finishedAt,
        categoryId,
        reminderEnabled,
        reminderTime,
        uuid,
        format,
        filePath,
        fileHash,
        totalChars,
        seriesName,
        seriesIndex,
        bookmarkOffset,
        confirmedOffset
      ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'books';
  @override
  VerificationContext validateIntegrity(Insertable<BookRow> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('title')) {
      context.handle(
          _titleMeta, title.isAcceptableOrUnknown(data['title']!, _titleMeta));
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('author')) {
      context.handle(_authorMeta,
          author.isAcceptableOrUnknown(data['author']!, _authorMeta));
    }
    if (data.containsKey('total_pages')) {
      context.handle(
          _totalPagesMeta,
          totalPages.isAcceptableOrUnknown(
              data['total_pages']!, _totalPagesMeta));
    } else if (isInserting) {
      context.missing(_totalPagesMeta);
    }
    if (data.containsKey('start_page')) {
      context.handle(_startPageMeta,
          startPage.isAcceptableOrUnknown(data['start_page']!, _startPageMeta));
    }
    if (data.containsKey('current_page')) {
      context.handle(
          _currentPageMeta,
          currentPage.isAcceptableOrUnknown(
              data['current_page']!, _currentPageMeta));
    }
    if (data.containsKey('created_at')) {
      context.handle(_createdAtMeta,
          createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta));
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('finished_at')) {
      context.handle(
          _finishedAtMeta,
          finishedAt.isAcceptableOrUnknown(
              data['finished_at']!, _finishedAtMeta));
    }
    if (data.containsKey('category_id')) {
      context.handle(
          _categoryIdMeta,
          categoryId.isAcceptableOrUnknown(
              data['category_id']!, _categoryIdMeta));
    }
    if (data.containsKey('reminder_enabled')) {
      context.handle(
          _reminderEnabledMeta,
          reminderEnabled.isAcceptableOrUnknown(
              data['reminder_enabled']!, _reminderEnabledMeta));
    }
    if (data.containsKey('reminder_time')) {
      context.handle(
          _reminderTimeMeta,
          reminderTime.isAcceptableOrUnknown(
              data['reminder_time']!, _reminderTimeMeta));
    }
    if (data.containsKey('uuid')) {
      context.handle(
          _uuidMeta, uuid.isAcceptableOrUnknown(data['uuid']!, _uuidMeta));
    }
    if (data.containsKey('format')) {
      context.handle(_formatMeta,
          format.isAcceptableOrUnknown(data['format']!, _formatMeta));
    }
    if (data.containsKey('file_path')) {
      context.handle(_filePathMeta,
          filePath.isAcceptableOrUnknown(data['file_path']!, _filePathMeta));
    }
    if (data.containsKey('file_hash')) {
      context.handle(_fileHashMeta,
          fileHash.isAcceptableOrUnknown(data['file_hash']!, _fileHashMeta));
    }
    if (data.containsKey('total_chars')) {
      context.handle(
          _totalCharsMeta,
          totalChars.isAcceptableOrUnknown(
              data['total_chars']!, _totalCharsMeta));
    }
    if (data.containsKey('series_name')) {
      context.handle(
          _seriesNameMeta,
          seriesName.isAcceptableOrUnknown(
              data['series_name']!, _seriesNameMeta));
    }
    if (data.containsKey('series_index')) {
      context.handle(
          _seriesIndexMeta,
          seriesIndex.isAcceptableOrUnknown(
              data['series_index']!, _seriesIndexMeta));
    }
    if (data.containsKey('bookmark_offset')) {
      context.handle(
          _bookmarkOffsetMeta,
          bookmarkOffset.isAcceptableOrUnknown(
              data['bookmark_offset']!, _bookmarkOffsetMeta));
    }
    if (data.containsKey('confirmed_offset')) {
      context.handle(
          _confirmedOffsetMeta,
          confirmedOffset.isAcceptableOrUnknown(
              data['confirmed_offset']!, _confirmedOffsetMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  BookRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return BookRow(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      title: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}title'])!,
      author: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}author'])!,
      totalPages: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}total_pages'])!,
      startPage: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}start_page'])!,
      currentPage: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}current_page'])!,
      createdAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}created_at'])!,
      finishedAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}finished_at']),
      categoryId: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}category_id']),
      reminderEnabled: attachedDatabase.typeMapping
          .read(DriftSqlType.bool, data['${effectivePrefix}reminder_enabled'])!,
      reminderTime: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}reminder_time']),
      uuid: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}uuid']),
      format: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}format'])!,
      filePath: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}file_path']),
      fileHash: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}file_hash']),
      totalChars: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}total_chars'])!,
      seriesName: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}series_name']),
      seriesIndex: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}series_index']),
      bookmarkOffset: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}bookmark_offset'])!,
      confirmedOffset: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}confirmed_offset'])!,
    );
  }

  @override
  $BooksTable createAlias(String alias) {
    return $BooksTable(attachedDatabase, alias);
  }
}

class BookRow extends DataClass implements Insertable<BookRow> {
  /// Surrogate primary key.
  final int id;

  /// Book title (required, non-empty enforced at the form / cubit layer).
  final String title;

  /// Author; optional, defaults to empty string.
  final String author;

  /// Total page count. Business rule `> 0` is enforced at the form layer; the
  /// DB keeps it a plain non-null int.
  final int totalPages;

  /// Baseline page the reader started from (not counted as read). Defaults 0.
  final int startPage;

  /// Current page reached. INVARIANT: `max(startPage, latest endPage)`.
  final int currentPage;

  /// When the book row was created.
  final DateTime createdAt;

  /// When the book was finished (`currentPage >= totalPages`); null while
  /// active. Set *and* cleared by the transactional write path (AC-17 / F2).
  final DateTime? finishedAt;

  /// Forward-compatible category hook (parent "Resolved Decisions"). Always
  /// `null` this iteration — no `Categories` table yet; null = uncategorized.
  /// Pre-added so the future category feature is a pure additive change.
  final int? categoryId;

  /// Whether a daily "log your progress" reminder is scheduled for this book.
  /// Declared `withDefault(false)` so the v1→v2 `ALTER TABLE ADD COLUMN`
  /// backfills existing rows (a NOT NULL add without a default would fail on a
  /// non-empty table — Eng A-4.2).
  final bool reminderEnabled;

  /// The reminder fire time as canonical zero-padded 24-hour `HH:mm` local;
  /// `null` whenever [reminderEnabled] is false.
  final String? reminderTime;

  /// Client-generated **UUID v4** sync identity (ADR-7). Nullable in the column
  /// definition so the migration can add it then backfill via the id seam before
  /// applying the UNIQUE index; always non-null in practice (set on insert /
  /// backfilled on upgrade). Tracked for a future backend without a schema break.
  final String? uuid;

  /// Book source format: `'fb2'` for imported FB2 books (the default for new
  /// rows). The v2→v3 migration stamps pre-existing manual rows as `'legacy'`
  /// (no file, read-only) so they stay fully trackable (AC-MIGRATE-COMPAT).
  final String format;

  /// Relative path (under `<appDocs>/books/`) to the imported `.fb2` file, or
  /// `null` for a legacy book with no backing file. Stored relative so a moved
  /// app sandbox still resolves (sp-r3 owns the copy/resolve).
  final String? filePath;

  /// sha256 content hash of the imported file, used to dedupe re-imports of the
  /// same bytes (AC-R3). `null` for legacy books.
  final String? fileHash;

  /// Total character count of the parsed FB2 body — the content-stable unit the
  /// synthetic-page engine derives `totalPages` from (`ceil(totalChars /
  /// pageSize)`, ADR-2). Defaults 0 (legacy / not-yet-parsed); populated by the
  /// importer, never hand-entered (AC-R6).
  final int totalChars;

  /// Series name from FB2 `<sequence name=…>`, or `null` if the book is not part
  /// of a series.
  final String? seriesName;

  /// Series index from FB2 `<sequence number=…>`, stored as TEXT to preserve odd
  /// values (e.g. `"2.5"`); `null` when there is no series.
  final String? seriesIndex;

  /// **Resume bookmark** as a CHAR OFFSET into the book (ADR-4 / C4). Follows the
  /// current scroll position (incl. peeks); controls only "reopen here". Stored
  /// as a char offset (device-independent — a `pageSize` tune never invalidates
  /// it). Defaults 0 (start of book).
  final int bookmarkOffset;

  /// **Confirmed progress** as a CHAR OFFSET (ADR-3 / C4): the furthest *read*
  /// position that drives stats. Monotonic up-only (sp-r7). Decoupled from
  /// [bookmarkOffset] so peeking ahead never inflates progress. Defaults 0.
  final int confirmedOffset;
  const BookRow(
      {required this.id,
      required this.title,
      required this.author,
      required this.totalPages,
      required this.startPage,
      required this.currentPage,
      required this.createdAt,
      this.finishedAt,
      this.categoryId,
      required this.reminderEnabled,
      this.reminderTime,
      this.uuid,
      required this.format,
      this.filePath,
      this.fileHash,
      required this.totalChars,
      this.seriesName,
      this.seriesIndex,
      required this.bookmarkOffset,
      required this.confirmedOffset});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['title'] = Variable<String>(title);
    map['author'] = Variable<String>(author);
    map['total_pages'] = Variable<int>(totalPages);
    map['start_page'] = Variable<int>(startPage);
    map['current_page'] = Variable<int>(currentPage);
    map['created_at'] = Variable<DateTime>(createdAt);
    if (!nullToAbsent || finishedAt != null) {
      map['finished_at'] = Variable<DateTime>(finishedAt);
    }
    if (!nullToAbsent || categoryId != null) {
      map['category_id'] = Variable<int>(categoryId);
    }
    map['reminder_enabled'] = Variable<bool>(reminderEnabled);
    if (!nullToAbsent || reminderTime != null) {
      map['reminder_time'] = Variable<String>(reminderTime);
    }
    if (!nullToAbsent || uuid != null) {
      map['uuid'] = Variable<String>(uuid);
    }
    map['format'] = Variable<String>(format);
    if (!nullToAbsent || filePath != null) {
      map['file_path'] = Variable<String>(filePath);
    }
    if (!nullToAbsent || fileHash != null) {
      map['file_hash'] = Variable<String>(fileHash);
    }
    map['total_chars'] = Variable<int>(totalChars);
    if (!nullToAbsent || seriesName != null) {
      map['series_name'] = Variable<String>(seriesName);
    }
    if (!nullToAbsent || seriesIndex != null) {
      map['series_index'] = Variable<String>(seriesIndex);
    }
    map['bookmark_offset'] = Variable<int>(bookmarkOffset);
    map['confirmed_offset'] = Variable<int>(confirmedOffset);
    return map;
  }

  BooksCompanion toCompanion(bool nullToAbsent) {
    return BooksCompanion(
      id: Value(id),
      title: Value(title),
      author: Value(author),
      totalPages: Value(totalPages),
      startPage: Value(startPage),
      currentPage: Value(currentPage),
      createdAt: Value(createdAt),
      finishedAt: finishedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(finishedAt),
      categoryId: categoryId == null && nullToAbsent
          ? const Value.absent()
          : Value(categoryId),
      reminderEnabled: Value(reminderEnabled),
      reminderTime: reminderTime == null && nullToAbsent
          ? const Value.absent()
          : Value(reminderTime),
      uuid: uuid == null && nullToAbsent ? const Value.absent() : Value(uuid),
      format: Value(format),
      filePath: filePath == null && nullToAbsent
          ? const Value.absent()
          : Value(filePath),
      fileHash: fileHash == null && nullToAbsent
          ? const Value.absent()
          : Value(fileHash),
      totalChars: Value(totalChars),
      seriesName: seriesName == null && nullToAbsent
          ? const Value.absent()
          : Value(seriesName),
      seriesIndex: seriesIndex == null && nullToAbsent
          ? const Value.absent()
          : Value(seriesIndex),
      bookmarkOffset: Value(bookmarkOffset),
      confirmedOffset: Value(confirmedOffset),
    );
  }

  factory BookRow.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return BookRow(
      id: serializer.fromJson<int>(json['id']),
      title: serializer.fromJson<String>(json['title']),
      author: serializer.fromJson<String>(json['author']),
      totalPages: serializer.fromJson<int>(json['totalPages']),
      startPage: serializer.fromJson<int>(json['startPage']),
      currentPage: serializer.fromJson<int>(json['currentPage']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      finishedAt: serializer.fromJson<DateTime?>(json['finishedAt']),
      categoryId: serializer.fromJson<int?>(json['categoryId']),
      reminderEnabled: serializer.fromJson<bool>(json['reminderEnabled']),
      reminderTime: serializer.fromJson<String?>(json['reminderTime']),
      uuid: serializer.fromJson<String?>(json['uuid']),
      format: serializer.fromJson<String>(json['format']),
      filePath: serializer.fromJson<String?>(json['filePath']),
      fileHash: serializer.fromJson<String?>(json['fileHash']),
      totalChars: serializer.fromJson<int>(json['totalChars']),
      seriesName: serializer.fromJson<String?>(json['seriesName']),
      seriesIndex: serializer.fromJson<String?>(json['seriesIndex']),
      bookmarkOffset: serializer.fromJson<int>(json['bookmarkOffset']),
      confirmedOffset: serializer.fromJson<int>(json['confirmedOffset']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'title': serializer.toJson<String>(title),
      'author': serializer.toJson<String>(author),
      'totalPages': serializer.toJson<int>(totalPages),
      'startPage': serializer.toJson<int>(startPage),
      'currentPage': serializer.toJson<int>(currentPage),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'finishedAt': serializer.toJson<DateTime?>(finishedAt),
      'categoryId': serializer.toJson<int?>(categoryId),
      'reminderEnabled': serializer.toJson<bool>(reminderEnabled),
      'reminderTime': serializer.toJson<String?>(reminderTime),
      'uuid': serializer.toJson<String?>(uuid),
      'format': serializer.toJson<String>(format),
      'filePath': serializer.toJson<String?>(filePath),
      'fileHash': serializer.toJson<String?>(fileHash),
      'totalChars': serializer.toJson<int>(totalChars),
      'seriesName': serializer.toJson<String?>(seriesName),
      'seriesIndex': serializer.toJson<String?>(seriesIndex),
      'bookmarkOffset': serializer.toJson<int>(bookmarkOffset),
      'confirmedOffset': serializer.toJson<int>(confirmedOffset),
    };
  }

  BookRow copyWith(
          {int? id,
          String? title,
          String? author,
          int? totalPages,
          int? startPage,
          int? currentPage,
          DateTime? createdAt,
          Value<DateTime?> finishedAt = const Value.absent(),
          Value<int?> categoryId = const Value.absent(),
          bool? reminderEnabled,
          Value<String?> reminderTime = const Value.absent(),
          Value<String?> uuid = const Value.absent(),
          String? format,
          Value<String?> filePath = const Value.absent(),
          Value<String?> fileHash = const Value.absent(),
          int? totalChars,
          Value<String?> seriesName = const Value.absent(),
          Value<String?> seriesIndex = const Value.absent(),
          int? bookmarkOffset,
          int? confirmedOffset}) =>
      BookRow(
        id: id ?? this.id,
        title: title ?? this.title,
        author: author ?? this.author,
        totalPages: totalPages ?? this.totalPages,
        startPage: startPage ?? this.startPage,
        currentPage: currentPage ?? this.currentPage,
        createdAt: createdAt ?? this.createdAt,
        finishedAt: finishedAt.present ? finishedAt.value : this.finishedAt,
        categoryId: categoryId.present ? categoryId.value : this.categoryId,
        reminderEnabled: reminderEnabled ?? this.reminderEnabled,
        reminderTime:
            reminderTime.present ? reminderTime.value : this.reminderTime,
        uuid: uuid.present ? uuid.value : this.uuid,
        format: format ?? this.format,
        filePath: filePath.present ? filePath.value : this.filePath,
        fileHash: fileHash.present ? fileHash.value : this.fileHash,
        totalChars: totalChars ?? this.totalChars,
        seriesName: seriesName.present ? seriesName.value : this.seriesName,
        seriesIndex: seriesIndex.present ? seriesIndex.value : this.seriesIndex,
        bookmarkOffset: bookmarkOffset ?? this.bookmarkOffset,
        confirmedOffset: confirmedOffset ?? this.confirmedOffset,
      );
  BookRow copyWithCompanion(BooksCompanion data) {
    return BookRow(
      id: data.id.present ? data.id.value : this.id,
      title: data.title.present ? data.title.value : this.title,
      author: data.author.present ? data.author.value : this.author,
      totalPages:
          data.totalPages.present ? data.totalPages.value : this.totalPages,
      startPage: data.startPage.present ? data.startPage.value : this.startPage,
      currentPage:
          data.currentPage.present ? data.currentPage.value : this.currentPage,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      finishedAt:
          data.finishedAt.present ? data.finishedAt.value : this.finishedAt,
      categoryId:
          data.categoryId.present ? data.categoryId.value : this.categoryId,
      reminderEnabled: data.reminderEnabled.present
          ? data.reminderEnabled.value
          : this.reminderEnabled,
      reminderTime: data.reminderTime.present
          ? data.reminderTime.value
          : this.reminderTime,
      uuid: data.uuid.present ? data.uuid.value : this.uuid,
      format: data.format.present ? data.format.value : this.format,
      filePath: data.filePath.present ? data.filePath.value : this.filePath,
      fileHash: data.fileHash.present ? data.fileHash.value : this.fileHash,
      totalChars:
          data.totalChars.present ? data.totalChars.value : this.totalChars,
      seriesName:
          data.seriesName.present ? data.seriesName.value : this.seriesName,
      seriesIndex:
          data.seriesIndex.present ? data.seriesIndex.value : this.seriesIndex,
      bookmarkOffset: data.bookmarkOffset.present
          ? data.bookmarkOffset.value
          : this.bookmarkOffset,
      confirmedOffset: data.confirmedOffset.present
          ? data.confirmedOffset.value
          : this.confirmedOffset,
    );
  }

  @override
  String toString() {
    return (StringBuffer('BookRow(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('author: $author, ')
          ..write('totalPages: $totalPages, ')
          ..write('startPage: $startPage, ')
          ..write('currentPage: $currentPage, ')
          ..write('createdAt: $createdAt, ')
          ..write('finishedAt: $finishedAt, ')
          ..write('categoryId: $categoryId, ')
          ..write('reminderEnabled: $reminderEnabled, ')
          ..write('reminderTime: $reminderTime, ')
          ..write('uuid: $uuid, ')
          ..write('format: $format, ')
          ..write('filePath: $filePath, ')
          ..write('fileHash: $fileHash, ')
          ..write('totalChars: $totalChars, ')
          ..write('seriesName: $seriesName, ')
          ..write('seriesIndex: $seriesIndex, ')
          ..write('bookmarkOffset: $bookmarkOffset, ')
          ..write('confirmedOffset: $confirmedOffset')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
      id,
      title,
      author,
      totalPages,
      startPage,
      currentPage,
      createdAt,
      finishedAt,
      categoryId,
      reminderEnabled,
      reminderTime,
      uuid,
      format,
      filePath,
      fileHash,
      totalChars,
      seriesName,
      seriesIndex,
      bookmarkOffset,
      confirmedOffset);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is BookRow &&
          other.id == this.id &&
          other.title == this.title &&
          other.author == this.author &&
          other.totalPages == this.totalPages &&
          other.startPage == this.startPage &&
          other.currentPage == this.currentPage &&
          other.createdAt == this.createdAt &&
          other.finishedAt == this.finishedAt &&
          other.categoryId == this.categoryId &&
          other.reminderEnabled == this.reminderEnabled &&
          other.reminderTime == this.reminderTime &&
          other.uuid == this.uuid &&
          other.format == this.format &&
          other.filePath == this.filePath &&
          other.fileHash == this.fileHash &&
          other.totalChars == this.totalChars &&
          other.seriesName == this.seriesName &&
          other.seriesIndex == this.seriesIndex &&
          other.bookmarkOffset == this.bookmarkOffset &&
          other.confirmedOffset == this.confirmedOffset);
}

class BooksCompanion extends UpdateCompanion<BookRow> {
  final Value<int> id;
  final Value<String> title;
  final Value<String> author;
  final Value<int> totalPages;
  final Value<int> startPage;
  final Value<int> currentPage;
  final Value<DateTime> createdAt;
  final Value<DateTime?> finishedAt;
  final Value<int?> categoryId;
  final Value<bool> reminderEnabled;
  final Value<String?> reminderTime;
  final Value<String?> uuid;
  final Value<String> format;
  final Value<String?> filePath;
  final Value<String?> fileHash;
  final Value<int> totalChars;
  final Value<String?> seriesName;
  final Value<String?> seriesIndex;
  final Value<int> bookmarkOffset;
  final Value<int> confirmedOffset;
  const BooksCompanion({
    this.id = const Value.absent(),
    this.title = const Value.absent(),
    this.author = const Value.absent(),
    this.totalPages = const Value.absent(),
    this.startPage = const Value.absent(),
    this.currentPage = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.finishedAt = const Value.absent(),
    this.categoryId = const Value.absent(),
    this.reminderEnabled = const Value.absent(),
    this.reminderTime = const Value.absent(),
    this.uuid = const Value.absent(),
    this.format = const Value.absent(),
    this.filePath = const Value.absent(),
    this.fileHash = const Value.absent(),
    this.totalChars = const Value.absent(),
    this.seriesName = const Value.absent(),
    this.seriesIndex = const Value.absent(),
    this.bookmarkOffset = const Value.absent(),
    this.confirmedOffset = const Value.absent(),
  });
  BooksCompanion.insert({
    this.id = const Value.absent(),
    required String title,
    this.author = const Value.absent(),
    required int totalPages,
    this.startPage = const Value.absent(),
    this.currentPage = const Value.absent(),
    required DateTime createdAt,
    this.finishedAt = const Value.absent(),
    this.categoryId = const Value.absent(),
    this.reminderEnabled = const Value.absent(),
    this.reminderTime = const Value.absent(),
    this.uuid = const Value.absent(),
    this.format = const Value.absent(),
    this.filePath = const Value.absent(),
    this.fileHash = const Value.absent(),
    this.totalChars = const Value.absent(),
    this.seriesName = const Value.absent(),
    this.seriesIndex = const Value.absent(),
    this.bookmarkOffset = const Value.absent(),
    this.confirmedOffset = const Value.absent(),
  })  : title = Value(title),
        totalPages = Value(totalPages),
        createdAt = Value(createdAt);
  static Insertable<BookRow> custom({
    Expression<int>? id,
    Expression<String>? title,
    Expression<String>? author,
    Expression<int>? totalPages,
    Expression<int>? startPage,
    Expression<int>? currentPage,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? finishedAt,
    Expression<int>? categoryId,
    Expression<bool>? reminderEnabled,
    Expression<String>? reminderTime,
    Expression<String>? uuid,
    Expression<String>? format,
    Expression<String>? filePath,
    Expression<String>? fileHash,
    Expression<int>? totalChars,
    Expression<String>? seriesName,
    Expression<String>? seriesIndex,
    Expression<int>? bookmarkOffset,
    Expression<int>? confirmedOffset,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (title != null) 'title': title,
      if (author != null) 'author': author,
      if (totalPages != null) 'total_pages': totalPages,
      if (startPage != null) 'start_page': startPage,
      if (currentPage != null) 'current_page': currentPage,
      if (createdAt != null) 'created_at': createdAt,
      if (finishedAt != null) 'finished_at': finishedAt,
      if (categoryId != null) 'category_id': categoryId,
      if (reminderEnabled != null) 'reminder_enabled': reminderEnabled,
      if (reminderTime != null) 'reminder_time': reminderTime,
      if (uuid != null) 'uuid': uuid,
      if (format != null) 'format': format,
      if (filePath != null) 'file_path': filePath,
      if (fileHash != null) 'file_hash': fileHash,
      if (totalChars != null) 'total_chars': totalChars,
      if (seriesName != null) 'series_name': seriesName,
      if (seriesIndex != null) 'series_index': seriesIndex,
      if (bookmarkOffset != null) 'bookmark_offset': bookmarkOffset,
      if (confirmedOffset != null) 'confirmed_offset': confirmedOffset,
    });
  }

  BooksCompanion copyWith(
      {Value<int>? id,
      Value<String>? title,
      Value<String>? author,
      Value<int>? totalPages,
      Value<int>? startPage,
      Value<int>? currentPage,
      Value<DateTime>? createdAt,
      Value<DateTime?>? finishedAt,
      Value<int?>? categoryId,
      Value<bool>? reminderEnabled,
      Value<String?>? reminderTime,
      Value<String?>? uuid,
      Value<String>? format,
      Value<String?>? filePath,
      Value<String?>? fileHash,
      Value<int>? totalChars,
      Value<String?>? seriesName,
      Value<String?>? seriesIndex,
      Value<int>? bookmarkOffset,
      Value<int>? confirmedOffset}) {
    return BooksCompanion(
      id: id ?? this.id,
      title: title ?? this.title,
      author: author ?? this.author,
      totalPages: totalPages ?? this.totalPages,
      startPage: startPage ?? this.startPage,
      currentPage: currentPage ?? this.currentPage,
      createdAt: createdAt ?? this.createdAt,
      finishedAt: finishedAt ?? this.finishedAt,
      categoryId: categoryId ?? this.categoryId,
      reminderEnabled: reminderEnabled ?? this.reminderEnabled,
      reminderTime: reminderTime ?? this.reminderTime,
      uuid: uuid ?? this.uuid,
      format: format ?? this.format,
      filePath: filePath ?? this.filePath,
      fileHash: fileHash ?? this.fileHash,
      totalChars: totalChars ?? this.totalChars,
      seriesName: seriesName ?? this.seriesName,
      seriesIndex: seriesIndex ?? this.seriesIndex,
      bookmarkOffset: bookmarkOffset ?? this.bookmarkOffset,
      confirmedOffset: confirmedOffset ?? this.confirmedOffset,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (author.present) {
      map['author'] = Variable<String>(author.value);
    }
    if (totalPages.present) {
      map['total_pages'] = Variable<int>(totalPages.value);
    }
    if (startPage.present) {
      map['start_page'] = Variable<int>(startPage.value);
    }
    if (currentPage.present) {
      map['current_page'] = Variable<int>(currentPage.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (finishedAt.present) {
      map['finished_at'] = Variable<DateTime>(finishedAt.value);
    }
    if (categoryId.present) {
      map['category_id'] = Variable<int>(categoryId.value);
    }
    if (reminderEnabled.present) {
      map['reminder_enabled'] = Variable<bool>(reminderEnabled.value);
    }
    if (reminderTime.present) {
      map['reminder_time'] = Variable<String>(reminderTime.value);
    }
    if (uuid.present) {
      map['uuid'] = Variable<String>(uuid.value);
    }
    if (format.present) {
      map['format'] = Variable<String>(format.value);
    }
    if (filePath.present) {
      map['file_path'] = Variable<String>(filePath.value);
    }
    if (fileHash.present) {
      map['file_hash'] = Variable<String>(fileHash.value);
    }
    if (totalChars.present) {
      map['total_chars'] = Variable<int>(totalChars.value);
    }
    if (seriesName.present) {
      map['series_name'] = Variable<String>(seriesName.value);
    }
    if (seriesIndex.present) {
      map['series_index'] = Variable<String>(seriesIndex.value);
    }
    if (bookmarkOffset.present) {
      map['bookmark_offset'] = Variable<int>(bookmarkOffset.value);
    }
    if (confirmedOffset.present) {
      map['confirmed_offset'] = Variable<int>(confirmedOffset.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('BooksCompanion(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('author: $author, ')
          ..write('totalPages: $totalPages, ')
          ..write('startPage: $startPage, ')
          ..write('currentPage: $currentPage, ')
          ..write('createdAt: $createdAt, ')
          ..write('finishedAt: $finishedAt, ')
          ..write('categoryId: $categoryId, ')
          ..write('reminderEnabled: $reminderEnabled, ')
          ..write('reminderTime: $reminderTime, ')
          ..write('uuid: $uuid, ')
          ..write('format: $format, ')
          ..write('filePath: $filePath, ')
          ..write('fileHash: $fileHash, ')
          ..write('totalChars: $totalChars, ')
          ..write('seriesName: $seriesName, ')
          ..write('seriesIndex: $seriesIndex, ')
          ..write('bookmarkOffset: $bookmarkOffset, ')
          ..write('confirmedOffset: $confirmedOffset')
          ..write(')'))
        .toString();
  }
}

class $ReadingEntriesTable extends ReadingEntries
    with TableInfo<$ReadingEntriesTable, ReadingEntryRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ReadingEntriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
      'id', aliasedName, false,
      hasAutoIncrement: true,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'));
  static const VerificationMeta _bookIdMeta = const VerificationMeta('bookId');
  @override
  late final GeneratedColumn<int> bookId = GeneratedColumn<int>(
      'book_id', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: true,
      defaultConstraints: GeneratedColumn.constraintIsAlways(
          'REFERENCES books (id) ON DELETE CASCADE'));
  static const VerificationMeta _dateMeta = const VerificationMeta('date');
  @override
  late final GeneratedColumn<String> date = GeneratedColumn<String>(
      'date', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _endPageMeta =
      const VerificationMeta('endPage');
  @override
  late final GeneratedColumn<int> endPage = GeneratedColumn<int>(
      'end_page', aliasedName, false,
      type: DriftSqlType.int, requiredDuringInsert: true);
  static const VerificationMeta _pagesReadMeta =
      const VerificationMeta('pagesRead');
  @override
  late final GeneratedColumn<int> pagesRead = GeneratedColumn<int>(
      'pages_read', aliasedName, false,
      type: DriftSqlType.int, requiredDuringInsert: true);
  static const VerificationMeta _updatedAtMeta =
      const VerificationMeta('updatedAt');
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
      'updated_at', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  static const VerificationMeta _uuidMeta = const VerificationMeta('uuid');
  @override
  late final GeneratedColumn<String> uuid = GeneratedColumn<String>(
      'uuid', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  @override
  List<GeneratedColumn> get $columns =>
      [id, bookId, date, endPage, pagesRead, updatedAt, uuid];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'reading_entries';
  @override
  VerificationContext validateIntegrity(Insertable<ReadingEntryRow> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('book_id')) {
      context.handle(_bookIdMeta,
          bookId.isAcceptableOrUnknown(data['book_id']!, _bookIdMeta));
    } else if (isInserting) {
      context.missing(_bookIdMeta);
    }
    if (data.containsKey('date')) {
      context.handle(
          _dateMeta, date.isAcceptableOrUnknown(data['date']!, _dateMeta));
    } else if (isInserting) {
      context.missing(_dateMeta);
    }
    if (data.containsKey('end_page')) {
      context.handle(_endPageMeta,
          endPage.isAcceptableOrUnknown(data['end_page']!, _endPageMeta));
    } else if (isInserting) {
      context.missing(_endPageMeta);
    }
    if (data.containsKey('pages_read')) {
      context.handle(_pagesReadMeta,
          pagesRead.isAcceptableOrUnknown(data['pages_read']!, _pagesReadMeta));
    } else if (isInserting) {
      context.missing(_pagesReadMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(_updatedAtMeta,
          updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta));
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('uuid')) {
      context.handle(
          _uuidMeta, uuid.isAcceptableOrUnknown(data['uuid']!, _uuidMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
        {bookId, date},
      ];
  @override
  ReadingEntryRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ReadingEntryRow(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      bookId: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}book_id'])!,
      date: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}date'])!,
      endPage: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}end_page'])!,
      pagesRead: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}pages_read'])!,
      updatedAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}updated_at'])!,
      uuid: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}uuid']),
    );
  }

  @override
  $ReadingEntriesTable createAlias(String alias) {
    return $ReadingEntriesTable(attachedDatabase, alias);
  }
}

class ReadingEntryRow extends DataClass implements Insertable<ReadingEntryRow> {
  /// Surrogate primary key.
  final int id;

  /// FK to the owning book. `ON DELETE CASCADE` so deleting a book removes its
  /// entries (requires `PRAGMA foreign_keys = ON`, asserted on open).
  final int bookId;

  /// The civil date as ISO `yyyy-MM-dd` TEXT (timezone/DST-proof, decision #8).
  final String date;

  /// The current page reached as of that day's latest update.
  final int endPage;

  /// Pages read that day = `ProgressEngine.pagesReadForDay(baseline, endPage)`;
  /// stored pre-aggregated for fast SUM.
  final int pagesRead;

  /// When this entry row was last written.
  final DateTime updatedAt;

  /// Client-generated **UUID v4** sync identity (ADR-7). Added nullable by the
  /// v2→v3 migration, backfilled via the id seam, then UNIQUE-indexed (the same
  /// 3-step path as `Books.uuid` — C2). Always non-null in practice.
  final String? uuid;
  const ReadingEntryRow(
      {required this.id,
      required this.bookId,
      required this.date,
      required this.endPage,
      required this.pagesRead,
      required this.updatedAt,
      this.uuid});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['book_id'] = Variable<int>(bookId);
    map['date'] = Variable<String>(date);
    map['end_page'] = Variable<int>(endPage);
    map['pages_read'] = Variable<int>(pagesRead);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    if (!nullToAbsent || uuid != null) {
      map['uuid'] = Variable<String>(uuid);
    }
    return map;
  }

  ReadingEntriesCompanion toCompanion(bool nullToAbsent) {
    return ReadingEntriesCompanion(
      id: Value(id),
      bookId: Value(bookId),
      date: Value(date),
      endPage: Value(endPage),
      pagesRead: Value(pagesRead),
      updatedAt: Value(updatedAt),
      uuid: uuid == null && nullToAbsent ? const Value.absent() : Value(uuid),
    );
  }

  factory ReadingEntryRow.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ReadingEntryRow(
      id: serializer.fromJson<int>(json['id']),
      bookId: serializer.fromJson<int>(json['bookId']),
      date: serializer.fromJson<String>(json['date']),
      endPage: serializer.fromJson<int>(json['endPage']),
      pagesRead: serializer.fromJson<int>(json['pagesRead']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
      uuid: serializer.fromJson<String?>(json['uuid']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'bookId': serializer.toJson<int>(bookId),
      'date': serializer.toJson<String>(date),
      'endPage': serializer.toJson<int>(endPage),
      'pagesRead': serializer.toJson<int>(pagesRead),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
      'uuid': serializer.toJson<String?>(uuid),
    };
  }

  ReadingEntryRow copyWith(
          {int? id,
          int? bookId,
          String? date,
          int? endPage,
          int? pagesRead,
          DateTime? updatedAt,
          Value<String?> uuid = const Value.absent()}) =>
      ReadingEntryRow(
        id: id ?? this.id,
        bookId: bookId ?? this.bookId,
        date: date ?? this.date,
        endPage: endPage ?? this.endPage,
        pagesRead: pagesRead ?? this.pagesRead,
        updatedAt: updatedAt ?? this.updatedAt,
        uuid: uuid.present ? uuid.value : this.uuid,
      );
  ReadingEntryRow copyWithCompanion(ReadingEntriesCompanion data) {
    return ReadingEntryRow(
      id: data.id.present ? data.id.value : this.id,
      bookId: data.bookId.present ? data.bookId.value : this.bookId,
      date: data.date.present ? data.date.value : this.date,
      endPage: data.endPage.present ? data.endPage.value : this.endPage,
      pagesRead: data.pagesRead.present ? data.pagesRead.value : this.pagesRead,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      uuid: data.uuid.present ? data.uuid.value : this.uuid,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ReadingEntryRow(')
          ..write('id: $id, ')
          ..write('bookId: $bookId, ')
          ..write('date: $date, ')
          ..write('endPage: $endPage, ')
          ..write('pagesRead: $pagesRead, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('uuid: $uuid')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, bookId, date, endPage, pagesRead, updatedAt, uuid);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ReadingEntryRow &&
          other.id == this.id &&
          other.bookId == this.bookId &&
          other.date == this.date &&
          other.endPage == this.endPage &&
          other.pagesRead == this.pagesRead &&
          other.updatedAt == this.updatedAt &&
          other.uuid == this.uuid);
}

class ReadingEntriesCompanion extends UpdateCompanion<ReadingEntryRow> {
  final Value<int> id;
  final Value<int> bookId;
  final Value<String> date;
  final Value<int> endPage;
  final Value<int> pagesRead;
  final Value<DateTime> updatedAt;
  final Value<String?> uuid;
  const ReadingEntriesCompanion({
    this.id = const Value.absent(),
    this.bookId = const Value.absent(),
    this.date = const Value.absent(),
    this.endPage = const Value.absent(),
    this.pagesRead = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.uuid = const Value.absent(),
  });
  ReadingEntriesCompanion.insert({
    this.id = const Value.absent(),
    required int bookId,
    required String date,
    required int endPage,
    required int pagesRead,
    required DateTime updatedAt,
    this.uuid = const Value.absent(),
  })  : bookId = Value(bookId),
        date = Value(date),
        endPage = Value(endPage),
        pagesRead = Value(pagesRead),
        updatedAt = Value(updatedAt);
  static Insertable<ReadingEntryRow> custom({
    Expression<int>? id,
    Expression<int>? bookId,
    Expression<String>? date,
    Expression<int>? endPage,
    Expression<int>? pagesRead,
    Expression<DateTime>? updatedAt,
    Expression<String>? uuid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (bookId != null) 'book_id': bookId,
      if (date != null) 'date': date,
      if (endPage != null) 'end_page': endPage,
      if (pagesRead != null) 'pages_read': pagesRead,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (uuid != null) 'uuid': uuid,
    });
  }

  ReadingEntriesCompanion copyWith(
      {Value<int>? id,
      Value<int>? bookId,
      Value<String>? date,
      Value<int>? endPage,
      Value<int>? pagesRead,
      Value<DateTime>? updatedAt,
      Value<String?>? uuid}) {
    return ReadingEntriesCompanion(
      id: id ?? this.id,
      bookId: bookId ?? this.bookId,
      date: date ?? this.date,
      endPage: endPage ?? this.endPage,
      pagesRead: pagesRead ?? this.pagesRead,
      updatedAt: updatedAt ?? this.updatedAt,
      uuid: uuid ?? this.uuid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (bookId.present) {
      map['book_id'] = Variable<int>(bookId.value);
    }
    if (date.present) {
      map['date'] = Variable<String>(date.value);
    }
    if (endPage.present) {
      map['end_page'] = Variable<int>(endPage.value);
    }
    if (pagesRead.present) {
      map['pages_read'] = Variable<int>(pagesRead.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (uuid.present) {
      map['uuid'] = Variable<String>(uuid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ReadingEntriesCompanion(')
          ..write('id: $id, ')
          ..write('bookId: $bookId, ')
          ..write('date: $date, ')
          ..write('endPage: $endPage, ')
          ..write('pagesRead: $pagesRead, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('uuid: $uuid')
          ..write(')'))
        .toString();
  }
}

class $HabitsTable extends Habits with TableInfo<$HabitsTable, HabitRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $HabitsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
      'id', aliasedName, false,
      hasAutoIncrement: true,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'));
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
      'name', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _typeMeta = const VerificationMeta('type');
  @override
  late final GeneratedColumn<String> type = GeneratedColumn<String>(
      'type', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _targetPagesMeta =
      const VerificationMeta('targetPages');
  @override
  late final GeneratedColumn<int> targetPages = GeneratedColumn<int>(
      'target_pages', aliasedName, true,
      type: DriftSqlType.int, requiredDuringInsert: false);
  static const VerificationMeta _createdAtMeta =
      const VerificationMeta('createdAt');
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
      'created_at', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  static const VerificationMeta _archivedAtMeta =
      const VerificationMeta('archivedAt');
  @override
  late final GeneratedColumn<DateTime> archivedAt = GeneratedColumn<DateTime>(
      'archived_at', aliasedName, true,
      type: DriftSqlType.dateTime, requiredDuringInsert: false);
  static const VerificationMeta _sortOrderMeta =
      const VerificationMeta('sortOrder');
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
      'sort_order', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultValue: const Constant(0));
  static const VerificationMeta _categoryIdMeta =
      const VerificationMeta('categoryId');
  @override
  late final GeneratedColumn<int> categoryId = GeneratedColumn<int>(
      'category_id', aliasedName, true,
      type: DriftSqlType.int, requiredDuringInsert: false);
  @override
  List<GeneratedColumn> get $columns => [
        id,
        name,
        type,
        targetPages,
        createdAt,
        archivedAt,
        sortOrder,
        categoryId
      ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'habits';
  @override
  VerificationContext validateIntegrity(Insertable<HabitRow> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('name')) {
      context.handle(
          _nameMeta, name.isAcceptableOrUnknown(data['name']!, _nameMeta));
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('type')) {
      context.handle(
          _typeMeta, type.isAcceptableOrUnknown(data['type']!, _typeMeta));
    } else if (isInserting) {
      context.missing(_typeMeta);
    }
    if (data.containsKey('target_pages')) {
      context.handle(
          _targetPagesMeta,
          targetPages.isAcceptableOrUnknown(
              data['target_pages']!, _targetPagesMeta));
    }
    if (data.containsKey('created_at')) {
      context.handle(_createdAtMeta,
          createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta));
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('archived_at')) {
      context.handle(
          _archivedAtMeta,
          archivedAt.isAcceptableOrUnknown(
              data['archived_at']!, _archivedAtMeta));
    }
    if (data.containsKey('sort_order')) {
      context.handle(_sortOrderMeta,
          sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta));
    }
    if (data.containsKey('category_id')) {
      context.handle(
          _categoryIdMeta,
          categoryId.isAcceptableOrUnknown(
              data['category_id']!, _categoryIdMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  HabitRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return HabitRow(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      name: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}name'])!,
      type: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}type'])!,
      targetPages: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}target_pages']),
      createdAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}created_at'])!,
      archivedAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}archived_at']),
      sortOrder: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}sort_order'])!,
      categoryId: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}category_id']),
    );
  }

  @override
  $HabitsTable createAlias(String alias) {
    return $HabitsTable(attachedDatabase, alias);
  }
}

class HabitRow extends DataClass implements Insertable<HabitRow> {
  /// Surrogate primary key.
  final int id;

  /// Habit name (required, non-empty enforced at the form / cubit layer).
  final String name;

  /// `'yesno'` (read anything) or `'count'` (read ≥ [targetPages]).
  final String type;

  /// Daily page target — required (≥1) for `count`, `null` for `yesno`.
  final int? targetPages;

  /// When the habit was created.
  final DateTime createdAt;

  /// Soft-archive instant; `null` while active. Archiving keeps history but
  /// hides the habit from the active list (ACH-02).
  final DateTime? archivedAt;

  /// Stable list ordering; defaults 0. Lower sorts first.
  final int sortOrder;

  /// Forward-compatible category hook (parent "Resolved Decisions"). Always
  /// `null` this iteration; null = global/uncategorized.
  final int? categoryId;
  const HabitRow(
      {required this.id,
      required this.name,
      required this.type,
      this.targetPages,
      required this.createdAt,
      this.archivedAt,
      required this.sortOrder,
      this.categoryId});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['name'] = Variable<String>(name);
    map['type'] = Variable<String>(type);
    if (!nullToAbsent || targetPages != null) {
      map['target_pages'] = Variable<int>(targetPages);
    }
    map['created_at'] = Variable<DateTime>(createdAt);
    if (!nullToAbsent || archivedAt != null) {
      map['archived_at'] = Variable<DateTime>(archivedAt);
    }
    map['sort_order'] = Variable<int>(sortOrder);
    if (!nullToAbsent || categoryId != null) {
      map['category_id'] = Variable<int>(categoryId);
    }
    return map;
  }

  HabitsCompanion toCompanion(bool nullToAbsent) {
    return HabitsCompanion(
      id: Value(id),
      name: Value(name),
      type: Value(type),
      targetPages: targetPages == null && nullToAbsent
          ? const Value.absent()
          : Value(targetPages),
      createdAt: Value(createdAt),
      archivedAt: archivedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(archivedAt),
      sortOrder: Value(sortOrder),
      categoryId: categoryId == null && nullToAbsent
          ? const Value.absent()
          : Value(categoryId),
    );
  }

  factory HabitRow.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return HabitRow(
      id: serializer.fromJson<int>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      type: serializer.fromJson<String>(json['type']),
      targetPages: serializer.fromJson<int?>(json['targetPages']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      archivedAt: serializer.fromJson<DateTime?>(json['archivedAt']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      categoryId: serializer.fromJson<int?>(json['categoryId']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'name': serializer.toJson<String>(name),
      'type': serializer.toJson<String>(type),
      'targetPages': serializer.toJson<int?>(targetPages),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'archivedAt': serializer.toJson<DateTime?>(archivedAt),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'categoryId': serializer.toJson<int?>(categoryId),
    };
  }

  HabitRow copyWith(
          {int? id,
          String? name,
          String? type,
          Value<int?> targetPages = const Value.absent(),
          DateTime? createdAt,
          Value<DateTime?> archivedAt = const Value.absent(),
          int? sortOrder,
          Value<int?> categoryId = const Value.absent()}) =>
      HabitRow(
        id: id ?? this.id,
        name: name ?? this.name,
        type: type ?? this.type,
        targetPages: targetPages.present ? targetPages.value : this.targetPages,
        createdAt: createdAt ?? this.createdAt,
        archivedAt: archivedAt.present ? archivedAt.value : this.archivedAt,
        sortOrder: sortOrder ?? this.sortOrder,
        categoryId: categoryId.present ? categoryId.value : this.categoryId,
      );
  HabitRow copyWithCompanion(HabitsCompanion data) {
    return HabitRow(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      type: data.type.present ? data.type.value : this.type,
      targetPages:
          data.targetPages.present ? data.targetPages.value : this.targetPages,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      archivedAt:
          data.archivedAt.present ? data.archivedAt.value : this.archivedAt,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      categoryId:
          data.categoryId.present ? data.categoryId.value : this.categoryId,
    );
  }

  @override
  String toString() {
    return (StringBuffer('HabitRow(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('type: $type, ')
          ..write('targetPages: $targetPages, ')
          ..write('createdAt: $createdAt, ')
          ..write('archivedAt: $archivedAt, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('categoryId: $categoryId')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, name, type, targetPages, createdAt,
      archivedAt, sortOrder, categoryId);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is HabitRow &&
          other.id == this.id &&
          other.name == this.name &&
          other.type == this.type &&
          other.targetPages == this.targetPages &&
          other.createdAt == this.createdAt &&
          other.archivedAt == this.archivedAt &&
          other.sortOrder == this.sortOrder &&
          other.categoryId == this.categoryId);
}

class HabitsCompanion extends UpdateCompanion<HabitRow> {
  final Value<int> id;
  final Value<String> name;
  final Value<String> type;
  final Value<int?> targetPages;
  final Value<DateTime> createdAt;
  final Value<DateTime?> archivedAt;
  final Value<int> sortOrder;
  final Value<int?> categoryId;
  const HabitsCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.type = const Value.absent(),
    this.targetPages = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.archivedAt = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.categoryId = const Value.absent(),
  });
  HabitsCompanion.insert({
    this.id = const Value.absent(),
    required String name,
    required String type,
    this.targetPages = const Value.absent(),
    required DateTime createdAt,
    this.archivedAt = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.categoryId = const Value.absent(),
  })  : name = Value(name),
        type = Value(type),
        createdAt = Value(createdAt);
  static Insertable<HabitRow> custom({
    Expression<int>? id,
    Expression<String>? name,
    Expression<String>? type,
    Expression<int>? targetPages,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? archivedAt,
    Expression<int>? sortOrder,
    Expression<int>? categoryId,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (type != null) 'type': type,
      if (targetPages != null) 'target_pages': targetPages,
      if (createdAt != null) 'created_at': createdAt,
      if (archivedAt != null) 'archived_at': archivedAt,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (categoryId != null) 'category_id': categoryId,
    });
  }

  HabitsCompanion copyWith(
      {Value<int>? id,
      Value<String>? name,
      Value<String>? type,
      Value<int?>? targetPages,
      Value<DateTime>? createdAt,
      Value<DateTime?>? archivedAt,
      Value<int>? sortOrder,
      Value<int?>? categoryId}) {
    return HabitsCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      type: type ?? this.type,
      targetPages: targetPages ?? this.targetPages,
      createdAt: createdAt ?? this.createdAt,
      archivedAt: archivedAt ?? this.archivedAt,
      sortOrder: sortOrder ?? this.sortOrder,
      categoryId: categoryId ?? this.categoryId,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (type.present) {
      map['type'] = Variable<String>(type.value);
    }
    if (targetPages.present) {
      map['target_pages'] = Variable<int>(targetPages.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (archivedAt.present) {
      map['archived_at'] = Variable<DateTime>(archivedAt.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (categoryId.present) {
      map['category_id'] = Variable<int>(categoryId.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('HabitsCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('type: $type, ')
          ..write('targetPages: $targetPages, ')
          ..write('createdAt: $createdAt, ')
          ..write('archivedAt: $archivedAt, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('categoryId: $categoryId')
          ..write(')'))
        .toString();
  }
}

class $ReaderSettingsTable extends ReaderSettings
    with TableInfo<$ReaderSettingsTable, ReaderSettingsRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ReaderSettingsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
      'id', aliasedName, false,
      hasAutoIncrement: true,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'));
  static const VerificationMeta _bookIdMeta = const VerificationMeta('bookId');
  @override
  late final GeneratedColumn<int> bookId = GeneratedColumn<int>(
      'book_id', aliasedName, true,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultConstraints: GeneratedColumn.constraintIsAlways(
          'REFERENCES books (id) ON DELETE CASCADE'));
  static const VerificationMeta _fontScaleMeta =
      const VerificationMeta('fontScale');
  @override
  late final GeneratedColumn<double> fontScale = GeneratedColumn<double>(
      'font_scale', aliasedName, true,
      type: DriftSqlType.double, requiredDuringInsert: false);
  static const VerificationMeta _fontFamilyMeta =
      const VerificationMeta('fontFamily');
  @override
  late final GeneratedColumn<String> fontFamily = GeneratedColumn<String>(
      'font_family', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _themeModeMeta =
      const VerificationMeta('themeMode');
  @override
  late final GeneratedColumn<String> themeMode = GeneratedColumn<String>(
      'theme_mode', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _orientationLockMeta =
      const VerificationMeta('orientationLock');
  @override
  late final GeneratedColumn<String> orientationLock = GeneratedColumn<String>(
      'orientation_lock', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _readingMarginMeta =
      const VerificationMeta('readingMargin');
  @override
  late final GeneratedColumn<String> readingMargin = GeneratedColumn<String>(
      'reading_margin', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultValue: const Constant('none'));
  static const VerificationMeta _fontWeightMeta =
      const VerificationMeta('fontWeight');
  @override
  late final GeneratedColumn<String> fontWeight = GeneratedColumn<String>(
      'font_weight', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _lineSpacingMeta =
      const VerificationMeta('lineSpacing');
  @override
  late final GeneratedColumn<String> lineSpacing = GeneratedColumn<String>(
      'line_spacing', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  @override
  List<GeneratedColumn> get $columns => [
        id,
        bookId,
        fontScale,
        fontFamily,
        themeMode,
        orientationLock,
        readingMargin,
        fontWeight,
        lineSpacing
      ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'reader_settings';
  @override
  VerificationContext validateIntegrity(Insertable<ReaderSettingsRow> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('book_id')) {
      context.handle(_bookIdMeta,
          bookId.isAcceptableOrUnknown(data['book_id']!, _bookIdMeta));
    }
    if (data.containsKey('font_scale')) {
      context.handle(_fontScaleMeta,
          fontScale.isAcceptableOrUnknown(data['font_scale']!, _fontScaleMeta));
    }
    if (data.containsKey('font_family')) {
      context.handle(
          _fontFamilyMeta,
          fontFamily.isAcceptableOrUnknown(
              data['font_family']!, _fontFamilyMeta));
    }
    if (data.containsKey('theme_mode')) {
      context.handle(_themeModeMeta,
          themeMode.isAcceptableOrUnknown(data['theme_mode']!, _themeModeMeta));
    }
    if (data.containsKey('orientation_lock')) {
      context.handle(
          _orientationLockMeta,
          orientationLock.isAcceptableOrUnknown(
              data['orientation_lock']!, _orientationLockMeta));
    }
    if (data.containsKey('reading_margin')) {
      context.handle(
          _readingMarginMeta,
          readingMargin.isAcceptableOrUnknown(
              data['reading_margin']!, _readingMarginMeta));
    }
    if (data.containsKey('font_weight')) {
      context.handle(
          _fontWeightMeta,
          fontWeight.isAcceptableOrUnknown(
              data['font_weight']!, _fontWeightMeta));
    }
    if (data.containsKey('line_spacing')) {
      context.handle(
          _lineSpacingMeta,
          lineSpacing.isAcceptableOrUnknown(
              data['line_spacing']!, _lineSpacingMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
        {bookId},
      ];
  @override
  ReaderSettingsRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ReaderSettingsRow(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      bookId: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}book_id']),
      fontScale: attachedDatabase.typeMapping
          .read(DriftSqlType.double, data['${effectivePrefix}font_scale']),
      fontFamily: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}font_family']),
      themeMode: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}theme_mode']),
      orientationLock: attachedDatabase.typeMapping.read(
          DriftSqlType.string, data['${effectivePrefix}orientation_lock']),
      readingMargin: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}reading_margin'])!,
      fontWeight: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}font_weight']),
      lineSpacing: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}line_spacing']),
    );
  }

  @override
  $ReaderSettingsTable createAlias(String alias) {
    return $ReaderSettingsTable(attachedDatabase, alias);
  }
}

class ReaderSettingsRow extends DataClass
    implements Insertable<ReaderSettingsRow> {
  /// Surrogate primary key.
  final int id;

  /// The book these settings apply to, or `null` for the global-default row.
  /// `ON DELETE CASCADE` so deleting a book drops its per-book override row
  /// (requires `PRAGMA foreign_keys = ON`). `UNIQUE` (one settings row per book;
  /// the global row is the single `null`) is enforced by a partial/expression
  /// index created in the migration — SQLite treats multiple NULLs as distinct,
  /// so a plain UNIQUE would still allow one null row, which is exactly the one
  /// global row we want.
  final int? bookId;

  /// Font scale multiplier (e.g. `1.0`), or `null` to inherit.
  final double? fontScale;

  /// Font family: `'serif'` or `'sans'`, or `null` to inherit.
  final String? fontFamily;

  /// Reader theme: `'day'`, `'night'` or `'system'`, or `null` to inherit.
  final String? themeMode;

  /// Orientation lock token (e.g. `'portrait'` / `'landscape'` / `'none'`), or
  /// `null` to inherit.
  final String? orientationLock;

  /// Reading side-margin token (`'none'` | `'small'` | `'medium'` | `'large'`)
  /// — drives the reader body's horizontal padding (reader-polish-2 AC-P3/P4).
  /// **Defaults `'none'`** (no left/right gutter — the explicit owner ask,
  /// AC-P4) so the v3→v4 `ADD COLUMN` backfills existing rows without failing on
  /// a populated table (Eng A-4.2). NOT nullable — it carries the inherit-able
  /// default directly; the codec maps any unknown/empty token back to `none`.
  final String readingMargin;

  /// Body font-weight token (`'light'` | `'regular'` | `'medium'` |
  /// `'semibold'`) — the base weight body prose renders at (reader-display-2), or
  /// `null` to inherit. Resolved to a [FontWeight] by the reader.
  final String? fontWeight;

  /// Line-spacing token (`'tight'` | `'normal'` | `'relaxed'` | `'loose'`) — the
  /// body prose line-height (reader-display-2), or `null` to inherit. Resolved to
  /// a height multiplier by the reader.
  final String? lineSpacing;
  const ReaderSettingsRow(
      {required this.id,
      this.bookId,
      this.fontScale,
      this.fontFamily,
      this.themeMode,
      this.orientationLock,
      required this.readingMargin,
      this.fontWeight,
      this.lineSpacing});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    if (!nullToAbsent || bookId != null) {
      map['book_id'] = Variable<int>(bookId);
    }
    if (!nullToAbsent || fontScale != null) {
      map['font_scale'] = Variable<double>(fontScale);
    }
    if (!nullToAbsent || fontFamily != null) {
      map['font_family'] = Variable<String>(fontFamily);
    }
    if (!nullToAbsent || themeMode != null) {
      map['theme_mode'] = Variable<String>(themeMode);
    }
    if (!nullToAbsent || orientationLock != null) {
      map['orientation_lock'] = Variable<String>(orientationLock);
    }
    map['reading_margin'] = Variable<String>(readingMargin);
    if (!nullToAbsent || fontWeight != null) {
      map['font_weight'] = Variable<String>(fontWeight);
    }
    if (!nullToAbsent || lineSpacing != null) {
      map['line_spacing'] = Variable<String>(lineSpacing);
    }
    return map;
  }

  ReaderSettingsCompanion toCompanion(bool nullToAbsent) {
    return ReaderSettingsCompanion(
      id: Value(id),
      bookId:
          bookId == null && nullToAbsent ? const Value.absent() : Value(bookId),
      fontScale: fontScale == null && nullToAbsent
          ? const Value.absent()
          : Value(fontScale),
      fontFamily: fontFamily == null && nullToAbsent
          ? const Value.absent()
          : Value(fontFamily),
      themeMode: themeMode == null && nullToAbsent
          ? const Value.absent()
          : Value(themeMode),
      orientationLock: orientationLock == null && nullToAbsent
          ? const Value.absent()
          : Value(orientationLock),
      readingMargin: Value(readingMargin),
      fontWeight: fontWeight == null && nullToAbsent
          ? const Value.absent()
          : Value(fontWeight),
      lineSpacing: lineSpacing == null && nullToAbsent
          ? const Value.absent()
          : Value(lineSpacing),
    );
  }

  factory ReaderSettingsRow.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ReaderSettingsRow(
      id: serializer.fromJson<int>(json['id']),
      bookId: serializer.fromJson<int?>(json['bookId']),
      fontScale: serializer.fromJson<double?>(json['fontScale']),
      fontFamily: serializer.fromJson<String?>(json['fontFamily']),
      themeMode: serializer.fromJson<String?>(json['themeMode']),
      orientationLock: serializer.fromJson<String?>(json['orientationLock']),
      readingMargin: serializer.fromJson<String>(json['readingMargin']),
      fontWeight: serializer.fromJson<String?>(json['fontWeight']),
      lineSpacing: serializer.fromJson<String?>(json['lineSpacing']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'bookId': serializer.toJson<int?>(bookId),
      'fontScale': serializer.toJson<double?>(fontScale),
      'fontFamily': serializer.toJson<String?>(fontFamily),
      'themeMode': serializer.toJson<String?>(themeMode),
      'orientationLock': serializer.toJson<String?>(orientationLock),
      'readingMargin': serializer.toJson<String>(readingMargin),
      'fontWeight': serializer.toJson<String?>(fontWeight),
      'lineSpacing': serializer.toJson<String?>(lineSpacing),
    };
  }

  ReaderSettingsRow copyWith(
          {int? id,
          Value<int?> bookId = const Value.absent(),
          Value<double?> fontScale = const Value.absent(),
          Value<String?> fontFamily = const Value.absent(),
          Value<String?> themeMode = const Value.absent(),
          Value<String?> orientationLock = const Value.absent(),
          String? readingMargin,
          Value<String?> fontWeight = const Value.absent(),
          Value<String?> lineSpacing = const Value.absent()}) =>
      ReaderSettingsRow(
        id: id ?? this.id,
        bookId: bookId.present ? bookId.value : this.bookId,
        fontScale: fontScale.present ? fontScale.value : this.fontScale,
        fontFamily: fontFamily.present ? fontFamily.value : this.fontFamily,
        themeMode: themeMode.present ? themeMode.value : this.themeMode,
        orientationLock: orientationLock.present
            ? orientationLock.value
            : this.orientationLock,
        readingMargin: readingMargin ?? this.readingMargin,
        fontWeight: fontWeight.present ? fontWeight.value : this.fontWeight,
        lineSpacing: lineSpacing.present ? lineSpacing.value : this.lineSpacing,
      );
  ReaderSettingsRow copyWithCompanion(ReaderSettingsCompanion data) {
    return ReaderSettingsRow(
      id: data.id.present ? data.id.value : this.id,
      bookId: data.bookId.present ? data.bookId.value : this.bookId,
      fontScale: data.fontScale.present ? data.fontScale.value : this.fontScale,
      fontFamily:
          data.fontFamily.present ? data.fontFamily.value : this.fontFamily,
      themeMode: data.themeMode.present ? data.themeMode.value : this.themeMode,
      orientationLock: data.orientationLock.present
          ? data.orientationLock.value
          : this.orientationLock,
      readingMargin: data.readingMargin.present
          ? data.readingMargin.value
          : this.readingMargin,
      fontWeight:
          data.fontWeight.present ? data.fontWeight.value : this.fontWeight,
      lineSpacing:
          data.lineSpacing.present ? data.lineSpacing.value : this.lineSpacing,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ReaderSettingsRow(')
          ..write('id: $id, ')
          ..write('bookId: $bookId, ')
          ..write('fontScale: $fontScale, ')
          ..write('fontFamily: $fontFamily, ')
          ..write('themeMode: $themeMode, ')
          ..write('orientationLock: $orientationLock, ')
          ..write('readingMargin: $readingMargin, ')
          ..write('fontWeight: $fontWeight, ')
          ..write('lineSpacing: $lineSpacing')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, bookId, fontScale, fontFamily, themeMode,
      orientationLock, readingMargin, fontWeight, lineSpacing);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ReaderSettingsRow &&
          other.id == this.id &&
          other.bookId == this.bookId &&
          other.fontScale == this.fontScale &&
          other.fontFamily == this.fontFamily &&
          other.themeMode == this.themeMode &&
          other.orientationLock == this.orientationLock &&
          other.readingMargin == this.readingMargin &&
          other.fontWeight == this.fontWeight &&
          other.lineSpacing == this.lineSpacing);
}

class ReaderSettingsCompanion extends UpdateCompanion<ReaderSettingsRow> {
  final Value<int> id;
  final Value<int?> bookId;
  final Value<double?> fontScale;
  final Value<String?> fontFamily;
  final Value<String?> themeMode;
  final Value<String?> orientationLock;
  final Value<String> readingMargin;
  final Value<String?> fontWeight;
  final Value<String?> lineSpacing;
  const ReaderSettingsCompanion({
    this.id = const Value.absent(),
    this.bookId = const Value.absent(),
    this.fontScale = const Value.absent(),
    this.fontFamily = const Value.absent(),
    this.themeMode = const Value.absent(),
    this.orientationLock = const Value.absent(),
    this.readingMargin = const Value.absent(),
    this.fontWeight = const Value.absent(),
    this.lineSpacing = const Value.absent(),
  });
  ReaderSettingsCompanion.insert({
    this.id = const Value.absent(),
    this.bookId = const Value.absent(),
    this.fontScale = const Value.absent(),
    this.fontFamily = const Value.absent(),
    this.themeMode = const Value.absent(),
    this.orientationLock = const Value.absent(),
    this.readingMargin = const Value.absent(),
    this.fontWeight = const Value.absent(),
    this.lineSpacing = const Value.absent(),
  });
  static Insertable<ReaderSettingsRow> custom({
    Expression<int>? id,
    Expression<int>? bookId,
    Expression<double>? fontScale,
    Expression<String>? fontFamily,
    Expression<String>? themeMode,
    Expression<String>? orientationLock,
    Expression<String>? readingMargin,
    Expression<String>? fontWeight,
    Expression<String>? lineSpacing,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (bookId != null) 'book_id': bookId,
      if (fontScale != null) 'font_scale': fontScale,
      if (fontFamily != null) 'font_family': fontFamily,
      if (themeMode != null) 'theme_mode': themeMode,
      if (orientationLock != null) 'orientation_lock': orientationLock,
      if (readingMargin != null) 'reading_margin': readingMargin,
      if (fontWeight != null) 'font_weight': fontWeight,
      if (lineSpacing != null) 'line_spacing': lineSpacing,
    });
  }

  ReaderSettingsCompanion copyWith(
      {Value<int>? id,
      Value<int?>? bookId,
      Value<double?>? fontScale,
      Value<String?>? fontFamily,
      Value<String?>? themeMode,
      Value<String?>? orientationLock,
      Value<String>? readingMargin,
      Value<String?>? fontWeight,
      Value<String?>? lineSpacing}) {
    return ReaderSettingsCompanion(
      id: id ?? this.id,
      bookId: bookId ?? this.bookId,
      fontScale: fontScale ?? this.fontScale,
      fontFamily: fontFamily ?? this.fontFamily,
      themeMode: themeMode ?? this.themeMode,
      orientationLock: orientationLock ?? this.orientationLock,
      readingMargin: readingMargin ?? this.readingMargin,
      fontWeight: fontWeight ?? this.fontWeight,
      lineSpacing: lineSpacing ?? this.lineSpacing,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (bookId.present) {
      map['book_id'] = Variable<int>(bookId.value);
    }
    if (fontScale.present) {
      map['font_scale'] = Variable<double>(fontScale.value);
    }
    if (fontFamily.present) {
      map['font_family'] = Variable<String>(fontFamily.value);
    }
    if (themeMode.present) {
      map['theme_mode'] = Variable<String>(themeMode.value);
    }
    if (orientationLock.present) {
      map['orientation_lock'] = Variable<String>(orientationLock.value);
    }
    if (readingMargin.present) {
      map['reading_margin'] = Variable<String>(readingMargin.value);
    }
    if (fontWeight.present) {
      map['font_weight'] = Variable<String>(fontWeight.value);
    }
    if (lineSpacing.present) {
      map['line_spacing'] = Variable<String>(lineSpacing.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ReaderSettingsCompanion(')
          ..write('id: $id, ')
          ..write('bookId: $bookId, ')
          ..write('fontScale: $fontScale, ')
          ..write('fontFamily: $fontFamily, ')
          ..write('themeMode: $themeMode, ')
          ..write('orientationLock: $orientationLock, ')
          ..write('readingMargin: $readingMargin, ')
          ..write('fontWeight: $fontWeight, ')
          ..write('lineSpacing: $lineSpacing')
          ..write(')'))
        .toString();
  }
}

class $ReaderControlsTable extends ReaderControls
    with TableInfo<$ReaderControlsTable, ReaderControlsRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ReaderControlsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
      'id', aliasedName, false,
      hasAutoIncrement: true,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'));
  static const VerificationMeta _volumeKeysEnabledMeta =
      const VerificationMeta('volumeKeysEnabled');
  @override
  late final GeneratedColumn<bool> volumeKeysEnabled = GeneratedColumn<bool>(
      'volume_keys_enabled', aliasedName, false,
      type: DriftSqlType.bool,
      requiredDuringInsert: false,
      defaultConstraints: GeneratedColumn.constraintIsAlways(
          'CHECK ("volume_keys_enabled" IN (0, 1))'),
      defaultValue: const Constant(true));
  static const VerificationMeta _volumeUpActionMeta =
      const VerificationMeta('volumeUpAction');
  @override
  late final GeneratedColumn<String> volumeUpAction = GeneratedColumn<String>(
      'volume_up_action', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultValue: const Constant('scrollUp'));
  static const VerificationMeta _volumeDownActionMeta =
      const VerificationMeta('volumeDownAction');
  @override
  late final GeneratedColumn<String> volumeDownAction = GeneratedColumn<String>(
      'volume_down_action', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultValue: const Constant('scrollDown'));
  static const VerificationMeta _tapGridColumnsMeta =
      const VerificationMeta('tapGridColumns');
  @override
  late final GeneratedColumn<int> tapGridColumns = GeneratedColumn<int>(
      'tap_grid_columns', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultValue: const Constant(10));
  static const VerificationMeta _tapGridRowsMeta =
      const VerificationMeta('tapGridRows');
  @override
  late final GeneratedColumn<int> tapGridRows = GeneratedColumn<int>(
      'tap_grid_rows', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultValue: const Constant(9));
  static const VerificationMeta _tapSingleMapMeta =
      const VerificationMeta('tapSingleMap');
  @override
  late final GeneratedColumn<String> tapSingleMap = GeneratedColumn<String>(
      'tap_single_map', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultValue: const Constant(''));
  static const VerificationMeta _tapDoubleMapMeta =
      const VerificationMeta('tapDoubleMap');
  @override
  late final GeneratedColumn<String> tapDoubleMap = GeneratedColumn<String>(
      'tap_double_map', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultValue: const Constant(''));
  static const VerificationMeta _brightnessMeta =
      const VerificationMeta('brightness');
  @override
  late final GeneratedColumn<double> brightness = GeneratedColumn<double>(
      'brightness', aliasedName, false,
      type: DriftSqlType.double,
      requiredDuringInsert: false,
      defaultValue: const Constant(1.0));
  @override
  List<GeneratedColumn> get $columns => [
        id,
        volumeKeysEnabled,
        volumeUpAction,
        volumeDownAction,
        tapGridColumns,
        tapGridRows,
        tapSingleMap,
        tapDoubleMap,
        brightness
      ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'reader_controls';
  @override
  VerificationContext validateIntegrity(Insertable<ReaderControlsRow> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('volume_keys_enabled')) {
      context.handle(
          _volumeKeysEnabledMeta,
          volumeKeysEnabled.isAcceptableOrUnknown(
              data['volume_keys_enabled']!, _volumeKeysEnabledMeta));
    }
    if (data.containsKey('volume_up_action')) {
      context.handle(
          _volumeUpActionMeta,
          volumeUpAction.isAcceptableOrUnknown(
              data['volume_up_action']!, _volumeUpActionMeta));
    }
    if (data.containsKey('volume_down_action')) {
      context.handle(
          _volumeDownActionMeta,
          volumeDownAction.isAcceptableOrUnknown(
              data['volume_down_action']!, _volumeDownActionMeta));
    }
    if (data.containsKey('tap_grid_columns')) {
      context.handle(
          _tapGridColumnsMeta,
          tapGridColumns.isAcceptableOrUnknown(
              data['tap_grid_columns']!, _tapGridColumnsMeta));
    }
    if (data.containsKey('tap_grid_rows')) {
      context.handle(
          _tapGridRowsMeta,
          tapGridRows.isAcceptableOrUnknown(
              data['tap_grid_rows']!, _tapGridRowsMeta));
    }
    if (data.containsKey('tap_single_map')) {
      context.handle(
          _tapSingleMapMeta,
          tapSingleMap.isAcceptableOrUnknown(
              data['tap_single_map']!, _tapSingleMapMeta));
    }
    if (data.containsKey('tap_double_map')) {
      context.handle(
          _tapDoubleMapMeta,
          tapDoubleMap.isAcceptableOrUnknown(
              data['tap_double_map']!, _tapDoubleMapMeta));
    }
    if (data.containsKey('brightness')) {
      context.handle(
          _brightnessMeta,
          brightness.isAcceptableOrUnknown(
              data['brightness']!, _brightnessMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ReaderControlsRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ReaderControlsRow(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      volumeKeysEnabled: attachedDatabase.typeMapping.read(
          DriftSqlType.bool, data['${effectivePrefix}volume_keys_enabled'])!,
      volumeUpAction: attachedDatabase.typeMapping.read(
          DriftSqlType.string, data['${effectivePrefix}volume_up_action'])!,
      volumeDownAction: attachedDatabase.typeMapping.read(
          DriftSqlType.string, data['${effectivePrefix}volume_down_action'])!,
      tapGridColumns: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}tap_grid_columns'])!,
      tapGridRows: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}tap_grid_rows'])!,
      tapSingleMap: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}tap_single_map'])!,
      tapDoubleMap: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}tap_double_map'])!,
      brightness: attachedDatabase.typeMapping
          .read(DriftSqlType.double, data['${effectivePrefix}brightness'])!,
    );
  }

  @override
  $ReaderControlsTable createAlias(String alias) {
    return $ReaderControlsTable(attachedDatabase, alias);
  }
}

class ReaderControlsRow extends DataClass
    implements Insertable<ReaderControlsRow> {
  /// Surrogate primary key. The single global row is always `id == 1` (the DAO
  /// upserts by this id), so the table holds at most one row.
  final int id;

  /// Whether the volume keys run their mapped actions (master on/off — AC-A1).
  /// Defaults `true` (carries a SQL default so the table-create / any future
  /// ADD COLUMN backfills cleanly).
  final bool volumeKeysEnabled;

  /// The volume-**up** action token (e.g. `'scrollUp'`). Stored as TEXT via
  /// [ReaderAction]'s stable token (unknown → `none` on decode).
  final String volumeUpAction;

  /// The volume-**down** action token (default `'scrollDown'`).
  final String volumeDownAction;

  /// The tap-grid column count (default 10). Persisted so a stale map (dims
  /// mismatch) resets rather than mis-indexing (codec).
  final int tapGridColumns;

  /// The tap-grid row count (default 9).
  final int tapGridRows;

  /// The single-tap map as a CSV of action tokens (one per cell, row-major).
  /// Defaults empty TEXT; the codec rebuilds the default map from an empty /
  /// wrong-length CSV.
  final String tapSingleMap;

  /// The double-tap map as a CSV of action tokens.
  final String tapDoubleMap;

  /// The in-app brightness dimmer level (`1.0` = no dim, floor `0.15`). Defaults
  /// `1.0`; the config value object clamps the range.
  final double brightness;
  const ReaderControlsRow(
      {required this.id,
      required this.volumeKeysEnabled,
      required this.volumeUpAction,
      required this.volumeDownAction,
      required this.tapGridColumns,
      required this.tapGridRows,
      required this.tapSingleMap,
      required this.tapDoubleMap,
      required this.brightness});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['volume_keys_enabled'] = Variable<bool>(volumeKeysEnabled);
    map['volume_up_action'] = Variable<String>(volumeUpAction);
    map['volume_down_action'] = Variable<String>(volumeDownAction);
    map['tap_grid_columns'] = Variable<int>(tapGridColumns);
    map['tap_grid_rows'] = Variable<int>(tapGridRows);
    map['tap_single_map'] = Variable<String>(tapSingleMap);
    map['tap_double_map'] = Variable<String>(tapDoubleMap);
    map['brightness'] = Variable<double>(brightness);
    return map;
  }

  ReaderControlsCompanion toCompanion(bool nullToAbsent) {
    return ReaderControlsCompanion(
      id: Value(id),
      volumeKeysEnabled: Value(volumeKeysEnabled),
      volumeUpAction: Value(volumeUpAction),
      volumeDownAction: Value(volumeDownAction),
      tapGridColumns: Value(tapGridColumns),
      tapGridRows: Value(tapGridRows),
      tapSingleMap: Value(tapSingleMap),
      tapDoubleMap: Value(tapDoubleMap),
      brightness: Value(brightness),
    );
  }

  factory ReaderControlsRow.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ReaderControlsRow(
      id: serializer.fromJson<int>(json['id']),
      volumeKeysEnabled: serializer.fromJson<bool>(json['volumeKeysEnabled']),
      volumeUpAction: serializer.fromJson<String>(json['volumeUpAction']),
      volumeDownAction: serializer.fromJson<String>(json['volumeDownAction']),
      tapGridColumns: serializer.fromJson<int>(json['tapGridColumns']),
      tapGridRows: serializer.fromJson<int>(json['tapGridRows']),
      tapSingleMap: serializer.fromJson<String>(json['tapSingleMap']),
      tapDoubleMap: serializer.fromJson<String>(json['tapDoubleMap']),
      brightness: serializer.fromJson<double>(json['brightness']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'volumeKeysEnabled': serializer.toJson<bool>(volumeKeysEnabled),
      'volumeUpAction': serializer.toJson<String>(volumeUpAction),
      'volumeDownAction': serializer.toJson<String>(volumeDownAction),
      'tapGridColumns': serializer.toJson<int>(tapGridColumns),
      'tapGridRows': serializer.toJson<int>(tapGridRows),
      'tapSingleMap': serializer.toJson<String>(tapSingleMap),
      'tapDoubleMap': serializer.toJson<String>(tapDoubleMap),
      'brightness': serializer.toJson<double>(brightness),
    };
  }

  ReaderControlsRow copyWith(
          {int? id,
          bool? volumeKeysEnabled,
          String? volumeUpAction,
          String? volumeDownAction,
          int? tapGridColumns,
          int? tapGridRows,
          String? tapSingleMap,
          String? tapDoubleMap,
          double? brightness}) =>
      ReaderControlsRow(
        id: id ?? this.id,
        volumeKeysEnabled: volumeKeysEnabled ?? this.volumeKeysEnabled,
        volumeUpAction: volumeUpAction ?? this.volumeUpAction,
        volumeDownAction: volumeDownAction ?? this.volumeDownAction,
        tapGridColumns: tapGridColumns ?? this.tapGridColumns,
        tapGridRows: tapGridRows ?? this.tapGridRows,
        tapSingleMap: tapSingleMap ?? this.tapSingleMap,
        tapDoubleMap: tapDoubleMap ?? this.tapDoubleMap,
        brightness: brightness ?? this.brightness,
      );
  ReaderControlsRow copyWithCompanion(ReaderControlsCompanion data) {
    return ReaderControlsRow(
      id: data.id.present ? data.id.value : this.id,
      volumeKeysEnabled: data.volumeKeysEnabled.present
          ? data.volumeKeysEnabled.value
          : this.volumeKeysEnabled,
      volumeUpAction: data.volumeUpAction.present
          ? data.volumeUpAction.value
          : this.volumeUpAction,
      volumeDownAction: data.volumeDownAction.present
          ? data.volumeDownAction.value
          : this.volumeDownAction,
      tapGridColumns: data.tapGridColumns.present
          ? data.tapGridColumns.value
          : this.tapGridColumns,
      tapGridRows:
          data.tapGridRows.present ? data.tapGridRows.value : this.tapGridRows,
      tapSingleMap: data.tapSingleMap.present
          ? data.tapSingleMap.value
          : this.tapSingleMap,
      tapDoubleMap: data.tapDoubleMap.present
          ? data.tapDoubleMap.value
          : this.tapDoubleMap,
      brightness:
          data.brightness.present ? data.brightness.value : this.brightness,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ReaderControlsRow(')
          ..write('id: $id, ')
          ..write('volumeKeysEnabled: $volumeKeysEnabled, ')
          ..write('volumeUpAction: $volumeUpAction, ')
          ..write('volumeDownAction: $volumeDownAction, ')
          ..write('tapGridColumns: $tapGridColumns, ')
          ..write('tapGridRows: $tapGridRows, ')
          ..write('tapSingleMap: $tapSingleMap, ')
          ..write('tapDoubleMap: $tapDoubleMap, ')
          ..write('brightness: $brightness')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
      id,
      volumeKeysEnabled,
      volumeUpAction,
      volumeDownAction,
      tapGridColumns,
      tapGridRows,
      tapSingleMap,
      tapDoubleMap,
      brightness);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ReaderControlsRow &&
          other.id == this.id &&
          other.volumeKeysEnabled == this.volumeKeysEnabled &&
          other.volumeUpAction == this.volumeUpAction &&
          other.volumeDownAction == this.volumeDownAction &&
          other.tapGridColumns == this.tapGridColumns &&
          other.tapGridRows == this.tapGridRows &&
          other.tapSingleMap == this.tapSingleMap &&
          other.tapDoubleMap == this.tapDoubleMap &&
          other.brightness == this.brightness);
}

class ReaderControlsCompanion extends UpdateCompanion<ReaderControlsRow> {
  final Value<int> id;
  final Value<bool> volumeKeysEnabled;
  final Value<String> volumeUpAction;
  final Value<String> volumeDownAction;
  final Value<int> tapGridColumns;
  final Value<int> tapGridRows;
  final Value<String> tapSingleMap;
  final Value<String> tapDoubleMap;
  final Value<double> brightness;
  const ReaderControlsCompanion({
    this.id = const Value.absent(),
    this.volumeKeysEnabled = const Value.absent(),
    this.volumeUpAction = const Value.absent(),
    this.volumeDownAction = const Value.absent(),
    this.tapGridColumns = const Value.absent(),
    this.tapGridRows = const Value.absent(),
    this.tapSingleMap = const Value.absent(),
    this.tapDoubleMap = const Value.absent(),
    this.brightness = const Value.absent(),
  });
  ReaderControlsCompanion.insert({
    this.id = const Value.absent(),
    this.volumeKeysEnabled = const Value.absent(),
    this.volumeUpAction = const Value.absent(),
    this.volumeDownAction = const Value.absent(),
    this.tapGridColumns = const Value.absent(),
    this.tapGridRows = const Value.absent(),
    this.tapSingleMap = const Value.absent(),
    this.tapDoubleMap = const Value.absent(),
    this.brightness = const Value.absent(),
  });
  static Insertable<ReaderControlsRow> custom({
    Expression<int>? id,
    Expression<bool>? volumeKeysEnabled,
    Expression<String>? volumeUpAction,
    Expression<String>? volumeDownAction,
    Expression<int>? tapGridColumns,
    Expression<int>? tapGridRows,
    Expression<String>? tapSingleMap,
    Expression<String>? tapDoubleMap,
    Expression<double>? brightness,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (volumeKeysEnabled != null) 'volume_keys_enabled': volumeKeysEnabled,
      if (volumeUpAction != null) 'volume_up_action': volumeUpAction,
      if (volumeDownAction != null) 'volume_down_action': volumeDownAction,
      if (tapGridColumns != null) 'tap_grid_columns': tapGridColumns,
      if (tapGridRows != null) 'tap_grid_rows': tapGridRows,
      if (tapSingleMap != null) 'tap_single_map': tapSingleMap,
      if (tapDoubleMap != null) 'tap_double_map': tapDoubleMap,
      if (brightness != null) 'brightness': brightness,
    });
  }

  ReaderControlsCompanion copyWith(
      {Value<int>? id,
      Value<bool>? volumeKeysEnabled,
      Value<String>? volumeUpAction,
      Value<String>? volumeDownAction,
      Value<int>? tapGridColumns,
      Value<int>? tapGridRows,
      Value<String>? tapSingleMap,
      Value<String>? tapDoubleMap,
      Value<double>? brightness}) {
    return ReaderControlsCompanion(
      id: id ?? this.id,
      volumeKeysEnabled: volumeKeysEnabled ?? this.volumeKeysEnabled,
      volumeUpAction: volumeUpAction ?? this.volumeUpAction,
      volumeDownAction: volumeDownAction ?? this.volumeDownAction,
      tapGridColumns: tapGridColumns ?? this.tapGridColumns,
      tapGridRows: tapGridRows ?? this.tapGridRows,
      tapSingleMap: tapSingleMap ?? this.tapSingleMap,
      tapDoubleMap: tapDoubleMap ?? this.tapDoubleMap,
      brightness: brightness ?? this.brightness,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (volumeKeysEnabled.present) {
      map['volume_keys_enabled'] = Variable<bool>(volumeKeysEnabled.value);
    }
    if (volumeUpAction.present) {
      map['volume_up_action'] = Variable<String>(volumeUpAction.value);
    }
    if (volumeDownAction.present) {
      map['volume_down_action'] = Variable<String>(volumeDownAction.value);
    }
    if (tapGridColumns.present) {
      map['tap_grid_columns'] = Variable<int>(tapGridColumns.value);
    }
    if (tapGridRows.present) {
      map['tap_grid_rows'] = Variable<int>(tapGridRows.value);
    }
    if (tapSingleMap.present) {
      map['tap_single_map'] = Variable<String>(tapSingleMap.value);
    }
    if (tapDoubleMap.present) {
      map['tap_double_map'] = Variable<String>(tapDoubleMap.value);
    }
    if (brightness.present) {
      map['brightness'] = Variable<double>(brightness.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ReaderControlsCompanion(')
          ..write('id: $id, ')
          ..write('volumeKeysEnabled: $volumeKeysEnabled, ')
          ..write('volumeUpAction: $volumeUpAction, ')
          ..write('volumeDownAction: $volumeDownAction, ')
          ..write('tapGridColumns: $tapGridColumns, ')
          ..write('tapGridRows: $tapGridRows, ')
          ..write('tapSingleMap: $tapSingleMap, ')
          ..write('tapDoubleMap: $tapDoubleMap, ')
          ..write('brightness: $brightness')
          ..write(')'))
        .toString();
  }
}

class $BookmarksTable extends Bookmarks
    with TableInfo<$BookmarksTable, BookmarkRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $BookmarksTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
      'id', aliasedName, false,
      hasAutoIncrement: true,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'));
  static const VerificationMeta _bookIdMeta = const VerificationMeta('bookId');
  @override
  late final GeneratedColumn<int> bookId = GeneratedColumn<int>(
      'book_id', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: true,
      defaultConstraints: GeneratedColumn.constraintIsAlways(
          'REFERENCES books (id) ON DELETE CASCADE'));
  static const VerificationMeta _charOffsetMeta =
      const VerificationMeta('charOffset');
  @override
  late final GeneratedColumn<int> charOffset = GeneratedColumn<int>(
      'char_offset', aliasedName, false,
      type: DriftSqlType.int, requiredDuringInsert: true);
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
      'title', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _createdAtMeta =
      const VerificationMeta('createdAt');
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
      'created_at', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  @override
  List<GeneratedColumn> get $columns =>
      [id, bookId, charOffset, title, createdAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'bookmarks';
  @override
  VerificationContext validateIntegrity(Insertable<BookmarkRow> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('book_id')) {
      context.handle(_bookIdMeta,
          bookId.isAcceptableOrUnknown(data['book_id']!, _bookIdMeta));
    } else if (isInserting) {
      context.missing(_bookIdMeta);
    }
    if (data.containsKey('char_offset')) {
      context.handle(
          _charOffsetMeta,
          charOffset.isAcceptableOrUnknown(
              data['char_offset']!, _charOffsetMeta));
    } else if (isInserting) {
      context.missing(_charOffsetMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
          _titleMeta, title.isAcceptableOrUnknown(data['title']!, _titleMeta));
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(_createdAtMeta,
          createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta));
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  BookmarkRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return BookmarkRow(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      bookId: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}book_id'])!,
      charOffset: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}char_offset'])!,
      title: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}title'])!,
      createdAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}created_at'])!,
    );
  }

  @override
  $BookmarksTable createAlias(String alias) {
    return $BookmarksTable(attachedDatabase, alias);
  }
}

class BookmarkRow extends DataClass implements Insertable<BookmarkRow> {
  /// Surrogate primary key.
  final int id;

  /// FK to the owning book. `ON DELETE CASCADE` so deleting a book removes its
  /// bookmarks (requires `PRAGMA foreign_keys = ON`, asserted on open — AC-C7
  /// keeps this table independent of the resume/progress offsets on [Books]).
  final int bookId;

  /// The global char offset this bookmark marks (the jump target — ADR-C2). The
  /// device/reflow-independent position, like the resume/confirmed offsets.
  final int charOffset;

  /// The auto-label shown in the bookmarks sheet ("Page N" for a page bookmark,
  /// the selected snippet for a selection bookmark — ADR-C4).
  final String title;

  /// When the bookmark was created (drives list display; injected-clock sourced).
  final DateTime createdAt;
  const BookmarkRow(
      {required this.id,
      required this.bookId,
      required this.charOffset,
      required this.title,
      required this.createdAt});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['book_id'] = Variable<int>(bookId);
    map['char_offset'] = Variable<int>(charOffset);
    map['title'] = Variable<String>(title);
    map['created_at'] = Variable<DateTime>(createdAt);
    return map;
  }

  BookmarksCompanion toCompanion(bool nullToAbsent) {
    return BookmarksCompanion(
      id: Value(id),
      bookId: Value(bookId),
      charOffset: Value(charOffset),
      title: Value(title),
      createdAt: Value(createdAt),
    );
  }

  factory BookmarkRow.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return BookmarkRow(
      id: serializer.fromJson<int>(json['id']),
      bookId: serializer.fromJson<int>(json['bookId']),
      charOffset: serializer.fromJson<int>(json['charOffset']),
      title: serializer.fromJson<String>(json['title']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'bookId': serializer.toJson<int>(bookId),
      'charOffset': serializer.toJson<int>(charOffset),
      'title': serializer.toJson<String>(title),
      'createdAt': serializer.toJson<DateTime>(createdAt),
    };
  }

  BookmarkRow copyWith(
          {int? id,
          int? bookId,
          int? charOffset,
          String? title,
          DateTime? createdAt}) =>
      BookmarkRow(
        id: id ?? this.id,
        bookId: bookId ?? this.bookId,
        charOffset: charOffset ?? this.charOffset,
        title: title ?? this.title,
        createdAt: createdAt ?? this.createdAt,
      );
  BookmarkRow copyWithCompanion(BookmarksCompanion data) {
    return BookmarkRow(
      id: data.id.present ? data.id.value : this.id,
      bookId: data.bookId.present ? data.bookId.value : this.bookId,
      charOffset:
          data.charOffset.present ? data.charOffset.value : this.charOffset,
      title: data.title.present ? data.title.value : this.title,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('BookmarkRow(')
          ..write('id: $id, ')
          ..write('bookId: $bookId, ')
          ..write('charOffset: $charOffset, ')
          ..write('title: $title, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, bookId, charOffset, title, createdAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is BookmarkRow &&
          other.id == this.id &&
          other.bookId == this.bookId &&
          other.charOffset == this.charOffset &&
          other.title == this.title &&
          other.createdAt == this.createdAt);
}

class BookmarksCompanion extends UpdateCompanion<BookmarkRow> {
  final Value<int> id;
  final Value<int> bookId;
  final Value<int> charOffset;
  final Value<String> title;
  final Value<DateTime> createdAt;
  const BookmarksCompanion({
    this.id = const Value.absent(),
    this.bookId = const Value.absent(),
    this.charOffset = const Value.absent(),
    this.title = const Value.absent(),
    this.createdAt = const Value.absent(),
  });
  BookmarksCompanion.insert({
    this.id = const Value.absent(),
    required int bookId,
    required int charOffset,
    required String title,
    required DateTime createdAt,
  })  : bookId = Value(bookId),
        charOffset = Value(charOffset),
        title = Value(title),
        createdAt = Value(createdAt);
  static Insertable<BookmarkRow> custom({
    Expression<int>? id,
    Expression<int>? bookId,
    Expression<int>? charOffset,
    Expression<String>? title,
    Expression<DateTime>? createdAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (bookId != null) 'book_id': bookId,
      if (charOffset != null) 'char_offset': charOffset,
      if (title != null) 'title': title,
      if (createdAt != null) 'created_at': createdAt,
    });
  }

  BookmarksCompanion copyWith(
      {Value<int>? id,
      Value<int>? bookId,
      Value<int>? charOffset,
      Value<String>? title,
      Value<DateTime>? createdAt}) {
    return BookmarksCompanion(
      id: id ?? this.id,
      bookId: bookId ?? this.bookId,
      charOffset: charOffset ?? this.charOffset,
      title: title ?? this.title,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (bookId.present) {
      map['book_id'] = Variable<int>(bookId.value);
    }
    if (charOffset.present) {
      map['char_offset'] = Variable<int>(charOffset.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('BookmarksCompanion(')
          ..write('id: $id, ')
          ..write('bookId: $bookId, ')
          ..write('charOffset: $charOffset, ')
          ..write('title: $title, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }
}

class $HighlightsTable extends Highlights
    with TableInfo<$HighlightsTable, HighlightRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $HighlightsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
      'id', aliasedName, false,
      hasAutoIncrement: true,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'));
  static const VerificationMeta _bookIdMeta = const VerificationMeta('bookId');
  @override
  late final GeneratedColumn<int> bookId = GeneratedColumn<int>(
      'book_id', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: true,
      defaultConstraints: GeneratedColumn.constraintIsAlways(
          'REFERENCES books (id) ON DELETE CASCADE'));
  static const VerificationMeta _startOffsetMeta =
      const VerificationMeta('startOffset');
  @override
  late final GeneratedColumn<int> startOffset = GeneratedColumn<int>(
      'start_offset', aliasedName, false,
      type: DriftSqlType.int, requiredDuringInsert: true);
  static const VerificationMeta _endOffsetMeta =
      const VerificationMeta('endOffset');
  @override
  late final GeneratedColumn<int> endOffset = GeneratedColumn<int>(
      'end_offset', aliasedName, false,
      type: DriftSqlType.int, requiredDuringInsert: true);
  static const VerificationMeta _colorIdMeta =
      const VerificationMeta('colorId');
  @override
  late final GeneratedColumn<int> colorId = GeneratedColumn<int>(
      'color_id', aliasedName, false,
      type: DriftSqlType.int, requiredDuringInsert: true);
  static const VerificationMeta _snippetMeta =
      const VerificationMeta('snippet');
  @override
  late final GeneratedColumn<String> snippet = GeneratedColumn<String>(
      'snippet', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _createdAtMeta =
      const VerificationMeta('createdAt');
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
      'created_at', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  @override
  List<GeneratedColumn> get $columns =>
      [id, bookId, startOffset, endOffset, colorId, snippet, createdAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'highlights';
  @override
  VerificationContext validateIntegrity(Insertable<HighlightRow> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('book_id')) {
      context.handle(_bookIdMeta,
          bookId.isAcceptableOrUnknown(data['book_id']!, _bookIdMeta));
    } else if (isInserting) {
      context.missing(_bookIdMeta);
    }
    if (data.containsKey('start_offset')) {
      context.handle(
          _startOffsetMeta,
          startOffset.isAcceptableOrUnknown(
              data['start_offset']!, _startOffsetMeta));
    } else if (isInserting) {
      context.missing(_startOffsetMeta);
    }
    if (data.containsKey('end_offset')) {
      context.handle(_endOffsetMeta,
          endOffset.isAcceptableOrUnknown(data['end_offset']!, _endOffsetMeta));
    } else if (isInserting) {
      context.missing(_endOffsetMeta);
    }
    if (data.containsKey('color_id')) {
      context.handle(_colorIdMeta,
          colorId.isAcceptableOrUnknown(data['color_id']!, _colorIdMeta));
    } else if (isInserting) {
      context.missing(_colorIdMeta);
    }
    if (data.containsKey('snippet')) {
      context.handle(_snippetMeta,
          snippet.isAcceptableOrUnknown(data['snippet']!, _snippetMeta));
    } else if (isInserting) {
      context.missing(_snippetMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(_createdAtMeta,
          createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta));
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  HighlightRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return HighlightRow(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      bookId: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}book_id'])!,
      startOffset: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}start_offset'])!,
      endOffset: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}end_offset'])!,
      colorId: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}color_id'])!,
      snippet: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}snippet'])!,
      createdAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}created_at'])!,
    );
  }

  @override
  $HighlightsTable createAlias(String alias) {
    return $HighlightsTable(attachedDatabase, alias);
  }
}

class HighlightRow extends DataClass implements Insertable<HighlightRow> {
  /// Surrogate primary key.
  final int id;

  /// FK to the owning book. `ON DELETE CASCADE` so deleting a book removes its
  /// highlights (requires `PRAGMA foreign_keys = ON`).
  final int bookId;

  /// Inclusive start char offset of the highlighted span (`start < end`).
  final int startOffset;

  /// Exclusive end char offset of the highlighted span.
  final int endOffset;

  /// The 4-color palette index (`0..3`). The actual render color is resolved
  /// (day/night aware) by the palette in a later stage; here it is just the int.
  final int colorId;

  /// The highlighted text, kept for the bookmarks-sheet list label (ADR-C4).
  final String snippet;

  /// When the highlight was created. The most-recent highlight's [colorId] is
  /// the derived "last-used color" (ADR-C4 — no extra column).
  final DateTime createdAt;
  const HighlightRow(
      {required this.id,
      required this.bookId,
      required this.startOffset,
      required this.endOffset,
      required this.colorId,
      required this.snippet,
      required this.createdAt});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['book_id'] = Variable<int>(bookId);
    map['start_offset'] = Variable<int>(startOffset);
    map['end_offset'] = Variable<int>(endOffset);
    map['color_id'] = Variable<int>(colorId);
    map['snippet'] = Variable<String>(snippet);
    map['created_at'] = Variable<DateTime>(createdAt);
    return map;
  }

  HighlightsCompanion toCompanion(bool nullToAbsent) {
    return HighlightsCompanion(
      id: Value(id),
      bookId: Value(bookId),
      startOffset: Value(startOffset),
      endOffset: Value(endOffset),
      colorId: Value(colorId),
      snippet: Value(snippet),
      createdAt: Value(createdAt),
    );
  }

  factory HighlightRow.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return HighlightRow(
      id: serializer.fromJson<int>(json['id']),
      bookId: serializer.fromJson<int>(json['bookId']),
      startOffset: serializer.fromJson<int>(json['startOffset']),
      endOffset: serializer.fromJson<int>(json['endOffset']),
      colorId: serializer.fromJson<int>(json['colorId']),
      snippet: serializer.fromJson<String>(json['snippet']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'bookId': serializer.toJson<int>(bookId),
      'startOffset': serializer.toJson<int>(startOffset),
      'endOffset': serializer.toJson<int>(endOffset),
      'colorId': serializer.toJson<int>(colorId),
      'snippet': serializer.toJson<String>(snippet),
      'createdAt': serializer.toJson<DateTime>(createdAt),
    };
  }

  HighlightRow copyWith(
          {int? id,
          int? bookId,
          int? startOffset,
          int? endOffset,
          int? colorId,
          String? snippet,
          DateTime? createdAt}) =>
      HighlightRow(
        id: id ?? this.id,
        bookId: bookId ?? this.bookId,
        startOffset: startOffset ?? this.startOffset,
        endOffset: endOffset ?? this.endOffset,
        colorId: colorId ?? this.colorId,
        snippet: snippet ?? this.snippet,
        createdAt: createdAt ?? this.createdAt,
      );
  HighlightRow copyWithCompanion(HighlightsCompanion data) {
    return HighlightRow(
      id: data.id.present ? data.id.value : this.id,
      bookId: data.bookId.present ? data.bookId.value : this.bookId,
      startOffset:
          data.startOffset.present ? data.startOffset.value : this.startOffset,
      endOffset: data.endOffset.present ? data.endOffset.value : this.endOffset,
      colorId: data.colorId.present ? data.colorId.value : this.colorId,
      snippet: data.snippet.present ? data.snippet.value : this.snippet,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('HighlightRow(')
          ..write('id: $id, ')
          ..write('bookId: $bookId, ')
          ..write('startOffset: $startOffset, ')
          ..write('endOffset: $endOffset, ')
          ..write('colorId: $colorId, ')
          ..write('snippet: $snippet, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
      id, bookId, startOffset, endOffset, colorId, snippet, createdAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is HighlightRow &&
          other.id == this.id &&
          other.bookId == this.bookId &&
          other.startOffset == this.startOffset &&
          other.endOffset == this.endOffset &&
          other.colorId == this.colorId &&
          other.snippet == this.snippet &&
          other.createdAt == this.createdAt);
}

class HighlightsCompanion extends UpdateCompanion<HighlightRow> {
  final Value<int> id;
  final Value<int> bookId;
  final Value<int> startOffset;
  final Value<int> endOffset;
  final Value<int> colorId;
  final Value<String> snippet;
  final Value<DateTime> createdAt;
  const HighlightsCompanion({
    this.id = const Value.absent(),
    this.bookId = const Value.absent(),
    this.startOffset = const Value.absent(),
    this.endOffset = const Value.absent(),
    this.colorId = const Value.absent(),
    this.snippet = const Value.absent(),
    this.createdAt = const Value.absent(),
  });
  HighlightsCompanion.insert({
    this.id = const Value.absent(),
    required int bookId,
    required int startOffset,
    required int endOffset,
    required int colorId,
    required String snippet,
    required DateTime createdAt,
  })  : bookId = Value(bookId),
        startOffset = Value(startOffset),
        endOffset = Value(endOffset),
        colorId = Value(colorId),
        snippet = Value(snippet),
        createdAt = Value(createdAt);
  static Insertable<HighlightRow> custom({
    Expression<int>? id,
    Expression<int>? bookId,
    Expression<int>? startOffset,
    Expression<int>? endOffset,
    Expression<int>? colorId,
    Expression<String>? snippet,
    Expression<DateTime>? createdAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (bookId != null) 'book_id': bookId,
      if (startOffset != null) 'start_offset': startOffset,
      if (endOffset != null) 'end_offset': endOffset,
      if (colorId != null) 'color_id': colorId,
      if (snippet != null) 'snippet': snippet,
      if (createdAt != null) 'created_at': createdAt,
    });
  }

  HighlightsCompanion copyWith(
      {Value<int>? id,
      Value<int>? bookId,
      Value<int>? startOffset,
      Value<int>? endOffset,
      Value<int>? colorId,
      Value<String>? snippet,
      Value<DateTime>? createdAt}) {
    return HighlightsCompanion(
      id: id ?? this.id,
      bookId: bookId ?? this.bookId,
      startOffset: startOffset ?? this.startOffset,
      endOffset: endOffset ?? this.endOffset,
      colorId: colorId ?? this.colorId,
      snippet: snippet ?? this.snippet,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (bookId.present) {
      map['book_id'] = Variable<int>(bookId.value);
    }
    if (startOffset.present) {
      map['start_offset'] = Variable<int>(startOffset.value);
    }
    if (endOffset.present) {
      map['end_offset'] = Variable<int>(endOffset.value);
    }
    if (colorId.present) {
      map['color_id'] = Variable<int>(colorId.value);
    }
    if (snippet.present) {
      map['snippet'] = Variable<String>(snippet.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('HighlightsCompanion(')
          ..write('id: $id, ')
          ..write('bookId: $bookId, ')
          ..write('startOffset: $startOffset, ')
          ..write('endOffset: $endOffset, ')
          ..write('colorId: $colorId, ')
          ..write('snippet: $snippet, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $BooksTable books = $BooksTable(this);
  late final $ReadingEntriesTable readingEntries = $ReadingEntriesTable(this);
  late final $HabitsTable habits = $HabitsTable(this);
  late final $ReaderSettingsTable readerSettings = $ReaderSettingsTable(this);
  late final $ReaderControlsTable readerControls = $ReaderControlsTable(this);
  late final $BookmarksTable bookmarks = $BookmarksTable(this);
  late final $HighlightsTable highlights = $HighlightsTable(this);
  late final Index idxReadingEntriesDate = Index('idx_reading_entries_date',
      'CREATE INDEX idx_reading_entries_date ON reading_entries (date)');
  late final BookDao bookDao = BookDao(this as AppDatabase);
  late final ReadingEntryDao readingEntryDao =
      ReadingEntryDao(this as AppDatabase);
  late final HabitDao habitDao = HabitDao(this as AppDatabase);
  late final ReaderSettingsDao readerSettingsDao =
      ReaderSettingsDao(this as AppDatabase);
  late final ReaderControlsDao readerControlsDao =
      ReaderControlsDao(this as AppDatabase);
  late final BookmarksDao bookmarksDao = BookmarksDao(this as AppDatabase);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
        books,
        readingEntries,
        habits,
        readerSettings,
        readerControls,
        bookmarks,
        highlights,
        idxReadingEntriesDate
      ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules(
        [
          WritePropagation(
            on: TableUpdateQuery.onTableName('books',
                limitUpdateKind: UpdateKind.delete),
            result: [
              TableUpdate('reading_entries', kind: UpdateKind.delete),
            ],
          ),
          WritePropagation(
            on: TableUpdateQuery.onTableName('books',
                limitUpdateKind: UpdateKind.delete),
            result: [
              TableUpdate('reader_settings', kind: UpdateKind.delete),
            ],
          ),
          WritePropagation(
            on: TableUpdateQuery.onTableName('books',
                limitUpdateKind: UpdateKind.delete),
            result: [
              TableUpdate('bookmarks', kind: UpdateKind.delete),
            ],
          ),
          WritePropagation(
            on: TableUpdateQuery.onTableName('books',
                limitUpdateKind: UpdateKind.delete),
            result: [
              TableUpdate('highlights', kind: UpdateKind.delete),
            ],
          ),
        ],
      );
}

typedef $$BooksTableCreateCompanionBuilder = BooksCompanion Function({
  Value<int> id,
  required String title,
  Value<String> author,
  required int totalPages,
  Value<int> startPage,
  Value<int> currentPage,
  required DateTime createdAt,
  Value<DateTime?> finishedAt,
  Value<int?> categoryId,
  Value<bool> reminderEnabled,
  Value<String?> reminderTime,
  Value<String?> uuid,
  Value<String> format,
  Value<String?> filePath,
  Value<String?> fileHash,
  Value<int> totalChars,
  Value<String?> seriesName,
  Value<String?> seriesIndex,
  Value<int> bookmarkOffset,
  Value<int> confirmedOffset,
});
typedef $$BooksTableUpdateCompanionBuilder = BooksCompanion Function({
  Value<int> id,
  Value<String> title,
  Value<String> author,
  Value<int> totalPages,
  Value<int> startPage,
  Value<int> currentPage,
  Value<DateTime> createdAt,
  Value<DateTime?> finishedAt,
  Value<int?> categoryId,
  Value<bool> reminderEnabled,
  Value<String?> reminderTime,
  Value<String?> uuid,
  Value<String> format,
  Value<String?> filePath,
  Value<String?> fileHash,
  Value<int> totalChars,
  Value<String?> seriesName,
  Value<String?> seriesIndex,
  Value<int> bookmarkOffset,
  Value<int> confirmedOffset,
});

final class $$BooksTableReferences
    extends BaseReferences<_$AppDatabase, $BooksTable, BookRow> {
  $$BooksTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$ReadingEntriesTable, List<ReadingEntryRow>>
      _readingEntriesRefsTable(_$AppDatabase db) =>
          MultiTypedResultKey.fromTable(db.readingEntries,
              aliasName:
                  $_aliasNameGenerator(db.books.id, db.readingEntries.bookId));

  $$ReadingEntriesTableProcessedTableManager get readingEntriesRefs {
    final manager = $$ReadingEntriesTableTableManager($_db, $_db.readingEntries)
        .filter((f) => f.bookId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_readingEntriesRefsTable($_db));
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: cache));
  }

  static MultiTypedResultKey<$ReaderSettingsTable, List<ReaderSettingsRow>>
      _readerSettingsRefsTable(_$AppDatabase db) =>
          MultiTypedResultKey.fromTable(db.readerSettings,
              aliasName:
                  $_aliasNameGenerator(db.books.id, db.readerSettings.bookId));

  $$ReaderSettingsTableProcessedTableManager get readerSettingsRefs {
    final manager = $$ReaderSettingsTableTableManager($_db, $_db.readerSettings)
        .filter((f) => f.bookId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_readerSettingsRefsTable($_db));
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: cache));
  }

  static MultiTypedResultKey<$BookmarksTable, List<BookmarkRow>>
      _bookmarksRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
          db.bookmarks,
          aliasName: $_aliasNameGenerator(db.books.id, db.bookmarks.bookId));

  $$BookmarksTableProcessedTableManager get bookmarksRefs {
    final manager = $$BookmarksTableTableManager($_db, $_db.bookmarks)
        .filter((f) => f.bookId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_bookmarksRefsTable($_db));
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: cache));
  }

  static MultiTypedResultKey<$HighlightsTable, List<HighlightRow>>
      _highlightsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
          db.highlights,
          aliasName: $_aliasNameGenerator(db.books.id, db.highlights.bookId));

  $$HighlightsTableProcessedTableManager get highlightsRefs {
    final manager = $$HighlightsTableTableManager($_db, $_db.highlights)
        .filter((f) => f.bookId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_highlightsRefsTable($_db));
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: cache));
  }
}

class $$BooksTableFilterComposer extends Composer<_$AppDatabase, $BooksTable> {
  $$BooksTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get title => $composableBuilder(
      column: $table.title, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get author => $composableBuilder(
      column: $table.author, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get totalPages => $composableBuilder(
      column: $table.totalPages, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get startPage => $composableBuilder(
      column: $table.startPage, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get currentPage => $composableBuilder(
      column: $table.currentPage, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get finishedAt => $composableBuilder(
      column: $table.finishedAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get categoryId => $composableBuilder(
      column: $table.categoryId, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get reminderEnabled => $composableBuilder(
      column: $table.reminderEnabled,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get reminderTime => $composableBuilder(
      column: $table.reminderTime, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get uuid => $composableBuilder(
      column: $table.uuid, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get format => $composableBuilder(
      column: $table.format, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get filePath => $composableBuilder(
      column: $table.filePath, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get fileHash => $composableBuilder(
      column: $table.fileHash, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get totalChars => $composableBuilder(
      column: $table.totalChars, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get seriesName => $composableBuilder(
      column: $table.seriesName, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get seriesIndex => $composableBuilder(
      column: $table.seriesIndex, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get bookmarkOffset => $composableBuilder(
      column: $table.bookmarkOffset,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get confirmedOffset => $composableBuilder(
      column: $table.confirmedOffset,
      builder: (column) => ColumnFilters(column));

  Expression<bool> readingEntriesRefs(
      Expression<bool> Function($$ReadingEntriesTableFilterComposer f) f) {
    final $$ReadingEntriesTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.readingEntries,
        getReferencedColumn: (t) => t.bookId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ReadingEntriesTableFilterComposer(
              $db: $db,
              $table: $db.readingEntries,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }

  Expression<bool> readerSettingsRefs(
      Expression<bool> Function($$ReaderSettingsTableFilterComposer f) f) {
    final $$ReaderSettingsTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.readerSettings,
        getReferencedColumn: (t) => t.bookId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ReaderSettingsTableFilterComposer(
              $db: $db,
              $table: $db.readerSettings,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }

  Expression<bool> bookmarksRefs(
      Expression<bool> Function($$BookmarksTableFilterComposer f) f) {
    final $$BookmarksTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.bookmarks,
        getReferencedColumn: (t) => t.bookId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BookmarksTableFilterComposer(
              $db: $db,
              $table: $db.bookmarks,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }

  Expression<bool> highlightsRefs(
      Expression<bool> Function($$HighlightsTableFilterComposer f) f) {
    final $$HighlightsTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.highlights,
        getReferencedColumn: (t) => t.bookId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$HighlightsTableFilterComposer(
              $db: $db,
              $table: $db.highlights,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }
}

class $$BooksTableOrderingComposer
    extends Composer<_$AppDatabase, $BooksTable> {
  $$BooksTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get title => $composableBuilder(
      column: $table.title, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get author => $composableBuilder(
      column: $table.author, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get totalPages => $composableBuilder(
      column: $table.totalPages, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get startPage => $composableBuilder(
      column: $table.startPage, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get currentPage => $composableBuilder(
      column: $table.currentPage, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get finishedAt => $composableBuilder(
      column: $table.finishedAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get categoryId => $composableBuilder(
      column: $table.categoryId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get reminderEnabled => $composableBuilder(
      column: $table.reminderEnabled,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get reminderTime => $composableBuilder(
      column: $table.reminderTime,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get uuid => $composableBuilder(
      column: $table.uuid, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get format => $composableBuilder(
      column: $table.format, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get filePath => $composableBuilder(
      column: $table.filePath, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get fileHash => $composableBuilder(
      column: $table.fileHash, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get totalChars => $composableBuilder(
      column: $table.totalChars, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get seriesName => $composableBuilder(
      column: $table.seriesName, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get seriesIndex => $composableBuilder(
      column: $table.seriesIndex, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get bookmarkOffset => $composableBuilder(
      column: $table.bookmarkOffset,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get confirmedOffset => $composableBuilder(
      column: $table.confirmedOffset,
      builder: (column) => ColumnOrderings(column));
}

class $$BooksTableAnnotationComposer
    extends Composer<_$AppDatabase, $BooksTable> {
  $$BooksTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get author =>
      $composableBuilder(column: $table.author, builder: (column) => column);

  GeneratedColumn<int> get totalPages => $composableBuilder(
      column: $table.totalPages, builder: (column) => column);

  GeneratedColumn<int> get startPage =>
      $composableBuilder(column: $table.startPage, builder: (column) => column);

  GeneratedColumn<int> get currentPage => $composableBuilder(
      column: $table.currentPage, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get finishedAt => $composableBuilder(
      column: $table.finishedAt, builder: (column) => column);

  GeneratedColumn<int> get categoryId => $composableBuilder(
      column: $table.categoryId, builder: (column) => column);

  GeneratedColumn<bool> get reminderEnabled => $composableBuilder(
      column: $table.reminderEnabled, builder: (column) => column);

  GeneratedColumn<String> get reminderTime => $composableBuilder(
      column: $table.reminderTime, builder: (column) => column);

  GeneratedColumn<String> get uuid =>
      $composableBuilder(column: $table.uuid, builder: (column) => column);

  GeneratedColumn<String> get format =>
      $composableBuilder(column: $table.format, builder: (column) => column);

  GeneratedColumn<String> get filePath =>
      $composableBuilder(column: $table.filePath, builder: (column) => column);

  GeneratedColumn<String> get fileHash =>
      $composableBuilder(column: $table.fileHash, builder: (column) => column);

  GeneratedColumn<int> get totalChars => $composableBuilder(
      column: $table.totalChars, builder: (column) => column);

  GeneratedColumn<String> get seriesName => $composableBuilder(
      column: $table.seriesName, builder: (column) => column);

  GeneratedColumn<String> get seriesIndex => $composableBuilder(
      column: $table.seriesIndex, builder: (column) => column);

  GeneratedColumn<int> get bookmarkOffset => $composableBuilder(
      column: $table.bookmarkOffset, builder: (column) => column);

  GeneratedColumn<int> get confirmedOffset => $composableBuilder(
      column: $table.confirmedOffset, builder: (column) => column);

  Expression<T> readingEntriesRefs<T extends Object>(
      Expression<T> Function($$ReadingEntriesTableAnnotationComposer a) f) {
    final $$ReadingEntriesTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.readingEntries,
        getReferencedColumn: (t) => t.bookId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ReadingEntriesTableAnnotationComposer(
              $db: $db,
              $table: $db.readingEntries,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }

  Expression<T> readerSettingsRefs<T extends Object>(
      Expression<T> Function($$ReaderSettingsTableAnnotationComposer a) f) {
    final $$ReaderSettingsTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.readerSettings,
        getReferencedColumn: (t) => t.bookId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ReaderSettingsTableAnnotationComposer(
              $db: $db,
              $table: $db.readerSettings,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }

  Expression<T> bookmarksRefs<T extends Object>(
      Expression<T> Function($$BookmarksTableAnnotationComposer a) f) {
    final $$BookmarksTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.bookmarks,
        getReferencedColumn: (t) => t.bookId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BookmarksTableAnnotationComposer(
              $db: $db,
              $table: $db.bookmarks,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }

  Expression<T> highlightsRefs<T extends Object>(
      Expression<T> Function($$HighlightsTableAnnotationComposer a) f) {
    final $$HighlightsTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.highlights,
        getReferencedColumn: (t) => t.bookId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$HighlightsTableAnnotationComposer(
              $db: $db,
              $table: $db.highlights,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }
}

class $$BooksTableTableManager extends RootTableManager<
    _$AppDatabase,
    $BooksTable,
    BookRow,
    $$BooksTableFilterComposer,
    $$BooksTableOrderingComposer,
    $$BooksTableAnnotationComposer,
    $$BooksTableCreateCompanionBuilder,
    $$BooksTableUpdateCompanionBuilder,
    (BookRow, $$BooksTableReferences),
    BookRow,
    PrefetchHooks Function(
        {bool readingEntriesRefs,
        bool readerSettingsRefs,
        bool bookmarksRefs,
        bool highlightsRefs})> {
  $$BooksTableTableManager(_$AppDatabase db, $BooksTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$BooksTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$BooksTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$BooksTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<String> title = const Value.absent(),
            Value<String> author = const Value.absent(),
            Value<int> totalPages = const Value.absent(),
            Value<int> startPage = const Value.absent(),
            Value<int> currentPage = const Value.absent(),
            Value<DateTime> createdAt = const Value.absent(),
            Value<DateTime?> finishedAt = const Value.absent(),
            Value<int?> categoryId = const Value.absent(),
            Value<bool> reminderEnabled = const Value.absent(),
            Value<String?> reminderTime = const Value.absent(),
            Value<String?> uuid = const Value.absent(),
            Value<String> format = const Value.absent(),
            Value<String?> filePath = const Value.absent(),
            Value<String?> fileHash = const Value.absent(),
            Value<int> totalChars = const Value.absent(),
            Value<String?> seriesName = const Value.absent(),
            Value<String?> seriesIndex = const Value.absent(),
            Value<int> bookmarkOffset = const Value.absent(),
            Value<int> confirmedOffset = const Value.absent(),
          }) =>
              BooksCompanion(
            id: id,
            title: title,
            author: author,
            totalPages: totalPages,
            startPage: startPage,
            currentPage: currentPage,
            createdAt: createdAt,
            finishedAt: finishedAt,
            categoryId: categoryId,
            reminderEnabled: reminderEnabled,
            reminderTime: reminderTime,
            uuid: uuid,
            format: format,
            filePath: filePath,
            fileHash: fileHash,
            totalChars: totalChars,
            seriesName: seriesName,
            seriesIndex: seriesIndex,
            bookmarkOffset: bookmarkOffset,
            confirmedOffset: confirmedOffset,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            required String title,
            Value<String> author = const Value.absent(),
            required int totalPages,
            Value<int> startPage = const Value.absent(),
            Value<int> currentPage = const Value.absent(),
            required DateTime createdAt,
            Value<DateTime?> finishedAt = const Value.absent(),
            Value<int?> categoryId = const Value.absent(),
            Value<bool> reminderEnabled = const Value.absent(),
            Value<String?> reminderTime = const Value.absent(),
            Value<String?> uuid = const Value.absent(),
            Value<String> format = const Value.absent(),
            Value<String?> filePath = const Value.absent(),
            Value<String?> fileHash = const Value.absent(),
            Value<int> totalChars = const Value.absent(),
            Value<String?> seriesName = const Value.absent(),
            Value<String?> seriesIndex = const Value.absent(),
            Value<int> bookmarkOffset = const Value.absent(),
            Value<int> confirmedOffset = const Value.absent(),
          }) =>
              BooksCompanion.insert(
            id: id,
            title: title,
            author: author,
            totalPages: totalPages,
            startPage: startPage,
            currentPage: currentPage,
            createdAt: createdAt,
            finishedAt: finishedAt,
            categoryId: categoryId,
            reminderEnabled: reminderEnabled,
            reminderTime: reminderTime,
            uuid: uuid,
            format: format,
            filePath: filePath,
            fileHash: fileHash,
            totalChars: totalChars,
            seriesName: seriesName,
            seriesIndex: seriesIndex,
            bookmarkOffset: bookmarkOffset,
            confirmedOffset: confirmedOffset,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) =>
                  (e.readTable(table), $$BooksTableReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: (
              {readingEntriesRefs = false,
              readerSettingsRefs = false,
              bookmarksRefs = false,
              highlightsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [
                if (readingEntriesRefs) db.readingEntries,
                if (readerSettingsRefs) db.readerSettings,
                if (bookmarksRefs) db.bookmarks,
                if (highlightsRefs) db.highlights
              ],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (readingEntriesRefs)
                    await $_getPrefetchedData<BookRow, $BooksTable,
                            ReadingEntryRow>(
                        currentTable: table,
                        referencedTable:
                            $$BooksTableReferences._readingEntriesRefsTable(db),
                        managerFromTypedResult: (p0) =>
                            $$BooksTableReferences(db, table, p0)
                                .readingEntriesRefs,
                        referencedItemsForCurrentItem: (item,
                                referencedItems) =>
                            referencedItems.where((e) => e.bookId == item.id),
                        typedResults: items),
                  if (readerSettingsRefs)
                    await $_getPrefetchedData<BookRow, $BooksTable,
                            ReaderSettingsRow>(
                        currentTable: table,
                        referencedTable:
                            $$BooksTableReferences._readerSettingsRefsTable(db),
                        managerFromTypedResult: (p0) =>
                            $$BooksTableReferences(db, table, p0)
                                .readerSettingsRefs,
                        referencedItemsForCurrentItem: (item,
                                referencedItems) =>
                            referencedItems.where((e) => e.bookId == item.id),
                        typedResults: items),
                  if (bookmarksRefs)
                    await $_getPrefetchedData<BookRow, $BooksTable,
                            BookmarkRow>(
                        currentTable: table,
                        referencedTable:
                            $$BooksTableReferences._bookmarksRefsTable(db),
                        managerFromTypedResult: (p0) =>
                            $$BooksTableReferences(db, table, p0).bookmarksRefs,
                        referencedItemsForCurrentItem: (item,
                                referencedItems) =>
                            referencedItems.where((e) => e.bookId == item.id),
                        typedResults: items),
                  if (highlightsRefs)
                    await $_getPrefetchedData<BookRow, $BooksTable,
                            HighlightRow>(
                        currentTable: table,
                        referencedTable:
                            $$BooksTableReferences._highlightsRefsTable(db),
                        managerFromTypedResult: (p0) =>
                            $$BooksTableReferences(db, table, p0)
                                .highlightsRefs,
                        referencedItemsForCurrentItem: (item,
                                referencedItems) =>
                            referencedItems.where((e) => e.bookId == item.id),
                        typedResults: items)
                ];
              },
            );
          },
        ));
}

typedef $$BooksTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $BooksTable,
    BookRow,
    $$BooksTableFilterComposer,
    $$BooksTableOrderingComposer,
    $$BooksTableAnnotationComposer,
    $$BooksTableCreateCompanionBuilder,
    $$BooksTableUpdateCompanionBuilder,
    (BookRow, $$BooksTableReferences),
    BookRow,
    PrefetchHooks Function(
        {bool readingEntriesRefs,
        bool readerSettingsRefs,
        bool bookmarksRefs,
        bool highlightsRefs})>;
typedef $$ReadingEntriesTableCreateCompanionBuilder = ReadingEntriesCompanion
    Function({
  Value<int> id,
  required int bookId,
  required String date,
  required int endPage,
  required int pagesRead,
  required DateTime updatedAt,
  Value<String?> uuid,
});
typedef $$ReadingEntriesTableUpdateCompanionBuilder = ReadingEntriesCompanion
    Function({
  Value<int> id,
  Value<int> bookId,
  Value<String> date,
  Value<int> endPage,
  Value<int> pagesRead,
  Value<DateTime> updatedAt,
  Value<String?> uuid,
});

final class $$ReadingEntriesTableReferences extends BaseReferences<
    _$AppDatabase, $ReadingEntriesTable, ReadingEntryRow> {
  $$ReadingEntriesTableReferences(
      super.$_db, super.$_table, super.$_typedResult);

  static $BooksTable _bookIdTable(_$AppDatabase db) => db.books
      .createAlias($_aliasNameGenerator(db.readingEntries.bookId, db.books.id));

  $$BooksTableProcessedTableManager get bookId {
    final $_column = $_itemColumn<int>('book_id')!;

    final manager = $$BooksTableTableManager($_db, $_db.books)
        .filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_bookIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: [item]));
  }
}

class $$ReadingEntriesTableFilterComposer
    extends Composer<_$AppDatabase, $ReadingEntriesTable> {
  $$ReadingEntriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get date => $composableBuilder(
      column: $table.date, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get endPage => $composableBuilder(
      column: $table.endPage, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get pagesRead => $composableBuilder(
      column: $table.pagesRead, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
      column: $table.updatedAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get uuid => $composableBuilder(
      column: $table.uuid, builder: (column) => ColumnFilters(column));

  $$BooksTableFilterComposer get bookId {
    final $$BooksTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.bookId,
        referencedTable: $db.books,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BooksTableFilterComposer(
              $db: $db,
              $table: $db.books,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$ReadingEntriesTableOrderingComposer
    extends Composer<_$AppDatabase, $ReadingEntriesTable> {
  $$ReadingEntriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get date => $composableBuilder(
      column: $table.date, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get endPage => $composableBuilder(
      column: $table.endPage, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get pagesRead => $composableBuilder(
      column: $table.pagesRead, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
      column: $table.updatedAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get uuid => $composableBuilder(
      column: $table.uuid, builder: (column) => ColumnOrderings(column));

  $$BooksTableOrderingComposer get bookId {
    final $$BooksTableOrderingComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.bookId,
        referencedTable: $db.books,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BooksTableOrderingComposer(
              $db: $db,
              $table: $db.books,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$ReadingEntriesTableAnnotationComposer
    extends Composer<_$AppDatabase, $ReadingEntriesTable> {
  $$ReadingEntriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get date =>
      $composableBuilder(column: $table.date, builder: (column) => column);

  GeneratedColumn<int> get endPage =>
      $composableBuilder(column: $table.endPage, builder: (column) => column);

  GeneratedColumn<int> get pagesRead =>
      $composableBuilder(column: $table.pagesRead, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<String> get uuid =>
      $composableBuilder(column: $table.uuid, builder: (column) => column);

  $$BooksTableAnnotationComposer get bookId {
    final $$BooksTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.bookId,
        referencedTable: $db.books,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BooksTableAnnotationComposer(
              $db: $db,
              $table: $db.books,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$ReadingEntriesTableTableManager extends RootTableManager<
    _$AppDatabase,
    $ReadingEntriesTable,
    ReadingEntryRow,
    $$ReadingEntriesTableFilterComposer,
    $$ReadingEntriesTableOrderingComposer,
    $$ReadingEntriesTableAnnotationComposer,
    $$ReadingEntriesTableCreateCompanionBuilder,
    $$ReadingEntriesTableUpdateCompanionBuilder,
    (ReadingEntryRow, $$ReadingEntriesTableReferences),
    ReadingEntryRow,
    PrefetchHooks Function({bool bookId})> {
  $$ReadingEntriesTableTableManager(
      _$AppDatabase db, $ReadingEntriesTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ReadingEntriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ReadingEntriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ReadingEntriesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<int> bookId = const Value.absent(),
            Value<String> date = const Value.absent(),
            Value<int> endPage = const Value.absent(),
            Value<int> pagesRead = const Value.absent(),
            Value<DateTime> updatedAt = const Value.absent(),
            Value<String?> uuid = const Value.absent(),
          }) =>
              ReadingEntriesCompanion(
            id: id,
            bookId: bookId,
            date: date,
            endPage: endPage,
            pagesRead: pagesRead,
            updatedAt: updatedAt,
            uuid: uuid,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            required int bookId,
            required String date,
            required int endPage,
            required int pagesRead,
            required DateTime updatedAt,
            Value<String?> uuid = const Value.absent(),
          }) =>
              ReadingEntriesCompanion.insert(
            id: id,
            bookId: bookId,
            date: date,
            endPage: endPage,
            pagesRead: pagesRead,
            updatedAt: updatedAt,
            uuid: uuid,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable(table),
                    $$ReadingEntriesTableReferences(db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: ({bookId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins: <
                  T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic>>(state) {
                if (bookId) {
                  state = state.withJoin(
                    currentTable: table,
                    currentColumn: table.bookId,
                    referencedTable:
                        $$ReadingEntriesTableReferences._bookIdTable(db),
                    referencedColumn:
                        $$ReadingEntriesTableReferences._bookIdTable(db).id,
                  ) as T;
                }

                return state;
              },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ));
}

typedef $$ReadingEntriesTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $ReadingEntriesTable,
    ReadingEntryRow,
    $$ReadingEntriesTableFilterComposer,
    $$ReadingEntriesTableOrderingComposer,
    $$ReadingEntriesTableAnnotationComposer,
    $$ReadingEntriesTableCreateCompanionBuilder,
    $$ReadingEntriesTableUpdateCompanionBuilder,
    (ReadingEntryRow, $$ReadingEntriesTableReferences),
    ReadingEntryRow,
    PrefetchHooks Function({bool bookId})>;
typedef $$HabitsTableCreateCompanionBuilder = HabitsCompanion Function({
  Value<int> id,
  required String name,
  required String type,
  Value<int?> targetPages,
  required DateTime createdAt,
  Value<DateTime?> archivedAt,
  Value<int> sortOrder,
  Value<int?> categoryId,
});
typedef $$HabitsTableUpdateCompanionBuilder = HabitsCompanion Function({
  Value<int> id,
  Value<String> name,
  Value<String> type,
  Value<int?> targetPages,
  Value<DateTime> createdAt,
  Value<DateTime?> archivedAt,
  Value<int> sortOrder,
  Value<int?> categoryId,
});

class $$HabitsTableFilterComposer
    extends Composer<_$AppDatabase, $HabitsTable> {
  $$HabitsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get name => $composableBuilder(
      column: $table.name, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get type => $composableBuilder(
      column: $table.type, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get targetPages => $composableBuilder(
      column: $table.targetPages, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get archivedAt => $composableBuilder(
      column: $table.archivedAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get sortOrder => $composableBuilder(
      column: $table.sortOrder, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get categoryId => $composableBuilder(
      column: $table.categoryId, builder: (column) => ColumnFilters(column));
}

class $$HabitsTableOrderingComposer
    extends Composer<_$AppDatabase, $HabitsTable> {
  $$HabitsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get name => $composableBuilder(
      column: $table.name, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get type => $composableBuilder(
      column: $table.type, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get targetPages => $composableBuilder(
      column: $table.targetPages, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get archivedAt => $composableBuilder(
      column: $table.archivedAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get sortOrder => $composableBuilder(
      column: $table.sortOrder, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get categoryId => $composableBuilder(
      column: $table.categoryId, builder: (column) => ColumnOrderings(column));
}

class $$HabitsTableAnnotationComposer
    extends Composer<_$AppDatabase, $HabitsTable> {
  $$HabitsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get type =>
      $composableBuilder(column: $table.type, builder: (column) => column);

  GeneratedColumn<int> get targetPages => $composableBuilder(
      column: $table.targetPages, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get archivedAt => $composableBuilder(
      column: $table.archivedAt, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<int> get categoryId => $composableBuilder(
      column: $table.categoryId, builder: (column) => column);
}

class $$HabitsTableTableManager extends RootTableManager<
    _$AppDatabase,
    $HabitsTable,
    HabitRow,
    $$HabitsTableFilterComposer,
    $$HabitsTableOrderingComposer,
    $$HabitsTableAnnotationComposer,
    $$HabitsTableCreateCompanionBuilder,
    $$HabitsTableUpdateCompanionBuilder,
    (HabitRow, BaseReferences<_$AppDatabase, $HabitsTable, HabitRow>),
    HabitRow,
    PrefetchHooks Function()> {
  $$HabitsTableTableManager(_$AppDatabase db, $HabitsTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$HabitsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$HabitsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$HabitsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<String> name = const Value.absent(),
            Value<String> type = const Value.absent(),
            Value<int?> targetPages = const Value.absent(),
            Value<DateTime> createdAt = const Value.absent(),
            Value<DateTime?> archivedAt = const Value.absent(),
            Value<int> sortOrder = const Value.absent(),
            Value<int?> categoryId = const Value.absent(),
          }) =>
              HabitsCompanion(
            id: id,
            name: name,
            type: type,
            targetPages: targetPages,
            createdAt: createdAt,
            archivedAt: archivedAt,
            sortOrder: sortOrder,
            categoryId: categoryId,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            required String name,
            required String type,
            Value<int?> targetPages = const Value.absent(),
            required DateTime createdAt,
            Value<DateTime?> archivedAt = const Value.absent(),
            Value<int> sortOrder = const Value.absent(),
            Value<int?> categoryId = const Value.absent(),
          }) =>
              HabitsCompanion.insert(
            id: id,
            name: name,
            type: type,
            targetPages: targetPages,
            createdAt: createdAt,
            archivedAt: archivedAt,
            sortOrder: sortOrder,
            categoryId: categoryId,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ));
}

typedef $$HabitsTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $HabitsTable,
    HabitRow,
    $$HabitsTableFilterComposer,
    $$HabitsTableOrderingComposer,
    $$HabitsTableAnnotationComposer,
    $$HabitsTableCreateCompanionBuilder,
    $$HabitsTableUpdateCompanionBuilder,
    (HabitRow, BaseReferences<_$AppDatabase, $HabitsTable, HabitRow>),
    HabitRow,
    PrefetchHooks Function()>;
typedef $$ReaderSettingsTableCreateCompanionBuilder = ReaderSettingsCompanion
    Function({
  Value<int> id,
  Value<int?> bookId,
  Value<double?> fontScale,
  Value<String?> fontFamily,
  Value<String?> themeMode,
  Value<String?> orientationLock,
  Value<String> readingMargin,
  Value<String?> fontWeight,
  Value<String?> lineSpacing,
});
typedef $$ReaderSettingsTableUpdateCompanionBuilder = ReaderSettingsCompanion
    Function({
  Value<int> id,
  Value<int?> bookId,
  Value<double?> fontScale,
  Value<String?> fontFamily,
  Value<String?> themeMode,
  Value<String?> orientationLock,
  Value<String> readingMargin,
  Value<String?> fontWeight,
  Value<String?> lineSpacing,
});

final class $$ReaderSettingsTableReferences extends BaseReferences<
    _$AppDatabase, $ReaderSettingsTable, ReaderSettingsRow> {
  $$ReaderSettingsTableReferences(
      super.$_db, super.$_table, super.$_typedResult);

  static $BooksTable _bookIdTable(_$AppDatabase db) => db.books
      .createAlias($_aliasNameGenerator(db.readerSettings.bookId, db.books.id));

  $$BooksTableProcessedTableManager? get bookId {
    final $_column = $_itemColumn<int>('book_id');
    if ($_column == null) return null;
    final manager = $$BooksTableTableManager($_db, $_db.books)
        .filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_bookIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: [item]));
  }
}

class $$ReaderSettingsTableFilterComposer
    extends Composer<_$AppDatabase, $ReaderSettingsTable> {
  $$ReaderSettingsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<double> get fontScale => $composableBuilder(
      column: $table.fontScale, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get fontFamily => $composableBuilder(
      column: $table.fontFamily, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get themeMode => $composableBuilder(
      column: $table.themeMode, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get orientationLock => $composableBuilder(
      column: $table.orientationLock,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get readingMargin => $composableBuilder(
      column: $table.readingMargin, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get fontWeight => $composableBuilder(
      column: $table.fontWeight, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get lineSpacing => $composableBuilder(
      column: $table.lineSpacing, builder: (column) => ColumnFilters(column));

  $$BooksTableFilterComposer get bookId {
    final $$BooksTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.bookId,
        referencedTable: $db.books,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BooksTableFilterComposer(
              $db: $db,
              $table: $db.books,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$ReaderSettingsTableOrderingComposer
    extends Composer<_$AppDatabase, $ReaderSettingsTable> {
  $$ReaderSettingsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<double> get fontScale => $composableBuilder(
      column: $table.fontScale, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get fontFamily => $composableBuilder(
      column: $table.fontFamily, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get themeMode => $composableBuilder(
      column: $table.themeMode, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get orientationLock => $composableBuilder(
      column: $table.orientationLock,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get readingMargin => $composableBuilder(
      column: $table.readingMargin,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get fontWeight => $composableBuilder(
      column: $table.fontWeight, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get lineSpacing => $composableBuilder(
      column: $table.lineSpacing, builder: (column) => ColumnOrderings(column));

  $$BooksTableOrderingComposer get bookId {
    final $$BooksTableOrderingComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.bookId,
        referencedTable: $db.books,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BooksTableOrderingComposer(
              $db: $db,
              $table: $db.books,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$ReaderSettingsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ReaderSettingsTable> {
  $$ReaderSettingsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<double> get fontScale =>
      $composableBuilder(column: $table.fontScale, builder: (column) => column);

  GeneratedColumn<String> get fontFamily => $composableBuilder(
      column: $table.fontFamily, builder: (column) => column);

  GeneratedColumn<String> get themeMode =>
      $composableBuilder(column: $table.themeMode, builder: (column) => column);

  GeneratedColumn<String> get orientationLock => $composableBuilder(
      column: $table.orientationLock, builder: (column) => column);

  GeneratedColumn<String> get readingMargin => $composableBuilder(
      column: $table.readingMargin, builder: (column) => column);

  GeneratedColumn<String> get fontWeight => $composableBuilder(
      column: $table.fontWeight, builder: (column) => column);

  GeneratedColumn<String> get lineSpacing => $composableBuilder(
      column: $table.lineSpacing, builder: (column) => column);

  $$BooksTableAnnotationComposer get bookId {
    final $$BooksTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.bookId,
        referencedTable: $db.books,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BooksTableAnnotationComposer(
              $db: $db,
              $table: $db.books,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$ReaderSettingsTableTableManager extends RootTableManager<
    _$AppDatabase,
    $ReaderSettingsTable,
    ReaderSettingsRow,
    $$ReaderSettingsTableFilterComposer,
    $$ReaderSettingsTableOrderingComposer,
    $$ReaderSettingsTableAnnotationComposer,
    $$ReaderSettingsTableCreateCompanionBuilder,
    $$ReaderSettingsTableUpdateCompanionBuilder,
    (ReaderSettingsRow, $$ReaderSettingsTableReferences),
    ReaderSettingsRow,
    PrefetchHooks Function({bool bookId})> {
  $$ReaderSettingsTableTableManager(
      _$AppDatabase db, $ReaderSettingsTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ReaderSettingsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ReaderSettingsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ReaderSettingsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<int?> bookId = const Value.absent(),
            Value<double?> fontScale = const Value.absent(),
            Value<String?> fontFamily = const Value.absent(),
            Value<String?> themeMode = const Value.absent(),
            Value<String?> orientationLock = const Value.absent(),
            Value<String> readingMargin = const Value.absent(),
            Value<String?> fontWeight = const Value.absent(),
            Value<String?> lineSpacing = const Value.absent(),
          }) =>
              ReaderSettingsCompanion(
            id: id,
            bookId: bookId,
            fontScale: fontScale,
            fontFamily: fontFamily,
            themeMode: themeMode,
            orientationLock: orientationLock,
            readingMargin: readingMargin,
            fontWeight: fontWeight,
            lineSpacing: lineSpacing,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<int?> bookId = const Value.absent(),
            Value<double?> fontScale = const Value.absent(),
            Value<String?> fontFamily = const Value.absent(),
            Value<String?> themeMode = const Value.absent(),
            Value<String?> orientationLock = const Value.absent(),
            Value<String> readingMargin = const Value.absent(),
            Value<String?> fontWeight = const Value.absent(),
            Value<String?> lineSpacing = const Value.absent(),
          }) =>
              ReaderSettingsCompanion.insert(
            id: id,
            bookId: bookId,
            fontScale: fontScale,
            fontFamily: fontFamily,
            themeMode: themeMode,
            orientationLock: orientationLock,
            readingMargin: readingMargin,
            fontWeight: fontWeight,
            lineSpacing: lineSpacing,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable(table),
                    $$ReaderSettingsTableReferences(db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: ({bookId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins: <
                  T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic>>(state) {
                if (bookId) {
                  state = state.withJoin(
                    currentTable: table,
                    currentColumn: table.bookId,
                    referencedTable:
                        $$ReaderSettingsTableReferences._bookIdTable(db),
                    referencedColumn:
                        $$ReaderSettingsTableReferences._bookIdTable(db).id,
                  ) as T;
                }

                return state;
              },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ));
}

typedef $$ReaderSettingsTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $ReaderSettingsTable,
    ReaderSettingsRow,
    $$ReaderSettingsTableFilterComposer,
    $$ReaderSettingsTableOrderingComposer,
    $$ReaderSettingsTableAnnotationComposer,
    $$ReaderSettingsTableCreateCompanionBuilder,
    $$ReaderSettingsTableUpdateCompanionBuilder,
    (ReaderSettingsRow, $$ReaderSettingsTableReferences),
    ReaderSettingsRow,
    PrefetchHooks Function({bool bookId})>;
typedef $$ReaderControlsTableCreateCompanionBuilder = ReaderControlsCompanion
    Function({
  Value<int> id,
  Value<bool> volumeKeysEnabled,
  Value<String> volumeUpAction,
  Value<String> volumeDownAction,
  Value<int> tapGridColumns,
  Value<int> tapGridRows,
  Value<String> tapSingleMap,
  Value<String> tapDoubleMap,
  Value<double> brightness,
});
typedef $$ReaderControlsTableUpdateCompanionBuilder = ReaderControlsCompanion
    Function({
  Value<int> id,
  Value<bool> volumeKeysEnabled,
  Value<String> volumeUpAction,
  Value<String> volumeDownAction,
  Value<int> tapGridColumns,
  Value<int> tapGridRows,
  Value<String> tapSingleMap,
  Value<String> tapDoubleMap,
  Value<double> brightness,
});

class $$ReaderControlsTableFilterComposer
    extends Composer<_$AppDatabase, $ReaderControlsTable> {
  $$ReaderControlsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get volumeKeysEnabled => $composableBuilder(
      column: $table.volumeKeysEnabled,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get volumeUpAction => $composableBuilder(
      column: $table.volumeUpAction,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get volumeDownAction => $composableBuilder(
      column: $table.volumeDownAction,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get tapGridColumns => $composableBuilder(
      column: $table.tapGridColumns,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get tapGridRows => $composableBuilder(
      column: $table.tapGridRows, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get tapSingleMap => $composableBuilder(
      column: $table.tapSingleMap, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get tapDoubleMap => $composableBuilder(
      column: $table.tapDoubleMap, builder: (column) => ColumnFilters(column));

  ColumnFilters<double> get brightness => $composableBuilder(
      column: $table.brightness, builder: (column) => ColumnFilters(column));
}

class $$ReaderControlsTableOrderingComposer
    extends Composer<_$AppDatabase, $ReaderControlsTable> {
  $$ReaderControlsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get volumeKeysEnabled => $composableBuilder(
      column: $table.volumeKeysEnabled,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get volumeUpAction => $composableBuilder(
      column: $table.volumeUpAction,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get volumeDownAction => $composableBuilder(
      column: $table.volumeDownAction,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get tapGridColumns => $composableBuilder(
      column: $table.tapGridColumns,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get tapGridRows => $composableBuilder(
      column: $table.tapGridRows, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get tapSingleMap => $composableBuilder(
      column: $table.tapSingleMap,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get tapDoubleMap => $composableBuilder(
      column: $table.tapDoubleMap,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<double> get brightness => $composableBuilder(
      column: $table.brightness, builder: (column) => ColumnOrderings(column));
}

class $$ReaderControlsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ReaderControlsTable> {
  $$ReaderControlsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<bool> get volumeKeysEnabled => $composableBuilder(
      column: $table.volumeKeysEnabled, builder: (column) => column);

  GeneratedColumn<String> get volumeUpAction => $composableBuilder(
      column: $table.volumeUpAction, builder: (column) => column);

  GeneratedColumn<String> get volumeDownAction => $composableBuilder(
      column: $table.volumeDownAction, builder: (column) => column);

  GeneratedColumn<int> get tapGridColumns => $composableBuilder(
      column: $table.tapGridColumns, builder: (column) => column);

  GeneratedColumn<int> get tapGridRows => $composableBuilder(
      column: $table.tapGridRows, builder: (column) => column);

  GeneratedColumn<String> get tapSingleMap => $composableBuilder(
      column: $table.tapSingleMap, builder: (column) => column);

  GeneratedColumn<String> get tapDoubleMap => $composableBuilder(
      column: $table.tapDoubleMap, builder: (column) => column);

  GeneratedColumn<double> get brightness => $composableBuilder(
      column: $table.brightness, builder: (column) => column);
}

class $$ReaderControlsTableTableManager extends RootTableManager<
    _$AppDatabase,
    $ReaderControlsTable,
    ReaderControlsRow,
    $$ReaderControlsTableFilterComposer,
    $$ReaderControlsTableOrderingComposer,
    $$ReaderControlsTableAnnotationComposer,
    $$ReaderControlsTableCreateCompanionBuilder,
    $$ReaderControlsTableUpdateCompanionBuilder,
    (
      ReaderControlsRow,
      BaseReferences<_$AppDatabase, $ReaderControlsTable, ReaderControlsRow>
    ),
    ReaderControlsRow,
    PrefetchHooks Function()> {
  $$ReaderControlsTableTableManager(
      _$AppDatabase db, $ReaderControlsTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ReaderControlsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ReaderControlsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ReaderControlsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<bool> volumeKeysEnabled = const Value.absent(),
            Value<String> volumeUpAction = const Value.absent(),
            Value<String> volumeDownAction = const Value.absent(),
            Value<int> tapGridColumns = const Value.absent(),
            Value<int> tapGridRows = const Value.absent(),
            Value<String> tapSingleMap = const Value.absent(),
            Value<String> tapDoubleMap = const Value.absent(),
            Value<double> brightness = const Value.absent(),
          }) =>
              ReaderControlsCompanion(
            id: id,
            volumeKeysEnabled: volumeKeysEnabled,
            volumeUpAction: volumeUpAction,
            volumeDownAction: volumeDownAction,
            tapGridColumns: tapGridColumns,
            tapGridRows: tapGridRows,
            tapSingleMap: tapSingleMap,
            tapDoubleMap: tapDoubleMap,
            brightness: brightness,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<bool> volumeKeysEnabled = const Value.absent(),
            Value<String> volumeUpAction = const Value.absent(),
            Value<String> volumeDownAction = const Value.absent(),
            Value<int> tapGridColumns = const Value.absent(),
            Value<int> tapGridRows = const Value.absent(),
            Value<String> tapSingleMap = const Value.absent(),
            Value<String> tapDoubleMap = const Value.absent(),
            Value<double> brightness = const Value.absent(),
          }) =>
              ReaderControlsCompanion.insert(
            id: id,
            volumeKeysEnabled: volumeKeysEnabled,
            volumeUpAction: volumeUpAction,
            volumeDownAction: volumeDownAction,
            tapGridColumns: tapGridColumns,
            tapGridRows: tapGridRows,
            tapSingleMap: tapSingleMap,
            tapDoubleMap: tapDoubleMap,
            brightness: brightness,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ));
}

typedef $$ReaderControlsTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $ReaderControlsTable,
    ReaderControlsRow,
    $$ReaderControlsTableFilterComposer,
    $$ReaderControlsTableOrderingComposer,
    $$ReaderControlsTableAnnotationComposer,
    $$ReaderControlsTableCreateCompanionBuilder,
    $$ReaderControlsTableUpdateCompanionBuilder,
    (
      ReaderControlsRow,
      BaseReferences<_$AppDatabase, $ReaderControlsTable, ReaderControlsRow>
    ),
    ReaderControlsRow,
    PrefetchHooks Function()>;
typedef $$BookmarksTableCreateCompanionBuilder = BookmarksCompanion Function({
  Value<int> id,
  required int bookId,
  required int charOffset,
  required String title,
  required DateTime createdAt,
});
typedef $$BookmarksTableUpdateCompanionBuilder = BookmarksCompanion Function({
  Value<int> id,
  Value<int> bookId,
  Value<int> charOffset,
  Value<String> title,
  Value<DateTime> createdAt,
});

final class $$BookmarksTableReferences
    extends BaseReferences<_$AppDatabase, $BookmarksTable, BookmarkRow> {
  $$BookmarksTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $BooksTable _bookIdTable(_$AppDatabase db) => db.books
      .createAlias($_aliasNameGenerator(db.bookmarks.bookId, db.books.id));

  $$BooksTableProcessedTableManager get bookId {
    final $_column = $_itemColumn<int>('book_id')!;

    final manager = $$BooksTableTableManager($_db, $_db.books)
        .filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_bookIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: [item]));
  }
}

class $$BookmarksTableFilterComposer
    extends Composer<_$AppDatabase, $BookmarksTable> {
  $$BookmarksTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get charOffset => $composableBuilder(
      column: $table.charOffset, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get title => $composableBuilder(
      column: $table.title, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnFilters(column));

  $$BooksTableFilterComposer get bookId {
    final $$BooksTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.bookId,
        referencedTable: $db.books,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BooksTableFilterComposer(
              $db: $db,
              $table: $db.books,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$BookmarksTableOrderingComposer
    extends Composer<_$AppDatabase, $BookmarksTable> {
  $$BookmarksTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get charOffset => $composableBuilder(
      column: $table.charOffset, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get title => $composableBuilder(
      column: $table.title, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnOrderings(column));

  $$BooksTableOrderingComposer get bookId {
    final $$BooksTableOrderingComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.bookId,
        referencedTable: $db.books,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BooksTableOrderingComposer(
              $db: $db,
              $table: $db.books,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$BookmarksTableAnnotationComposer
    extends Composer<_$AppDatabase, $BookmarksTable> {
  $$BookmarksTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get charOffset => $composableBuilder(
      column: $table.charOffset, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  $$BooksTableAnnotationComposer get bookId {
    final $$BooksTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.bookId,
        referencedTable: $db.books,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BooksTableAnnotationComposer(
              $db: $db,
              $table: $db.books,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$BookmarksTableTableManager extends RootTableManager<
    _$AppDatabase,
    $BookmarksTable,
    BookmarkRow,
    $$BookmarksTableFilterComposer,
    $$BookmarksTableOrderingComposer,
    $$BookmarksTableAnnotationComposer,
    $$BookmarksTableCreateCompanionBuilder,
    $$BookmarksTableUpdateCompanionBuilder,
    (BookmarkRow, $$BookmarksTableReferences),
    BookmarkRow,
    PrefetchHooks Function({bool bookId})> {
  $$BookmarksTableTableManager(_$AppDatabase db, $BookmarksTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$BookmarksTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$BookmarksTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$BookmarksTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<int> bookId = const Value.absent(),
            Value<int> charOffset = const Value.absent(),
            Value<String> title = const Value.absent(),
            Value<DateTime> createdAt = const Value.absent(),
          }) =>
              BookmarksCompanion(
            id: id,
            bookId: bookId,
            charOffset: charOffset,
            title: title,
            createdAt: createdAt,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            required int bookId,
            required int charOffset,
            required String title,
            required DateTime createdAt,
          }) =>
              BookmarksCompanion.insert(
            id: id,
            bookId: bookId,
            charOffset: charOffset,
            title: title,
            createdAt: createdAt,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable(table),
                    $$BookmarksTableReferences(db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: ({bookId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins: <
                  T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic>>(state) {
                if (bookId) {
                  state = state.withJoin(
                    currentTable: table,
                    currentColumn: table.bookId,
                    referencedTable:
                        $$BookmarksTableReferences._bookIdTable(db),
                    referencedColumn:
                        $$BookmarksTableReferences._bookIdTable(db).id,
                  ) as T;
                }

                return state;
              },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ));
}

typedef $$BookmarksTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $BookmarksTable,
    BookmarkRow,
    $$BookmarksTableFilterComposer,
    $$BookmarksTableOrderingComposer,
    $$BookmarksTableAnnotationComposer,
    $$BookmarksTableCreateCompanionBuilder,
    $$BookmarksTableUpdateCompanionBuilder,
    (BookmarkRow, $$BookmarksTableReferences),
    BookmarkRow,
    PrefetchHooks Function({bool bookId})>;
typedef $$HighlightsTableCreateCompanionBuilder = HighlightsCompanion Function({
  Value<int> id,
  required int bookId,
  required int startOffset,
  required int endOffset,
  required int colorId,
  required String snippet,
  required DateTime createdAt,
});
typedef $$HighlightsTableUpdateCompanionBuilder = HighlightsCompanion Function({
  Value<int> id,
  Value<int> bookId,
  Value<int> startOffset,
  Value<int> endOffset,
  Value<int> colorId,
  Value<String> snippet,
  Value<DateTime> createdAt,
});

final class $$HighlightsTableReferences
    extends BaseReferences<_$AppDatabase, $HighlightsTable, HighlightRow> {
  $$HighlightsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $BooksTable _bookIdTable(_$AppDatabase db) => db.books
      .createAlias($_aliasNameGenerator(db.highlights.bookId, db.books.id));

  $$BooksTableProcessedTableManager get bookId {
    final $_column = $_itemColumn<int>('book_id')!;

    final manager = $$BooksTableTableManager($_db, $_db.books)
        .filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_bookIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: [item]));
  }
}

class $$HighlightsTableFilterComposer
    extends Composer<_$AppDatabase, $HighlightsTable> {
  $$HighlightsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get startOffset => $composableBuilder(
      column: $table.startOffset, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get endOffset => $composableBuilder(
      column: $table.endOffset, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get colorId => $composableBuilder(
      column: $table.colorId, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get snippet => $composableBuilder(
      column: $table.snippet, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnFilters(column));

  $$BooksTableFilterComposer get bookId {
    final $$BooksTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.bookId,
        referencedTable: $db.books,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BooksTableFilterComposer(
              $db: $db,
              $table: $db.books,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$HighlightsTableOrderingComposer
    extends Composer<_$AppDatabase, $HighlightsTable> {
  $$HighlightsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get startOffset => $composableBuilder(
      column: $table.startOffset, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get endOffset => $composableBuilder(
      column: $table.endOffset, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get colorId => $composableBuilder(
      column: $table.colorId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get snippet => $composableBuilder(
      column: $table.snippet, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnOrderings(column));

  $$BooksTableOrderingComposer get bookId {
    final $$BooksTableOrderingComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.bookId,
        referencedTable: $db.books,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BooksTableOrderingComposer(
              $db: $db,
              $table: $db.books,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$HighlightsTableAnnotationComposer
    extends Composer<_$AppDatabase, $HighlightsTable> {
  $$HighlightsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get startOffset => $composableBuilder(
      column: $table.startOffset, builder: (column) => column);

  GeneratedColumn<int> get endOffset =>
      $composableBuilder(column: $table.endOffset, builder: (column) => column);

  GeneratedColumn<int> get colorId =>
      $composableBuilder(column: $table.colorId, builder: (column) => column);

  GeneratedColumn<String> get snippet =>
      $composableBuilder(column: $table.snippet, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  $$BooksTableAnnotationComposer get bookId {
    final $$BooksTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.bookId,
        referencedTable: $db.books,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BooksTableAnnotationComposer(
              $db: $db,
              $table: $db.books,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$HighlightsTableTableManager extends RootTableManager<
    _$AppDatabase,
    $HighlightsTable,
    HighlightRow,
    $$HighlightsTableFilterComposer,
    $$HighlightsTableOrderingComposer,
    $$HighlightsTableAnnotationComposer,
    $$HighlightsTableCreateCompanionBuilder,
    $$HighlightsTableUpdateCompanionBuilder,
    (HighlightRow, $$HighlightsTableReferences),
    HighlightRow,
    PrefetchHooks Function({bool bookId})> {
  $$HighlightsTableTableManager(_$AppDatabase db, $HighlightsTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$HighlightsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$HighlightsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$HighlightsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<int> bookId = const Value.absent(),
            Value<int> startOffset = const Value.absent(),
            Value<int> endOffset = const Value.absent(),
            Value<int> colorId = const Value.absent(),
            Value<String> snippet = const Value.absent(),
            Value<DateTime> createdAt = const Value.absent(),
          }) =>
              HighlightsCompanion(
            id: id,
            bookId: bookId,
            startOffset: startOffset,
            endOffset: endOffset,
            colorId: colorId,
            snippet: snippet,
            createdAt: createdAt,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            required int bookId,
            required int startOffset,
            required int endOffset,
            required int colorId,
            required String snippet,
            required DateTime createdAt,
          }) =>
              HighlightsCompanion.insert(
            id: id,
            bookId: bookId,
            startOffset: startOffset,
            endOffset: endOffset,
            colorId: colorId,
            snippet: snippet,
            createdAt: createdAt,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable(table),
                    $$HighlightsTableReferences(db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: ({bookId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins: <
                  T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic>>(state) {
                if (bookId) {
                  state = state.withJoin(
                    currentTable: table,
                    currentColumn: table.bookId,
                    referencedTable:
                        $$HighlightsTableReferences._bookIdTable(db),
                    referencedColumn:
                        $$HighlightsTableReferences._bookIdTable(db).id,
                  ) as T;
                }

                return state;
              },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ));
}

typedef $$HighlightsTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $HighlightsTable,
    HighlightRow,
    $$HighlightsTableFilterComposer,
    $$HighlightsTableOrderingComposer,
    $$HighlightsTableAnnotationComposer,
    $$HighlightsTableCreateCompanionBuilder,
    $$HighlightsTableUpdateCompanionBuilder,
    (HighlightRow, $$HighlightsTableReferences),
    HighlightRow,
    PrefetchHooks Function({bool bookId})>;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$BooksTableTableManager get books =>
      $$BooksTableTableManager(_db, _db.books);
  $$ReadingEntriesTableTableManager get readingEntries =>
      $$ReadingEntriesTableTableManager(_db, _db.readingEntries);
  $$HabitsTableTableManager get habits =>
      $$HabitsTableTableManager(_db, _db.habits);
  $$ReaderSettingsTableTableManager get readerSettings =>
      $$ReaderSettingsTableTableManager(_db, _db.readerSettings);
  $$ReaderControlsTableTableManager get readerControls =>
      $$ReaderControlsTableTableManager(_db, _db.readerControls);
  $$BookmarksTableTableManager get bookmarks =>
      $$BookmarksTableTableManager(_db, _db.bookmarks);
  $$HighlightsTableTableManager get highlights =>
      $$HighlightsTableTableManager(_db, _db.highlights);
}
