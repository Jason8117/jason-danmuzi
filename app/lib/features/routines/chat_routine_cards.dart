import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/clock.dart';
import 'notification_consent_sheet.dart';
import 'routine_form_fields.dart';
import 'routine_sheet.dart';
import 'routines_controller.dart';

/// SPEC-CHAT-003 REQ-021 (OD-6 (A)): the reminder form as a waiting card in the "지금 할 일" slot — the sheet's
/// own fields, checks and wording. [저장] creates; the alert consent follows like after the sheet.
class ChatRoutineFormCard extends StatelessWidget {
  const ChatRoutineFormCard({
    super.key,
    this.title,
    this.schedule,
    this.openUrl,
    required this.onSaved,
    required this.onCancel,
  });

  final String? title;
  final RoutineSchedule? schedule;
  final String? openUrl;
  final void Function(Routine saved) onSaved;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) => Card(
    key: const Key('chat-routine-form'),
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.lg,
        AppSpace.md,
        AppSpace.lg,
        AppSpace.md,
      ),
      // The form scrolls inside the slot's share (360x640 at 1.5x with the keyboard up, AC-021).
      child: RoutineForm(
        title: title,
        schedule: schedule,
        openUrl: openUrl,
        heading: '반복 알림 만들기',
        onCancel: onCancel,
        onSaved: (saved) async {
          await afterRoutineCreated(context);
          onSaved(saved);
        },
      ),
    ),
  );
}

/// "12월 4일 (목) 오전 7:00" in Seoul.
String _nextLabel(DateTime at) =>
    DateFormat('M월 d일 (E) a h:mm', 'ko').format(at.toUtc().add(seoulOffset));

/// SPEC-CHAT-003 REQ-022: a routine saved from the conversation, read live from the routine list — title, repeat,
/// next alert, on/off and [고치기]. The history keeps only its id and title.
class ChatRoutineCard extends ConsumerStatefulWidget {
  const ChatRoutineCard({super.key, required this.entry});

  final ChatRoutine entry;

  @override
  ConsumerState<ChatRoutineCard> createState() => _ChatRoutineCardState();
}

class _ChatRoutineCardState extends ConsumerState<ChatRoutineCard> {
  bool _busy = false;

  Future<void> _toggle(Routine routine, bool on) async {
    setState(() => _busy = true);
    final routines = ref.read(routinesControllerProvider.notifier);
    try {
      on ? await routines.resume(routine.id) : await routines.pause(routine.id);
    } catch (_) {
      // The list stays the truth; a failed change shows the old state.
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final list = ref.watch(routinesControllerProvider);
    final routine = list.value?[widget.entry.routineId];
    final failed = list.hasError && !list.hasValue;
    final now = ref.watch(clockProvider)();
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final Widget body;
    if (failed) {
      body = Text('알림 상태를 불러오지 못했어요', style: muted);
    } else if (list.hasValue && routine == null) {
      body = Text('지워진 알림이에요', style: muted);
    } else if (routine == null) {
      body = const LinearProgressIndicator();
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(scheduleLabel(routine.schedule)),
          if (routine.enabled)
            Text(
              '다음 알림 ${_nextLabel(nextOccurrence(routine.schedule, after: now))}',
              style: muted,
            ),
        ],
      );
    }
    return KolbiChatCard(
      key: Key('chat-routine-${widget.entry.routineId}'),
      title: routine?.title ?? widget.entry.title,
      leading: const Icon(Icons.notifications_active_outlined),
      status: Row(
        children: [
          Expanded(
            child: Text(routine?.enabled ?? false ? '켜짐' : '꺼짐', style: muted),
          ),
          Switch(
            value: routine?.enabled ?? false,
            onChanged: routine == null || failed || _busy
                ? null
                : (on) => _toggle(routine, on),
          ),
        ],
      ),
      body: body,
      actions: [
        if (routine != null && !failed)
          TextButton(
            onPressed: () => showRoutineSheet(context, editing: routine),
            child: const Text('고치기'),
          ),
      ],
    );
  }
}
