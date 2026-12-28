import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/clock.dart';
import '../../../../core/config/app_settings.dart';
import '../../../../shell/chat_cards.dart';
import '../../../../shell/phone_check.dart' show callbackNumberToSend;
import '../../../../shell/navigation.dart';
import '../../../../core/memory/memory_copy.dart' show placeSearchHeldLine;
import 'chat_call_start.dart';
import 'schedule_time_sheet.dart';

/// Server limit on `goal`, like the plan card (SPEC-INTAKE-001 REQ-021).
const _maxGoalLength = 1000;

enum _Field { target, phone, goal, info }

/// SPEC-CHAT-001 REQ-007, REQ-008, REQ-017: the plan card's rows as a chat card, edited where they are.
/// [이대로 시작] sends what the plan card's [이대로 시작] sends, through the one gate.
const _maskedNotice = '카드 번호처럼 보이는 숫자는 화면에서만 가렸어요. 전화로는 그대로 전해질 수 있어요';

class ChatConfirmCard extends ConsumerStatefulWidget {
  const ChatConfirmCard({
    super.key,
    required this.prompt,
    required this.sending,
    required this.phoneError,
    required this.callbacks,
  });

  final ConfirmPrompt prompt;
  final bool sending;
  final String? phoneError;
  final ChatCardCallbacks callbacks;

  @override
  ConsumerState<ChatConfirmCard> createState() => _ChatConfirmCardState();
}

