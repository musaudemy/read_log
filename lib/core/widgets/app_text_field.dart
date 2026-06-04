import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A thin wrapper over [TextField] that standardizes ReadLog's form inputs:
/// a [label], an externally-controlled [errorText] (so the owning cubit drives
/// validation — no silent clamp, inline errors per AC-01/AC-05), and common
/// knobs for the page-number fields ([keyboardType], [inputFormatters]).
///
/// It deliberately exposes `errorText` as a **prop** rather than running its
/// own [FormField] validator: validation lives in the cubits via the shared
/// `ProgressEngine.isValidPage`, and the widget just renders the message it is
/// given. All visual styling (fill, radius, focus color) comes from the
/// theme's [InputDecorationTheme] (SP-02 AC-3) — nothing is hard-coded here.
///
/// Supply **either** a [controller] (the common case for cubit-driven forms)
/// **or** an [initialValue] (an internal controller is created for you), not
/// both.
///
/// ```dart
/// AppTextField(
///   label: 'Current page',
///   controller: pageController,
///   errorText: state.pageError, // e.g. 'Enter 20–300'
///   keyboardType: TextInputType.number,
///   onChanged: cubit.onPageChanged,
/// )
/// ```
class AppTextField extends StatefulWidget {
  const AppTextField({
    required this.label,
    this.controller,
    this.initialValue,
    this.errorText,
    this.hintText,
    this.helperText,
    this.keyboardType,
    this.inputFormatters,
    this.textInputAction,
    this.autofocus = false,
    this.obscureText = false,
    this.enabled = true,
    this.maxLength,
    this.onChanged,
    this.onSubmitted,
    super.key,
  }) : assert(
          controller == null || initialValue == null,
          'Provide either a controller or an initialValue, not both.',
        );

  /// Floating label / field name.
  final String label;

  /// Optional external controller. Mutually exclusive with [initialValue].
  final TextEditingController? controller;

  /// Optional starting text when no [controller] is supplied; an internal
  /// controller is created and disposed for you.
  final String? initialValue;

  /// Externally-driven error message; when non-null the field renders in its
  /// error state. `null` (the default) means valid / pristine.
  final String? errorText;

  /// Placeholder shown when the field is empty.
  final String? hintText;

  /// Supporting text shown below the field when there is no [errorText].
  final String? helperText;

  /// Keyboard variant (e.g. [TextInputType.number] for page fields).
  final TextInputType? keyboardType;

  /// Input filters (e.g. digits-only for page fields).
  final List<TextInputFormatter>? inputFormatters;

  /// The action button on the soft keyboard (e.g. [TextInputAction.done]).
  final TextInputAction? textInputAction;

  /// Whether the field grabs focus when first shown.
  final bool autofocus;

  /// Whether to obscure input (unused in MVP but kept for completeness).
  final bool obscureText;

  /// Whether the field accepts input.
  final bool enabled;

  /// Optional max character count.
  final int? maxLength;

  /// Called on every keystroke.
  final ValueChanged<String>? onChanged;

  /// Called when the user submits via the keyboard action.
  final ValueChanged<String>? onSubmitted;

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  /// Created only when the caller supplies no external controller, so we can
  /// honor [AppTextField.initialValue]. Disposed in [dispose].
  TextEditingController? _internalController;

  TextEditingController? get _effectiveController =>
      widget.controller ?? _internalController;

  @override
  void initState() {
    super.initState();
    if (widget.controller == null) {
      _internalController = TextEditingController(text: widget.initialValue);
    }
  }

  @override
  void dispose() {
    _internalController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _effectiveController,
      enabled: widget.enabled,
      autofocus: widget.autofocus,
      obscureText: widget.obscureText,
      keyboardType: widget.keyboardType,
      inputFormatters: widget.inputFormatters,
      textInputAction: widget.textInputAction,
      maxLength: widget.maxLength,
      onChanged: widget.onChanged,
      onSubmitted: widget.onSubmitted,
      decoration: InputDecoration(
        labelText: widget.label,
        hintText: widget.hintText,
        helperText: widget.helperText,
        errorText: widget.errorText,
        // Keep layout stable whether or not an error/helper line is present.
        helperMaxLines: 2,
        errorMaxLines: 2,
      ),
    );
  }
}
