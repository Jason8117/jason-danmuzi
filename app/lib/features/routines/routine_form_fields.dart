import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'notification_consent_sheet.dart';
import 'routines_controller.dart';

/// Picks a time; the OS time picker by default. Tests override it because the dial cannot be driven reliably.
typedef RoutineTimePicker = Future<TimeOfDay?> Function(
  BuildContext context,
  TimeOfDay initial,
);

final routineTimePickerProvider = Provider<RoutineTimePicker>(
  (ref) =>
      (context, initial) =>
          showTimePicker(context: context, initialTime: initial),
);

const _limitText = '반복 알림은 10개까지 만들 수 있어요';
const _failedText = '저장하지 못했어요. 잠시 뒤 다시 시도해 주세요';
const _noticeFirst = '알림을 드리고, 처리는 직접 해 주세요.';
const _noticeOpens = '누르면 정한 곳을 바로 열어요.';
const _noticeScreen = '누르면 콜비의 반복 화면이 열려요.';
const _weekdayNames = ['월', '화', '수', '목', '금', '토', '일'];

/// SCR-H06 / CMP-25: title, repeat, time, where to open, the L0 notice and [저장]. SPEC-CHAT-003 OD-6 (A): one
/// widget for the sheet and the conversation's form card, so both keep the same fields, checks and wording.
class RoutineForm extends ConsumerStatefulWidget {
  const RoutineForm({
    super.key,
    this.title,
    this.schedule,
    this.openUrl,
    this.editing,
    required this.onSaved,
    this.onCancel,
    this.heading,
  });

  /// The prefill of a new routine (the assistant's draft, or a server [알림 만들기] suggestion).
  final String? title;

  /// Null: the form's defaults (daily, 09:00).
  final RoutineSchedule? schedule;
  final String? openUrl;
  final Routine? editing;

  /// After a successful save.
  final void Function(Routine saved) onSaved;

  /// Shows [취소] (the conversation's card); the sheet closes by its own drag and scrim.
  final VoidCallback? onCancel;

  /// The title line; the sheet's wording when null.
  final String? heading;

  @override
  ConsumerState<RoutineForm> createState() => _RoutineFormState();
}

class _RoutineFormState extends ConsumerState<RoutineForm> {
  late final TextEditingController _title;
  late final TextEditingController _url;
  late RoutineFreq _freq;
  late Set<int> _weekdays;
  late int _day;
  late TimeOfDay _time;
  bool _saving = false;
  String? _dayError;
  String? _urlError;
  String? _error;

  @override
  void initState() {
    super.initState();
    final editing = widget.editing;
    final schedule = editing?.schedule ?? widget.schedule;
    _title = TextEditingController(text: editing?.title ?? widget.title ?? '')
      ..addListener(_changed);
    _url = TextEditingController(text: editing?.openUrl ?? widget.openUrl ?? '')
      ..addListener(_changed);
    _freq = schedule?.freq ?? RoutineFreq.daily;
    _weekdays = {...?schedule?.weekdays};
    _day = schedule?.dayOfMonth ?? 1;
    // A blank sheet starts at 09:00 (design.md D9.2).
    _time = TimeOfDay(hour: schedule?.hour ?? 9, minute: schedule?.minute ?? 0);
  }

  void _changed() => setState(() => _urlError = null);

  void _chooseFreq(RoutineFreq freq) => setState(() {
    _freq = freq;
    _dayError = null;
  });

  void _toggleDay(int day) => setState(() {
    _weekdays.contains(day) ? _weekdays.remove(day) : _weekdays.add(day);
    _dayError = null;
  });

  @override
  void dispose() {
    _title.dispose();
    _url.dispose();
    super.dispose();
  }

  String get _timeText => clockLabel(_time.hour, _time.minute);

  Future<void> _pickTime() async {
    final picked = await ref.read(routineTimePickerProvider)(context, _time);
    if (picked != null && mounted) setState(() => _time = picked);
  }

