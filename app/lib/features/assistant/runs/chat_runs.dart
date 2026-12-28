import 'dart:async';
import 'dart:convert' show utf8;

import 'package:flutter/services.dart' show Uint8List;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shell/phone_check.dart' show PhoneCheckButton;
import '../../../shell/routine_feed.dart' show urlOpenerProvider;
import '../../../shell/run_feed.dart';
import '../contacts/contacts_port.dart';
import '../conversation.dart';

// SPEC-AGENT-001 design.md §7 (REQ-018, REQ-022, REQ-023): the run card of the conversation (one per run: plan,
// progress, step confirm, hand-off and result in the same card, owner review 1), the cancel confirmation and the
// record sheet. Every decision goes through RunsRepository with confirmId and via; the card decides nothing.

/// What a spoken approval needs to answer the focused run card's step confirm.
@immutable
class RunConfirmFocus {
  const RunConfirmFocus({
    required this.runId,
    required this.stepId,
    required this.confirmId,
    required this.risk,
    required this.numberReady,
    required this.pendingCount,
    this.contactNumber,
    this.numberChoice,
  });

  final String runId;
  final String stepId;
  final String confirmId;
  final RiskLevel risk;

  /// A contact or place call has its one number (picked, or the only one).
  final bool numberReady;

  /// Runs with a confirm card waiting (the voice gate's queue length).
  final int pendingCount;
  final String? contactNumber;
  final int? numberChoice;
}

/// Shared by the screen (spoken sentences) and the focused run card (what it shows now). Not reactive on purpose: the
/// card writes it while drawing, the screen reads it when a sentence arrives.
class RunConfirmLink {
  RunConfirmFocus? current;
  bool busy = false;

  /// Confirms drawn for at least two seconds (the voice gate's "settled", like a call approval card).
  final settled = <String>{};
  final _timers = <String, Timer>{};

  /// Starts the two seconds of [confirmId] the first time it is drawn.
  void shown(String confirmId) => _timers.putIfAbsent(
    confirmId,
    () => Timer(const Duration(seconds: 2), () => settled.add(confirmId)),
  );

  void dispose() {
    for (final t in _timers.values) {
      t.cancel();
    }
  }
}

/// The run a spoken approval answers (the focused card): a confirm or hand-off first, then a plan; the newest of the
/// conversation's runs.
AgentRun? runForSlot(
  List<StoredChatEntry> entries,
  Map<String, AgentRun> runs,
) {
  final mine = [
    for (final e in entries)
      if (e is ChatRun)
        if (runs[e.runId] case final run? when runSlotOf(run) != RunSlot.none)
          run,
  ];
  if (mine.isEmpty) return null;
  return mine.lastWhere(
    (r) => runSlotOf(r) != RunSlot.plan,
    orElse: () => mine.last,
  );
}

/// A stored run line as a run, for the card when the server's copy is not here (another device, a restart).
AgentRun runFromStored(ChatRun entry) => AgentRun(
  id: entry.runId,
  version: 0,
  planVersion: 0,
  status: entry.status,
  request: entry.request,
  steps: [
    for (final (i, s) in entry.steps.indexed)
      RunStep(
        id: 'stored-$i',
        index: i,
        tool: '',
        purpose: s.purpose,
        risk: s.risk,
        status: s.status,
      ),
  ],
  records: [
    for (final r in entry.records)
      RunRecord(at: r.at, actor: r.actor, text: r.text),
  ],
  resultSummary: entry.resultSummary,
  // SPEC-WEB-001 REQ-020: the stored table and the source hosts (no paths, no evidence).
  comparison: entry.comparison,
  sources: [for (final h in entry.sourceHosts) RunSource(where: h)],
  doneSteps: [
    for (final (i, s) in entry.steps.indexed)
      if (s.status == RunStepStatus.done) 'stored-$i',
  ],
  createdAt: entry.createdAt,
);

const runRefusedText = '이 일은 콜비가 대신하지 않아요';

