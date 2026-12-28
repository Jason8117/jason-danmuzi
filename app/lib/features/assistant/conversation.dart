import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/chat/attachment_files.dart';
import '../../core/chat/conversation_store.dart';
import '../../core/chat/device_conversation_store.dart'
    show activeAccountProvider;
import '../../core/clock.dart';
import '../../core/config/app_settings.dart';
import '../../shell/chat_cards.dart';
import '../../shell/run_feed.dart' show runsControllerProvider;

/// What the conversation shows: the stored history, the working line, and the one pending card with its
/// sending state (design.md §3.2).
@immutable
class ConversationState {
  const ConversationState({
    this.entries = const [],
    this.working,
    this.pending,
    this.sending = false,
    this.phoneError,
    this.spokenEchoes = const {},
  });

  final List<StoredChatEntry> entries;
  final Working? working;
  final PendingEntry? pending;
  final bool sending;
  final String? phoneError;

  /// SPEC-CHAT-002 REQ-005: the read-back line under a spoken approval's summary (summary ID → line). Memory
  /// only: it holds the question, so it never reaches the store (REQ-014).
  final Map<String, String> spokenEchoes;

  /// REQ-002: nothing said and nothing waiting — the assistant shows its first screen.
  bool get isEmpty => entries.isEmpty && pending == null && working == null;

  ChatPendingView? get pendingView => pending == null
      ? null
      : ChatPendingView(
          entry: pending!,
          sending: sending,
          phoneError: phoneError,
        );
}

// @MX:ANCHOR: [AUTO] The conversation's only owner: history through the store, the pending card, and the
// sending mark every create request passes.
// @MX:REASON: REQ-010 — beginStart/finishStart live here, not in a card widget, so a result after the card is
// gone still lands and a card drawn again can never send a second request.
// @MX:SPEC: SPEC-CHAT-001 REQ-001, REQ-003, REQ-010
class ConversationController extends Notifier<ConversationState> {
  ConversationStore get _store => ref.read(conversationStoreProvider);

  /// SPEC-AUTH-001 third review N2, N3: whose conversation is open (the logged-in account, null for this
  /// device's profile). Work started for one is not written into another's.
  String? get _profile => ref.read(activeAccountProvider);

  int _sequence = 0;

  /// Pending entries a widget has already drawn once (design.md §3.2).
  final _presented = <String>{};

  /// SPEC-CHAT-002 REQ-004: approvals whose expiry already left its summary.
  final _expiredSummaries = <String>{};

  // @MX:NOTE: [AUTO] The change signal is listened to, never watched: a rebuild would drop the pending card
  // and the sending mark. Only "모두 지우기" (cleared) closes the pending card (SPEC-CHAT-004 MF-1).
  @override
  ConversationState build() {
    ref.listen(chatStoreChangeProvider, (_, change) => _storeChanged(change));
    // SPEC-AGENT-001 REQ-014: each stored run line follows its run (result and record lines), in place.
    ref.listen(runsControllerProvider, (_, runs) => _followRuns(runs));
    // REQ-002 / REQ-008: loading is purging first, then reading.
    final store = ref.read(conversationStoreProvider)
      ..purge(_now, ref.read(settingsProvider).chatRetention);
    return ConversationState(entries: store.entries);
  }

  /// SPEC-CHAT-004 REQ-001: the store changed elsewhere (or by [removeEntries]); the list is read again. A
  /// clear also closes the pending card; a request already sent is answered by [finishStart]'s late rule.
  void _storeChanged(ChatStoreChange change) {
    if (!change.cleared) {
      _emit();
      return;
    }
    _emit(keepPending: false, sending: false, keepPhoneError: false);
  }

  /// REQ-002 / REQ-008: the assistant opened — what is past the retention goes (the signal re-reads the list).
  void load() => ref.read(chatHistoryProvider).purge();

  /// REQ-011 / REQ-012: removes history entries only; the pending card and the sending mark stay.
  void removeEntries(Iterable<String> ids) =>
      ref.read(chatHistoryProvider).remove(ids);

  DateTime get _now => ref.read(clockProvider)().toUtc();

  String _newId() =>
      'c-${DateTime.now().microsecondsSinceEpoch}-${_sequence++}';

  void _emit({
    Working? working,
    bool keepWorking = true,
    PendingEntry? pending,
    bool keepPending = true,
    bool? sending,
    String? phoneError,
    bool keepPhoneError = true,
    Map<String, String>? spokenEchoes,
  }) {
    state = ConversationState(
      entries: _store.entries,
      working: keepWorking ? state.working : working,
      pending: keepPending ? state.pending : pending,
      sending: sending ?? state.sending,
      phoneError: keepPhoneError ? state.phoneError : phoneError,
      spokenEchoes: spokenEchoes ?? state.spokenEchoes,
    );
  }