class _ChatConfirmCardState extends ConsumerState<ChatConfirmCard>
    implements ChatCardHandle {
  PlanDraft get _draft => widget.prompt.draft;

  late final _target = TextEditingController(text: _draft.targetName ?? '');
  late final _phone = TextEditingController(
    text: _draft.phoneNumber == null ? '' : formatPhone(_draft.phoneNumber!),
  );
  // SPEC-CHAT-003 REQ-015: opened to edit the goal, the cursor waits at its end.
  late final _goal = TextEditingController(text: _draft.goal)
    ..selection = TextSelection.collapsed(offset: _draft.goal.length);
  final _newCondition = TextEditingController();

  /// SPEC-MEM-001 AC-015b (OD-8 (A)): what the call partner may hear from saved facts, editable before start.
  late final _info = TextEditingController(text: _draft.context ?? '');

  /// The "알려 줄 정보" row shows only when the draft used saved facts and carries something to say.
  bool get _showInfo =>
      _draft.memoryLines.isNotEmpty && (_draft.context ?? '').trim().isNotEmpty;
  late final List<String> _conditions = [..._draft.conditions];
  late final Set<_Field> _editing = {
    if (_draft.targetName == null) _Field.target,
    if (_draft.goal.isEmpty || widget.prompt.editGoal) _Field.goal,
  };
  bool _phoneEdited = false;
  bool _addingCondition = false;

  /// The error shown under the number; cleared when the number is edited.
  String? _phoneError;

  /// SPEC-SCHED-001 REQ-014: the time from the server's `callAt`, or the one the user picked. Never from text.
  late DateTime? _callAt = widget.prompt.callAt;

  bool get _scheduleMode => widget.prompt.scheduleMode;

  /// The last press was [예약하기] (the sending line then speaks of the schedule).
  bool _scheduling = false;

  DateTime get _now => ref.read(clockProvider)();

  bool _canSchedule(AppSettings settings) =>
      _canStart(settings) &&
      _callAt != null &&
      scheduleRangeOf(_callAt!, now: _now) == ScheduleRange.ok;

  Future<void> _pickTime() async {
    final picked = await showScheduleTimeSheet(
      context,
      now: _now,
      initial: _callAt,
      applyLabel: '이 시각으로',
    );
    if (picked != null && mounted) setState(() => _callAt = picked);
  }

  /// [예약하기]: the same gate, with `callAt` and without `autoStart` (REQ-015 (2)).
  void _schedule() {
    final callAt = _callAt;
    if (callAt == null) return;
    _scheduling = true;
    startCallFromChat(
      context,
      ref,
      request: (settings) => newCallRequestFor(
        _currentDraft(),
        requesterName: settings.requesterName,
        callbackNumber: callbackNumberToSend(ref, settings),
        targetKind: _targetKind,
        callAt: callAt,
      ),
      callbacks: widget.callbacks,
    );
  }

  bool get _askNumber => _draft.phoneNumber == null;

  /// Like the plan card: the draft's E.164 value until the user types; the server normalizes what was typed.
  String get _phoneValue =>
      _askNumber || _phoneEdited ? _phone.text.trim() : _draft.phoneNumber!;

  String get _fullGoal => goalWithConditions(_goal.text.trim(), _conditions);

  bool get _goalTooLong => _fullGoal.length > _maxGoalLength;

  /// The plan card's start rule (plan_card_screen.dart:55-60).
  bool _canStart(AppSettings settings) =>
      _target.text.trim().isNotEmpty &&
      _phoneValue.replaceAll(RegExp(r'\D'), '').length >= 8 &&
      _goal.text.trim().length >= 5 &&
      !_goalTooLong &&
      settings.hasProfile;

  @override
  void initState() {
    super.initState();
    _phoneError = widget.phoneError;
    if (_phoneError != null) _editing.add(_Field.phone);
    widget.callbacks.attach(this);
    widget.callbacks.claimFirstPresentation();
  }

  @override
  void didUpdateWidget(ChatConfirmCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.phoneError != oldWidget.phoneError &&
        widget.phoneError != null) {
      _phoneError = widget.phoneError;
      _editing.add(_Field.phone);
    }
  }

  @override
  void dispose() {
    widget.callbacks.detach(this);
    for (final c in [_target, _phone, _goal, _newCondition, _info]) {
      c.dispose();
    }
    super.dispose();
  }

  /// The card's current values as a draft (for [자세히 보기] and "걸어").
  /// Sync audit 1 M1: the prompt's kind (intake, the contact pick) or else the draft's own (a [다시 걸기] from a
  /// task), so a person call stays a person call on every chat path.
  TargetKind? get _targetKind => widget.prompt.targetKind ?? _draft.targetKind;

  PlanDraft _currentDraft() {
    final phone = _phoneValue;
    final untouched = !_askNumber && !_phoneEdited;
    return PlanDraft(
      goal: _goal.text.trim(),
      targetName: _target.text.trim(),
      phoneNumber: phone.isEmpty ? null : phone,
      conditions: List.unmodifiable(_conditions),
      // SPEC-MEM-001 AC-015b: what the user left in "알려 줄 정보" is all that may reach the call.
      context: _showInfo
          ? (_info.text.trim().isEmpty ? null : _info.text.trim())
          : _draft.context,
      language: _draft.language,
      phoneSource: untouched ? _draft.phoneSource : null,
      source: _draft.source,
      // SPEC-INTG-001 sync audit 1 S1: [자세히 보기] keeps who the callee is.
      targetKind: _targetKind,
      memoryLines: _draft.memoryLines,
    );
  }

  void _start() {
    _scheduling = false;
    setState(() => _phoneError = null);
    startCallFromChat(
      context,
      ref,
      // SPEC-SRV-001 REQ-006: one builder for every chat start, so conditions travel the same way.
      request: (settings) => newCallRequestFor(
        _currentDraft(),
        requesterName: settings.requesterName,
        callbackNumber: callbackNumberToSend(ref, settings),
        // SPEC-SCHED-001 REQ-015 (1): business/person instructions also for calls placed now.
        targetKind: _targetKind,
      ),
      callbacks: widget.callbacks,
    );
  }

  /// REQ-008 (OD-2): the chat card closes first, so the same draft is never started twice.
  void _detail() {
    final router = GoRouter.of(context);
    final draft = _currentDraft();
    widget.callbacks.resolve(summary: SummaryKind.toPlanCard);
    openAssistantPlan(router, draft);
  }

  void _addCondition(String value) {
    final condition = value.trim();
    setState(() {
      if (condition.isNotEmpty) _conditions.add(condition);
      _newCondition.clear();
      _addingCondition = false;
    });
  }

  // ChatCardHandle

  @override
  String? apply(ChatCommand command) {
    if (widget.sending) return null;
    switch (command) {
      case ChatCancel():
        widget.callbacks.cancelled();
      case ChatEdit():
        setState(() => _editing.addAll(_Field.values));
      // REQ-017: a new countdown with the values as edited here, never a call.
      case ChatStart():
        if (!_canStart(ref.read(settingsProvider))) {
          return '전화할 곳·번호·부탁할 일을 먼저 확인해 주세요';
        }
        final draft = _currentDraft();
        widget.callbacks.resolve(
          next: (id, at) => CountdownPrompt(
            id: id,
            createdAt: at,
            start: AutoDialStart(
              draft: draft,
              origin: AutoDialOrigin.intake,
              targetKind: _targetKind,
            ),
          ),
        );
      default:
        break;
    }
    return null;
  }

  @override
  void pause() {}

  @override
  void userActed() {}

  @override
  List<ChatCandidate>? get candidates => null;

  @override
  int get generation => 0;

  TextField _phoneField({String? helper}) => TextField(
    key: const Key('plan-phone-field'),
    controller: _phone,
    // SPEC-SRV-001 REQ-011: asked for a person's number, the field takes the focus.
    autofocus: widget.prompt.focusNumber && _askNumber,
    keyboardType: TextInputType.phone,
    inputFormatters: [
      FilteringTextInputFormatter.allow(RegExp(r'[0-9+\-() ]')),
    ],
    decoration: InputDecoration(
      labelText: '전화번호',
      hintText: '예: 02-123-4567',
      helperText: helper,
      helperMaxLines: 2,
      errorText: _phoneError,
      errorMaxLines: 2,
    ),
    onChanged: (_) => setState(() {
      _phoneEdited = true;
      _phoneError = null;
    }),
  );

  TextField _textField(
    Key key,
    TextEditingController controller, {
    int maxLines = 1,
  }) => TextField(
    key: key,
    controller: controller,
    minLines: 1,
    maxLines: maxLines,
    onChanged: (_) => setState(() {}),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = ref.watch(settingsProvider);
    final busy = widget.sending;
    final target = _target.text.trim();
    final masked =
        (!_editing.contains(_Field.goal) &&
            maskCardNumbersForDisplay(_goal.text) != _goal.text) ||
        _conditions.any((c) => maskCardNumbersForDisplay(c) != c);
    return KolbiChatCard(
      key: const Key('chat-confirm'),
      title: _scheduleMode ? '이렇게 예약할게요' : '이렇게 전화할게요',
      status: Text(
        busy
            // Review 2026-12-02: [예약하기] does not place a call.
            ? (_scheduleMode && _scheduling
                  ? '$target 예약을 보내고 있어요'
                  : '$target에 전화를 걸고 있어요')
            : '고칠 곳이 있으면 눌러서 바꿔 주세요',
        style: theme.textTheme.bodyMedium,
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_draft.fromAttachment) ...[
            Text(
              attachmentDraftLine,
              key: const Key('chat-confirm-attachment'),
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpace.sm),
          ],
          // SPEC-MEM-001 design.md §5.2 (m-1): the server's gate held the place search.
          if (_draft.placeSearchHeld) ...[
            Semantics(
              liveRegion: true,
              child: Text(
                placeSearchHeldLine,
                key: const Key('chat-confirm-place-held'),
                style: theme.textTheme.bodyMedium,
              ),
            ),
            const SizedBox(height: AppSpace.sm),
          ],
          // SPEC-MEM-001 REQ-010 (OD-8 (A)): one "기억" line per saved fact the request used.
          if (_draft.memoryLines.isNotEmpty) ...[
            KolbiMemoryLines(_draft.memoryLines),
            const SizedBox(height: AppSpace.sm),
          ],
          if (_askNumber) ...[
            _phoneField(
              helper: _draft.numberBlocked
                  ? '긴급·특수번호에는 걸 수 없어요. 다른 번호를 알려 주세요.'
                  // Review 2026-12-02: a schedule is not called at once.
                  : _scheduleMode
                  ? '번호만 알려 주시면 정한 시각에 걸게요.'
                  : '번호만 알려 주시면 바로 걸게요.',
            ),
            const SizedBox(height: AppSpace.sm),
          ],
          _Row(
            label: '전화할 곳',
            onTap: _editing.contains(_Field.target) || busy
                ? null
                : () => setState(() => _editing.add(_Field.target)),
            child: _editing.contains(_Field.target)
                ? _textField(const Key('plan-target-field'), _target)
                : Text(_target.text),
          ),
          if (!_askNumber)
            _Row(
              label: '전화번호',
              onTap: _editing.contains(_Field.phone) || busy
                  ? null
                  : () => setState(() => _editing.add(_Field.phone)),
              child: _editing.contains(_Field.phone)
                  ? _phoneField()
                  : Wrap(
                      spacing: AppSpace.sm,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(formatPhone(_draft.phoneNumber!)),
                        if (_draft.phoneSource case final source?)
                          Text(
                            source.label,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: theme.colorScheme.primary,
                            ),
                          ),
                      ],
                    ),
            ),
          _Row(
            label: '부탁할 일',
            onTap: _editing.contains(_Field.goal) || busy
                ? null
                : () => setState(() => _editing.add(_Field.goal)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_editing.contains(_Field.goal))
                  _textField(const Key('plan-goal-field'), _goal, maxLines: 4)
                else
                  // SPEC-CHAT-002 REQ-015 (OD-9 (A)): read display only; the field and the request keep it.
                  Text(maskCardNumbersForDisplay(_goal.text)),
                if (masked)
                  Text(
                    _maskedNotice,
                    key: const Key('chat-masked-notice'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                if (_goalTooLong)
                  Text(
                    '부탁할 일이 너무 길어요.',
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
              ],
            ),
          ),
          _Row(
            label: '조건',
            child: Wrap(
              spacing: AppSpace.sm,
              runSpacing: AppSpace.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final (i, condition) in _conditions.indexed)
                  InputChip(
                    label: Text(maskCardNumbersForDisplay(condition)),
                    deleteButtonTooltipMessage: '조건 삭제',
                    onDeleted: busy
                        ? null
                        : () => setState(() => _conditions.removeAt(i)),
                  ),
                if (_addingCondition)
                  SizedBox(
                    width: 200,
                    child: TextField(
                      key: const Key('plan-condition-field'),
                      controller: _newCondition,
                      autofocus: true,
                      decoration: const InputDecoration(
                        hintText: '예: 8시도 괜찮아요',
                      ),
                      onSubmitted: _addCondition,
                    ),
                  )
                else
                  ActionChip(
                    avatar: const Icon(Icons.add, size: 18),
                    label: const Text('조건 추가'),
                    onPressed: busy
                        ? null
                        : () => setState(() => _addingCondition = true),
                  ),
              ],
            ),
          ),
          if (_showInfo)
            _Row(
              label: '알려 줄 정보',
              onTap: _editing.contains(_Field.info) || busy
                  ? null
                  : () => setState(() => _editing.add(_Field.info)),
              child: _editing.contains(_Field.info)
                  ? _textField(
                      const Key('chat-confirm-info-field'),
                      _info,
                      maxLines: 4,
                    )
                  : Text(_info.text, key: const Key('chat-confirm-info')),
            ),
          if (_scheduleMode) ..._scheduleRows(theme, busy),
          if (_draft.source == IntakeSource.heuristic)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.sm),
              child: Text(
                'AI 없이 간단히 정리했어요. 내용을 확인해 주세요.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
      actions: [
        if (_scheduleMode) ...[
          FilledButton(
            key: const Key('chat-confirm-schedule'),
            onPressed: busy || !_canSchedule(settings) ? null : _schedule,
            child: const Text('예약하기'),
          ),
          OutlinedButton(
            key: const Key('chat-confirm-start'),
            onPressed: busy || !_canStart(settings) ? null : _start,
            child: const Text('지금 걸기'),
          ),
        ] else
          FilledButton(
            key: const Key('chat-confirm-start'),
            onPressed: busy || !_canStart(settings) ? null : _start,
            child: const Text('이대로 시작'),
          ),
        // The plan card has no call time, so a schedule stays in the chat card.
        if (!_scheduleMode)
          OutlinedButton(
            key: const Key('chat-confirm-detail'),
            onPressed: busy ? null : _detail,
            child: const Text('자세히 보기'),
          ),
        TextButton(
          key: const Key('chat-confirm-cancel'),
          onPressed: busy ? null : widget.callbacks.cancelled,
          child: const Text('취소'),
        ),
      ],
    );
  }
}