// @MX:NOTE: [AUTO] SPEC-MEM-001 design.md §5.1-3: the body is built once here; without a stand-alone [request] and
// without saved facts it is `{text, language}` as before (REQ-019). Lookups never use the request.
// @MX:SPEC: SPEC-MEM-001 REQ-002
/// The run body for [text]: with [request], the run is made from it and [text] goes along as `said` with [context];
/// [memory] (design.md §3.4) holds only the saved facts the intake used.
RunCreateBody runBodyFor(
  String text, {
  String? request,
  Map<String, Object?>? context,
  List<MemoryItem> memory = const [],
}) {
  final facts = memory.isEmpty ? null : memoryForRun(memory);
  return request == null
      ? RunCreateBody(text: text, memory: facts, language: CallLanguage.ko)
      : RunCreateBody(
          text: request,
          said: text,
          context: context == null || context.isEmpty ? null : context,
          memory: facts,
          language: CallLanguage.ko,
        );
}

/// REQ-021: the sentence the server read as `task` goes to `POST /v1/runs`; its card joins the conversation.
Future<void> startRun(
  WidgetRef ref,
  ConversationController chat,
  String text, {
  String? request,
  Map<String, Object?>? context,
  List<MemoryItem> memory = const [],
}) async {
  final body = runBodyFor(
    text,
    request: request,
    context: context,
    memory: memory,
  );
  chat.working();
  try {
    final run = await ref.read(runsRepositoryProvider).createBody(body);
    chat.doneWorking();
    ref.read(runsControllerProvider.notifier).upsert(run);
    // SPEC-MEM-001 REQ-010: the card shows a "기억" line for each fact the run took.
    chat.recordRun(run, memoryLines: [for (final m in memory) m.text]);
    if (run.status == RunStatus.refused) chat.say(runRefusedText);
  } on ApiException catch (e) {
    chat.doneWorking();
    chat.say(e.userMessage);
  }
}

/// The body every step decision sends (REQ-023): confirmId and via always; the contact number or the place pick
/// with an approval.
Future<void> sendRunDecision(
  WidgetRef ref,
  RunConfirmFocus focus,
  RunDecision decision, {
  required ApprovalVia via,
  ContactLookupKind? handoff,
  required void Function(String text) say,
}) async {
  try {
    final run = await ref
        .read(runsRepositoryProvider)
        .confirmStep(
          focus.runId,
          focus.stepId,
          confirmId: focus.confirmId,
          decision: decision,
          via: via,
          contactNumber: decision == RunDecision.approve
              ? focus.contactNumber
              : null,
          numberChoice: decision == RunDecision.approve
              ? focus.numberChoice
              : null,
          reason: handoff?.reason,
        );
    ref.read(runsControllerProvider.notifier).upsert(run);
  } on ApiException catch (e) {
    say(e.userMessage);
  }
}

// @MX:NOTE: [AUTO] REQ-023 / AC-023b,c: a spoken "승인" for the focused card's step confirm — R3 never, R2 through the call
// gate's rules, a contact call only with its number picked. Nothing is sent when the gate says no.
// @MX:SPEC: SPEC-AGENT-001 REQ-023
/// The spoken approval of the focused step confirm; false when the gate refused (its sentence was said).
Future<bool> spokenRunApprove(
  WidgetRef ref,
  RunConfirmLink link,
  RunConfirmFocus focus, {
  required void Function(String text) say,
}) async {
  final gate = runConfirmGate(
    risk: focus.risk,
    queueLength: focus.pendingCount,
    settled: link.settled.contains(focus.confirmId),
    sameAsSeen: link.current?.confirmId == focus.confirmId,
    busy: link.busy,
    numberReady: focus.numberReady,
  );
  if (gate != RunConfirmGate.allowed) {
    say(gate.text!);
    return false;
  }
  link.busy = true;
  try {
    await sendRunDecision(
      ref,
      focus,
      RunDecision.approve,
      via: ApprovalVia.spoken,
      say: say,
    );
  } finally {
    link.busy = false;
  }
  return true;
}

