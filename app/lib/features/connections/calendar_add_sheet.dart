import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/clock.dart';
import '../../shell/connections.dart';
import 'calendar/calendar_port.dart';

const alreadyAddedLine = '이미 넣은 일정이에요';
const addFailedLine = '캘린더에 넣지 못했어요';
const googleOfflineLine = '지금은 Google 캘린더에 닿지 않아요';
const googleReauthLine = 'Google 캘린더를 다시 연결해 주세요';
const devicePermissionLine = '캘린더 권한이 없어 넣지 못했어요';
const outlookOfflineLine = '지금은 Outlook 캘린더에 닿지 않아요';
const outlookReauthLine = 'Outlook 캘린더를 다시 연결해 주세요';

/// Sync audit 1 M1: no calendar is chosen to read, so no overlap was looked for.
const noCalendarChosenLine = '읽을 캘린더를 고르지 않아 겹치는 일정은 보지 않았어요';

/// Sync audit 2 R1: the device calendar list could not be read and nothing was stored.
const calendarListFailedOverlapLine = '캘린더 목록을 읽지 못해 겹치는 일정은 보지 않았어요';

// @MX:NOTE: [AUTO] SPEC-INTG-001 REQ-016/017/025 (OD-7): the event comes only from the server AI's appointment;
// it is added only on [추가]; the overlap lines are read on the device and never sent anywhere.
/// The preview of one event before it goes into a connected calendar. [onIcs] shares the `.ics` file instead.
///
/// SPEC-INTG-002 REQ-018: the sheet takes a draft — a call's appointment or a mail item. Only a draft with a
/// task id is recorded in `addedTaskIds`.
class CalendarAddSheet extends ConsumerStatefulWidget {
  const CalendarAddSheet({
    super.key,
    required this.draft,
    required this.onIcs,
    this.onAdded,
  });

  /// Null shows nothing (a task without an appointment).
  final CalendarEventDraft? draft;
  final Future<void> Function() onIcs;

  /// SPEC-CHAT-003 REQ-014: after an event went in (the conversation's summary line); nothing else changes.
  final VoidCallback? onAdded;

  @override
  ConsumerState<CalendarAddSheet> createState() => _CalendarAddSheetState();
}

typedef _Target = ({ConnectedCalendar calendar, WritableCalendar target});

class _CalendarAddSheetState extends ConsumerState<CalendarAddSheet> {
  late final CalendarEventDraft? _draft = widget.draft;
  List<_Target>? _targets;
  String? _chosen;
  List<CalendarEventView> _overlaps = const [];
  bool _noneChosen = false;
  bool _listFailed = false;
  bool _busy = false;
  String? _done;
  String? _failed;