  /// A blank assistant line is never kept: the text of an error that says nothing (SPEC-AUTH-001 N-2).
  void _add(StoredChatEntry entry) {
    if (entry is AssistantSaid && entry.text.trim().isEmpty) return;
    _store.add(entry);
  }

  /// What the user sent (REQ-004).
  void said(String text, {required bool spoken}) {
    _add(UserSaid(id: _newId(), createdAt: _now, text: text, spoken: spoken));
    _emit();
  }

  /// One assistant line.
  void say(String text) {
    _add(AssistantSaid(id: _newId(), createdAt: _now, text: text));
    _emit();
  }

  void summary(SummaryKind kind) {
    _add(Summary(id: _newId(), createdAt: _now, kind: kind));
    _emit();
  }

  /// SPEC-CHAT-002 REQ-003 / REQ-005: an approval was answered; a spoken approval also gets [spokenEcho]
  /// under its summary, in memory only.
  void approvalAnswered(bool approve, {String? spokenEcho}) {
    final id = _newId();
    _add(
      Summary(
        id: id,
        createdAt: _now,
        kind: approve
            ? SummaryKind.approvalApproved
            : SummaryKind.approvalRejected,
      ),
    );
    _emit(
      spokenEchoes: spokenEcho == null
          ? null
          : {...state.spokenEchoes, id: spokenEcho},
    );
  }

  /// SPEC-CHAT-002 REQ-004: [approvalId] expired while it was shown; once per approval.
  void approvalExpired(String approvalId) {
    if (!_expiredSummaries.add(approvalId)) return;
    summary(SummaryKind.approvalExpired);
  }

  /// SPEC-CHAT-002 REQ-009: [통화 끊기] was accepted.
  void hungUp() => summary(SummaryKind.hungUp);

  void working() => _emit(
    working: Working(id: _newId(), createdAt: _now),
    keepWorking: false,
  );

  void doneWorking() => _emit(keepWorking: false);

  /// Puts a new pending card in the slot and returns its ID. Refused (null) while a card is sending
  /// (REQ-010); a waiting card it replaces is closed with the same summary as [moveOn].
  String? show(PendingBuilder next) {
    if (state.sending) return null;
    if (state.pending != null) {
      _add(Summary(id: _newId(), createdAt: _now, kind: SummaryKind.movedOn));
    }
    final id = _newId();
    _emit(
      pending: next(id, _now),
      keepPending: false,
      sending: false,
      keepPhoneError: false,
    );
    return id;
  }

  /// SPEC-CHAT-005 REQ-003, REQ-015, REQ-019: the call button, [다시 걸기] and a number chip open a confirm card
  /// for [draft]. Nothing is said for the user (a button was pressed, not a sentence); while another card is
  /// sending, only a line says so.
  void openConfirm(PlanDraft draft, {bool editGoal = false}) {
    final id = show(
      (id, at) => ConfirmPrompt(
        id: id,
        createdAt: at,
        draft: draft,
        editGoal: editGoal,
        // Sync audit 1 M1: [다시 걸기] and [조건 바꿔 다시] keep the task's callee kind.
        targetKind: draft.targetKind,
      ),
    );
    if (id == null) say('지금은 다른 전화를 거는 중이에요');
  }

  // @MX:WARN: [AUTO] The order is the safety: protect → copy (queued) → discard the plugin copies → write the
  // entry → release and sweep (queued). A clear-all meanwhile wins: no entry is written (audit 2 N7).
  // @MX:REASON: SPEC-CHAT-005 design.md §11.5; AC-024 (12) pins each race with a held copy.
  /// SPEC-CHAT-005 REQ-024: [picked] go to this device's attachment folder and one [UserAttachment] entry is
  /// added. Nothing is sent anywhere; the words sent with them take the usual path afterwards.
  ///
  /// SPEC-SRV-002: returns the stored entry (null when nothing was stored), so its files can be read.
  Future<UserAttachment?> addAttachments(List<PickedAttachment> picked) async {
    if (picked.isEmpty) return null;
    final files = ref.read(attachmentFileStoreProvider);
    final history = ref.read(chatHistoryProvider);
    final generation = history.clearGeneration;
    final profile = _profile;
    final id = _newId();
    final at = _now;
    files.protect(id);
    final names = await files.save(id, picked);
    await files.discardPicked(picked);
    UserAttachment? stored;
    if (history.clearGeneration == generation && _profile == profile) {
      stored = UserAttachment(
        id: id,
        createdAt: at,
        items: [
          for (final (i, p) in picked.indexed)
            ChatAttachment(
              kind: p.kind,
              name: p.name,
              size: p.size,
              mime: p.mime,
              file: names[i],
            ),
        ],
      );
      _add(stored);
      _emit();
    }
    files.release(id);
    history.sweepFiles();
    return stored;
  }

