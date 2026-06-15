import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/di/locator.dart';
import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../cubit/goal_cubit.dart';

/// Opens the daily-goal edit sheet as a modal bottom sheet over a fresh
/// [GoalCubit] (goals-and-analytics Stage 3 / AC-G2). Returns when dismissed.
///
/// The sheet is self-contained: it provides its own [GoalCubit] from DI, so the
/// caller just needs an outer [context]. The marks on the calendar update live
/// via the [StatisticsCubit]'s own goal-stream subscription (no result needs to
/// flow back through this call).
Future<void> showGoalEditSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => BlocProvider<GoalCubit>(
      create: (_) => getIt<GoalCubit>(),
      child: const GoalEditSheet(),
    ),
  );
}

/// A bottom sheet to **set / edit / clear** the daily reading-pages goal
/// (AC-G2). A numeric field (validated `>= 1` at the form layer, mirroring the
/// old `Habit.isValidShape`), a Save action, and — when a goal already exists —
/// a destructive "Clear goal" action.
///
/// Tokens-only styling (spacing/typography/shape from `core/theme`); no raw
/// color or size literals. The owning [GoalCubit] is expected above this widget
/// (provided by [showGoalEditSheet]); a widget test seeds a mock cubit directly.
class GoalEditSheet extends StatefulWidget {
  const GoalEditSheet({super.key});

  @override
  State<GoalEditSheet> createState() => _GoalEditSheetState();
}

class _GoalEditSheetState extends State<GoalEditSheet> {
  final TextEditingController _controller = TextEditingController();

  /// Inline validation message for the target field (`null` ⇒ valid/pristine).
  String? _error;

  /// Whether the field was seeded from the loaded goal yet (so a later stream
  /// re-emit doesn't clobber what the user is typing).
  bool _seeded = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Validates the field locally (form-level guard so an invalid value never
  /// reaches `setGoal` — TC-G-SHEET-002), then asks the cubit to persist. On a
  /// repo-level failure (defence in depth) the sheet stays open showing the
  /// error; on success it dismisses.
  Future<void> _save() async {
    final parsed = int.tryParse(_controller.text.trim());
    if (parsed == null || parsed < 1) {
      setState(() => _error = 'Enter a whole number of pages (at least 1).');
      return;
    }
    setState(() => _error = null);

    final cubit = context.read<GoalCubit>();
    final result = await cubit.setGoal(parsed);
    if (!mounted) return;

    // Branch on the RESULT of this call, not the post-await cubit state: on a
    // repo SUCCESS the cubit emits nothing synchronously (the new GoalLoaded
    // arrives later via the async stream), so a stale GoalEditError from a prior
    // failed attempt would otherwise trap the sheet open. A failure here keeps
    // the sheet open and surfaces the message inline.
    if (result.isFailure) {
      setState(() => _error = result.failureOrNull!.message);
      return;
    }
    Navigator.of(context).pop();
  }

  Future<void> _clear() async {
    final confirmed = await confirmDestructive(
      context,
      title: 'Clear daily goal?',
      message: 'Your calendar will stop showing goal marks. '
          'Your reading history is unaffected.',
      confirmLabel: 'Clear goal',
    );
    if (!confirmed || !mounted) return;
    final result = await context.read<GoalCubit>().clearGoal();
    if (!mounted) return;
    // Same rule as _save(): pop on the call's success, surface the failure
    // inline (never pop over an error) — read the result, not post-await state.
    if (result.isFailure) {
      setState(() => _error = result.failureOrNull!.message);
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Pad above the on-screen keyboard so the field stays visible.
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return BlocBuilder<GoalCubit, GoalState>(
      builder: (context, state) {
        final hasGoal = state is GoalLoaded && state.goal != null;
        // Seed the field once from the loaded goal (if any).
        if (!_seeded && state is GoalLoaded) {
          _seeded = true;
          if (state.targetPages != null) {
            _controller.text = '${state.targetPages}';
          }
        }

        return Padding(
          key: const Key('goal_edit_sheet'),
          padding: EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.lg,
            AppSpacing.lg,
            AppSpacing.lg + bottomInset,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                hasGoal ? 'Edit daily goal' : 'Set a daily goal',
                style: theme.textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'A daily pages target. Each day you hit it, your calendar '
                'shows a check.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              AppTextField(
                key: const Key('goal_target_field'),
                label: 'Pages per day',
                controller: _controller,
                errorText: _error,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                textInputAction: TextInputAction.done,
                autofocus: true,
                onSubmitted: (_) => _save(),
              ),
              const SizedBox(height: AppSpacing.lg),
              FilledButton(
                key: const Key('goal_save_button'),
                onPressed: _save,
                child: const Text('Save goal'),
              ),
              if (hasGoal) ...[
                const SizedBox(height: AppSpacing.sm),
                TextButton(
                  key: const Key('goal_clear_button'),
                  onPressed: _clear,
                  style: TextButton.styleFrom(
                    foregroundColor: theme.colorScheme.error,
                  ),
                  child: const Text('Clear goal'),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
