import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../domain/book.dart';

/// The edited metadata returned by [showBookMetadataSheet] on Save (AC-6C).
///
/// Every field is the sheet's **final** value (the pre-filled text, possibly
/// edited). The caller maps these onto [BookRepository.updateMetadata]; an
/// emptied optional field (author/series) is returned as `null` so it can be
/// cleared, while title is required and always non-empty.
class BookMetadataEdit {
  const BookMetadataEdit({
    required this.title,
    this.author,
    this.seriesName,
    this.seriesIndex,
  });

  /// The (required, non-empty) title.
  final String title;

  /// The author, or `null` when left blank.
  final String? author;

  /// The series name, or `null` when left blank.
  final String? seriesName;

  /// The series index, or `null` when left blank.
  final String? seriesIndex;
}

/// Shows the editable book-details sheet (AC-6C / quick action), pre-filled with
/// [book]'s current title / author / series, returning the user's
/// [BookMetadataEdit] on Save or `null` if dismissed.
///
/// Generalises the import-time [MissingMetadataSheet] into a full editor: it
/// always shows title + author + the two series fields (pre-populated), and
/// gates Save on a non-empty title. It never types a page number or creates a
/// manual book (AC-R6 holds) — it only edits an existing FB2 book's metadata.
Future<BookMetadataEdit?> showBookMetadataSheet(
  BuildContext context,
  Book book,
) {
  return showModalBottomSheet<BookMetadataEdit>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.card)),
    ),
    builder: (context) => BookMetadataSheet(book: book),
  );
}

/// The editable book-details sheet body (AC-6C). Pre-filled from [book]; Save is
/// enabled only while the (required) title is non-empty.
class BookMetadataSheet extends StatefulWidget {
  const BookMetadataSheet({required this.book, super.key});

  /// The book whose metadata is being edited (seeds the fields).
  final Book book;

  @override
  State<BookMetadataSheet> createState() => _BookMetadataSheetState();
}

class _BookMetadataSheetState extends State<BookMetadataSheet> {
  late final TextEditingController _titleController;
  late final TextEditingController _authorController;
  late final TextEditingController _seriesNameController;
  late final TextEditingController _seriesIndexController;

  /// Save is enabled only once the (required) title is non-empty.
  bool get _canSave => _titleController.text.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    final book = widget.book;
    _titleController = TextEditingController(text: book.title);
    _authorController = TextEditingController(text: book.author);
    _seriesNameController = TextEditingController(text: book.seriesName ?? '');
    _seriesIndexController =
        TextEditingController(text: book.seriesIndex ?? '');
    // Re-evaluate the Save gate as the (required) title is edited.
    _titleController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _titleController.dispose();
    _authorController.dispose();
    _seriesNameController.dispose();
    _seriesIndexController.dispose();
    super.dispose();
  }

  /// Trims a controller's text; an empty result becomes `null` (so an emptied
  /// optional field clears, while a present value persists).
  String? _trimmedOrNull(TextEditingController c) {
    final value = c.text.trim();
    return value.isEmpty ? null : value;
  }

  void _save() {
    Navigator.of(context).pop(
      BookMetadataEdit(
        title: _titleController.text.trim(),
        author: _trimmedOrNull(_authorController),
        seriesName: _trimmedOrNull(_seriesNameController),
        seriesIndex: _trimmedOrNull(_seriesIndexController),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Lift the sheet above the keyboard so the fields stay visible.
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.lg + bottomInset,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Edit details',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            AppTextField(
              key: const Key('edit_meta_title'),
              label: 'Title',
              controller: _titleController,
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              key: const Key('edit_meta_author'),
              label: 'Author',
              controller: _authorController,
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              key: const Key('edit_meta_series_name'),
              label: 'Series (optional)',
              controller: _seriesNameController,
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              key: const Key('edit_meta_series_index'),
              label: 'Series number (optional)',
              controller: _seriesIndexController,
              textInputAction: TextInputAction.done,
            ),
            const SizedBox(height: AppSpacing.xl),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton(
                key: const Key('edit_meta_save'),
                onPressed: _canSave ? _save : null,
                child: const Text('Save'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
