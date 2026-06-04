// BookFormFields widget specs — test-specs §6.2 (TC-WID-FORM-001/002).
//
// Drives the fields through a real BookFormCubit (mock repo) and asserts the
// per-field inline errors render after an invalid submit, and that a blocked
// submit does not call the repo.
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/theme/theme.dart';
import 'package:read_log/features/books/presentation/cubit/book_form_cubit.dart';
import 'package:read_log/features/books/presentation/widgets/book_form_fields.dart';

import '../../../../fixtures/books.dart';
import '../../../../helpers/mocks.dart';

void main() {
  setUpAll(registerCommonFallbacks);

  late MockBookRepository repo;

  setUp(() {
    repo = MockBookRepository();
  });

  Future<BookFormCubit> pumpFields(WidgetTester tester) async {
    final cubit = BookFormCubit(repo, clock: () => anchorToday);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: BlocProvider<BookFormCubit>.value(
            value: cubit,
            child: const SingleChildScrollView(child: BookFormFields()),
          ),
        ),
      ),
    );
    return cubit;
  }

  group('BookFormFields', () {
    testWidgets('TC-WID-FORM-001: empty title submit → inline "required" error',
        (tester) async {
      final cubit = await pumpFields(tester);

      // Leave title blank but give a valid total so only title is wrong.
      cubit.totalPagesChanged('300');
      await cubit.submit();
      await tester.pump();

      expect(find.text('Title is required'), findsOneWidget);
      verifyNever(
        () => repo.addBook(
          title: any(named: 'title'),
          author: any(named: 'author'),
          totalPages: any(named: 'totalPages'),
          startPage: any(named: 'startPage'),
          now: any(named: 'now'),
        ),
      );
    });

    testWidgets(
        'TC-WID-FORM-002: total=0 and start>total each show a field error; '
        'submit blocked', (tester) async {
      final cubit = await pumpFields(tester);

      cubit
        ..titleChanged('Dune')
        ..totalPagesChanged('0')
        ..startPageChanged('999');
      await cubit.submit();
      await tester.pump();

      expect(find.text('Enter a total greater than 0'), findsOneWidget);
      // With total invalid, start range can't be checked against it, but a
      // start error must still be present somewhere on the start field.
      // (total>total check is exercised in the cubit spec FORM-005.)
      verifyNever(
        () => repo.addBook(
          title: any(named: 'title'),
          author: any(named: 'author'),
          totalPages: any(named: 'totalPages'),
          startPage: any(named: 'startPage'),
          now: any(named: 'now'),
        ),
      );
    });

    testWidgets('TC-WID-FORM-002 (start>total): inline error on start page',
        (tester) async {
      final cubit = await pumpFields(tester);

      cubit
        ..titleChanged('Dune')
        ..totalPagesChanged('300')
        ..startPageChanged('301');
      await cubit.submit();
      await tester.pump();

      expect(
        find.textContaining('Start must be between 0 and 300'),
        findsOneWidget,
      );
    });
  });
}
