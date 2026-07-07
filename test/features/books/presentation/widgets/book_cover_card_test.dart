// BookCoverCard / BookCoverPlaceholder widget specs — test-specs §2.5.3
// (TC-R5-WID-001/002/004).
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/features/books/domain/book.dart';
import 'package:read_log/features/books/presentation/widgets/book_cover_card.dart';
import 'package:read_log/features/books/presentation/widgets/book_cover_placeholder.dart';

import '../../../../helpers/pump_app.dart';

void main() {
  final createdAt = DateTime(2026, 6, 5);

  Book book({
    int id = 1,
    String title = 'The Metamorphosis',
    String author = 'Franz Kafka',
    int confirmedOffset = 0,
    int currentPage = 0,
    DateTime? finishedAt,
  }) =>
      Book(
        id: id,
        title: title,
        author: author,
        totalPages: 60,
        startPage: 0,
        currentPage: currentPage,
        createdAt: createdAt,
        finishedAt: finishedAt,
        uuid: 'uuid-$id',
        filePath: 'uuid-$id.fb2',
        fileHash: 'hash',
        totalChars: 90000,
        confirmedOffset: confirmedOffset,
      );

  group('BookCoverCard', () {
    testWidgets(
        'TC-R5-WID-001: cover from a binary renders an Image + title (no author '
        'on the tile)', (tester) async {
      // The card decodes raw cover bytes (the extracted FB2 `<binary>`) via
      // Image.memory — an in-memory, format-agnostic decode (the same path the
      // reader's image nodes use), so it mounts deterministically in a widget
      // test. (Image.file's disk-read future never resolves under the fake-async
      // test clock and would hang the runner — hence the card takes bytes.)
      final coverBytes = Uint8List.fromList(_onePxPng);

      await tester.pumpApp(
        BookCoverCard(
          book: book(confirmedOffset: 4200),
          coverBytes: coverBytes,
        ),
      );
      await tester.pump();

      expect(find.byType(Image), findsOneWidget);
      // No placeholder when a cover is present.
      expect(find.byType(BookCoverPlaceholder), findsNothing);
      expect(find.text('The Metamorphosis'), findsOneWidget);
      // The author is no longer shown on the tile (3-up grid).
      expect(find.text('Franz Kafka'), findsNothing);
    });

    testWidgets('TC-R5-WID-002: no cover → placeholder (not a broken image)',
        (tester) async {
      await tester.pumpApp(BookCoverCard(book: book()));

      // The typographic placeholder, never an Image.
      expect(find.byType(BookCoverPlaceholder), findsOneWidget);
      expect(find.byType(Image), findsNothing);
      // The placeholder shows the title inside the cover region (2 instances:
      // the in-cover title + the under-cover title block).
      expect(find.text('The Metamorphosis'), findsNWidgets(2));
      // The author is no longer shown on the tile (3-up grid).
      expect(find.text('Franz Kafka'), findsNothing);
    });

    testWidgets('TC-R5-WID-004: no RenderFlex overflow at textScaleFactor 2.0',
        (tester) async {
      await tester.pumpApp(
        // A 3-up tile footprint (~120 wide at the 0.50 aspect ratio) — the denser
        // grid is the tighter overflow case to guard.
        SizedBox(
          width: 120,
          height: 240,
          child: BookCoverCard(
            book: book(title: 'A Rather Long Title That Should Ellipsize'),
          ),
        ),
        textScaleFactor: 2.0,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('finished book shows the finished badge', (tester) async {
      await tester.pumpApp(
        BookCoverCard(
          book: book(confirmedOffset: 90000, finishedAt: createdAt),
        ),
      );
      final badge = tester.widget<Icon>(find.byIcon(Icons.check_circle));
      expect(badge.semanticLabel, 'Finished');
    });

    testWidgets('read-today pill shows when readToday > 0', (tester) async {
      await tester.pumpApp(
        BookCoverCard(book: book(confirmedOffset: 4200), readToday: 12),
      );
      expect(find.text('▲ 12 today'), findsOneWidget);
    });

    testWidgets('missing-file variant shows the warning + "File missing" line',
        (tester) async {
      await tester.pumpApp(
        BookCoverCard(book: book(), fileMissing: true),
      );
      expect(find.byIcon(Icons.error_outline), findsOneWidget);
      expect(find.text('File missing'), findsOneWidget);
      // The author line is replaced by the missing-file notice.
      expect(find.text('Franz Kafka'), findsNothing);
    });

    testWidgets('tapping the card fires onTap', (tester) async {
      var tapped = false;
      await tester.pumpApp(
        BookCoverCard(book: book(), onTap: () => tapped = true),
      );
      await tester.tap(find.byType(BookCoverCard));
      await tester.pumpAndSettle();
      expect(tapped, isTrue);
    });
  });
}

/// A minimal valid 1x1 transparent PNG (so `Image.memory` decodes without error).
final List<int> _onePxPng = <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x44, 0x41,
  0x54, 0x78, 0x9C, 0x62, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
];
