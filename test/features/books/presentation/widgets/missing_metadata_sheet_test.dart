// MissingMetadataSheet specs — test-specs §2.5.3 (TC-R5-WID-META-001).
//
// The sheet prompts ONLY the absent fields (AC-R2): a present field is not
// shown; Save is gated on the required (title) field; submit returns the filled
// values.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/fb2/fb2_document.dart';
import 'package:read_log/features/books/domain/import_preview.dart';
import 'package:read_log/features/books/presentation/widgets/missing_metadata_sheet.dart';

import '../../../../helpers/pump_app.dart';

void main() {
  ImportPreview preview({
    String? title,
    String? author = 'Franz Kafka',
    required Set<Fb2MissingField> missing,
  }) =>
      ImportPreview(
        pickedPath: '/tmp/book.fb2',
        metadata: Fb2Metadata(
          title: title,
          author: author,
          missingFields: missing,
        ),
        totalChars: 90000,
        hash: 'sha-1',
      );

  group('MissingMetadataSheet', () {
    testWidgets(
        'TC-R5-WID-META-001: missing title only → only the title field is '
        'shown; author (present) is NOT prompted; Save returns the filled title',
        (tester) async {
      MetadataSubmission? submitted;
      await tester.pumpApp(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              submitted = await showMissingMetadataSheet(
                context,
                preview(missing: const {Fb2MissingField.title}),
              );
            },
            child: const Text('open'),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      // Only the title field is prompted (author present ⇒ not shown).
      expect(find.byKey(const Key('missing_meta_title')), findsOneWidget);
      expect(find.byKey(const Key('missing_meta_author')), findsNothing);

      // Save is disabled until the required title is non-empty.
      final saveBefore = tester.widget<FilledButton>(
        find.byKey(const Key('missing_meta_save')),
      );
      expect(saveBefore.onPressed, isNull);

      await tester.enterText(
        find.byKey(const Key('missing_meta_title')),
        'Filled Title',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('missing_meta_save')));
      await tester.pumpAndSettle();

      expect(submitted, isNotNull);
      expect(submitted!.title, 'Filled Title');
      expect(submitted!.author, isNull, reason: 'author was not prompted');
    });

    testWidgets('both missing → both fields prompted', (tester) async {
      await tester.pumpApp(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showMissingMetadataSheet(
              context,
              preview(
                author: null,
                missing: const {Fb2MissingField.title, Fb2MissingField.author},
              ),
            ),
            child: const Text('open'),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('missing_meta_title')), findsOneWidget);
      expect(find.byKey(const Key('missing_meta_author')), findsOneWidget);
    });
  });
}
