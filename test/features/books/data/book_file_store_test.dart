// BookFileStore specs — copy + sha256 + resolve/exists + idempotent delete +
// typed missing-file (test-specs sp-r3 §2.3.1 / TC-R3-FILE-001..005).
//
// REAL temp dirs (no path_provider): the store's books-dir + the id seam are
// injected, so every path is under `Directory.systemTemp` and torn down in
// tearDown. The deterministic FakeIdGenerator names files `uuid-0001.fb2`, …
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:read_log/core/utils/failures.dart';
import 'package:read_log/features/books/data/book_file_store.dart';

import '../../../helpers/fake_id_generator.dart';

void main() {
  late Directory tempRoot;
  late Directory booksDir;
  late Directory sourceDir;
  late FakeIdGenerator ids;
  late BookFileStore store;

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('readlog_filestore_');
    booksDir = Directory(p.join(tempRoot.path, 'books'));
    sourceDir = Directory(p.join(tempRoot.path, 'src'))
      ..createSync(recursive: true);
    ids = FakeIdGenerator();
    store = BookFileStore(booksDir: booksDir, newId: ids.next);
  });

  tearDown(() async {
    if (tempRoot.existsSync()) {
      await tempRoot.delete(recursive: true);
    }
  });

  /// Writes a picked source file with [bytes] and returns its absolute path.
  Future<String> pickedFile(String name, List<int> bytes) async {
    final f = File(p.join(sourceDir.path, name));
    await f.writeAsBytes(bytes);
    return f.path;
  }

  final List<int> sampleBytes =
      Uint8List.fromList(List<int>.generate(256, (i) => i));

  test('TC-R3-FILE-001 copy to app-private books/ as <uuid>.fb2; source intact',
      () async {
    final src = await pickedFile('Some Book.fb2', sampleBytes);

    final result = await store.store(sampleBytes);

    // Stored under the books dir as the minted uuid (NOT the picked filename).
    expect(result.relPath, 'uuid-0001.fb2');
    final copied = File(store.resolve(result.relPath));
    expect(copied.existsSync(), isTrue);
    expect(await copied.readAsBytes(), sampleBytes);
    expect(copied.path, p.join(booksDir.path, 'uuid-0001.fb2'));

    // Content hash returned (sha256 of bytes).
    expect(result.hash, sha256.convert(sampleBytes).toString());

    // Source file untouched.
    expect(File(src).existsSync(), isTrue);
    expect(await File(src).readAsBytes(), sampleBytes);
  });

  test('TC-R3-FILE-002 sha256 is content-based + stable across two stores',
      () async {
    final a = await store.store(sampleBytes);
    final b = await store.store(sampleBytes); // same bytes, different name

    // Identical content ⇒ identical hash (not path/name-based).
    expect(a.hash, b.hash);
    // …but two distinct files on disk (distinct minted uuids).
    expect(a.relPath, isNot(b.relPath));
    expect(a.relPath, 'uuid-0001.fb2');
    expect(b.relPath, 'uuid-0002.fb2');
    // Static hashBytes matches the instance result.
    expect(BookFileStore.hashBytes(sampleBytes), a.hash);
  });

  test('TC-R3-FILE-003 resolve to absolute + exists true for a stored file',
      () async {
    final result = await store.store(sampleBytes);

    final abs = store.resolve(result.relPath);
    expect(p.isAbsolute(abs), isTrue);
    expect(abs, p.join(booksDir.path, result.relPath));
    expect(await store.exists(result.relPath), isTrue);
    // A never-stored rel path does not exist.
    expect(await store.exists('uuid-9999.fb2'), isFalse);
  });

  test('TC-R3-FILE-004 delete removes the file; second delete is idempotent',
      () async {
    final result = await store.store(sampleBytes);
    expect(await store.exists(result.relPath), isTrue);

    await store.delete(result.relPath);
    expect(await store.exists(result.relPath), isFalse);

    // Deleting an already-gone file is a no-op (no throw).
    await expectLater(store.delete(result.relPath), completes);
    // Deleting a never-existed file is also a no-op.
    await expectLater(store.delete('uuid-does-not-exist.fb2'), completes);
  });

  test(
      'TC-R3-FILE-005 readBytes on a file deleted out-of-band -> typed '
      'BookFileMissingFailure (not a raw FileSystemException)', () async {
    final result = await store.store(sampleBytes);

    // Delete the backing file out-of-band (simulating a sandbox wipe).
    File(store.resolve(result.relPath)).deleteSync();

    expect(
      () => store.readBytes(result.relPath),
      throwsA(isA<BookFileMissingFailure>()),
    );
    // And a read of a never-stored path is the same typed failure.
    expect(
      () => store.readBytes('uuid-missing.fb2'),
      throwsA(
        isA<BookFileMissingFailure>().having(
          (f) => f.message,
          'message',
          isNot(contains('FileSystemException')),
        ),
      ),
    );
  });
}
