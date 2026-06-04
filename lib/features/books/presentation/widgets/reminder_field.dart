import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/di/locator.dart';
import '../../../../core/theme/theme.dart';
import '../../../../core/utils/hhmm.dart';
import '../../domain/book.dart';
import '../cubit/book_reminder_cubit.dart';

/// The "Daily reminder" control (SP-H4): a switch + a time picker for [book].
///
/// Owns its own [BookReminderCubit] (created from `get_it`, seeded with [book])
/// so the host page doesn't need to provide one — the field is self-contained.
/// Toggling on prompts for permission via the cubit; if granted it persists +
/// schedules at the chosen time, else the switch snaps back off and an "enable
/// in system settings" hint shows (no crash — TC-HWID-REM-001/002). The copy
/// reads **"around HH:mm"** because scheduling is intentionally inexact (R-2).
class ReminderField extends StatelessWidget {
  const ReminderField({required this.book, super.key});

  /// The (persisted) book whose reminder this control manages — seeds the cubit.
  final Book book;

  @override
  Widget build(BuildContext context) {
    return BlocProvider<BookReminderCubit>(
      create: (_) => getIt<BookReminderCubit>(param1: book),
      child: const _ReminderFieldView(),
    );
  }
}

/// The field body (assumes a [BookReminderCubit] above it). Split out so the
/// provider wraps it once.
class _ReminderFieldView extends StatelessWidget {
  const _ReminderFieldView();

  /// The fallback time offered when enabling with no time chosen yet (a sensible
  /// evening reading slot).
  static const String _defaultTime = '20:00';

  Future<void> _pickTime(BuildContext context, String current) async {
    final parsed = isValidHhmm(current) ? parseHhmm(current) : null;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: parsed?.hour ?? 20,
        minute: parsed?.minute ?? 0,
      ),
    );
    if (picked == null || !context.mounted) return;
    final hhmm = HhmmTime(picked.hour, picked.minute).formatted;
    // Re-arm at the new time (idempotent by the book's stable id).
    await context.read<BookReminderCubit>().enable(hhmm);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return BlocConsumer<BookReminderCubit, BookReminderState>(
      listenWhen: (a, b) => a.status != b.status,
      listener: (context, state) {
        if (state.status == BookReminderStatus.error &&
            state.errorMessage != null) {
          ScaffoldMessenger.of(context)
            ..clearSnackBars()
            ..showSnackBar(SnackBar(content: Text(state.errorMessage!)));
        }
      },
      builder: (context, state) {
        final cubit = context.read<BookReminderCubit>();
        final time = state.time ?? _defaultTime;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SwitchListTile(
              key: const Key('book_reminder_switch'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Daily reminder'),
              subtitle: Text(
                state.enabled
                    ? 'Around $time every day'
                    : 'Get a daily nudge to log your reading.',
              ),
              value: state.enabled,
              onChanged: (on) => cubit.toggle(on: on, time: time),
            ),
            if (state.enabled)
              Padding(
                padding: const EdgeInsets.only(left: AppSpacing.xs),
                child: TextButton.icon(
                  key: const Key('book_reminder_time'),
                  icon: const Icon(Icons.schedule_outlined, size: 18),
                  label: Text('Around $time'),
                  onPressed: () => _pickTime(context, time),
                ),
              ),
            if (state.status == BookReminderStatus.permissionDenied)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                child: _DeniedHint(theme: theme),
              ),
          ],
        );
      },
    );
  }
}

/// The graceful-degrade hint shown when notification permission is refused: an
/// explanation + an "Open settings" affordance (R-3). The toggle stays off.
class _DeniedHint extends StatelessWidget {
  const _DeniedHint({required this.theme});

  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('book_reminder_denied_hint'),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppRadius.small),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.notifications_off_outlined,
            size: 18,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              'Notifications are turned off. Enable them in your system '
              'settings to get reading reminders.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
