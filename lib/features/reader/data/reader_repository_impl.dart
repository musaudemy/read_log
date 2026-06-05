import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;

import '../../../core/database/app_database.dart';
import '../../../core/database/daos/book_dao.dart';
import '../../../core/utils/failures.dart';
import '../../books/data/book_file_store.dart';
import '../domain/reader_book.dart';
import '../domain/reader_repository.dart';

/// [ReaderRepository] backed by [BookDao] (book row + bookmark write) and
/// [BookFileStore] (the FB2 file lifecycle). Maps the `BookRow` to the
/// framework-free [ReaderBook] so the reader never sees a Drift type (AC-R19).
class ReaderRepositoryImpl implements ReaderRepository {
  ReaderRepositoryImpl(this._bookDao, this._fileStore);

  final BookDao _bookDao;
  final BookFileStore _fileStore;

  @override
  Future<ReaderBook?> getReaderBook(int bookId) async {
    final row = await _bookDao.getById(bookId);
    if (row == null) return null;
    return ReaderBook(
      id: row.id,
      title: row.title,
      author: row.author,
      filePath: row.filePath,
      totalChars: row.totalChars,
      bookmarkOffset: row.bookmarkOffset,
      confirmedOffset: row.confirmedOffset,
    );
  }

  @override
  Future<Uint8List> readBookBytes(ReaderBook book) async {
    final path = book.filePath;
    if (path == null) {
      // A legacy book carries no backing file — surface the same typed failure
      // as a deleted-out-of-band file so the cubit shows the missing-file state.
      throw BookFileMissingFailure.forPath('<no file>');
    }
    final bytes = await _fileStore.readBytes(path);
    return Uint8List.fromList(bytes);
  }

  @override
  Future<void> saveBookmark(int bookId, int charOffset) => _bookDao.updateById(
        bookId,
        BooksCompanion(bookmarkOffset: Value(charOffset)),
      );

  @override
  Future<void> saveConfirmedOffset(int bookId, int charOffset) =>
      _bookDao.updateById(
        bookId,
        BooksCompanion(confirmedOffset: Value(charOffset)),
      );
}
