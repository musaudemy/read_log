import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../cubit/book_form_cubit.dart';

/// The four book fields (title, author, total pages, start page) wired to a
/// [BookFormCubit]. Each [AppTextField] renders the cubit's per-field error so
/// validation messages appear inline (no silent clamp — AC-01) and `Save` is
/// blocked while a submit is in flight.
///
/// Used by both the add and edit pages; the cubit (seeded with the book or not)
/// decides which it is. The widget itself does no validation — it forwards
/// changes and submit to the cubit (TC-WID-FORM-001/002).
class BookFormFields extends StatefulWidget {
  const BookFormFields({super.key});

  @override
  State<BookFormFields> createState() => _BookFormFieldsState();
}

class _BookFormFieldsState extends State<BookFormFields> {
  late final TextEditingController _title;
  late final TextEditingController _author;
  late final TextEditingController _totalPages;
  late final TextEditingController _startPage;

  @override
  void initState() {
    super.initState();
    final state = context.read<BookFormCubit>().state;
    _title = TextEditingController(text: state.title);
    _author = TextEditingController(text: state.author);
    _totalPages = TextEditingController(text: state.totalPages);
    _startPage = TextEditingController(text: state.startPage);
  }

  @override
  void dispose() {
    _title.dispose();
    _author.dispose();
    _totalPages.dispose();
    _startPage.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<BookFormCubit>();

    return BlocBuilder<BookFormCubit, BookFormState>(
      buildWhen: (a, b) =>
          a.titleError != b.titleError ||
          a.totalPagesError != b.totalPagesError ||
          a.startPageError != b.startPageError ||
          a.status != b.status,
      builder: (context, state) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppTextField(
              key: const Key('book_form_title'),
              label: 'Title',
              controller: _title,
              errorText: state.titleError,
              textInputAction: TextInputAction.next,
              onChanged: cubit.titleChanged,
            ),
            const SizedBox(height: AppSpacing.lg),
            AppTextField(
              key: const Key('book_form_author'),
              label: 'Author (optional)',
              controller: _author,
              textInputAction: TextInputAction.next,
              onChanged: cubit.authorChanged,
            ),
            const SizedBox(height: AppSpacing.lg),
            AppTextField(
              key: const Key('book_form_total'),
              label: 'Total pages',
              controller: _totalPages,
              errorText: state.totalPagesError,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              textInputAction: TextInputAction.next,
              onChanged: cubit.totalPagesChanged,
            ),
            const SizedBox(height: AppSpacing.lg),
            AppTextField(
              key: const Key('book_form_start'),
              label: 'Start page (optional)',
              controller: _startPage,
              errorText: state.startPageError,
              helperText: 'The page you started from — not counted as read.',
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              textInputAction: TextInputAction.done,
              onChanged: cubit.startPageChanged,
              onSubmitted: (_) => cubit.submit(),
            ),
          ],
        );
      },
    );
  }
}
