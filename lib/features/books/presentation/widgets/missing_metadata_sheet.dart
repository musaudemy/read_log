import 'package:flutter/material.dart';

import '../../../../core/fb2/fb2_document.dart';
import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../domain/import_preview.dart';

/// The user-supplied metadata returned by [MissingMetadataSheet] on Save: only
/// the fields the file lacked are non-null (the present ones keep their parsed
/// values at commit).
class MetadataSubmission {
  const MetadataSubmission({this.title, this.author});

  /// The supplied title (only when title was missing), else `null`.
  final String? title;

  /// The supplied author (only when author was missing), else `null`.
  final String? author;
}

/// Shows the metadata-completion sheet (design-spec A.7 / AC-R2) for a [preview]
/// that has missing fields, returning the user's [MetadataSubmission] on Save or
/// `null` if dismissed. Prompts **only** the absent fields.
Future<MetadataSubmission?> showMissingMetadataSheet(
  BuildContext context,
  ImportPreview preview,
) {
  return showModalBottomSheet<MetadataSubmission>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.card)),
    ),
    builder: (context) => MissingMetadataSheet(preview: preview),
  );
}

/// The sheet body (design-spec A.7). The **only** surviving "type into a book"
/// surface — and it never creates a manual book or types a page number: it only
/// fills metadata for an already-parsed FB2 (AC-R6 holds). Title is required;
/// author may be left blank.
class MissingMetadataSheet extends StatefulWidget {
  const MissingMetadataSheet({required this.preview, super.key});

  /// The preview whose missing fields are prompted.
  final ImportPreview preview;

  @override
  State<MissingMetadataSheet> createState() => _MissingMetadataSheetState();
}

class _MissingMetadataSheetState extends State<MissingMetadataSheet> {
  final _titleController = TextEditingController();
  final _authorController = TextEditingController();

  bool get _needsTitle =>
      widget.preview.missing.contains(Fb2MissingField.title);
  bool get _needsAuthor =>
      widget.preview.missing.contains(Fb2MissingField.author);

  /// Save is enabled only once every **required** prompted field is non-empty.
  /// Title is required; author may stay blank, so it never gates Save.
  bool get _canSave => !_needsTitle || _titleController.text.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    // Re-evaluate the Save gate as the (required) title is typed.
    _titleController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _titleController.dispose();
    _authorController.dispose();
    super.dispose();
  }

  void _save() {
    Navigator.of(context).pop(
      MetadataSubmission(
        title: _needsTitle ? _titleController.text.trim() : null,
        author: _needsAuthor ? _authorController.text.trim() : null,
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
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Add a couple of details',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            "We couldn't read these from the file.",
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          if (_needsTitle)
            AppTextField(
              key: const Key('missing_meta_title'),
              label: 'Title',
              controller: _titleController,
              textInputAction: TextInputAction.next,
              autofocus: true,
            ),
          if (_needsTitle && _needsAuthor)
            const SizedBox(height: AppSpacing.md),
          if (_needsAuthor)
            AppTextField(
              key: const Key('missing_meta_author'),
              label: 'Author',
              controller: _authorController,
              textInputAction: TextInputAction.done,
            ),
          const SizedBox(height: AppSpacing.xl),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              key: const Key('missing_meta_save'),
              onPressed: _canSave ? _save : null,
              child: const Text('Save'),
            ),
          ),
        ],
      ),
    );
  }
}