  /// SPEC-SRV-002 REQ-019: what AI read from [forEntryId]'s attachments, stored (the store masks numbers);
  /// returns the new entry's ID.
  String attachmentRead(String forEntryId, AttachmentReadResult result) {
    final id = _newId();
    _add(
      AttachmentReading(
        id: id,
        createdAt: _now,
        forEntryId: forEntryId,
        items: [
          for (final item in result.items)
            AttachmentReadingItem(
              index: item.index,
              kind: item.kind,
              summary: item.summary,
            ),
        ],
        combined: result.combined,
      ),
    );
    _emit();
    return id;
  }

  /// SPEC-AGENT-001 REQ-022: a run started from the conversation; its card reads the run live.
  /// SPEC-MEM-001 REQ-010: [memoryLines] are the saved facts the run was sent with.
  void recordRun(AgentRun run, {List<String> memoryLines = const []}) {
    if (state.entries.any((e) => e is ChatRun && e.runId == run.id)) return;
    _add(
      ChatRun.fromRun(
        run,
        id: _newId(),
        createdAt: _now,
        memoryLines: memoryLines,
      ),
    );
    _emit();
  }

  void _followRuns(Map<String, AgentRun> runs) {
    var changed = false;
    for (final e in _store.entries) {
      if (e is! ChatRun) continue;
      final run = runs[e.runId];
      if (run == null) continue;
      final next = ChatRun.fromRun(
        run,
        id: e.id,
        createdAt: e.createdAt,
        memoryLines: e.memoryLines,
      );
      if (sanitizeForStorage(next) == e) continue;
      _store.update(next);
      changed = true;
    }
    if (changed) _emit();
  }

  /// SPEC-INTENT-001 REQ-024: a lookup answer block, stored like any assistant line.
  /// SPEC-MEM-001 OD-10: [memoryLines] are the saved facts the search query used.
  void lookupAnswered(
    LookupResult result, {
    List<String> memoryLines = const [],
  }) {
    _add(
      LookupAnswer(
        id: _newId(),
        createdAt: _now,
        result: result,
        memoryLines: memoryLines,
      ),
    );
    _emit();
  }

  /// SPEC-MEM-001 design.md §5.2: a memory line (read-back, suggestion, refusal, full, off).
  void memoryNote(
    MemoryNoteKind note, {
    String text = '',
    String? memoryId,
    MemoryCategory? category,
  }) {
    _add(
      MemoryNote(
        id: _newId(),
        createdAt: _now,
        note: note,
        text: text,
        memoryId: memoryId,
        category: category,
      ),
    );
    _emit();
  }

  /// A suggestion that was saved on its tap becomes the read-back line, in place.
  void memoryNoteSaved(MemoryNote note, String memoryId, String text) {
    _store.update(
      MemoryNote(
        id: note.id,
        createdAt: note.createdAt,
        note: MemoryNoteKind.saved,
        text: text,
        memoryId: memoryId,
        category: note.category,
      ),
    );
    _emit();
  }

  /// SPEC-INTG-002 REQ-020: the masked mail result (answer, items, source lines), stored; never a body.
  void mailRead(MailReading reading) {
    _add(MailLookupResult(id: _newId(), createdAt: _now, reading: reading));
    _emit();
  }

  /// A new request closes the waiting card (OD-4): the countdown stops, nothing is created.
  void moveOn() {
    if (state.pending == null || state.sending) return;
    _add(Summary(id: _newId(), createdAt: _now, kind: SummaryKind.movedOn));
    _emit(keepPending: false, sending: false, keepPhoneError: false);
  }

  /// Closes the card [promptId] with [summary] and opens [next] in its place; ignored when it is not the
  /// pending card or is sending.
  void resolve(String promptId, {SummaryKind? summary, PendingBuilder? next}) {
    if (state.pending?.id != promptId || state.sending) return;
    if (summary != null) {
      _add(Summary(id: _newId(), createdAt: _now, kind: summary));
    }
    _emit(
      pending: next?.call(_newId(), _now),
      keepPending: false,
      sending: false,
      keepPhoneError: false,
    );
  }

  /// Synchronous check-and-mark: true only for the pending card that is not already sending.
  bool beginStart(String promptId) {
    if (state.pending?.id != promptId || state.sending) return false;
    _emit(sending: true);
    return true;
  }

