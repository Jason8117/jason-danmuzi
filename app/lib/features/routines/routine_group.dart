import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/clock.dart';
import '../../shell/navigation.dart';
import 'notification_consent_sheet.dart';
import 'routine_sheet.dart';
import 'routines_controller.dart';

const _emptySentence = '반복할 일을 만들면 여기에 모여요';

/// The tasks tab "반복" group body (SPEC-ROUTINE-001 REQ-015, design.md D9.1): routine cards and
/// [반복 알림 만들기]. Until the list has arrived (loading, failed, an older server's 404) only today's sentence
/// shows, so the existing tests and screens stay as they were (design.md D8.3).
class RoutineGroup extends ConsumerWidget {
  const RoutineGroup({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final sentence = Text(
      _emptySentence,
      style: theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
    final routines = switch (ref.watch(routinesControllerProvider)) {
      AsyncValue(hasValue: true, :final value?) => value,
      _ => null,
    };
    if (routines == null) return sentence;
    final ordered = routineGroupOrder(
      routines.values,
      now: ref.watch(clockProvider)(),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const NotificationStateLine(showUnsupported: false),
        if (ordered.isEmpty) sentence,
        for (final routine in ordered) RoutineCard(routine: routine),
        const SizedBox(height: AppSpace.sm),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            key: const Key('routine-create'),
            onPressed: () => showRoutineSheet(context),
            icon: const Icon(Icons.add_alarm_outlined),
            label: const Text('반복 알림 만들기'),
          ),
        ),
      ],
    );
  }
}

/// CMP-24: bell, title, schedule and its state; read as one sentence.
class RoutineCard extends StatelessWidget {
  const RoutineCard({super.key, required this.routine});

  final Routine routine;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final schedule = scheduleLabel(routine.schedule);
    final state = routine.enabled ? '켜짐' : '일시정지';
    final muted = theme.colorScheme.onSurfaceVariant;
    void open() => openRoutine(GoRouter.of(context), routine.id);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.md),
      child: Semantics(
        key: Key('routine-card-${routine.id}'),
        container: true,
        button: true,
        label: '${routine.title} 알림, $schedule, $state',
        excludeSemantics: true,
        onTap: open,
        child: Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: open,
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.lg),
              child: Row(
                children: [
                  Icon(
                    Icons.notifications_outlined,
                    color: routine.enabled ? theme.colorScheme.primary : muted,
                  ),
                  const SizedBox(width: AppSpace.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          routine.title,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: routine.enabled ? null : muted,
                          ),
                        ),
                        const SizedBox(height: AppSpace.xs),
                        Text(
                          schedule,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  Text(
                    state,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: routine.enabled
                          ? theme.colorScheme.primary
                          : muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
