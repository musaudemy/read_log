import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/di/locator.dart';
import '../../../../core/theme/theme.dart';
import '../../domain/book.dart';
import '../cubit/book_form_cubit.dart';
import '../widgets/book_form_fields.dart';

/// The add / edit book form (one page reused for both — AC-01/02).
///
/// Pass [editing] to edit an existing book; omit it to add a new one. It
/// provides a [BookFormCubit] (seeded from [editing] via DI), renders the
/// [BookFormFields], pops on success, and surfaces a repo failure as a
/// snackbar. Validation is the cubit's job; this page only wires it up.
class BookFormPage extends StatelessWidget {
  const BookFormPage({this.editing, super.key});

  /// The book being edited, or null when adding.
  final Book? editing;

  @override
  Widget build(BuildContext context) {
    return BlocProvider<BookFormCubit>(
      create: (_) => getIt<BookFormCubit>(param1: editing),
      child: const BookFormView(),
    );
  }
}

/// The form body (assumes a [BookFormCubit] above it). Split out for tests.
class BookFormView extends StatelessWidget {
  const BookFormView({super.key});

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<BookFormCubit>();
    final title = cubit.isEditing ? 'Edit book' : 'Add book';

    return BlocListener<BookFormCubit, BookFormState>(
      listenWhen: (a, b) => a.status != b.status,
      listener: (context, state) {
        if (state.isSuccess) {
          // Return to the previous screen; the list updates via streams.
          if (context.canPop()) context.pop();
          return;
        }
        // A repo (non-field) failure → snackbar. Field validation shows inline
        // on the fields themselves, so only surface a snackbar when the failure
        // is not attributable to a specific field.
        if (state.status == FormSubmitStatus.failure &&
            state.failure != null &&
            state.titleError == null &&
            state.totalPagesError == null &&
            state.startPageError == null) {
          ScaffoldMessenger.of(context)
            ..clearSnackBars()
            ..showSnackBar(
              SnackBar(content: Text(state.failure!.message)),
            );
        }
      },
      child: Scaffold(
        appBar: AppBar(title: Text(title)),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const BookFormFields(),
              const SizedBox(height: AppSpacing.xl),
              BlocBuilder<BookFormCubit, BookFormState>(
                buildWhen: (a, b) => a.isSubmitting != b.isSubmitting,
                builder: (context, state) {
                  return FilledButton(
                    key: const Key('book_form_save'),
                    onPressed: state.isSubmitting ? null : () => cubit.submit(),
                    child: state.isSubmitting
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(cubit.isEditing ? 'Save changes' : 'Add book'),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
