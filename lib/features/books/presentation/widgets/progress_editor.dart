import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/progress/progress_engine.dart';
import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';

/// The "update current page" control on the book-detail screen.
///
/// A numeric [AppTextField] for the current page, a stepper to nudge it, a
/// quick "+1" button, and a Save action. Entering an out-of-range page shows an
/// **inline validation error and does not call [onSave]** — no silent clamp
/// (AC-05 / TC-WID-EDIT-002), mirroring `ProgressEngine.isValidPage` (the same
/// predicate the cubit enforces). Pressing the keyboard "done" action submits
/// when valid (TC-WID-EDIT-003). The "+1" button bumps the field by one
/// (TC-WID-EDIT-001).
///
/// The widget is purely a control: it surfaces the entered page through
/// [onSave]; the owning cubit runs the real write. An [externalError] (e.g. a
/// repo failure message) can be shown alongside the local range check.
class ProgressEditor extends StatefulWidget {
  const ProgressEditor({
    required this.currentPage,
    required this.startPage,
    required this.totalPages,
    required this.onSave,
    this.externalError,
    this.isSubmitting = false,
    super.key,
  });

  /// The book's current page (seeds the field).
  final int currentPage;

  /// Baseline page (lower bound for a valid entry).
  final int startPage;

  /// Total pages (upper bound for a valid entry).
  final int totalPages;

  /// Called with a validated page when the user saves / submits / taps "+1".
  final ValueChanged<int> onSave;

  /// An optional externally-driven error (e.g. from the cubit on a repo fail).
  final String? externalError;

  /// Disables the controls while a save is in flight.
  final bool isSubmitting;

  @override
  State<ProgressEditor> createState() => _ProgressEditorState();
}

class _ProgressEditorState extends State<ProgressEditor> {
  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.currentPage.toString());
  }

  @override
  void didUpdateWidget(ProgressEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Reflect a new current page (e.g. after a successful save streamed back)
    // only when the field isn't being actively edited to a different value.
    if (oldWidget.currentPage != widget.currentPage &&
        _controller.text == oldWidget.currentPage.toString()) {
      _controller.text = widget.currentPage.toString();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  int get _enteredPage => int.tryParse(_controller.text.trim()) ?? -1;

  /// Validates the current field text; sets/clears the inline error and returns
  /// the page when valid, else null.
  int? _validate() {
    final page = int.tryParse(_controller.text.trim());
    if (page == null ||
        !ProgressEngine.isValidPage(
          page,
          startPage: widget.startPage,
          totalPages: widget.totalPages,
        )) {
      setState(() {
        _error = 'Enter a page between ${widget.startPage} and '
            '${widget.totalPages}';
      });
      return null;
    }
    setState(() => _error = null);
    return page;
  }

  void _save() {
    final page = _validate();
    if (page != null) widget.onSave(page);
  }

  void _setField(int page) {
    _controller.text = page.toString();
    setState(() => _error = null);
  }

  void _step(int delta) {
    final base = _enteredPage < 0 ? widget.currentPage : _enteredPage;
    final next =
        (base + delta).clamp(widget.startPage, widget.totalPages).toInt();
    _setField(next);
  }

  void _incrementAndSave() {
    final base = _enteredPage < 0 ? widget.currentPage : _enteredPage;
    final next = base + 1;
    _setField(next);
    _save();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final errorText = _error ?? widget.externalError;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Current page',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IconButton.filledTonal(
              key: const Key('progress_step_down'),
              onPressed: widget.isSubmitting ? null : () => _step(-1),
              icon: const Icon(Icons.remove),
              tooltip: 'Minus one page',
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: AppTextField(
                key: const Key('progress_editor_field'),
                label: 'Page',
                controller: _controller,
                errorText: errorText,
                enabled: !widget.isSubmitting,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
                onSubmitted: (_) => _save(),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            IconButton.filledTonal(
              key: const Key('progress_step_up'),
              onPressed: widget.isSubmitting ? null : () => _step(1),
              icon: const Icon(Icons.add),
              tooltip: 'Plus one page',
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            OutlinedButton.icon(
              key: const Key('progress_plus_one'),
              onPressed: widget.isSubmitting ? null : _incrementAndSave,
              icon: const Icon(Icons.add),
              label: const Text('+1 page'),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: FilledButton(
                key: const Key('progress_save'),
                onPressed: widget.isSubmitting ? null : _save,
                child: widget.isSubmitting
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Save'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