  String _key(_Target t) => '${t.calendar.source}:${t.target.id}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final draft = _draft;
    if (draft == null) return;
    final calendars = await ref.read(connectedCalendarsProvider.future);
    final targets = <_Target>[];
    final events = <CalendarEventView>[];
    final range = TimeRange(start: draft.start, end: draft.end);
    for (final c in calendars) {
      try {
        for (final w in await c.port.calendars()) {
          targets.add((calendar: c, target: w));
        }
      } catch (_) {}
      try {
        // Whole Seoul days around the event, so all-day events on that date are seen too.
        // Sync audit 1 M1: only the calendars chosen to read.
        events.addAll(
          await c.read(
            range.start.subtract(const Duration(days: 1)),
            range.end.add(const Duration(days: 1)),
          ),
        );
      } catch (_) {}
    }
    if (!mounted) return;
    final stored = ref.read(connectionPrefsProvider).calendarTarget;
    setState(() {
      _targets = targets;
      _chosen = targets.any((t) => _key(t) == stored)
          ? stored
          : targets.isEmpty
          ? null
          : _key(
              targets.firstWhere(
                (t) => t.target.isDefault,
                orElse: () => targets.first,
              ),
            );
      _overlaps = overlapping(events, range);
      _noneChosen = calendars.any((c) => c.readsNothing && !c.listFailed);
      _listFailed = calendars.any((c) => c.readsNothing && c.listFailed);
    });
  }

  _Target? get _target =>
      _targets?.where((t) => _key(t) == _chosen).firstOrNull;

  Future<void> _add() async {
    final draft = _draft;
    final target = _target;
    if (draft == null || target == null) return;
    setState(() {
      _busy = true;
      _failed = null;
    });
    final prefs = ref.read(connectionPrefsProvider);
    try {
      await target.calendar.port.insert(draft, calendarId: target.target.id);
      if (draft.taskId case final taskId?) await prefs.addTaskId(taskId);
      await prefs.markUsed(target.calendar.id, ref.read(clockProvider)());
      if (mounted) setState(() => _done = '${target.target.name}에 넣었어요');
      widget.onAdded?.call();
    } on CalendarFailure catch (failure) {
      final google = target.calendar.id == ConnectionId.googleCalendar;
      final outlook = target.calendar.id == ConnectionId.outlookCalendar;
      if (mounted) {
        setState(
          () => _failed = switch (failure.kind) {
            CalendarFailureKind.permission =>
              google
                  ? googleReauthLine
                  : outlook
                  ? outlookReauthLine
                  : devicePermissionLine,
            CalendarFailureKind.network =>
              google
                  ? googleOfflineLine
                  : outlook
                  ? outlookOfflineLine
                  : addFailedLine,
            CalendarFailureKind.server => addFailedLine,
          },
        );
      }
    } catch (_) {
      if (mounted) setState(() => _failed = addFailedLine);
    } finally {
      if (mounted) setState(() => _busy = false);
      ref.invalidate(connectionsProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final draft = _draft;
    if (draft == null) return const SizedBox.shrink();
    final prefs = ref.watch(connectionPrefsProvider);
    final again =
        draft.taskId != null && prefs.addedTaskIds.contains(draft.taskId);
    final targets = _targets;
    return SafeArea(
      child: SingleChildScrollView(
        child: Padding(
          key: const Key('calendar-add-sheet'),
          padding: const EdgeInsets.all(AppSpace.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('캘린더에 추가', style: theme.textTheme.labelLarge),
              const SizedBox(height: AppSpace.xs),
              Text(draft.title, style: theme.textTheme.titleMedium),
              Text(calendarDraftTimeLabel(draft)),
              if (draft.place case final place?)
                Text(place, key: const Key('calendar-add-place')),
              const SizedBox(height: AppSpace.md),
              if (targets == null)
                const LinearProgressIndicator()
              else if (targets.isNotEmpty) ...[
                Text('넣을 곳', style: theme.textTheme.labelLarge),
                RadioGroup<String>(
                  groupValue: _chosen,
                  onChanged: (value) => setState(() => _chosen = value),
                  child: Column(
                    children: [
                      for (final t in targets)
                        RadioListTile<String>(
                          key: Key('calendar-add-target-${_key(t)}'),
                          value: _key(t),
                          title: Text(t.target.name),
                        ),
                    ],
                  ),
                ),
              ],
              if (_listFailed)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpace.xs),
                  child: Text(
                    calendarListFailedOverlapLine,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              if (_noneChosen)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpace.xs),
                  child: Text(
                    noCalendarChosenLine,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              for (final e in _overlaps)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpace.xs),
                  child: Row(
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        size: 18,
                        color: theme.colorScheme.error,
                      ),
                      const SizedBox(width: AppSpace.xs),
                      Expanded(
                        child: Text("그 시간에 '${e.title.trim()}' 일정이 있어요"),
                      ),
                    ],
                  ),
                ),
              Text(
                draft.taskId == null ? draft.note : calendarDraftNote,
                key: const Key('calendar-add-note'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpace.md),
              if (_done case final done?) ...[
                Text(done, style: theme.textTheme.bodyLarge),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('닫기'),
                ),
              ] else ...[
                if (_failed case final failed?) ...[
                  Text(
                    failed,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                  OutlinedButton(
                    key: const Key('calendar-add-ics'),
                    onPressed: widget.onIcs,
                    child: const Text('.ics 파일로 받기'),
                  ),
                ],
                if (again)
                  Text(alreadyAddedLine, style: theme.textTheme.bodyMedium),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('취소'),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    FilledButton(
                      key: Key(again ? 'calendar-add-again' : 'calendar-add'),
                      onPressed: _busy || _target == null ? null : _add,
                      child: Text(again ? '그래도 넣기' : '추가'),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