/// N-7: the cancel confirmation; with a call of this run connecting or connected it says the call ends at once.
Future<void> confirmRunCancel(
  BuildContext context,
  WidgetRef ref,
  AgentRun run, {
  required void Function(String text) say,
}) async {
  final live = runHasLiveCall(run, ref.read(runTaskStatusProvider));
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      key: const Key('run-cancel-dialog'),
      title: const Text('할 일 멈추기'),
      content: Text(runCancelText(live)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('돌아가기'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('멈추기'),
        ),
      ],
    ),
  );
  if (ok != true) return;
  try {
    final canceled = await ref.read(runsRepositoryProvider).cancel(run.id);
    ref.read(runsControllerProvider.notifier).upsert(canceled);
  } on ApiException catch (e) {
    say(e.userMessage);
  }
}

/// design.md §7 [기록 보기]: a bottom sheet over the whole app; evidence is fetched only when asked (OD-4).
/// Screen check: a long record must not cover the whole screen — the sheet stops at 90% height (the strip
/// above it closes it) and carries its own [닫기].
Future<void> showRunRecords(BuildContext context, AgentRun run) =>
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.9,
      ),
      builder: (_) => _RecordsSheet(run: run),
    );

class _RecordsSheet extends ConsumerStatefulWidget {
  const _RecordsSheet({required this.run});
  final AgentRun run;

  @override
  ConsumerState<_RecordsSheet> createState() => _RecordsSheetState();
}

class _RecordsSheetState extends ConsumerState<_RecordsSheet> {
  final _missing = <String>{};
  AgentRun? _fresh;

  @override
  void initState() {
    super.initState();
    // A stored line only (restart, another device): ask the server for the full record once.
    if (widget.run.version == 0) unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final run = await ref.read(runsRepositoryProvider).get(widget.run.id);
      if (mounted) setState(() => _fresh = run);
    } on ApiException {
      // Gone from the server (kept 30 days): the stored lines stay.
    }
  }

  Future<void> _evidence(String id) async {
    final Uint8List bytes;
    try {
      bytes = await ref
          .read(runsRepositoryProvider)
          .evidence(widget.run.id, id);
    } on ApiException catch (e) {
      if (e.statusCode == 404 && mounted) setState(() => _missing.add(id));
      return;
    }
    if (!mounted) return;
    // SPEC-WEB-001 AC-019c: a page's text is shown as text (address and time on top), a picture as a picture.
    final picture = runEvidenceIsPicture(bytes);
    await showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        child: picture
            ? Semantics(
                label: '증거 화면',
                image: true,
                child: Image.memory(
                  bytes,
                  key: const Key('run-evidence-image'),
                ),
              )
            : SingleChildScrollView(
                child: RunTextEvidenceView(
                  evidence: parseRunTextEvidence(
                    utf8.decode(bytes, allowMalformed: true),
                  ),
                ),
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: SingleChildScrollView(
            child: RunRecordSheet(
              records: (_fresh ?? widget.run).records,
              missingEvidence: _missing,
              textEvidence: {
                for (final step in (_fresh ?? widget.run).steps)
                  for (final e in step.evidence)
                    if (e.isText) e.id,
              },
              onEvidence: _evidence,
            ),
          ),
        ),
        // Always visible under the list, however long the record is.
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: OutlinedButton(
            key: const Key('run-records-close'),
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('닫기'),
          ),
        ),
      ],
    ),
  );
}

String _handoffText(String? reason) => switch (reason) {
  'identity_verification' => '본인 인증·인증서 단계는 직접 해 주세요.',
  'found_number' => '페이지에서 찾은 번호로는 콜비가 걸지 않아요. 번호를 확인해 직접 걸어 주세요.',
  'contact_not_found' ||
  'contact_permission_denied' => '연락처에서 번호를 찾지 못했어요. 직접 걸어 주세요.',
  _ => '이 단계는 직접 해 주세요.',
};

// @MX:NOTE: [AUTO] Owner review 1 (2026-12-06): one run is one card in the conversation. The plan with [시작],
// the progress, a step confirm or a hand-off with their buttons and the result all change inside this card; the
// "지금 할 일" slot holds no second copy. Only the focused card (the newest run that asks something) answers a
// spoken approval through [RunConfirmLink].
// @MX:SPEC: SPEC-AGENT-001 REQ-022
/// The conversation card of a [ChatRun]: the live run when the app has it, the stored line otherwise.
class ChatRunEntryCard extends ConsumerStatefulWidget {
  const ChatRunEntryCard({
    super.key,
    required this.entry,
    required this.say,
    this.link,
    this.focused = false,
    this.pendingCount = 0,
  });

