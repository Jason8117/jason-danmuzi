import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/clock.dart';
import 'notification_consent_sheet.dart';
import 'routine_sheet.dart';
import 'routines_controller.dart';

const _changeFailed = '바꾸지 못했어요. 잠시 뒤 다시 시도해 주세요';

/// "오늘 오후 9:00", "내일 오전 7:30", "12월 31일(목) 오전 9:00" on the Seoul wall clock (design.md D9.4).
String nextAlarmLabel(DateTime next, DateTime now) {
  final at = next.toUtc().add(seoulOffset);
  final today = now.toUtc().add(seoulOffset);
  final clock = clockLabel(at.hour, at.minute);
  final days = DateTime.utc(
    at.year,
    at.month,
    at.day,
  ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
  if (days == 0) return '오늘 $clock';
  if (days == 1) return '내일 $clock';
  return '${DateFormat('M월 d일(E)', 'ko').format(at)} $clock';
}

/// Where a tap opens: the site's host, "앱 주소", or the routine screen.
String openPlaceLabel(String? url) {
  final check = openUrlCheck(url);
  return switch (check.verdict) {
    OpenUrlVerdict.none => '콜비 반복 화면',
    OpenUrlVerdict.rejected => '열 수 없는 주소',
    OpenUrlVerdict.allowed
        when check.url!.toLowerCase().startsWith('https://') =>
      Uri.parse(check.url!).host,
    OpenUrlVerdict.allowed => '앱 주소',
  };
}

/// SCR-T07 `/routines/:id` (REQ-018): schedule, on/off, next alarm, where it opens, change and delete.
class RoutineDetailScreen extends ConsumerStatefulWidget {
  const RoutineDetailScreen({super.key, required this.routineId});

  final String routineId;

  @override
  ConsumerState<RoutineDetailScreen> createState() =>
      _RoutineDetailScreenState();
}

class _RoutineDetailScreenState extends ConsumerState<RoutineDetailScreen> {
  /// The switch position while pause/resume is on its way; null otherwise.
  bool? _pending;

  RoutinesController get _controller =>
      ref.read(routinesControllerProvider.notifier);

  @override
  void initState() {
    super.initState();
    // Opening a routine reads the OS state and the list again; reconcile follows (design.md D8.1, D9.3).
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await ref.read(notificationStatusProvider.notifier).refresh();
      if (mounted) await _controller.refresh();
    });
  }

  void _snack(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _toggle(Routine routine, bool on) async {
    setState(() => _pending = on);
    try {
      on
          ? await _controller.resume(routine.id)
          : await _controller.pause(routine.id);
    } catch (_) {
      if (mounted) _snack(_changeFailed);
    } finally {
      if (mounted) setState(() => _pending = null);
    }
  }

  Future<void> _changeTime(Routine routine) async {
    final s = routine.schedule;
    final picked = await ref.read(routineTimePickerProvider)(
      context,
      TimeOfDay(hour: s.hour, minute: s.minute),
    );
    if (picked == null || !mounted) return;
    final time =
        '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    try {
      await _controller.edit(
        routine.id,
        RoutinePatch(
          schedule: RoutineSchedule(
            freq: s.freq,
            time: time,
            weekdays: s.weekdays,
            dayOfMonth: s.dayOfMonth,
          ),
        ),
      );
    } catch (_) {
      if (mounted) _snack(_changeFailed);
    }
  }

  Future<void> _delete(Routine routine) async {
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (context) => const _DeleteConfirm(),
    );
    if (confirmed != true || !mounted) return;
    try {
      await _controller.delete(routine.id);
      if (mounted) context.pop();
    } catch (_) {
      if (mounted) _snack('지우지 못했어요. 잠시 뒤 다시 시도해 주세요');
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(routinesControllerProvider);
    final routine = async.value?[widget.routineId];
    if (routine == null) {
      final known = async.hasValue;
      return Scaffold(
        appBar: AppBar(),
        body: async.hasError && !known
            ? const MessageView(
                icon: Icons.cloud_off_rounded,
                title: '반복 알림을 불러오지 못했어요',
                message: '잠시 뒤 업무 탭에서 다시 열어 주세요.',
              )
            : known
            ? const MessageView(
                icon: Icons.notifications_off_outlined,
                title: '이 반복 알림은 지워졌어요',
                message: '업무 탭의 반복에서 다른 알림을 볼 수 있어요.',
              )
            : const Center(child: CircularProgressIndicator()),
      );
    }

    final theme = Theme.of(context);
    final on = _pending ?? routine.enabled;
    final now = ref.watch(clockProvider)();
    return Scaffold(
      key: const Key('routine-detail'),
      appBar: AppBar(title: Text(routine.title)),
      body: ResponsiveBody(
        child: ListView(
          padding: const EdgeInsets.all(AppSpace.lg),
          children: [
            const NotificationStateLine(),
            Row(
              children: [
                Icon(
                  Icons.notifications_outlined,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: AppSpace.md),
                Expanded(
                  child: Text(
                    scheduleLabel(routine.schedule),
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                MergeSemantics(
                  child: Semantics(
                    label: '${routine.title} 알림, ${on ? '켜짐' : '일시정지'}',
                    child: Switch(
                      key: const Key('routine-detail-switch'),
                      value: on,
                      onChanged: _pending == null
                          ? (value) => _toggle(routine, value)
                          : null,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.md),
            Text(
              routine.enabled
                  ? '다음 알림 ${nextAlarmLabel(nextOccurrence(routine.schedule, after: now), now)}'
                  : '일시정지 중이에요',
              key: const Key('routine-detail-next'),
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: AppSpace.md),
            ListTile(
              key: const Key('routine-detail-open'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.open_in_new_rounded),
              title: const Text('여는 곳'),
              subtitle: Text(openPlaceLabel(routine.openUrl)),
            ),
            const SizedBox(height: AppSpace.md),
            OutlinedButton(
              key: const Key('routine-change-time'),
              onPressed: () => _changeTime(routine),
              child: const Text('시각 바꾸기'),
            ),
            const SizedBox(height: AppSpace.sm),
            OutlinedButton(
              key: const Key('routine-change-repeat'),
              onPressed: () => showRoutineSheet(context, editing: routine),
              child: const Text('반복 바꾸기'),
            ),
            const SizedBox(height: AppSpace.sm),
            OutlinedButton(
              key: const Key('routine-change-open'),
              onPressed: () => showRoutineSheet(context, editing: routine),
              child: const Text('여는 곳 바꾸기'),
            ),
            const SizedBox(height: AppSpace.lg),
            TextButton(
              key: const Key('routine-delete'),
              style: TextButton.styleFrom(
                foregroundColor: theme.colorScheme.error,
              ),
              onPressed: () => _delete(routine),
              child: const Text('반복 작업 지우기'),
            ),
          ],
        ),
      ),
    );
  }
}

class _DeleteConfirm extends StatelessWidget {
  const _DeleteConfirm();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpace.lg,
          0,
          AppSpace.lg,
          AppSpace.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '이 반복 알림을 지울까요? 지우면 되돌릴 수 없어요.',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpace.lg),
            FilledButton(
              key: const Key('routine-delete-confirm'),
              style: FilledButton.styleFrom(
                backgroundColor: theme.colorScheme.error,
              ),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('지우기'),
            ),
            const SizedBox(height: AppSpace.sm),
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('취소'),
            ),
          ],
        ),
      ),
    );
  }
}
