// CoverStore specs — sp-r5 cover extract/cache (no schema change).
//
// Extracts the FB2 `<coverpage>` binary keyed by book uuid; coverless books
// leave no cached cover (the card falls back to the placeholder). Real temp dir.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/fb2/fb2_document.dart';
import 'package:read_log/features/books/data/cover_store.dart';

void main() {
  late Directory dir;
  late CoverStore store;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('cover_store');
    store = CoverStore(coversDir: Directory('${dir.path}/covers'));
  });

  tearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  final coverBytes = Uint8List.fromList(List<int>.generate(64, (i) => i));

  Fb2Document docWithCover() => Fb2Document(
        metadata: const Fb2Metadata(title: 'War and Peace', author: 'Tolstoy'),
        nodes: const [],
        toc: const [],
        binaries: {'cover.jpg': coverBytes},
        coverId: 'cover.jpg',
        totalChars: 90000,
      );

  Fb2Document docWithoutCover() => const Fb2Document(
        metadata: Fb2Metadata(title: 'The Metamorphosis', author: 'Kafka'),
        nodes: [],
        toc: [],
        binaries: {},
        totalChars: 90000,
      );

  test('extracts + caches the cover binary keyed by uuid, then reads it back',
      () async {
    final wrote = await store.extractFromDocument('uuid-0001', docWithCover());
    expect(wrote, isTrue);

    final file = await store.coverFile('uuid-0001');
    expect(file, isNotNull);
    expect(await store.readCover('uuid-0001'), coverBytes);
  });

  test('a coverless document caches nothing (placeholder fallback)', () async {
    final wrote =
        await store.extractFromDocument('uuid-0002', docWithoutCover());
    expect(wrote, isFalse);
    expect(await store.coverFile('uuid-0002'), isNull);
    expect(await store.readCover('uuid-0002'), isNull);
  });

  test('delete is idempotent (no throw when never cached)', () async {
    await store.extractFromDocument('uuid-0003', docWithCover());
    expect(await store.coverFile('uuid-0003'), isNotNull);
    await store.delete('uuid-0003');
    expect(await store.coverFile('uuid-0003'), isNull);
    // Second delete is a no-op.
    await store.delete('uuid-0003');
    await store.delete('never-existed');
  });

  test('putCover stores raw bytes (the restore path)', () async {
    final wrote = await store.putCover('uuid-0004', coverBytes);
    expect(wrote, isTrue);
    expect(await store.readCover('uuid-0004'), coverBytes);
  });
}