extension on _ChatConfirmCardState {
  /// The time row (long label), the quiet-hours line (REQ-018) and the range line (REQ-014).
  List<Widget> _scheduleRows(ThemeData theme, bool busy) {
    final at = _callAt;
    final range = at == null ? null : scheduleRangeOf(at, now: _now);
    final quiet = at == null ? null : quietHourOf(at);
    final small = theme.textTheme.bodySmall;
    return [
      _Row(
        label: '걸 시각',
        onTap: busy ? null : _pickTime,
        child: Text(
          key: const Key('plan-call-at'),
          at == null ? '시각을 골라 주세요' : scheduledLongLabel(at, now: _now),
        ),
      ),
      if (quiet != null)
        Text(quiet.line, key: const Key('chat-quiet-hours'), style: small),
      if (range?.line case final line?)
        Text(
          line,
          key: const Key('chat-call-at-range'),
          style: small?.copyWith(color: theme.colorScheme.error),
        ),
    ];
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.child, this.onTap});

  final String label;
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: kMinTapTarget),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
          child: Row(
            children: [
              SizedBox(
                width: 88,
                child: Text(
                  label,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              Expanded(child: child),
              if (onTap != null)
                IconButton(
                  tooltip: '$label 수정',
                  onPressed: onTap,
                  icon: Icon(
                    Icons.edit_outlined,
                    size: 18,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// SPEC-SRV-002 REQ-021: the line on a card that an attachment flow opened.
const attachmentDraftLine = '첨부 내용으로 만든 부탁이에요. 맞는지 확인해 주세요';