  final ChatRun entry;
  final void Function(String text) say;

  /// The screen's spoken-approval link; only the [focused] card writes it.
  final RunConfirmLink? link;

  /// This run is the one a spoken approval answers ([runForSlot]).
  final bool focused;

  /// Runs with a confirm waiting (the voice gate's queue length).
  final int pendingCount;

  @override
  ConsumerState<ChatRunEntryCard> createState() => _ChatRunEntryCardState();
}

class _ChatRunEntryCardState extends ConsumerState<ChatRunEntryCard> {
  final _lookups = <String, ContactLookup>{};
  final _started = <String>{};
  ({String confirmId, int index})? _pick;
  ({String runId, int planVersion})? _changedPlan;
  bool _busy = false;

  @override
  void dispose() {
    final link = widget.link;
    if (link != null && link.current?.runId == widget.entry.runId) {
      link.current = null;
    }
    super.dispose();
  }

  void _setFocus(RunConfirmFocus? focus) {
    final link = widget.link;
    if (link == null) return;
    if (!widget.focused || focus == null) {
      // A card that no longer asks, or lost the focus, never leaves its old confirm behind for a spoken approval.
      if (link.current?.runId == widget.entry.runId) link.current = null;
      return;
    }
    link.current = focus;
    link.shown(focus.confirmId);
  }

  Future<void> _lookupContact(StepConfirm confirm) async {
    _started.add(confirm.id);
    final port = ref.read(contactsPortProvider);
    ContactLookup result;
    try {
      final permitted = await port.permission() == ContactsPermission.granted;
      result = permitted
          ? contactLookupFor(
              matchContacts([
                confirm.call?.contactQuery ?? '',
              ], await port.readAll()),
              permitted: true,
            )
          : contactLookupFor(const [], permitted: false);
    } catch (_) {
      result = contactLookupFor(const [], permitted: false);
    }
    if (mounted) setState(() => _lookups[confirm.id] = result);
  }

  Future<void> _guard(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    widget.link?.busy = true;
    try {
      await action();
    } finally {
      widget.link?.busy = false;
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _start(AgentRun run) => _guard(() async {
    final runs = ref.read(runsControllerProvider.notifier);
    try {
      runs.upsert(
        await ref
            .read(runsRepositoryProvider)
            .approvePlan(run.id, version: run.planVersion),
      );
      _changedPlan = null;
    } on RunPlanChanged catch (e) {
      // AC-023d: the new plan is drawn; nothing is approved until [시작] again.
      runs.upsert(e.run);
      _changedPlan = (runId: e.run.id, planVersion: e.run.planVersion);
    } on ApiException catch (e) {
      widget.say(e.userMessage);
    }
  });

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final live = ref.watch(
      runsControllerProvider.select((runs) => runs[entry.runId]),
    );
    final run = live ?? runFromStored(entry);
    final say = widget.say;
    void cancel() => confirmRunCancel(context, ref, run, say: say);
    RunConfirmCard? confirm;
    HandoffCard? handoff;
    if (live != null) {
      switch (runSlotOf(live)) {
        case RunSlot.confirm:
          final (:step, confirm: stepConfirm) = live.pendingConfirm!;
          confirm = _confirm(live, step, stepConfirm);
        case RunSlot.handoff:
          handoff = HandoffCard(
            message: _handoffText(live.handoffStep?.handoffReason),
            busy: _busy,
            onDone: () => _guard(() async {
              try {
                ref
                    .read(runsControllerProvider.notifier)
                    .upsert(
                      await ref
                          .read(runsRepositoryProvider)
                          .handoffDone(live.id),
                    );
              } on ApiException catch (e) {
                say(e.userMessage);
              }
            }),
            onCancel: cancel,
          );
        case RunSlot.plan || RunSlot.none:
          break;
      }
    }
    if (confirm == null) _setFocus(null);
    final card = RunCard(
      key: Key('chat-run-${entry.runId}'),
      run: run,
      busy: _busy,
      planChanged:
          _changedPlan == (runId: run.id, planVersion: run.planVersion),
      onStart: live == null ? null : () => _start(live),
      onCancel: live == null || run.status.isTerminal ? null : cancel,
      onRecords: run.status.isTerminal
          ? () => showRunRecords(context, run)
          : null,
      confirm: confirm,
      handoff: handoff,
      onOpenLink: _openLink,
      memoryLines: entry.memoryLines,
    );
    // SPEC-AUTH-001 design.md §9.5 (PR④ review S5): a run stopped for an unconfirmed number offers the check.
    if (run.failureCode != 'phone_verification_required') return card;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [card, const PhoneCheckButton()],
    );
  }

