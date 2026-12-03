import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

/// SPEC-SCHED-001 REQ-016, design.md §6.4: pick a call time. Quick chips from [base], a date and a time picker,
/// all in Seoul time whatever the device zone; the button is off outside 1 minute .. 30 days.
/// Returns the picked instant (UTC), or null when dismissed.
Future<DateTime?> showScheduleTimeSheet(
  BuildContext context, {
  required DateTime now,
  DateTime? initial,
  String applyLabel = '바꾸기',
}) => showModalBottomSheet<DateTime>(
  useRootNavigator: true,
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (context) =>
      ScheduleTimeSheet(now: now, initial: initial, applyLabel: applyLabel),
);

class ScheduleTimeSheet extends StatefulWidget {
  const ScheduleTimeSheet({
    super.key,
    required this.now,
    this.initial,
    this.applyLabel = '바꾸기',
  });

  final DateTime now;
  final DateTime? initial;
  final String applyLabel;

  @override
  State<ScheduleTimeSheet> createState() => _ScheduleTimeSheetState();
}

class _ScheduleTimeSheetState extends State<ScheduleTimeSheet> {
  late DateTime? _at = widget.initial?.toUtc();

  /// The chips move from the current pick, or from now when there is none.
  DateTime get _base => _at ?? widget.now.toUtc();

  DateTime _seoulWall(DateTime t) => t.toUtc().add(seoulOffset);

  void _set(DateTime at) => setState(() => _at = at.toUtc());

  Future<void> _pickDate() async {
    final wall = _seoulWall(_base);
    final today = _seoulWall(widget.now);
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(wall.year, wall.month, wall.day),
      firstDate: DateTime(today.year, today.month, today.day),
      lastDate: DateTime(
        today.year,
        today.month,
        today.day,
      ).add(scheduleHorizon),
    );
    if (picked == null || !mounted) return;
    _set(
      seoulToUtc(picked.year, picked.month, picked.day, wall.hour, wall.minute),
    );
  }

  Future<void> _pickTime() async {
    final wall = _seoulWall(_base);
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: wall.hour, minute: wall.minute),
    );
    if (picked == null || !mounted) return;
    _set(
      seoulToUtc(wall.year, wall.month, wall.day, picked.hour, picked.minute),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final at = _at;
    final range = at == null ? null : scheduleRangeOf(at, now: widget.now);
    final quiet = at == null ? null : quietHourOf(at);
    final wall = _seoulWall(_base);
    final tomorrowSame = _base.add(const Duration(days: 1));
    Widget chip(String key, String label, DateTime value) => ActionChip(
      key: Key(key),
      label: Text(label),
      onPressed: scheduleRangeOf(value, now: widget.now) == ScheduleRange.ok
          ? () => _set(value)
          : null,
    );
    return SafeArea(
      child: Padding(
        key: const Key('schedule-sheet'),
        padding: EdgeInsets.fromLTRB(
          AppSpace.lg,
          0,
          AppSpace.lg,
          AppSpace.lg + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('언제 걸까요?', style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpace.md),
            Wrap(
              spacing: AppSpace.sm,
              runSpacing: AppSpace.sm,
              children: [
                chip(
                  'schedule-chip-10m',
                  '+10분',
                  _base.add(const Duration(minutes: 10)),
                ),
                chip(
                  'schedule-chip-1h',
                  '+1시간',
                  _base.add(const Duration(hours: 1)),
                ),
                chip('schedule-chip-tomorrow', '내일 같은 시각', tomorrowSame),
              ],
            ),
            const SizedBox(height: AppSpace.md),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: const Key('schedule-pick-date'),
                    onPressed: _pickDate,
                    child: Text(
                      '${wall.month}월 ${wall.day}일(${koreanWeekdayNames[wall.weekday - 1]})',
                    ),
                  ),
                ),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: OutlinedButton(
                    key: const Key('schedule-pick-time'),
                    onPressed: _pickTime,
                    child: Text(clockLabel(wall.hour, wall.minute)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.md),
            Text(
              key: const Key('schedule-sheet-label'),
              at == null
                  ? '시각을 골라 주세요'
                  : scheduledLongLabel(at, now: widget.now),
              style: theme.textTheme.titleSmall,
            ),
            if (quiet != null)
              Text(
                quiet.line,
                key: const Key('schedule-sheet-quiet'),
                style: theme.textTheme.bodySmall,
              ),
            if (range?.line case final line?)
              Text(
                line,
                key: const Key('schedule-sheet-range'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            const SizedBox(height: AppSpace.md),
            FilledButton(
              key: const Key('schedule-sheet-apply'),
              onPressed: range == ScheduleRange.ok
                  ? () => Navigator.of(context).pop(at)
                  : null,
              child: Text(widget.applyLabel),
            ),
          ],
        ),
      ),
    );
  }
}
