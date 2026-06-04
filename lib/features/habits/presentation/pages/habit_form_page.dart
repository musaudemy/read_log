import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/di/locator.dart';
import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../domain/habit.dart';
import '../cubit/habit_form_cubit.dart';

/// The add / edit habit form (one page reused for both — ACH-01/02).
///
/// Pass [editing] to edit an existing habit; omit it to add a new one. Provides
/// a [HabitFormCubit] (seeded from [editing] via DI), renders the name field, a
/// **Yes/No · Count** segmented control, and (for count) the target field. It
/// pops on success and surfaces a repo failure as a snackbar; field validation
/// is the cubit's job and shows inline.
class HabitFormPage extends StatelessWidget {
  const HabitFormPage({this.editing, super.key});

  /// The habit being edited, or null when adding.
  final Habit? editing;

  @override
  Widget build(BuildContext context) {
    return BlocProvider<HabitFormCubit>(
      create: (_) => getIt<HabitFormCubit>(param1: editing),
      child: const HabitFormView(),
    );
  }
}

/// The form body (assumes a [HabitFormCubit] above it). Split out for tests.
class HabitFormView extends StatefulWidget {
  const HabitFormView({super.key});

  @override
  State<HabitFormView> createState() => _HabitFormViewState();
}

class _HabitFormViewState extends State<HabitFormView> {
  late final TextEditingController _nameController;
  late final TextEditingController _targetController;

  @override
  void initState() {
    super.initState();
    final state = context.read<HabitFormCubit>().state;
    _nameController = TextEditingController(text: state.name);
    _targetController = TextEditingController(text: state.target);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _targetController.dispose();
    super.dispose();
  }

  /// Submits, first asking for confirmation when an **existing count target**
  /// changed — re-evaluating the whole history against the new goal (Dec 4B).
  Future<void> _save(BuildContext context) async {
    final cubit = context.read<HabitFormCubit>();
    final editing = cubit.editing;
    final state = cubit.state;

    final changingCountTarget = editing != null &&
        state.type == HabitType.count &&
        editing.type == HabitType.count &&
        state.target.trim() != (editing.targetPages?.toString() ?? '');

    if (changingCountTarget) {
      final ok = await confirmDestructive(
        context,
        title: 'Change daily target?',
        message: 'This re-evaluates your whole history against the new goal — '
            'past days are marked met or missed using the current target.',
        confirmLabel: 'Change target',
      );
      if (!ok || !context.mounted) return;
    }
    await cubit.submit();
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<HabitFormCubit>();
    final title = cubit.isEditing ? 'Edit habit' : 'New habit';

    return BlocListener<HabitFormCubit, HabitFormState>(
      listenWhen: (a, b) => a.status != b.status,
      listener: (context, state) {
        if (state.isSuccess) {
          if (context.canPop()) context.pop();
          return;
        }
        // Surface only non-field (repo) failures as a snackbar — field errors
        // show inline on the fields themselves.
        if (state.status == HabitFormStatus.failure &&
            state.failure != null &&
            state.nameError == null &&
            state.targetError == null) {
          ScaffoldMessenger.of(context)
            ..clearSnackBars()
            ..showSnackBar(SnackBar(content: Text(state.failure!.message)));
        }
      },
      child: Scaffold(
        appBar: AppBar(title: Text(title)),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              BlocBuilder<HabitFormCubit, HabitFormState>(
                buildWhen: (a, b) => a.nameError != b.nameError,
                builder: (context, state) => AppTextField(
                  key: const Key('habit_name_field'),
                  label: 'Habit name',
                  hintText: 'e.g. Read 30 pages a day',
                  controller: _nameController,
                  errorText: state.nameError,
                  textInputAction: TextInputAction.next,
                  onChanged: cubit.nameChanged,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Type',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              BlocBuilder<HabitFormCubit, HabitFormState>(
                buildWhen: (a, b) => a.type != b.type,
                builder: (context, state) => SegmentedButton<HabitType>(
                  key: const Key('habit_type_segmented'),
                  segments: const [
                    ButtonSegment(
                      value: HabitType.yesno,
                      label: Text('Yes/No'),
                      icon: Icon(Icons.check_circle_outline),
                    ),
                    ButtonSegment(
                      value: HabitType.count,
                      label: Text('Count'),
                      icon: Icon(Icons.tag),
                    ),
                  ],
                  selected: {state.type},
                  onSelectionChanged: (sel) => cubit.typeChanged(sel.first),
                ),
              ),
              BlocBuilder<HabitFormCubit, HabitFormState>(
                buildWhen: (a, b) =>
                    a.showsTarget != b.showsTarget ||
                    a.targetError != b.targetError,
                builder: (context, state) {
                  if (!state.showsTarget) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.lg),
                    child: AppTextField(
                      key: const Key('habit_target_field'),
                      label: 'Daily page target',
                      controller: _targetController,
                      errorText: state.targetError,
                      helperText: cubit.isEditing
                          ? 'History reflects your current goal'
                          : 'Met when you read at least this many pages',
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      textInputAction: TextInputAction.done,
                      onChanged: cubit.targetChanged,
                    ),
                  );
                },
              ),
              const SizedBox(height: AppSpacing.xl),
              BlocBuilder<HabitFormCubit, HabitFormState>(
                buildWhen: (a, b) => a.isSubmitting != b.isSubmitting,
                builder: (context, state) => FilledButton(
                  key: const Key('habit_form_save'),
                  onPressed: state.isSubmitting ? null : () => _save(context),
                  child: state.isSubmitting
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(cubit.isEditing ? 'Save changes' : 'Add habit'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
