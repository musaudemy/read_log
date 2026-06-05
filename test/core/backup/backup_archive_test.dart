// BackupArchive specs (test-specs §2.8.2 — TC-R8-ZIP-001..004).
//
// Zip read/write of {backup.json + books/<key>.fb2} + the zip-slip guard. Uses
// real temp dirs for extraction; the archive package for a hand-crafted
// malicious zip (the only way to exercise the slip path).
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:read_log/core/backup/backup_archive.dart';
import 'package:read_log/core/utils/failures.dart';

void main() {
  late Directory tmp;

  setUp(() => tmp = Directory.systemTemp.createTempSync('readlog_zip_'));
  tearDown(() {
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  const manifest = '{"formatVersion":3,"schemaVersion":3}';
  final fileA = utf8.encode('<FictionBook>book A</FictionBook>');
  final fileB = utf8.encode('<FictionBook>book B 日本語</FictionBook>');

  test('TC-R8-ZIP-001/002: write {manifest + 2 files} → round-trip read', () {
    final bytes = BackupArchive.write(
      manifestJson: manifest,
      bookFiles: {'uuid-1.fb2': fileA, 'uuid-2.fb2': fileB},
    );
    final archive = BackupArchive.decode(bytes);

    // Manifest round-trips byte-identical.
    expect(BackupArchive.readManifest(archive), manifest);

    // Both book entries present under books/.
    final names = archive.files.map((f) => f.name).toSet();
    expect(
      names,
      containsAll(<String>{
        'backup.json',
        'books/uuid-1.fb2',
        'books/uuid-2.fb2',
      }),
    );
  });

  test('TC-R8-ZIP-002: extracted book files are byte-identical', () async {
    final bytes = BackupArchive.write(
      manifestJson: manifest,
      bookFiles: {'uuid-1.fb2': fileA, 'uuid-2.fb2': fileB},
    );
    final archive = BackupArchive.decode(bytes);
    final dest = Directory(p.join(tmp.path, 'books_import_tmp'));

    final written = await BackupArchive.extractBooksTo(archive, dest);

    expect(written.keys.toSet(), {'uuid-1.fb2', 'uuid-2.fb2'});
    expect(await File(written['uuid-1.fb2']!).readAsBytes(), fileA);
    expect(await File(written['uuid-2.fb2']!).readAsBytes(), fileB);
  });

  test('TC-R8-ZIP-003: zip-slip entry (../../evil) rejected, nothing escapes',
      () async {
    // Hand-craft a malicious archive with a traversal entry under books/.
    final archive = Archive()
      ..addFile(ArchiveFile.string('backup.json', manifest))
      ..addFile(ArchiveFile.bytes('books/../../evil.fb2', utf8.encode('pwn')));
    final dest = Directory(p.join(tmp.path, 'books_import_tmp'));

    await expectLater(
      () => BackupArchive.extractBooksTo(archive, dest),
      throwsA(isA<BackupFailure>()),
    );

    // Nothing was written outside dest (the parent temp dir holds only dest +
    // possibly an empty dest dir — no `evil.fb2` anywhere up the tree).
    final escaped = File(p.join(tmp.path, 'evil.fb2'));
    final escapedParent = File(p.join(tmp.parent.path, 'evil.fb2'));
    expect(escaped.existsSync(), isFalse);
    expect(escapedParent.existsSync(), isFalse);
  });

  test('TC-R8-ZIP-003b: absolute-path entry rejected', () async {
    final archive = Archive()
      ..addFile(ArchiveFile.bytes('books//etc/passwd', utf8.encode('x')));
    final dest = Directory(p.join(tmp.path, 'books_import_tmp'));
    await expectLater(
      () => BackupArchive.extractBooksTo(archive, dest),
      throwsA(isA<BackupFailure>()),
    );
  });

  test(
      'TC-R8-ZIP-004: unexpected top-level entry ignored; books still extracted',
      () async {
    final archive = Archive()
      ..addFile(ArchiveFile.string('backup.json', manifest))
      ..addFile(ArchiveFile.string('README.txt', 'hello'))
      ..addFile(ArchiveFile.string('covers/uuid-1.png', 'PNG'))
      ..addFile(ArchiveFile.bytes('books/uuid-1.fb2', fileA));
    final dest = Directory(p.join(tmp.path, 'books_import_tmp'));

    final written = await BackupArchive.extractBooksTo(archive, dest);

    // Only the books/ entry was extracted; the stray entries were ignored, not
    // fatal, and the manifest is still readable.
    expect(written.keys.toSet(), {'uuid-1.fb2'});
    expect(BackupArchive.readManifest(archive), manifest);
    expect(File(p.join(dest.path, 'README.txt')).existsSync(), isFalse);
    expect(File(p.join(dest.path, 'uuid-1.png')).existsSync(), isFalse);
  });

  test('decode rejects non-zip bytes with a typed BackupFailure', () {
    expect(
      () => BackupArchive.decode(utf8.encode('not a zip')),
      throwsA(isA<BackupFailure>()),
    );
  });

  test('readManifest throws when backup.json is absent', () {
    final archive = Archive()
      ..addFile(ArchiveFile.bytes('books/uuid-1.fb2', fileA));
    expect(
      () => BackupArchive.readManifest(archive),
      throwsA(isA<BackupFailure>()),
    );
  });
}