  /// SPEC-CHAT-003 REQ-022: a routine saved from the conversation leaves its card (id and title only).
  void addRoutine({required String routineId, required String title}) {
    _add(
      ChatRoutine(
        id: _newId(),
        createdAt: _now,
        routineId: routineId,
        title: title,
      ),
    );
    _emit();
  }

  /// SPEC-CHAT-003 REQ-008 (OD-8 (A)): a task made outside the conversation (the manual form, the plan card, the
  /// detail's [다시 걸기]) gets the same status line and summary as one made here — once; a task that already has a
  /// line adds nothing.
  void recordTask({
    required String taskId,
    required String targetName,
    DateTime? scheduledAt,
    bool person = false,
  }) {
    if (state.entries.any((e) => e is ChatTaskStatus && e.taskId == taskId)) {
      return;
    }
    finishStart(
      '',
      ChatStarted(
        taskId: taskId,
        targetName: targetName,
        scheduledAt: scheduledAt,
        person: person,
      ),
    );
  }

  // @MX:WARN: [AUTO] Applies a create result without the card widget; the pending entry may be gone.
  // @MX:REASON: REQ-010 / design.md §2.3 step 4 — a late success only adds the status line and summary.
  void finishStart(String promptId, ChatStartResult result) {
    final mine = state.pending?.id == promptId;
    switch (result) {
      case ChatStarted(
        :final taskId,
        :final targetName,
        :final scheduledAt,
        :final person,
      ):
        _add(
          ChatTaskStatus(
            id: _newId(),
            createdAt: _now,
            taskId: taskId,
            targetName: targetName,
          ),
        );
        // SPEC-SCHED-001 review 2026-12-02: a schedule is not a started call.
        _add(
          scheduledAt == null
              ? Summary.started(
                  id: _newId(),
                  createdAt: _now,
                  targetName: targetName,
                )
              : AssistantSaid(
                  id: _newId(),
                  createdAt: _now,
                  text:
                      '${scheduledLabel(scheduledAt, now: _now)}에 '
                      '$targetName${person ? '에게' : '에'} 걸도록 예약했어요',
                ),
        );
        if (mine) {
          _emit(keepPending: false, sending: false, keepPhoneError: false);
        } else {
          _emit();
        }
      case ChatStartFailed(:final message, :final phoneProblem):
        final pending = state.pending;
        if (!mine) {
          say(message);
          return;
        }
        switch (pending) {
          // REQ-009: a failed countdown becomes the confirm card of the same draft; never sent again.
          case CountdownPrompt(:final start):
            _add(AssistantSaid(id: _newId(), createdAt: _now, text: message));
            _emit(
              pending: ConfirmPrompt(
                id: _newId(),
                createdAt: _now,
                draft: start.draft,
                targetKind: start.targetKind,
              ),
              keepPending: false,
              sending: false,
              phoneError: phoneProblem ? message : null,
              keepPhoneError: false,
            );
          default:
            if (!phoneProblem) {
              _add(AssistantSaid(id: _newId(), createdAt: _now, text: message));
            }
            _emit(
              sending: false,
              phoneError: phoneProblem ? message : null,
              keepPhoneError: false,
            );
        }
    }
  }

  /// The confirm card's number was edited: its error goes.
  void clearPhoneError() {
    if (state.phoneError != null) _emit(keepPhoneError: false);
  }

  bool claimFirstPresentation(String promptId) => _presented.add(promptId);

  /// The callbacks a card for [promptId] reports through; [inputBusy], [attach] and [detach] come from the
  /// screen that draws it.
  ChatCardCallbacks callbacksFor(
    String promptId, {
    required bool Function() inputBusy,
    required void Function(ChatCardHandle handle) attach,
    required void Function(ChatCardHandle handle) detach,
  }) {
    // Third review N2: the conversation the start was sent from; a late answer for another stays out.
    (String?,)? startedFor;
    return ChatCardCallbacks(
      beginStart: () {
        final began = beginStart(promptId);
        if (began) startedFor = (_profile,);
        return began;
      },
      finishStart: (result) {
        if (startedFor case (final profile,)? when profile != _profile) {
          if (state.pending?.id == promptId && state.sending) {
            _emit(sending: false);
          }
          return;
        }
        finishStart(promptId, result);
      },
      cancelled: () => resolve(promptId, summary: SummaryKind.cancelled),
      resolve: ({summary, next}) =>
          resolve(promptId, summary: summary, next: next),
      say: say,
      claimFirstPresentation: () => claimFirstPresentation(promptId),
      inputBusy: inputBusy,
      attach: attach,
      detach: detach,
    );
  }
}

/// Never auto-disposed: the conversation outlives the assistant screen (REQ-001).
final conversationProvider =
    NotifierProvider<ConversationController, ConversationState>(
      ConversationController.new,
    );