  Future<void> _pickDay() async {
    final picked = await showModalBottomSheet<int>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Padding(
          key: const Key('routine-day-sheet'),
          padding: const EdgeInsets.fromLTRB(
            AppSpace.lg,
            0,
            AppSpace.lg,
            AppSpace.lg,
          ),
          child: Wrap(
            spacing: AppSpace.xs,
            runSpacing: AppSpace.xs,
            children: [
              for (var day = 1; day <= 31; day++)
                ChoiceChip(
                  label: Text('$day일'),
                  selected: day == _day,
                  onSelected: (_) => Navigator.of(sheet).pop(day),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked != null && mounted) setState(() => _day = picked);
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) return;
    if (_freq == RoutineFreq.weekly && _weekdays.isEmpty) {
      setState(() => _dayError = '요일을 하나 이상 골라 주세요');
      return;
    }
    final check = openUrlCheck(_url.text);
    if (check.verdict == OpenUrlVerdict.rejected) {
      setState(() => _urlError = '이 주소는 열 수 없어요');
      return;
    }
    final schedule = RoutineSchedule(
      freq: _freq,
      time:
          '${_time.hour.toString().padLeft(2, '0')}:${_time.minute.toString().padLeft(2, '0')}',
      weekdays: _weekdays.toList(),
      dayOfMonth: _freq == RoutineFreq.monthly ? _day : null,
    );
    setState(() {
      _saving = true;
      _error = null;
    });
    final controller = ref.read(routinesControllerProvider.notifier);
    try {
      final editing = widget.editing;
      final saved = editing == null
          ? await controller.create(
              RoutineDraft(
                title: title,
                schedule: schedule,
                openUrl: check.url,
              ),
            )
          : await controller.edit(
              editing.id,
              RoutinePatch(
                title: title,
                schedule: schedule,
                openUrl: check.url,
                clearOpenUrl: check.url == null,
              ),
            );
      if (mounted) widget.onSaved(saved);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(
        () => _error = error.statusCode == 409 || error.code == 'routine_limit'
            ? _limitText
            : _failedText,
      );
    } catch (_) {
      if (mounted) setState(() => _error = _failedText);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final hasUrl = _url.text.trim().isNotEmpty;
    return SingleChildScrollView(
      padding: widget.onCancel == null
          ? const EdgeInsets.fromLTRB(AppSpace.lg, 0, AppSpace.lg, AppSpace.xl)
          : EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              widget.heading ??
                  (widget.editing == null ? '반복 알림 만들기' : '반복 알림 바꾸기'),
              style: theme.textTheme.titleLarge,
            ),
          ),
          // Owner web review 2026-12-03: in the conversation the card says plainly that it repeats.
          if (widget.onCancel != null) ...[
            const SizedBox(height: AppSpace.xs),
            Text(
              '정한 날마다 되풀이해 알려 드려요. 한 번만 알릴 일정은 캘린더에 넣어 주세요.',
              key: const Key('chat-routine-repeat-note'),
              style: muted,
            ),
          ],
          const SizedBox(height: AppSpace.lg),
          TextField(
            key: const Key('routine-title'),
            controller: _title,
            maxLength: 40,
            decoration: const InputDecoration(labelText: '무엇을 알려 드릴까요'),
          ),
          const SizedBox(height: AppSpace.md),
          Text('반복', style: theme.textTheme.titleSmall),
          const SizedBox(height: AppSpace.sm),
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            children: [
              for (final (freq, label) in const [
                (RoutineFreq.daily, '매일'),
                (RoutineFreq.weekly, '매주'),
                (RoutineFreq.monthly, '매월'),
              ])
                // One node per chip carrying the selection and the single-choice group (REQ-024).
                Semantics(
                  key: Key('routine-freq-${freq.name}'),
                  container: true,
                  button: true,
                  inMutuallyExclusiveGroup: true,
                  selected: _freq == freq,
                  label: label,
                  excludeSemantics: true,
                  onTap: () => _chooseFreq(freq),
                  child: ChoiceChip(
                    label: Text(label),
                    selected: _freq == freq,
                    onSelected: (_) => _chooseFreq(freq),
                  ),
                ),
            ],
          ),
          if (_freq == RoutineFreq.weekly) ...[
            const SizedBox(height: AppSpace.md),
            Wrap(
              spacing: AppSpace.xs,
              runSpacing: AppSpace.xs,
              children: [
                for (var day = 1; day <= 7; day++)
                  Semantics(
                    key: Key('routine-day-$day'),
                    container: true,
                    button: true,
                    selected: _weekdays.contains(day),
                    label: '${_weekdayNames[day - 1]}요일',
                    excludeSemantics: true,
                    onTap: () => _toggleDay(day),
                    child: FilterChip(
                      label: Text(_weekdayNames[day - 1]),
                      selected: _weekdays.contains(day),
                      onSelected: (_) => _toggleDay(day),
                    ),
                  ),
              ],
            ),
            if (_dayError case final error?)
              Padding(
                padding: const EdgeInsets.only(top: AppSpace.xs),
                child: Text(
                  error,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
          ],
          if (_freq == RoutineFreq.monthly) ...[
            const SizedBox(height: AppSpace.md),
            Row(
              children: [
                Text('날짜', style: theme.textTheme.bodyLarge),
                const SizedBox(width: AppSpace.md),
                // SPEC-CHAT-003 AC-021: a picker on the root navigator, not a dropdown in the branch, so its
                // list is never drawn under the floating tab pill.
                OutlinedButton(
                  key: const Key('routine-day-of-month'),
                  onPressed: _pickDay,
                  child: Text('$_day일'),
                ),
              ],
            ),
            if (_day >= 29) Text('짧은 달은 마지막 날에 알려 드려요', style: muted),
          ],
          const SizedBox(height: AppSpace.sm),
          ListTile(
            key: const Key('routine-time'),
            contentPadding: EdgeInsets.zero,
            title: const Text('시각'),
            trailing: Text(_timeText, style: theme.textTheme.titleMedium),
            onTap: _pickTime,
          ),
          TextField(
            key: const Key('routine-open-url'),
            controller: _url,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: '여는 곳(선택)',
              hintText: '누르면 열 주소(https:// 또는 앱 주소)',
              errorText: _urlError,
            ),
          ),
          const SizedBox(height: AppSpace.md),
          Container(
            key: const Key('routine-notice'),
            padding: const EdgeInsets.all(AppSpace.md),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.notifications_outlined,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: Text(
                    '$_noticeFirst ${hasUrl ? _noticeOpens : _noticeScreen}',
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
          ),
          const NotificationStateLine(showOff: false),
          if (_error case final error?)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.md),
              child: Text(
                error,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
          const SizedBox(height: AppSpace.lg),
          if (widget.onCancel case final cancel?)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.sm),
              child: OutlinedButton(
                key: const Key('chat-routine-cancel'),
                onPressed: _saving ? null : cancel,
                child: const Text('취소'),
              ),
            ),
          FilledButton(
            key: const Key('routine-save'),
            onPressed: _saving || _title.text.trim().isEmpty ? null : _save,
            child: _saving
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('저장'),
          ),
        ],
      ),
    );
  }
}