  /// SPEC-WEB-001 REQ-020: a source link opens only as https, through the one url_opener (AC-020a, AC-020c).
  void _openLink(String url) {
    final link = runOpenableLink(url);
    if (link == null) return;
    unawaited(ref.read(urlOpenerProvider).open(link));
  }

  RunConfirmCard _confirm(AgentRun run, RunStep step, StepConfirm confirm) {
    final call = confirm.call;
    final picked = _pick?.confirmId == confirm.id ? _pick!.index : null;
    RunPhoneView? phone;
    var ready = true;
    var lookingUp = false;
    String? contactNumber;
    int? numberChoice;
    ContactLookup? lookup;
    if (call != null) {
      switch (call.source) {
        case RunPhoneSource.request:
          phone = RunPhoneView(
            sourceLabel: call.sourceLabel,
            number: call.number,
          );
        case RunPhoneSource.place:
          final choices = call.candidates;
          if (choices.length > 1) {
            phone = RunPhoneView(
              sourceLabel: call.sourceLabel,
              choices: choices,
            );
            ready = picked != null;
            numberChoice = picked;
          } else {
            phone = RunPhoneView(
              sourceLabel: call.sourceLabel,
              number: call.number ?? choices.firstOrNull?.number,
            );
          }
        case RunPhoneSource.contact:
          lookup = _lookups[confirm.id];
          if (lookup == null && !_started.contains(confirm.id)) {
            unawaited(_lookupContact(confirm));
          }
          switch (lookup?.kind) {
            case null:
              lookingUp = true;
              ready = false;
              phone = RunPhoneView(sourceLabel: '연락처에서 찾는 중…');
            case ContactLookupKind.found:
              final c = lookup!.candidates.single;
              contactNumber = c.phone;
              phone = RunPhoneView(
                sourceLabel: "연락처에서 '${c.displayName}'",
                number: c.phone,
              );
            case ContactLookupKind.choose:
              final cs = lookup!.candidates;
              phone = RunPhoneView(
                sourceLabel: call.sourceLabel,
                choices: [
                  for (final c in cs)
                    PhoneChoice(label: c.displayName, number: c.phone),
                ],
              );
              ready = picked != null;
              if (picked != null) contactNumber = cs[picked].phone;
            case ContactLookupKind.notFound ||
                ContactLookupKind.permissionDenied:
              ready = false;
              phone = RunPhoneView(
                sourceLabel: call.sourceLabel,
                notFound: true,
              );
          }
      }
    }
    final focus = RunConfirmFocus(
      runId: run.id,
      stepId: step.id,
      confirmId: confirm.id,
      risk: confirm.risk.index >= step.risk.index ? confirm.risk : step.risk,
      numberReady: ready,
      pendingCount: widget.pendingCount,
      contactNumber: contactNumber,
      numberChoice: numberChoice,
    );
    _setFocus(focus);
    void decide(RunDecision decision, {ContactLookupKind? handoff}) => _guard(
      () => sendRunDecision(
        ref,
        focus,
        decision,
        via: ApprovalVia.button,
        handoff: handoff,
        say: widget.say,
      ),
    );
    return RunConfirmCard(
      key: Key('chat-run-confirm-${confirm.id}'),
      step: step,
      confirm: confirm,
      phone: phone,
      selected: picked,
      onSelect: (i) =>
          setState(() => _pick = (confirmId: confirm.id, index: i)),
      busy: _busy || lookingUp,
      onApprove: () => decide(RunDecision.approve),
      onReject: () => decide(RunDecision.reject),
      onHandoff: lookup == null
          ? null
          : () => decide(RunDecision.handoff, handoff: lookup!.kind),
    );
  }
}
