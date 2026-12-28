import 'dart:convert';
import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart' show Uint8List;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/chat/attachment_read_consent.dart';
import '../../core/chat/chat_carry_store.dart';
import '../../core/chat/chat_delete_dialog.dart';
import '../../core/chat/conversation_store.dart';
import '../../core/clock.dart';
import '../../core/memory/memory_store.dart';
import 'memory_note_line.dart';
import '../../core/config/app_settings.dart';
import '../../shell/chat_approvals.dart';
import '../../shell/chat_cards.dart';
import '../../shell/connections.dart'
    show contactsEnabled, openPlaceInMap, recordContactsConsent;
import '../../shell/routine_feed.dart' show urlOpenerProvider;
import '../../shell/app_router.dart';
import '../../shell/chat_pinned_bar.dart';
import '../../shell/task_feed.dart' show taskListProvider;
import '../../shell/chat_tab.dart';
import '../../shell/navigation.dart';
import '../../shell/mail_lookup.dart';
import '../../shell/request_intake.dart';
import '../../shell/route_cover.dart';
import '../../shell/run_feed.dart'
    show
        agentRunsEnabledProvider,
        runsControllerProvider,
        runsRepositoryProvider;
import '../../shell/server_info.dart';
import 'assistant_controller.dart';
import '../../core/chat/attachment_files.dart';
import 'attachments/attachment_picker.dart';
import 'attachments/attachment_read_consent.dart';
import 'attachments/attachment_reading_block.dart';
import 'chat_menus.dart';
import 'contacts/contact_pick_card.dart';
import 'contacts/contacts_consent_sheet.dart';
import 'contacts/contacts_port.dart';
import 'chat_thread.dart';
import 'chat_welcome.dart';
import 'clarify_chips.dart';
import 'in_call_chips.dart';
import 'intent_router.dart';
import 'lookup_answer_block.dart';
import 'mail/mail_lookup_card.dart';
import 'conversation.dart';
import 'mic_consent_sheet.dart';
import 'profile_card.dart';
import 'request_box.dart';
import 'runs/chat_runs.dart';
import 'speech/speech_recognizer.dart';

/// SCR-A01, the chat tab's first screen (SPEC-CHAT-003 REQ-001, OD-1 (A)): always immersive dark, no close
/// button. Voice mode listens through the speech port; text mode holds the request box. Everything it opens is
/// a route of the chat branch. SPEC-CHAT-001: once the conversation has a line, the screen is the conversation —
/// the history, the pending card above the input, and the input row; requests stay in it. Callers reach it
/// through `openAssistant`, whose text/fill request arrives by [chatRequestsOf].
/// SPEC-INTENT-001 REQ-009, REQ-010: the device reminder rule, kept only for older servers, offline and the
/// rules path. A provider so tests can count its calls (AC-005, AC-010b).
final reminderRuleProvider = Provider<RoutineDraft? Function(String)>(
  (ref) => reminderDraftFor,
);

/// SPEC-INTENT-001: one screen-memory line in the slot (REQ-024: never stored).
class _IntentSlot {
  const _IntentSlot(
    this.text, {
    this.chips = const [],
    this.result,
    this.sentence,
    this.working = false,
    this.stop = false,
  });

  final String text;
  final List<AskChip> chips;

  /// The interpretation the chips act on ([전화로 알아보기] opens its draft).
  final IntakeResult? result;
  final String? sentence;
  final bool working;
  final bool stop;
}

/// SPEC-SRV-002: one screen-memory note above the slot card — the approval-card and in-call lines (REQ-011:
/// never stored and never in the intake history).
class _CallNote {
  const _CallNote({
    this.user,
    this.text,
    this.chips = const [],
    this.working = false,
    this.sentence,
    this.taskId,
    this.onStop,
  });

  /// SPEC-SRV-002 REQ-018: [그만 읽기] while attachments are read.
  final VoidCallback? onStop;

  /// The user's sentence shown as a bubble that is not stored (REQ-011).
  final String? user;
  final String? text;
  final List<AskChip> chips;
  final bool working;

  /// What [통화에 전하기] sends and [새 부탁으로] interprets again, and the live call it is for.
  final String? sentence;
  final String? taskId;
}

class AssistantScreen extends ConsumerStatefulWidget {
  const AssistantScreen({super.key});

  @override
  ConsumerState<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends ConsumerState<AssistantScreen>
    with WidgetsBindingObserver {
  final _input = TextEditingController();
  late final AssistantController _controller;
  bool _sending = false;

  /// The pending card on screen (commands, pauses, candidates).
  ChatCardHandle? _handle;

  /// The candidate list generation when the user started typing or listening (design.md §4.2).
  int? _seenGeneration;

  /// Assistant lines, summaries and pending cards already announced (REQ-022).
  final _announcedEntries = <String>{};
  String? _announcedPending;

  // SPEC-CHAT-002: the in-call approval card in the slot.

  /// What spoken "승인"/"거절" and other sentences reach while an approval card holds the slot.
  final _approvalLink = ChatApprovalLink();

  /// The head approval ID drawn in the slot now (design.md §5.2).
  String? _headId;

  /// The head approval whose 2-second timer runs or ran ([_settledApprovalId] once it ran).
  String? _settleFor;
  String? _settledApprovalId;
  Timer? _settleTimer;

  /// The assistant route is on top (no child route or sheet over it) and the app is in front.
  bool _routeCurrent = true;

  /// SPEC-CHAT-003: the chat tab is the selected tab (its branch tickers run).
  bool _tabSelected = true;
  bool _foreground = true;

  /// The head approval ID when the user started typing or listening (`changed`, design.md §5.2).
  bool _seenApprovalSet = false;
  String? _seenApprovalId;

  /// The read-back line of a spoken approval being sent.
  ({String approvalId, String text})? _spokenEcho;

  /// Approvals already announced, and the heads shown (approval ID → task ID) for the expiry summary.
  final _announcedApprovals = <String>{};
  final _shownApprovals = <String, String>{};

  /// SPEC-CHAT-005: brings a task's card into view.
  final _scroller = ChatThreadScroller();

  /// SPEC-CHAT-005 REQ-017: chat tasks seen unfinished on this screen, and the ones whose end was announced.
  final _seenOpenTasks = <String>{};
  final _announcedEnds = <String>{};

  bool get _canSend =>
      !_sending && !_attaching && _input.text.trim().length >= 2;

  /// Sync audit 1 S1: attachments of a send are being copied; the send stays locked until the words left.
  bool _attaching = false;

  /// SPEC-CHAT-005 REQ-024: attachments picked and not sent yet (screen only; dropped on close).
  final _picked = <PickedAttachment>[];

  /// Held from the start: a close cleans up after `dispose`, where `ref` is gone (audit 3 N3).
  late final AttachmentPicker _picker;
  late final AttachmentFileStore _files;

  static const _interpretingText = '부탁을 살펴보고 있어요. 끝나면 다시 말씀해 주세요';

  ConversationController get _chat => ref.read(conversationProvider.notifier);

  /// REQ-011: typing or listening keeps a countdown from starting.
  bool _inputBusy() =>
      _input.text.isNotEmpty ||
      _controller.value.phase == AssistantPhase.listening;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _picker = ref.read(attachmentPickerProvider);
    _picker.openScreens += 1;
    _files = ref.read(attachmentFileStoreProvider);
    _controller = AssistantController(
      recognizer: ref.read(speechRecognizerProvider),
      memory: ref.read(assistantMemoryProvider),
      onFinal: _submit,
      needsSpeechServiceNotice: _needsSpeechServiceNotice,
      acknowledgeSpeechServiceNotice: _acknowledgeSpeechServiceNotice,
    )..addListener(_onState);
    final router = ref.read(routerProvider);
    _requests = chatRequestsOf(router)..addListener(_onChatRequest);
    final request = _requests.value;
    _requests.value = null;
    if (request?.fill case final fill?) _fill(fill);
    ref.listenManual(chatTabReselectProvider, (_, _) => _scroller.toBottom());
    // SPEC-CHAT-003 REQ-007, REQ-009: a card to bring into view, once the history is drawn.
    ref.listenManual(
      chatScrollRequestProvider,
      (_, next) => _takeScrollRequest(),
      fireImmediately: true,
    );
    final chat = ref.read(conversationProvider);
    _announcedEntries.addAll(chat.entries.map((e) => e.id));
    _announcedPending = chat.pending?.id;
    ref.listenManual(conversationProvider, (_, next) => _announceChat(next));
    // SPEC-CHAT-002 REQ-017: approvals already in the queue were announced before, except a focus the user
    // just opened (N6); REQ-005: the app starts in front unless the binding says otherwise.
    final queue = ref.read(chatApprovalQueueProvider);
    final focus = ref.read(chatApprovalFocusProvider);
    final announceFocus = ref
        .read(chatApprovalFocusProvider.notifier)
        .takeAnnounce();
    for (final (i, item) in queue.indexed) {
      final focused =
          i == 0 &&
          announceFocus &&
          focus?.taskId == item.taskId &&
          focus?.approvalId == item.approval.id;
      if (!focused) _announcedApprovals.add(item.approval.id);
    }
    _foreground = _inFront(WidgetsBinding.instance.lifecycleState);
    ref.listenManual(chatApprovalQueueProvider, (_, next) => _onQueue(next));
    // SPEC-CHAT-005 REQ-017: tasks already finished when the screen opens are never announced.
    _onTasks(announce: false);
    ref.listenManual(chatTaskListProvider, (_, _) => _onTasks());
    // SPEC-CHAT-004 REQ-002 / REQ-008: opening the assistant purges what is past the retention. After the
    // frame, because providers may not change while the tree builds.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _chat.load();
      _onQueue(ref.read(chatApprovalQueueProvider));
    });
    // REQ-002: reopened on a conversation (or an approval card), the assistant waits for the microphone button.
    // SPEC-CHAT-003 REQ-001: as the first tab it never listens on its own; only a voice request does.
    _controller.start(
      textMode:
          request == null || request.text || !chat.isEmpty || queue.isNotEmpty,
    );
  }

  late final ValueNotifier<ChatRequest?> _requests;

  /// SPEC-CHAT-003 REQ-021: the reminder form card waiting in the slot (screen memory only, never stored).
  ChatRoutineFormRequest? _routineForm;

  /// SPEC-INTENT-001: the ask-back, working or failure line with its chips (screen memory only, REQ-024).
  _IntentSlot? _intentSlot;

  /// SPEC-SRV-002: the approval-card and in-call note (screen memory only).
  _CallNote? _note;

  /// SPEC-INTG-002 REQ-017/019: the one mail card while it works or when it cannot finish (screen memory only);
  /// its result is a stored entry. The request and query are kept for [다시 시도] / [다른 말로 찾기].
  MailCardState? _mailCard;
  ({String request, MailQuery? query})? _mailAsk;
  Object? _mailRun;

  /// SPEC-AGENT-001 REQ-023: the step confirm in the slot, for a spoken "승인".
  final _runLink = RunConfirmLink();

  /// Keeps the slot card's state when the note above it comes or goes.
  final _slotCardKey = GlobalKey(debugLabel: 'chat-slot-card');

  /// SPEC-SRV-002 REQ-007: the approval a sentence is being read for; a second sentence waits meanwhile.
  String? _approvalAsking;

  /// SPEC-SRV-002 REQ-019: the server's answer per stored reading (entry ID) — the chips' only source, memory only.
  final _readings = <String, AttachmentReadResult>{};

  /// SPEC-SRV-002 REQ-022: the last reading's notes and numbers, for [다시 시도] inside the attachment flow.
  ({String notes, List<String> phones})? _lastAttachment;

  /// [그만 읽기] for the attachment read in flight.
  Completer<void>? _readStop;

  /// SPEC-SRV-002 REQ-021: the attachment flow, computed from the stored conversation each time (never held in
  /// memory, so a restart gives the same answer); when it cannot be computed it counts as on (the safe side).
  bool _attachmentFlowNow() {
    try {
      return attachmentFlowFor(ref.read(conversationProvider).entries);
    } catch (_) {
      return true;
    }
  }

  /// SPEC-SRV-002 REQ-008: approvals whose condition field the AI filled; they never take an AI decision.
  final _aiConditionApprovals = <String>{};

  void _setNote(_CallNote? note) {
    if (!mounted) return;
    setState(() => _note = note);
  }

  /// Puts [text] back into the input unless the user typed something new.
  void _restoreInput(String text) {
    if (mounted && _input.text.trim().isEmpty) _fill(text);
  }

  /// The ask-back question still open; the next intake gets it as the last assistant line (AC-004b).
  String? _askedBack;

  /// [그만 찾기] for the lookup in flight; completing it aborts the request (REQ-012).
  Completer<void>? _lookupStop;
  Timer? _lookupSlow;

  void _showIntentSlot(_IntentSlot slot) => setState(() => _intentSlot = slot);

  void _dropIntentSlot() {
    _askedBack = null;
    _mailRun = null;
    if (_intentSlot == null && _mailCard == null) return;
    setState(() {
      _intentSlot = null;
      _mailCard = null;
    });
  }

  MailCardStage _mailNotConnectedStage() => switch (mailConnectOffer(ref)) {
    MailConnectOffer.connect => MailCardStage.notConnected,
    MailConnectOffer.web => MailCardStage.web,
    MailConnectOffer.preparing => MailCardStage.preparing,
  };

  void _showMailCard(MailCardState card) => setState(() {
    _intentSlot = null;
    _mailCard = card;
  });

  // @MX:NOTE: [AUTO] SPEC-INTG-002 REQ-017/019/021: one card per request; nothing here dials, sends, pays, runs or
  // searches again by itself — every next step is a button the user presses.
  Future<void> _mailLookup(String request, MailQuery? query) async {
    final run = Object();
    _mailRun = run;
    _mailAsk = (request: request, query: query);
    _showMailCard(const MailCardState(MailCardStage.reading));
    final outcome = await runMailLookup(
      ref,
      request,
      query,
      mounted: () => mounted,
      onFound: (count) {
        if (mounted && identical(_mailRun, run)) {
          _showMailCard(MailCardState(MailCardStage.reading, count: count));
        }
      },
    );
    // A late answer after another sentence took the slot is dropped.
    if (!mounted || !identical(_mailRun, run)) return;
    _mailRun = null;
    switch (outcome) {
      case MailLookupDone(:final reading) when reading.limitReached:
        _showMailCard(const MailCardState(MailCardStage.limit));
      case MailLookupDone(:final reading):
        setState(() => _mailCard = null);
        _chat.mailRead(reading);
      case MailLookupNotConnected():
        _showMailCard(MailCardState(_mailNotConnectedStage()));
      case MailLookupNeedsReauth(:final accounts):
        _showMailCard(
          MailCardState(MailCardStage.needsReauth, accounts: accounts),
        );
      case MailLookupEmpty(:final reconnect, :final missed):
        _showMailCard(
          MailCardState(
            MailCardStage.empty,
            reconnect: reconnect,
            missed: missed,
          ),
        );
      case MailLookupFailed(:final reconnect):
        _showMailCard(
          MailCardState(MailCardStage.failed, reconnect: reconnect),
        );
      case MailLookupRejected():
        _showMailCard(const MailCardState(MailCardStage.rejected));
    }
  }

  Future<void> _onMailAction(MailCardAction action) async {
    final ask = _mailAsk;
    switch (action) {
      case MailCardAction.connect || MailCardAction.reconnect:
        await openMailConnection(context, ref);
      case MailCardAction.rephrase:
        _dropIntentSlot();
        if (ask != null) _restoreInput(ask.request);
      case MailCardAction.retry:
        if (ask != null) await _mailLookup(ask.request, ask.query);
    }
  }

  void _openRoutineForm(ChatRoutineFormRequest request) {
    _chat.moveOn();
    setState(() => _routineForm = request);
  }

  /// [취소] or a new request: the form goes with the cancel line; nothing was made.
  void _dropRoutineForm() {
    if (_routineForm == null) return;
    setState(() => _routineForm = null);
    _chat.summary(SummaryKind.cancelled);
  }

  void _routineSaved(Routine saved) {
    if (!mounted) return;
    setState(() => _routineForm = null);
    _chat.addRoutine(routineId: saved.id, title: saved.title);
  }

  void _takeScrollRequest() {
    if (ref.read(chatScrollRequestProvider) == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final id = ref.read(chatScrollRequestProvider.notifier).take();
      if (id == null) return;
      // The history may take a frame more after the tab switch; ask again once the frame is drawn.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scroller.highlightTask(id);
      });
    });
  }

  /// SPEC-CHAT-003 REQ-002: `openAssistant` while the tab is alive — a request start fills the input, text mode
  /// switches, a voice request on an empty conversation listens.
  void _onChatRequest() {
    final request = _requests.value;
    if (request == null || !mounted) return;
    _requests.value = null;
    final empty =
        ref.read(conversationProvider).isEmpty &&
        ref.read(chatApprovalQueueProvider).isEmpty;
    if (request.text) {
      if (!_controller.value.isText) _controller.switchToText();
      if (request.fill case final fill?) _fill(fill);
    } else if (empty && _controller.value.phase != AssistantPhase.listening) {
      _controller.start(textMode: false);
    }
  }

  /// SPEC-CHAT-002 design.md §5.2: `paused`, `hidden` and `detached` are "not in front"; the first value (null in
  /// widget tests), `resumed` and `inactive` (the microphone permission dialog) are.
  static bool _inFront(AppLifecycleState? state) =>
      state != AppLifecycleState.paused &&
      state != AppLifecycleState.hidden &&
      state != AppLifecycleState.detached;

  // @MX:WARN: [AUTO] A spoken "승인" may press [승인] only after this timer ran for the head approval.
  // @MX:REASON: OD-1 (C) / REQ-005 (b): the timer runs only while the head is actually visible (assistant on top,
  // app in front) and restarts from zero after any cover, so an approval never seen cannot be approved by voice.
  void _syncSettle() {
    final id = _headId;
    if (id == null || !_routeCurrent || !_foreground) {
      _settleTimer?.cancel();
      _settleTimer = null;
      _settleFor = null;
      _settledApprovalId = null;
      return;
    }
    if (_settleFor == id) return;
    _settleTimer?.cancel();
    _settledApprovalId = null;
    _settleFor = id;
    _settleTimer = Timer(const Duration(seconds: 2), () {
      if (mounted && _settleFor == id) {
        setState(() => _settledApprovalId = id);
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // SPEC-CHAT-003 REQ-002: as a tab, the screen is also covered while another tab is selected (the branch
    // stack turns its tickers off).
    final current = isRouteShown(context);
    if (current != _routeCurrent) {
      _routeCurrent = current;
      _syncSettle();
    }
    // SPEC-CHAT-003: leaving the chat tab does what closing the assistant did, and coming back what opening it
    // did — dictation ends (SPEC-ASSIST-001 REQ-007), a head seen before is not summarised on expiry
    // (SPEC-CHAT-002 REQ-004), and the retention purge runs again (SPEC-CHAT-004 REQ-002).
    final selected = TickerMode.valuesOf(context).enabled;
    if (selected != _tabSelected) {
      _tabSelected = selected;
      if (!selected) {
        if (_controller.value.phase == AssistantPhase.listening) {
          _controller.cancel();
        }
        _shownApprovals.clear();
        // A build follows didChangeDependencies, so the cleared preview is drawn without setState.
        _releasePicks();
      } else {
        _picker.openScreens += 1;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _chat.load();
          _onQueue(ref.read(chatApprovalQueueProvider));
        });
      }
    }
  }

  /// SPEC-CHAT-002: the queue changed — a new head is announced once (REQ-017), and a shown head that ended by
  /// expiry leaves one summary (REQ-004).
  void _onQueue(List<ChatApprovalItem> queue) {
    if (!mounted) return;
    ref.read(chatApprovalFocusProvider.notifier).takeAnnounce();
    final head = queue.firstOrNull;
    final ended = [
      for (final MapEntry(key: id, value: taskId) in _shownApprovals.entries)
        if (!queue.any((i) => i.approval.id == id)) (id, taskId),
    ];
    for (final (id, _) in ended) {
      _shownApprovals.remove(id);
    }
    if (ended.isNotEmpty) {
      // After the notification: the conversation may not change while providers rebuild.
      Future.microtask(() {
        if (!mounted) return;
        for (final (id, taskId) in ended) {
          if (approvalStatusOf(ref, taskId, id) == ApprovalStatus.expired) {
            _chat.approvalExpired(id);
          }
        }
      });
    }
    // SPEC-CHAT-003: a head drawn on an unselected chat tab is not seen yet; it counts once the tab is back.
    if (head == null || !_tabSelected) return;
    _shownApprovals[head.approval.id] = head.taskId;
    if (_announcedApprovals.add(head.approval.id)) {
      SemanticsService.sendAnnouncement(
        View.of(context),
        '승인 요청: ${head.targetName} — ${head.approval.question}',
        TextDirection.ltr,
        assertiveness: Assertiveness.assertive,
      );
    }
  }

  /// SPEC-CHAT-005 REQ-017: a chat task seen unfinished here that ended is announced once, politely.
  void _onTasks({bool announce = true}) {
    if (!mounted) return;
    final tasks = ref.read(chatTaskListProvider);
    for (final entry
        in ref.read(conversationProvider).entries.whereType<ChatTaskStatus>()) {
      final task = tasks[entry.taskId];
      if (task == null) continue;
      if (!task.status.isTerminal) {
        _seenOpenTasks.add(task.id);
        continue;
      }
      if (!_seenOpenTasks.contains(task.id) || !_announcedEnds.add(task.id)) {
        continue;
      }
      if (!announce) continue;
      final result = task.outcome?.result.label;
      SemanticsService.sendAnnouncement(
        View.of(context),
        '${task.targetName} 통화가 끝났어요${result == null ? '' : '. $result'}',
        TextDirection.ltr,
        assertiveness: Assertiveness.polite,
      );
    }
  }

  /// SPEC-CHAT-005 REQ-019: a chip's sheet — copy, or a confirm card with the number (no request by itself).
  Future<void> _onEntity(ChatEntity entity) async {
    final action = await showChatTokenSheet(context, entity);
    if (!mounted) return;
    switch (action) {
      case ChatTokenAction.copy:
        await copyChatText(context, entity.value);
      case ChatTokenAction.call:
        _chat.openConfirm(PlanDraft(goal: '', phoneNumber: entity.value));
      case null:
        break;
    }
  }

  /// SPEC-CHAT-005 REQ-013: the approval comes to the slot; its card takes the keyboard focus after the frame.
  void _goToApproval(String taskId, String approvalId) {
    ref.read(chatApprovalFocusProvider.notifier).set((
      taskId: taskId,
      approvalId: approvalId,
    ));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _approvalLink.highlight();
    });
  }

  ChatTaskActions _taskActions(List<ChatApprovalItem> queue) => ChatTaskActions(
    redial: (draft) {
      _dropRoutineForm();
      _chat.openConfirm(draft);
    },
    goToApproval: _goToApproval,
    onEntity: _onEntity,
    entitiesFor: ref.read(chatEntitySourceProvider),
    isChatApproval: (taskId) => queue.any((i) => i.taskId == taskId),
    onHungUp: _chat.hungUp,
    say: _chat.say,
    // SPEC-CHAT-003 REQ-014, REQ-015.
    redialEditing: (draft) {
      _dropRoutineForm();
      _chat.openConfirm(draft, editGoal: true);
    },
    // SPEC-CHAT-003 REQ-018: the server's reminder suggestion fills the form card.
    setReminder: (reminder) => _openRoutineForm(
      ChatRoutineFormRequest(
        title: reminder.title,
        schedule: reminder.schedule,
      ),
    ),
    calendarAdded: () => _chat.summary(SummaryKind.calendarAdded),
  );

  /// The head approval when the user starts a sentence (typing or listening), once per sentence.
  void _markSeenApproval() {
    if (_seenApprovalSet) return;
    _seenApprovalSet = true;
    _seenApprovalId = ref
        .read(chatApprovalQueueProvider)
        .firstOrNull
        ?.approval
        .id;
  }

  /// A decision on the slot's approval was accepted: its summary, and the read-back for a spoken approval.
  /// [chat] is captured while the card is built, so the summary still lands when the assistant closed while
  /// the answer was being sent (sync audit 1 S1); only the announcement needs the screen.
  void _onApprovalDecided(
    ConversationController chat,
    String approvalId,
    bool approve,
  ) {
    final echo = _spokenEcho;
    _spokenEcho = null;
    final line = approve && echo != null && echo.approvalId == approvalId
        ? echo.text
        : null;
    chat.approvalAnswered(approve, spokenEcho: line);
    if (line != null && mounted) {
      SemanticsService.sendAnnouncement(
        View.of(context),
        line,
        TextDirection.ltr,
        assertiveness: Assertiveness.assertive,
      );
    }
  }

  Future<void> _approveBySpeech() async {
    if (!await _approvalLink.approve()) _spokenEcho = null;
  }

  // @MX:ANCHOR: [AUTO] Every sentence sent while an approval card holds the slot.
  // @MX:REASON: OD-1 (C) / OD-7 — only the spoken approval rule plus every gate condition presses [승인]; other
  // sentences go to the condition field and are never stored or sent to intake (REQ-005 .. REQ-007, REQ-014).
  // @MX:SPEC: SPEC-CHAT-002 REQ-005
  void _approvalSentence(
    String text, {
    required bool spoken,
    required ChatApprovalItem head,
    required int queueLength,
  }) {
    final chat = _chat;
    final sameAsSeen = _seenApprovalSet && _seenApprovalId == head.approval.id;
    String? restore;
    // SPEC-SRV-002 REQ-007: while the previous sentence is read, nothing else is handled.
    if (_approvalAsking != null) {
      _setNote(_CallNote(text: ApprovalReplyText.stillChecking, working: true));
      _clearInput();
      _finish(spoken: spoken, restore: text);
      return;
    }
    final command = deviceApprovalCommandFor(text);
    // SPEC-SRV-002 REQ-007 (3): a new server reads every other sentence; nothing is stored or sent yet.
    if (command == null &&
        (currentServerInfo(ref)?.has('approval_reply') ?? false)) {
      _clearInput();
      _finish(spoken: spoken);
      unawaited(_readApprovalSentence(text, head));
      return;
    }
    switch (command) {
      case DeviceApprovalCommand.approve:
        chat.said(text, spoken: spoken);
        final gate = spokenApproveGate(
          queueLength: queueLength,
          settled: _settledApprovalId == head.approval.id,
          sameAsSeen: sameAsSeen,
          busy: _approvalLink.busy,
          // SPEC-SRV-001 REQ-017 (OD-1 (B)): money kinds need the button.
          kind: head.approval.kind,
        );
        if (gate == SpokenApproveGate.allowed) {
          final condition = _approvalLink.condition;
          _spokenEcho = (
            approvalId: head.approval.id,
            text:
                '말로 승인했어요: ${head.targetName} — ${head.approval.question}'
                '${condition.isEmpty ? '' : ' · 조건: $condition'}',
          );
          unawaited(_approveBySpeech());
        } else {
          chat.say(gate.text!);
        }
      case DeviceApprovalCommand.cancelAskBack ||
          DeviceApprovalCommand.hangUpAsk:
        chat.said(text, spoken: spoken);
        chat.say(command!.text!);
      case null:
        if (_approvalLink.busy) {
          chat.say(SpokenApproveGate.busy.text!);
          restore = text;
        } else if (_approvalLink.appendCondition(text)) {
          chat.say('조건 칸에 옮겼어요. [승인]이나 [거절]을 눌러 주세요');
        } else {
          chat.say('조건 칸이 가득 찼어요');
          restore = text;
        }
    }
    _clearInput();
    _finish(spoken: spoken, restore: restore);
  }

  // @MX:WARN: [AUTO] An approval answer read by the server AI may approve or reject a live call's question.
  // @MX:REASON: SPEC-SRV-002 REQ-008 — only approvalReplyActionFor decides, from the values when the answer
  // arrives (head, condition field, gate); an AI decision never carries the condition field (via: "ai").
  /// SPEC-SRV-002 REQ-007 (3): the sentence goes to `/v1/intake` with the approval card; the answer goes through
  /// the gate table. The sentence and every line here stay in screen memory (REQ-011).
  Future<void> _readApprovalSentence(
    String text,
    ChatApprovalItem head, {
    bool fromAttachment = false,
    Map<String, Object?> extra = const {},
  }) async {
    final sentFor = head.approval.id;
    _approvalAsking = sentFor;
    _setNote(
      _CallNote(
        user: text.trim().isEmpty ? null : text,
        text: ApprovalReplyText.checking,
        working: true,
      ),
    );
    final tasks = ref.read(taskListProvider).value ?? const <CallTask>[];
    final choice = pendingFor(
      approvalHead: head,
      requestCard: PendingCardKind.none,
      tasks: tasks,
      chatTaskIds: chatTaskIdsOf(ref.read(conversationProvider).entries),
      callGuidanceEnabled:
          currentServerInfo(ref)?.has('call_guidance') ?? false,
    );
    final outcome = await requestIntakeResult(
      ref,
      text,
      context: {
        ...intakeContextFor(
          entries: ref.read(conversationProvider).entries,
          pendingCard: choice.card,
          tasks: tasks,
          call: choice.call,
        ),
        ...extra,
      },
    );
    if (!mounted) return;
    _approvalAsking = null;
    final queue = ref.read(chatApprovalQueueProvider);
    final current = queue.firstOrNull;
    final result = outcome.result;
    final user = text.trim().isEmpty ? null : text;
    if (result == null ||
        !result.hasIntent ||
        result.intentSource != IntentSource.llm) {
      // REQ-010: without the AI the sentence goes to the condition field, as before.
      if (current?.approval.id != sentFor || _approvalLink.busy) {
        _setNote(
          current != null && current.approval.id != sentFor
              ? const _CallNote(text: ApprovalReplyText.headChanged)
              : null,
        );
        return;
      }
      if (fromAttachment) {
        _setNote(const _CallNote(text: ApprovalReplyText.useButtons));
        return;
      }
      _toConditionField(text, approvalId: sentFor, byAi: false);
      return;
    }
    final kind = current?.approval.kind;
    final action = approvalReplyActionFor(
      intent: result.intent,
      decision: result.approvalDecision,
      confidence: result.intentConfidence,
      sentence: text,
      kind: kind,
      amountWon: current?.approval.amountWon,
      sentForApprovalId: sentFor,
      headApprovalId: current?.approval.id,
      gate: spokenApproveGate(
        queueLength: queue.length,
        settled: _settledApprovalId == current?.approval.id,
        sameAsSeen: true,
        busy: _approvalLink.busy,
        kind: kind,
      ),
      busy: false,
      condition: _approvalLink.condition,
      aiConditionUsed: _aiConditionApprovals.contains(sentFor),
      fromAttachment: fromAttachment,
      pressedSince: _approvalLink.busy,
      reply: result.reply,
    );
    switch (action) {
      case ApprovalReplyApprove():
        _setNote(_CallNote(user: user));
        _spokenEcho = (
          approvalId: sentFor,
          text:
              '말로 승인했어요: ${current!.targetName} — ${current.approval.question}',
        );
        if (!await _approvalLink.decideByAi(true)) _spokenEcho = null;
      case ApprovalReplyReject():
        _setNote(_CallNote(user: user));
        await _approvalLink.decideByAi(false);
      case ApprovalReplyCondition():
        _toConditionField(text, approvalId: sentFor, byAi: true);
      case ApprovalReplySay(text: final answer, :final restore):
        _setNote(_CallNote(user: user, text: answer));
        if (restore) _restoreInput(text);
      case ApprovalReplyDrop(text: final answer):
        _setNote(answer == null ? null : _CallNote(text: answer));
    }
  }

  /// The sentence at the end of the slot card's condition field; [byAi] marks the approval (REQ-008).
  void _toConditionField(
    String text, {
    required String approvalId,
    required bool byAi,
  }) {
    if (_approvalLink.busy) {
      _setNote(_CallNote(user: text, text: SpokenApproveGate.busy.text));
      _restoreInput(text);
    } else if (_approvalLink.appendCondition(text)) {
      if (byAi) _aiConditionApprovals.add(approvalId);
      _setNote(_CallNote(user: text, text: '조건 칸에 옮겼어요. [승인]이나 [거절]을 눌러 주세요'));
    } else {
      _setNote(_CallNote(user: text, text: '조건 칸이 가득 찼어요'));
      _restoreInput(text);
    }
  }

  /// SPEC-SRV-002 REQ-006: a chip under the in-call note.
  Future<void> _onNoteChip(AskChip chip) async {
    final note = _note;
    final sentence = note?.sentence;
    if (note == null || sentence == null) return;
    switch (chip.kind) {
      case AskChipKind.guidance:
        final taskId = note.taskId;
        if (taskId == null) return;
        _setNote(const _CallNote(text: '통화에 전하는 중이에요', working: true));
        try {
          final delivery = await requestGuidance(ref, taskId, sentence);
          if (!mounted) return;
          if (delivery == GuidanceDelivery.sent) {
            _setNote(null);
            _chat.say(guidanceSentText);
          } else {
            _setNote(const _CallNote(text: guidanceQueuedText));
          }
        } catch (error) {
          final failure = guidanceFailure(error);
          _setNote(
            _CallNote(
              text: failure.text,
              chips: failure.retry
                  ? const [AskChip.guidance(), AskChip.newRequest()]
                  : const [],
              sentence: sentence,
              taskId: taskId,
            ),
          );
        }
      case AskChipKind.newRequest:
        _setNote(null);
        await _intake(sentence, spoken: false, withCall: false);
      default:
        return;
    }
  }

  /// REQ-022: each new assistant line and summary once, and each new pending card's header once.
  void _announceChat(ConversationState state) {
    if (!mounted) return;
    void say(String message) => SemanticsService.sendAnnouncement(
      View.of(context),
      message,
      TextDirection.ltr,
      assertiveness: Assertiveness.polite,
    );
    for (final entry in state.entries) {
      if (!_announcedEntries.add(entry.id)) continue;
      switch (entry) {
        case AssistantSaid(:final text):
          say(text);
        case Summary(:final text):
          say(text);
        default:
          break;
      }
    }
    final pending = state.pending;
    if (pending != null && pending.id != _announcedPending) {
      if (pendingHeader(pending) case final header?) say(header);
    }
    _announcedPending = pending?.id;
  }

  // OD-2 deviation (owner decision 2026-11-28): on Android the plugin may use the network recognizer
  // without telling the app, so the speech-service sentence is shown once, up front.
  bool _needsSpeechServiceNotice() =>
      defaultTargetPlatform == TargetPlatform.android &&
      !(ref
              .read(sharedPreferencesProvider)
              .getBool(androidSpeechServiceNoticeKey) ??
          false);

  void _acknowledgeSpeechServiceNotice() => ref
      .read(sharedPreferencesProvider)
      .setBool(androidSpeechServiceNoticeKey, true);

  @override
  void dispose() {
    if (_tabSelected) _releasePicks();
    _settleTimer?.cancel();
    _lookupSlow?.cancel();
    _stopLookup();
    _requests.removeListener(_onChatRequest);
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    _input.dispose();
    _approvalLink.dispose();
    _runLink.dispose();
    super.dispose();
  }

  // SPEC-CHAT-005 design.md §11.1: unsent picks go; the plugins' copies are cleaned once the file store is
  // idle (a copy in flight keeps its source) and only when no assistant screen is open again by then.
  // SPEC-CHAT-003: leaving the chat tab counts as closing the screen, coming back as opening it.
  void _releasePicks() {
    final picker = _picker;
    picker.openScreens -= 1;
    final files = _files;
    final leftover = List.of(_picked);
    _picked.clear();
    unawaited(() async {
      await files.discardPicked(leftover);
      await files.whenIdle();
      if (picker.openScreens == 0) await picker.clearTemporaryFiles();
    }());
  }

  /// REQ-007: the background (`paused`, `hidden`) ends dictation; `inactive` (the OS permission dialog) does not.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final front = _inFront(state);
    if (front != _foreground) {
      _foreground = front;
      _syncSettle();
    }
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _controller.cancel();
    }
  }

  AssistantPhase? _phase;
  String _announced = const AssistantState(AssistantPhase.idle).statusLabel;

  void _onState() {
    final next = _controller.value;
    _announce(next);
    final entering = next.isText && _phase != AssistantPhase.text;
    if (next.phase == AssistantPhase.listening &&
        _phase != AssistantPhase.listening) {
      _markSeenApproval();
    }
    _phase = next.phase;
    if (entering && next.words.isNotEmpty) _fill(next.words);
    setState(() {});
  }

  /// REQ-002 / REQ-014: one polite announcement per change of the status chip, never for partial words; the
  /// final sentence is read with the change to processing.
  void _announce(AssistantState state) {
    if (state.isText || state.statusLabel == _announced) return;
    _announced = state.statusLabel;
    final message = state.phase == AssistantPhase.processing
        ? '${state.statusLabel}. ${state.words}'
        : state.statusLabel;
    SemanticsService.sendAnnouncement(
      View.of(context),
      message,
      TextDirection.ltr,
    );
  }

  /// Replaces the input and puts the cursor at the end, so the user can keep typing.
  void _fill(String text) => setState(() {
    _input.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  });

  void _clearInput() {
    _input.clear();
    _seenGeneration = null;
    _seenApprovalSet = false;
    _seenApprovalId = null;
  }

  /// After a sentence was handled: a spoken one returns to text mode with an empty input (REQ-004); [restore]
  /// puts the sentence back (intake failed, the reminder sheet closed, a call was being placed) unless the user typed something new.
  void _finish({required bool spoken, String? restore}) {
    if (!mounted) return;
    if (spoken) _controller.keepAsText('');
    // Never overwrite what the user typed while the sentence was handled.
    if (restore != null && _input.text.trim().isEmpty) _fill(restore);
  }

  // @MX:ANCHOR: [AUTO] One path for spoken and typed sentences: commands for the pending card, then the
  // reminder sheet, the name form, intake and its branches.
  // @MX:REASON: SPEC-CHAT-001 REQ-004 .. REQ-006, REQ-016 — the reminder branch stays first, commands never
  // reach intake, and a sentence sent while a call is being placed changes nothing.
  // @MX:SPEC: SPEC-INTAKE-001 REQ-017, SPEC-CHAT-001 REQ-004
  Future<void> _submit(String text) async {
    final spoken = !_controller.value.isText;
    if (_contactsSettings) setState(() => _contactsSettings = false);
    // Sync audit 1 S1: a sentence finished while a send copies its attachments waits in the input.
    if (_attaching) {
      _finish(spoken: spoken, restore: text);
      return;
    }
    // SPEC-CHAT-002 REQ-005 .. REQ-007: an approval card in the slot comes first, before the user line.
    final queue = ref.read(chatApprovalQueueProvider);
    if (queue.firstOrNull case final head?) {
      _approvalSentence(
        text,
        spoken: spoken,
        head: head,
        queueLength: queue.length,
      );
      return;
    }
    // SPEC-AGENT-001 REQ-023: a step confirm in the slot answers a spoken approval through its own gate.
    if (_runLink.current case final focus?
        when deviceApprovalCommandFor(text) == DeviceApprovalCommand.approve) {
      _chat.said(text, spoken: spoken);
      _clearInput();
      await spokenRunApprove(ref, _runLink, focus, say: _chat.say);
      _finish(spoken: spoken);
      return;
    }
    final chat = _chat;
    final state = ref.read(conversationProvider);
    final seen = _seenGeneration;
    if (_note != null) _setNote(null);
    chat.said(text, spoken: spoken);
    // REQ-004 / REQ-010: while a request is interpreted, a second sentence (a dictation that ends now)
    // changes nothing; it goes back into the input, as while a call is being placed. What the user typed
    // meanwhile stays (_finish restores only into an empty input).
    if (_sending) {
      chat.say(_interpretingText);
      _finish(spoken: spoken, restore: text);
      return;
    }
    _clearInput();
    final pending = state.pending;
    final handle = _handle;
    // REQ-019: anything sent keeps a place card from picking by itself.
    handle?.userActed();
    final command = chatCommandFor(
      text,
      pending == null
          ? null
          : ChatPrompt(
              kind: pending.promptKind,
              sending: state.sending,
              candidates: handle?.candidates,
              generation: handle?.generation ?? 0,
              seenGeneration: seen,
              scheduleMode: pending is ConfirmPrompt && pending.scheduleMode,
            ),
      // SPEC-CHAT-002 REQ-009: "끊어" is answered by whether a chat task is on a call.
      liveCall: ref.read(chatLiveCallProvider),
      // SPEC-SRV-002 REQ-012: a new server answers "승인해" with no approval card itself.
      serverAnswersApproval:
          currentServerInfo(ref)?.has('approval_reply') ?? false,
    );
    switch (command) {
      case ChatAsk(:final reason, text: final answer):
        chat.say(answer);
        _finish(
          spoken: spoken,
          restore: reason == ChatAskReason.sending ? text : null,
        );
        return;
      case NotACommand():
        break;
      default:
        if (handle?.apply(command) case final answer?) chat.say(answer);
        _finish(spoken: spoken);
        return;
    }
    final askedBack = _askedBack;
    _dropIntentSlot();
    // SPEC-INTENT-001 REQ-006: a server that reads intent may answer for the card in the slot, so the card
    // stays until its answer; a countdown stops now, without waiting (AC-006b).
    final intentServer = currentServerInfo(ref)?.has('intent') ?? false;
    if (intentServer) {
      if (pending is CountdownPrompt) handle?.pause();
    } else {
      _closeForNewRequest();
      // SPEC-ROUTINE-001 REQ-017 with SPEC-CHAT-003 REQ-021: on an older server (REQ-009) a reminder request
      // opens the form card by the device rule; nothing goes to the server until [저장].
      if (_openReminderByRule(text)) {
        _finish(spoken: spoken);
        return;
      }
    }
    // SPEC-WEB-001 screen check 1 (finding 1): the name is asked where a call is set up (_needsName), not
    // here, so a lookup or a web-only run goes on without it.
    await _intake(text, spoken: spoken, before: state, askedBack: askedBack);
  }

  /// SPEC-CHAT-003 REQ-021 / OD-4: a new request closes an unsaved reminder form and the waiting card; a
  /// countdown stops without calling. Nothing is made.
  void _closeForNewRequest() {
    _dropRoutineForm();
    _chat.moveOn();
  }

  /// The device reminder rule; on a server that reads intent it runs only as the fallback (REQ-009, REQ-022).
  bool _openReminderByRule(String text) {
    final draft = ref.read(reminderRuleProvider)(text);
    if (draft == null) return false;
    _openRoutineForm(
      ChatRoutineFormRequest(
        title: draft.title,
        schedule: draft.schedule,
        openUrl: draft.openUrl,
      ),
    );
    return true;
  }

  /// SPEC-INTENT-001 REQ-001: the conversation before this sentence, the card in the slot and the open tasks.
  ///
  /// SPEC-SRV-002 REQ-005: with [withCall], a live chat call goes along as `pending.call` (and no card is inCall).
  Map<String, Object?> _intakeContext(
    ConversationState before,
    String? askedBack, {
    bool withCall = true,
    String? attachmentNotes,
    List<String> attachmentPhones = const [],
  }) {
    final pending = before.pending;
    final kind = _routineForm != null
        ? PendingCardKind.reminderForm
        : switch (pending?.promptKind) {
            ChatPromptKind.confirm => PendingCardKind.confirm,
            ChatPromptKind.countdown => PendingCardKind.countdown,
            ChatPromptKind.places => PendingCardKind.placeChoice,
            ChatPromptKind.profile => PendingCardKind.nameForm,
            ChatPromptKind.contactPick || null => PendingCardKind.none,
          };
    final entries = [
      ...before.entries,
      // The ask-back line is screen memory only, but it is what the next sentence answers.
      if (askedBack != null)
        AssistantSaid(
          id: 'asked-back',
          createdAt: ref.read(clockProvider)(),
          text: askedBack,
        ),
    ];
    final tasks = ref.read(taskListProvider).value ?? const <CallTask>[];
    final choice = withCall
        ? pendingFor(
            approvalHead: null,
            requestCard: kind,
            tasks: tasks,
            chatTaskIds: chatTaskIdsOf(ref.read(conversationProvider).entries),
            callGuidanceEnabled:
                currentServerInfo(ref)?.has('call_guidance') ?? false,
          )
        : IntakePendingChoice(kind);
    // SPEC-MEM-001 REQ-001: the 10-item window with result lines and the carry line, only toward a server that
    // lists conversation_context (otherwise the body of before, REQ-019).
    final conversation = ref.read(conversationContextEnabledProvider);
    return intakeContextFor(
      conversation: conversation,
      carry: conversation ? _carryToSend(entries) : null,
      entries: entries,
      pendingCard: choice.card,
      placeNames: [
        if (pending is PlacesPrompt)
          for (final c in _handle?.candidates ?? const <ChatCandidate>[])
            c.name,
      ],
      tasks: tasks,
      call: choice.call,
      // SPEC-SRV-002 REQ-020/021: the reading's notes, and the flow mark from the stored conversation.
      attachmentNotes: attachmentNotes,
      attachmentPhones: attachmentPhones,
      fromAttachment: _attachmentFlowNow(),
      // SPEC-AGENT-001 REQ-021: only while the server lists agent_runs.
      agentRuns: ref.read(agentRunsEnabledProvider),
      // SPEC-INTG-002 REQ-011: only to a server that lists mail_read.
      mailConnected: mailConnectedForIntake(ref),
      // SPEC-MEM-001 design.md §3.1: the saved facts, only toward a server that lists memory and while memory
      // is on (otherwise no key at all, REQ-019).
      memory: ref.read(memoryFeatureProvider)
          ? memoryForIntake(ref.read(memoryProvider))
          : null,
    );
  }

  /// SPEC-MEM-001 REQ-007: the stored carry line while its source sentence is still in [entries]; once that
  /// sentence was deleted (one, a day, all, retention) the line is deleted here and never sent.
  ConversationCarry? _carryToSend(List<ChatEntry> entries) {
    final store = ref.read(chatCarryStoreProvider);
    final stored = store.read();
    final send = carryToSend(stored, entries);
    if (stored != null && send == null) store.clear();
    return send;
  }

  /// SPEC-MEM-001 design.md §2.3: the answer's carry replaces the stored line (null clears it); an answer without
  /// the key leaves it alone. The line belongs to the newest sentence the user sent.
  void _keepCarry(IntakeResult result) {
    if (!result.carryServed) return;
    final store = ref.read(chatCarryStoreProvider);
    final source = ref
        .read(conversationProvider)
        .entries
        .whereType<UserSaid>()
        .lastOrNull;
    final carry = result.carry == null || source == null
        ? null
        : ConversationCarry.of(
            result.carry!,
            sourceEntryId: source.id,
            updatedAt: ref.read(clockProvider)(),
          );
    carry == null ? store.clear() : store.write(carry);
  }

  /// Intake and the branch (REQ-006).
  Future<void> _intake(
    String text, {
    required bool spoken,
    ConversationState? before,
    String? askedBack,
    bool withCall = true,
    String? attachmentNotes,
    List<String> attachmentPhones = const [],
  }) async {
    final chat = _chat;
    setState(() => _sending = true);
    chat.working();
    final context = _intakeContext(
      before ?? ref.read(conversationProvider),
      askedBack,
      withCall: withCall,
      attachmentNotes: attachmentNotes,
      attachmentPhones: attachmentPhones,
    );
    // SPEC-SRV-002 REQ-006: the live call the sentence went with, if any.
    final callTaskId = switch (context['pending']) {
      {'call': {'taskId': final String id}} => id,
      _ => null,
    };
    final outcome = await requestIntakeResult(ref, text, context: context);
    final result = outcome.result;
    // SPEC-AUTOPILOT-001 REQ-004: only a heuristic draft depends on the server kind, so only then wait
    // (at most 2 s) for `/v1/config`; unknown reads as "not a practice server".
    final auto =
        mounted &&
        result != null &&
        ref.read(settingsProvider).callStartMode == CallStartMode.auto;
    // SPEC-SRV-001 REQ-011: the person branch needs `intake_target`; the already-read server info is enough
    // (an unknown server keeps today's flow). REQ-012: the call-time branch does not (see _targetBranch).
    final server = auto && result.draft.source == IntakeSource.heuristic
        ? await serverInfoWithin(ref, const Duration(seconds: 2))
        : null;
    final targetAware =
        (server ?? currentServerInfo(ref))?.has('intake_target') ?? false;
    chat.doneWorking();
    // Closed meanwhile: nothing opens, so no countdown starts unseen.
    if (!mounted) return;
    setState(() => _sending = false);
    if (result == null) {
      // SPEC-INTENT-001 REQ-009: offline, the card goes, and a reminder sentence still opens the form.
      if (currentServerInfo(ref)?.has('intent') ?? false) {
        _closeForNewRequest();
        if (_openReminderByRule(text)) {
          _finish(spoken: spoken);
          return;
        }
      }
      chat.say(outcome.error ?? describeError(Exception()));
      _finish(spoken: spoken, restore: text);
      return;
    }
    _finish(spoken: spoken);
    // SPEC-MEM-001 design.md §2.3 / §3.4: the carry line, and what a run made from this answer takes along.
    final conversation = ref.read(conversationContextEnabledProvider);
    if (conversation) _keepCarry(result);
    final runContext = conversation
        ? <String, Object?>{
            'history': ?context['history'],
            // The line this answer wrote, or (an answer without the key) the line that went with it.
            'carry': ?(result.carryServed ? result.carry : context['carry']),
          }
        : null;
    // SPEC-SRV-001 REQ-018: the request's spans, for the user's bubble; screen memory only.
    ref
        .read(chatIntakeEntitiesProvider.notifier)
        .remember(text, result.entities);
    // SPEC-MEM-001 REQ-010 (OD-8, OD-10): the saved facts this answer used ride on its draft as "기억" lines, so
    // the confirm card, the lookup answer and the run card show each one; a run takes only these.
    final memoryOn = ref.read(memoryFeatureProvider);
    final used = memoryOn
        ? memoryUsedItems(ref.read(memoryProvider), result.memoryUsed)
        : const <MemoryItem>[];
    if (used.isNotEmpty) {
      ref.read(memoryProvider.notifier).markUsed([for (final i in used) i.id]);
    }
    final routed = memoryOn && (used.isNotEmpty || result.placeSearchHold)
        ? result.withDraft(
            result.draft.withMemory(
              lines: [for (final i in used) i.text],
              placeSearchHeld: result.placeSearchHold,
            ),
          )
        : result;
    if (result.hasIntent) {
      await _route(
        text,
        routed,
        auto: auto,
        server: server,
        targetAware: targetAware,
        callTaskId: callTaskId,
        runContext: runContext,
        runMemory: used,
      );
    } else {
      await _callFlow(
        text,
        routed,
        auto: auto,
        server: server,
        targetAware: targetAware,
      );
    }
    if (memoryOn && mounted) _memoryAnswer(result);
  }

  // @MX:NOTE: [AUTO] SPEC-MEM-001 design.md §5.2 (OD-3 (A)): the server's gate already decided told vs noticed and
  // refused the sensitive; the app saves a told fact at once (the store re-checks the rules), shows a noticed one as
  // a one-tap suggestion, and never guesses a fact from the sentence itself (AI-first).
  // @MX:SPEC: SPEC-MEM-001 REQ-011, REQ-012, REQ-013
  /// The memory line under whatever the sentence started: read-back, suggestion, refusal, full or off.
  void _memoryAnswer(IntakeResult result) {
    final chat = _chat;
    if (result.memoryRefused) {
      chat.memoryNote(MemoryNoteKind.refused);
      return;
    }
    final candidate = result.memoryCandidate;
    final category = MemoryCategory.parse(candidate?.category);
    if (candidate == null || category == null) return;
    final state = ref.read(memoryProvider);
    final told = candidate.kind == 'told';
    if (!state.enabled) {
      // OD-5 (A): nothing is suggested while memory is off; a request to remember says it is off.
      if (told) chat.memoryNote(MemoryNoteKind.off);
      return;
    }
    final text = candidate.text.trim();
    final same = state.items.where((i) => i.text == text).firstOrNull;
    if (!told) {
      if (same == null) {
        chat.memoryNote(
          MemoryNoteKind.suggested,
          text: text,
          category: category,
        );
      }
      return;
    }
    if (same != null) {
      chat.memoryNote(
        MemoryNoteKind.saved,
        text: same.text,
        memoryId: same.id,
        category: same.category,
      );
      return;
    }
    _memorySaveLine(
      ref
          .read(memoryProvider.notifier)
          .add(category, text, source: MemorySource.told),
      category,
    );
  }

  /// The line a save attempt ends with; null when nothing was said (the read-back of a tap replaces its line).
  void _memorySaveLine(MemoryChange change, MemoryCategory category) {
    switch (change) {
      case MemorySaved(:final item):
        _chat.memoryNote(
          MemoryNoteKind.saved,
          text: item.text,
          memoryId: item.id,
          category: category,
        );
      case MemoryRejected(reason: MemoryRejection.full):
        _chat.memoryNote(MemoryNoteKind.full);
      case MemoryRejected(reason: MemoryRejection.sensitive):
        _chat.memoryNote(MemoryNoteKind.refused);
      case MemoryRejected():
        break;
    }
  }

  /// [기억하기] on a suggestion: saved now (the store checks again), and the line becomes the read-back.
  void _saveSuggested(MemoryNote note) {
    final category = note.category ?? MemoryCategory.about_me;
    final change = ref
        .read(memoryProvider.notifier)
        .add(category, note.text, source: MemorySource.noticed);
    if (change case MemorySaved(:final item)) {
      _chat.memoryNoteSaved(note, item.id, item.text);
    } else {
      _memorySaveLine(change, category);
    }
  }

  // @MX:ANCHOR: [AUTO] The screen side of the intent table: only CallRoute reaches the call flow.
  // @MX:REASON: REQ-003, REQ-011 — every other branch shows a line, chips, a form, a task or an answer; an AI card
  // action goes through the card's own command, so `start` at most (re)opens a countdown.
  // @MX:SPEC: SPEC-INTENT-001 REQ-003
  Future<void> _route(
    String text,
    IntakeResult result, {
    required bool auto,
    required ServerInfo? server,
    required bool targetAware,
    String? callTaskId,
    Map<String, Object?>? runContext,
    List<MemoryItem> runMemory = const [],
  }) async {
    final chat = _chat;
    final info = server ?? currentServerInfo(ref);
    final route = routeFor(
      result,
      lookupEnabled: info?.has('lookup') ?? false,
      inCall: callTaskId != null,
      emptySentence: text.trim().isEmpty,
      runsEnabled: ref.read(agentRunsEnabledProvider),
    );
    final pendingKind = ref.read(conversationProvider).pending?.promptKind;
    // SPEC-SRV-002 REQ-006 (audit 2 N5): the call-side answers leave the request card (and a paused countdown).
    final callSide =
        route is CallGuidanceRoute ||
        route is CallChoiceRoute ||
        route is CallHangupRoute ||
        route is NothingRoute;
    if (route is! CardActionRoute && !callSide) _closeForNewRequest();
    switch (route) {
      case CallGuidanceRoute():
        _setNote(
          _CallNote(
            text: guidanceAskText(text),
            chips: const [AskChip.guidance(), AskChip.newRequest()],
            sentence: text,
            taskId: callTaskId,
          ),
        );
      case CallChoiceRoute():
        _setNote(
          _CallNote(
            text: guidanceChoiceText,
            chips: const [AskChip.guidance(), AskChip.newRequest()],
            sentence: text,
            taskId: callTaskId,
          ),
        );
      case CallHangupRoute():
        chat.say(callHangupText);
      case NothingRoute():
        break;
      case CallRoute(:final allowAuto, :final candidateIndex):
        if (candidateIndex != null) {
          if (_answerCandidate(candidateIndex) case final candidate?) {
            _callCandidate(
              candidate,
              goal: result.draft.goal,
              memoryLines: result.draft.memoryLines,
            );
            return;
          }
        }
        await _callFlow(
          text,
          result,
          auto: auto && allowAuto,
          server: server,
          targetAware: targetAware,
        );
      case AskRoute(:final question, :final chips):
        _askedBack = question;
        _showIntentSlot(
          _IntentSlot(question, chips: chips, result: result, sentence: text),
        );
      case LookupRoute(:final query, :final kind):
        await _lookup(query ?? text, kind, result: result, sentence: text);
      case MailLookupRoute(:final query):
        await _mailLookup(text, query);
      case MailNotConnectedRoute(:final reply):
        _showMailCard(MailCardState(_mailNotConnectedStage(), text: reply));
      case ReminderRoute(:final draft):
        _openRoutineForm(
          ChatRoutineFormRequest(
            title: draft?.title ?? '',
            schedule: draft?.schedule,
          ),
        );
      case CardActionRoute(:final action)
          when (action.kind == CardActionKind.start ||
                  action.kind == CardActionKind.pick) &&
              _attachmentFlowNow():
        // SPEC-SRV-002 REQ-021 (b): text read from an attachment never starts a card or picks a place.
        chat.say(
          action.kind == CardActionKind.start
              ? '카드의 버튼으로 시작해 주세요'
              : '후보를 눌러 골라 주세요',
        );
      case CardActionRoute(:final action):
        // AC-006d: an action for another kind of card changes nothing.
        final command = commandForCard(action, pendingKind);
        if (command == null) return;
        if (_handle?.apply(command) case final answer?) chat.say(answer);
      case TaskRoute(:final taskId, :final button):
        if (taskId != null) {
          await showTaskInChatFrom(ref, taskId);
          chat.say('이 업무는 카드의 [$button]로 바꿀 수 있어요');
        } else {
          chat.say('어느 업무인지 찾지 못했어요');
          if (mounted) await openTaskListInChat(context, ref);
        }
      case ChitchatRoute(:final reply):
        chat.say(reply);
      case RunRoute(:final request):
        // SPEC-AGENT-001 REQ-021: the sentence becomes a run; its card shows the plan. SPEC-MEM-001 REQ-002: made
        // from the server's stand-alone request when there is one, with the sentence and the context along.
        await startRun(
          ref,
          chat,
          text,
          // REQ-019: an older server's body never changes, whatever the answer carried.
          request: runContext == null ? null : request,
          context: runContext,
          // SPEC-MEM-001 design.md §3.4: only the facts this answer used.
          memory: runMemory,
        );
      case NoAiRoute():
        // REQ-022: a reminder can still be made on the device.
        if (_openReminderByRule(text)) return;
        _showIntentSlot(
          _IntentSlot(
            route.text,
            chips: route.chips,
            result: result,
            sentence: text,
          ),
        );
    }
  }

  /// A chip under the ask-back, failure or no-AI line.
  Future<void> _onIntentChip(AskChip chip) async {
    final slot = _intentSlot;
    if (slot == null) return;
    _dropIntentSlot();
    switch (chip.kind) {
      case AskChipKind.text:
        await _submit(chip.text);
      case AskChipKind.call || AskChipKind.entrust:
        // REQ-004: the same interpretation's draft, on the confirm card only (no countdown).
        final result = slot.result;
        if (result == null) return;
        await _callFlow(
          slot.sentence ?? '',
          result,
          auto: false,
          server: null,
          targetAware: currentServerInfo(ref)?.has('intake_target') ?? false,
        );
      case AskChipKind.search:
        await _lookup(
          slot.result?.lookupQuery ?? slot.sentence ?? '',
          LookupKind.lookup,
          result: slot.result,
          sentence: slot.sentence,
        );
      case AskChipKind.retry:
        if (slot.sentence case final sentence?) {
          // SPEC-SRV-002 REQ-022: inside the attachment flow, the same notes again (nothing is read again).
          final attached = _attachmentFlowNow() ? _lastAttachment : null;
          await _intake(
            sentence,
            spoken: false,
            attachmentNotes: attached?.notes,
            attachmentPhones: attached?.phones ?? const [],
          );
        }
      // SPEC-SRV-002: these chips live on the in-call note only (_onNoteChip).
      case AskChipKind.guidance || AskChipKind.newRequest:
        return;
    }
  }

  static const _lookupFailedText = '지금은 알아보기를 할 수 없어요. 잠시 뒤 다시 시도해 주세요';

  // @MX:WARN: [AUTO] A 50 s request with a 10 s slow-line timer and a stop trigger.
  // @MX:REASON: REQ-012, REQ-016 — [그만 찾기] and a closed screen both drop a late answer; no failure ever opens
  // the call flow by itself.
  /// REQ-012: "찾는 중이에요" with [그만 찾기], then the answer block, or a failure line with [전화로 알아보기].
  Future<void> _lookup(
    String query,
    LookupKind kind, {
    IntakeResult? result,
    String? sentence,
  }) async {
    final chips = [if (result != null) const AskChip.call()];
    final info = currentServerInfo(ref);
    if (!(info?.has('lookup') ?? false)) {
      // REQ-016: a server without the feature; sync audit 1 N3: an AI server says only lookup is off.
      _showIntentSlot(
        _IntentSlot(
          info?.brain == 'openai' ? lookupOffText : noAiText,
          chips: chips,
          result: result,
          sentence: sentence,
        ),
      );
      return;
    }
    // Sync audit 1 S1: a query dropped for a person's name is asked again, never replaced by the sentence.
    if (result?.lookupQueryDropped != null) {
      _askedBack = personNameAskText;
      _showIntentSlot(const _IntentSlot(personNameAskText));
      return;
    }
    final stop = Completer<void>();
    _lookupStop = stop;
    _showIntentSlot(const _IntentSlot('찾는 중이에요', working: true, stop: true));
    _lookupSlow?.cancel();
    _lookupSlow = Timer(const Duration(seconds: 10), () {
      if (mounted && identical(_lookupStop, stop)) {
        _showIntentSlot(
          const _IntentSlot('조금 더 걸리고 있어요', working: true, stop: true),
        );
      }
    });
    final outcome = await requestLookup(
      ref,
      query,
      kind,
      abortTrigger: stop.future,
      // Sync audit 1 S1: the server masks these names out of the query before any search.
      personNames: personNamesFor(ref.read(taskListProvider).value ?? const []),
    );
    _lookupSlow?.cancel();
    final stopped = stop.isCompleted;
    if (!mounted) return;
    if (identical(_lookupStop, stop)) _lookupStop = null;
    // A late answer after [그만 찾기] or after another sentence took the slot is dropped.
    if (stopped) {
      _showIntentSlot(
        _IntentSlot(
          '찾기를 멈췄어요',
          chips: chips,
          result: result,
          sentence: sentence,
        ),
      );
      return;
    }
    if (_intentSlot?.working != true) return;
    switch (outcome) {
      case LookupAnswered(result: final answer) when answer.limitReached:
        _showIntentSlot(
          _IntentSlot(
            '오늘 알아보기 횟수를 다 썼어요',
            chips: chips,
            result: result,
            sentence: sentence,
          ),
        );
      case LookupAnswered(result: final answer):
        _dropIntentSlot();
        // REQ-015: the question stays with the block as the goal of a later [전화로 물어보기].
        // SPEC-MEM-001 OD-10: a "기억" line for each saved fact the query used.
        _chat.lookupAnswered(
          answer.copyWith(question: query),
          memoryLines: result?.draft.memoryLines ?? const [],
        );
      case LookupNotAnswered():
        _showIntentSlot(
          _IntentSlot(
            _lookupFailedText,
            chips: chips,
            result: result,
            sentence: sentence,
          ),
        );
    }
  }

  /// REQ-015: every chip goes through a confirm step or the map; nothing starts a call by itself.
  Future<void> _onLookupAction(
    LookupActionKind kind,
    LookupCandidate candidate,
    LookupResult result,
  ) async {
    _dropIntentSlot();
    switch (kind) {
      case LookupActionKind.callAsk:
        _callCandidate(
          candidate,
          goal: result.question ?? '${candidate.name}에 문의',
        );
      case LookupActionKind.bookingCall:
        _callCandidate(candidate, goal: '예약 문의');
      case LookupActionKind.openMap:
        await openPlaceInMap(
          ref,
          Place(id: '', name: candidate.name, address: candidate.address),
          PlaceSearchSource.unknown,
        );
    }
  }

  void _stopLookup() {
    final stop = _lookupStop;
    if (stop == null || stop.isCompleted) return;
    stop.complete();
  }

  /// The candidate [index] of the newest answer block (REQ-001: the one the server saw).
  LookupCandidate? _answerCandidate(int index) {
    for (final entry in ref.read(conversationProvider).entries.reversed) {
      if (entry is LookupAnswer) {
        final candidates = entry.result.candidates;
        return index < candidates.length ? candidates[index] : null;
      }
    }
    return null;
  }

  /// REQ-015: a candidate's call goes through the confirm card (with its number) or the place list (by its
  /// name); never a countdown, never an automatic pick.
  void _callCandidate(
    LookupCandidate candidate, {
    required String goal,
    List<String> memoryLines = const [],
  }) {
    if (_needsName(
      candidate.name,
      () => _callCandidate(candidate, goal: goal, memoryLines: memoryLines),
    )) {
      return;
    }
    final draft = PlanDraft(
      targetName: candidate.name,
      phoneNumber: candidate.phone,
      goal: goal,
      phoneSource: candidate.phone == null ? null : PhoneSource.search,
      targetKind: TargetKind.business,
      memoryLines: memoryLines,
    );
    if (candidate.phone != null) {
      _chat.openConfirm(draft);
      return;
    }
    _chat.show(
      (id, at) => PlacesPrompt(
        id: id,
        createdAt: at,
        start: PlaceSearchStart(
          draft: draft,
          requestText: candidate.name,
          keyword: candidate.name,
          nearby: false,
          targetKind: TargetKind.business,
        ),
        autoPick: false,
      ),
    );
  }

  /// What [저장하고 계속] on the name form goes on with; the sentence's intake again when unset (a stored form).
  Future<void> Function()? _afterName;

  /// SPEC-CHAT-001 REQ-005, moved by SPEC-WEB-001 screen check 1 (finding 1): every way to a call card asks for
  /// the caller's name first when there is none, and [then] continues once it is saved. Other requests never ask.
  bool _needsName(String text, FutureOr<void> Function() then) {
    if (ref.read(settingsProvider).hasProfile) return false;
    _closeForNewRequest();
    _afterName = () async => then();
    _chat.show((id, at) => ProfilePrompt(id: id, createdAt: at, text: text));
    return true;
  }

  Future<void> _nameSaved(String text) async {
    final then = _afterName;
    _afterName = null;
    if (then != null) return then();
    return _intake(text, spoken: false);
  }

  /// Today's call flow: the person and call-time branches, the countdown, place selection or the confirm card.
  Future<void> _callFlow(
    String text,
    IntakeResult result, {
    required bool auto,
    required ServerInfo? server,
    required bool targetAware,
  }) async {
    final chat = _chat;
    if (_needsName(
      text,
      () => _callFlow(
        text,
        result,
        auto: auto,
        server: server,
        targetAware: targetAware,
      ),
    )) {
      return;
    }
    if (await _targetBranch(text, result, targetAware: targetAware)) return;
    if (!mounted) return;
    // @MX:ANCHOR: [AUTO] The one attachment-flow gate every path to a countdown or an automatic pick passes.
    // @MX:REASON: SPEC-SRV-002 REQ-021 — CallRoute, the old-server path, the ask chips [전화]/[맡기기] and the lookup
    // failure chip all come here; it is computed here from the stored conversation, never passed in or read
    // from the server answer, so text read from an attachment only ever opens a card the user confirms.
    // @MX:SPEC: SPEC-SRV-002 REQ-021
    if (_attachmentFlowNow()) {
      final draft = result.draft.asFromAttachment();
      if (placeSearchStartFor(text, result) case final start?) {
        chat.show(
          (id, at) => PlacesPrompt(
            id: id,
            createdAt: at,
            start: PlaceSearchStart(
              draft: draft,
              requestText: start.requestText,
              keyword: start.keyword,
              nearby: start.nearby,
              keywordFrom: start.keywordFrom,
              targetKind: start.targetKind,
              scheduled: start.scheduled,
              scheduleMode: start.scheduleMode,
              callAt: start.callAt,
            ),
            autoPick: false,
          ),
        );
      } else {
        chat.show(
          (id, at) => ConfirmPrompt(
            id: id,
            createdAt: at,
            draft: draft,
            targetKind: result.targetKind,
          ),
        );
      }
      return;
    }
    // SPEC-MEM-001 OD-8 (A): a draft that used saved facts never starts by itself — the confirm card shows them.
    final usedMemory = result.draft.memoryLines.isNotEmpty;
    if (auto && !usedMemory && autoDialReady(result, server)) {
      chat.show(
        (id, at) => CountdownPrompt(
          id: id,
          createdAt: at,
          start: AutoDialStart(
            draft: result.draft,
            origin: AutoDialOrigin.intake,
            targetKind: result.targetKind,
          ),
        ),
      );
      return;
    }
    // SPEC-PLACE-001 REQ-009: no number and not blocked → choose a place first.
    if (placeSearchStartFor(text, result) case final start?) {
      chat.show(
        (id, at) => PlacesPrompt(
          id: id,
          createdAt: at,
          start: start,
          autoPick:
              ref.read(settingsProvider).callStartMode == CallStartMode.auto &&
              !usedMemory,
        ),
      );
    } else {
      chat.show(
        (id, at) => ConfirmPrompt(
          id: id,
          createdAt: at,
          draft: result.draft,
          targetKind: result.targetKind,
        ),
      );
    }
  }

  // @MX:NOTE: [AUTO] design.md §2.6 order: a blocked number keeps today's flow; the call-time signal comes before
  // every automatic start (REQ-012, OD-6 (A)); a person without a number is asked for it (REQ-011).
  // The call-time signal is honoured whatever `/v1/config` says: only a new server sends `callAt`/`callAtRequested`,
  // so a late or failed config read must not let it auto-start (sync audit 1 S1). The person branch alone needs
  // `intake_target` ([targetAware]).
  // @MX:SPEC: SPEC-SRV-001 REQ-011, REQ-012
  /// Handles the person and call-time branches; false leaves today's flow.
  Future<bool> _targetBranch(
    String text,
    IntakeResult result, {
    required bool targetAware,
  }) async {
    final draft = result.draft;
    if (draft.numberBlocked) return false;
    final person =
        targetAware &&
        result.targetKind == TargetKind.person &&
        draft.phoneNumber == null;
    final chat = _chat;
    // SPEC-SCHED-001 REQ-014/023: a server that lists scheduled_calls gets the schedule card; the time is the
    // server's callAt only (no text rule here).
    var info = currentServerInfo(ref);
    if (result.scheduled && info == null) {
      info = await serverInfoWithin(ref, const Duration(seconds: 2));
      if (!mounted) return true;
    }
    final scheduleAware = info?.has('scheduled_calls') ?? false;
    if (result.scheduled && scheduleAware) {
      final callAt = result.callAt;
      final now = ref.read(clockProvider)();
      chat.say(
        callAt == null
            ? '언제 걸지 골라 주세요'
            : '${scheduledLabel(callAt, now: now)}에 걸게요. 확인하고 예약해 주세요',
      );
      if (draft.phoneNumber == null && !person) {
        if (placeSearchStartFor(text, result) case final start?) {
          chat.show(
            (id, at) => PlacesPrompt(
              id: id,
              createdAt: at,
              start: start.forSchedule(callAt),
              autoPick: false,
            ),
          );
          return true;
        }
      }
      if (person) {
        await _personNumber(result, scheduleMode: true, callAt: callAt);
        return true;
      }
      chat.show(
        (id, at) => ConfirmPrompt(
          id: id,
          createdAt: at,
          draft: draft,
          scheduleMode: true,
          callAt: callAt,
          targetKind: result.targetKind,
        ),
      );
      return true;
    }
    if (result.scheduled) {
      // SPEC-SRV-001 REQ-012: an older server cannot schedule.
      chat.say('정한 시각에 거는 전화는 아직 못 해요. 지금 걸려면 확인하고 시작해 주세요');
      if (draft.phoneNumber == null && !person) {
        if (placeSearchStartFor(text, result) case final start?) {
          chat.show(
            (id, at) => PlacesPrompt(
              id: id,
              createdAt: at,
              start: start,
              autoPick: false,
            ),
          );
          return true;
        }
      }
      if (person) {
        await _personNumber(result);
        return true;
      }
      chat.show(
        (id, at) => ConfirmPrompt(
          id: id,
          createdAt: at,
          draft: draft,
          targetKind: result.targetKind,
        ),
      );
      return true;
    }
    if (person) {
      await _personNumber(result);
      return true;
    }
    return false;
  }

  // @MX:NOTE: [AUTO] SPEC-SCHED-001 REQ-020..022 (OD-6 (A)): the names come from the server AI's contactQueries;
  // the device list is matched in memory and dropped; only the picked number goes on into the draft.
  // @MX:SPEC: SPEC-SCHED-001
  /// A person without a number: the device contacts first (iOS/Android, with consent), else the question.
  Future<void> _personNumber(
    IntakeResult result, {
    bool scheduleMode = false,
    DateTime? callAt,
  }) async {
    final chat = _chat;
    final draft = result.draft;
    final port = ref.read(contactsPortProvider);
    void ask({bool settings = false}) {
      chat.say(askNumberLine(draft));
      if (settings) setState(() => _contactsSettings = true);
      chat.show(
        (id, at) => ConfirmPrompt(
          id: id,
          createdAt: at,
          draft: draft,
          focusNumber: true,
          scheduleMode: scheduleMode,
          callAt: callAt,
          targetKind: result.targetKind,
        ),
      );
    }

    // SPEC-INTG-001 REQ-005: contacts turned off on the connections screen are not read at all.
    if (!contactsEnabled(ref)) return ask();
    // REQ-021: a missing plugin or any platform error means "ask for the number", never an exception.
    List<DeviceContact> contacts;
    try {
      var permission = await port.permission();
      if (!mounted) return;
      if (permission == ContactsPermission.notAsked) {
        if (ref.read(contactsConsentDeclinedProvider)) return ask();
        final allowed = await showContactsConsentSheet(context);
        if (!mounted) return;
        if (!allowed) {
          ref.read(contactsConsentDeclinedProvider.notifier).decline();
          return ask();
        }
        // SPEC-INTG-001 sync audit 1 N1: the connections screen will not ask again.
        await recordContactsConsent(ref);
        if (!mounted) return;
        permission = await port.request();
        if (!mounted) return;
      }
      switch (permission) {
        case ContactsPermission.granted:
          break;
        case ContactsPermission.permanentlyDenied:
          return ask(settings: true);
        case ContactsPermission.denied ||
            ContactsPermission.notAsked ||
            ContactsPermission.unsupported:
          return ask();
      }
      contacts = await port.readAll();
    } catch (_) {
      if (mounted) ask();
      return;
    }
    if (!mounted) return;
    final name = draft.targetName?.trim() ?? '';
    final queries =
        result.contactQueries ?? (name.isEmpty ? const <String>[] : [name]);
    final found = matchContacts(queries, contacts);
    switch (found) {
      case []:
        ask();
      case [final only]:
        chat.say('연락처에서 ${withObjectParticleKo(only.displayName)} 찾았어요');
        chat.show(
          (id, at) => ConfirmPrompt(
            id: id,
            createdAt: at,
            draft: draftWithContactNumber(draft, only.phone),
            scheduleMode: scheduleMode,
            callAt: callAt,
            targetKind: result.targetKind,
          ),
        );
      default:
        chat.show(
          (id, at) => ContactPickPrompt(
            id: id,
            createdAt: at,
            draft: draft,
            candidates: found,
            scheduleMode: scheduleMode,
            callAt: callAt,
            targetKind: result.targetKind,
          ),
        );
    }
  }

  /// REQ-021: [설정 열기] under the number question after a permanent refusal; cleared by the next request.
  bool _contactsSettings = false;

  void _sendTyped() {
    final text = _input.text.trim();
    if (_canSend) _submit(text);
  }

  /// The conversation's input changed: a countdown pauses and a place card keeps its list (REQ-011, REQ-019).
  void _inputChanged() {
    _handle?.pause();
    _handle?.userActed();
    if (_input.text.isNotEmpty) {
      _seenGeneration ??= _handle?.generation;
      _markSeenApproval();
    }
    if (_input.text.isEmpty) {
      _seenGeneration = null;
      _seenApprovalSet = false;
      _seenApprovalId = null;
    }
    setState(() {});
  }

  /// The conversation's microphone: listening pauses a countdown first (REQ-011).
  Future<void> _mic() async {
    final phase = _controller.value.phase;
    if (phase == AssistantPhase.listening) {
      await _controller.finishSpeaking();
      return;
    }
    // Listening alone does not count as acting on a place list (REQ-019 lists typing and commands): a
    // countdown it opens starts paused instead (REQ-011).
    _handle?.pause();
    _seenGeneration ??= _handle?.generation;
    _markSeenApproval();
    if (phase == AssistantPhase.idle) {
      await _controller.tapOrb();
      return;
    }
    await _controller.start(textMode: false);
    if (mounted && _controller.value.phase == AssistantPhase.idle) {
      await _controller.tapOrb();
    }
  }

  /// SPEC-CHAT-005 design.md §3.1: the menu pill — [비서 설정], or SPEC-CHAT-004 REQ-010's [대화 모두 지우기] →
  /// confirmation → every record; the pending card closes.
  Future<void> _openChatMenu() async {
    final router = GoRouter.of(context);
    final chosen = await showChatMenuSheet(context);
    if (!mounted) return;
    switch (chosen) {
      case ChatMenuAction.settings:
        openAssistantSettings(router);
        return;
      case ChatMenuAction.clearAll:
        break;
      case null:
        return;
    }
    final ok = await confirmChatDelete(
      context,
      title: chatClearAllTitle,
      message: chatClearAllMessage(
        conversationContext: ref.read(conversationContextEnabledProvider),
      ),
    );
    if (ok) ref.read(chatHistoryProvider).clearAll();
  }

  /// SPEC-CHAT-005 REQ-004: the [+] sheet. Opening it is a route over the assistant, so a countdown pauses.
  Future<void> _openPlus() async {
    _handle?.pause();
    final action = await showChatPlusSheet(
      context,
      canUseCamera: _picker.canUseCamera,
    );
    if (!mounted) return;
    switch (action) {
      case ChatPlusAction.media:
        await _pick(_picker.pickMedia);
      case ChatPlusAction.camera:
        await _pick(_picker.takePhoto);
      case ChatPlusAction.file:
        await _pick(_picker.pickFiles);
      case ChatPlusAction.connections:
        await showChatConnectionsSheet(context);
      case null:
        break;
    }
  }

  /// A picking sentence shown above the input (not a snack bar over it) until the next pick or send.
  String? _attachNotice;

  void _tell(String text) {
    setState(() => _attachNotice = text);
    SemanticsService.sendAnnouncement(
      View.of(context),
      text,
      TextDirection.ltr,
      assertiveness: Assertiveness.polite,
    );
  }

  // @MX:NOTE: [AUTO] design.md §11.4: one at a time against the caps (10 items, 200MB in all, video 100MB, file
  // and image 20MB); what does not fit is left out with one sentence and its plugin copy is discarded.
  Future<void> _pick(Future<AttachmentPick> Function() pick) async {
    final result = await pick();
    if (!mounted) return;
    setState(() => _attachNotice = null);
    switch (result) {
      case AttachmentCancelled():
        return;
      case AttachmentDenied(:final text):
        _tell(text);
        return;
      case AttachmentPicked(:final items):
        final messages = <String>[];
        final dropped = <PickedAttachment>[];
        var total = _picked.fold<int>(0, (sum, p) => sum + p.size);
        final added = <PickedAttachment>[];
        for (final item in items) {
          final cap = attachmentCapFor(item.kind, item.size);
          if (cap != null) {
            dropped.add(item);
            messages.add('${item.name}은 너무 커서 붙이지 못했어요 (최대 ${cap}MB)');
            continue;
          }
          final refusal = attachmentRefusal(
            count: _picked.length + added.length,
            total: total,
            adding: item.size,
          );
          if (refusal != null) {
            dropped.add(item);
            if (!messages.contains(refusal.text)) messages.add(refusal.text);
            continue;
          }
          added.add(item);
          total += item.size;
        }
        setState(() => _picked.addAll(added));
        if (dropped.isNotEmpty) unawaited(_files.discardPicked(dropped));
        if (messages.isNotEmpty) _tell(messages.join('\n'));
    }
  }

  /// [빼기] on the preview strip.
  void _removePicked(int index) {
    final item = _picked[index];
    setState(() => _picked.removeAt(index));
    unawaited(_files.discardPicked([item]));
  }

  /// The end button: attachments first (to this device only), then the words on their usual path.
  /// The send stays locked (end button, Enter, a finished dictation) until the attachment entry is stored and
  /// the words started on their way, so the words go once and after the bubble (REQ-024, sync audit 1 S1).
  Future<void> _send() async {
    if (_attaching || _sending) return;
    final text = _input.text.trim();
    final picked = List.of(_picked);
    if (picked.isNotEmpty) {
      setState(() {
        _attaching = true;
        _picked.clear();
        _attachNotice = null;
      });
      UserAttachment? entry;
      try {
        entry = await _chat.addAttachments(picked);
      } finally {
        _attaching = false;
      }
      if (!mounted) return;
      setState(() {});
      // SPEC-SRV-002 REQ-017..019: with consent, the readable ones go to be read; the words then go with them.
      if (entry != null && await _readAttachments(entry, text)) return;
    }
    if (text.length >= 2 && !_sending) _submit(text);
  }

  // @MX:WARN: [AUTO] A 45 s request with a stop trigger; its answer may reach the AI provider's view of the call flow.
  // @MX:REASON: SPEC-SRV-002 REQ-018..022 — [그만 읽기] drops a late answer, a failed read never starts anything, and
  // the interpretation after it is an attachment flow (confirm card only, REQ-021).
  /// True when the attachments went to be read (the words were handled here); false leaves today's path.
  Future<bool> _readAttachments(UserAttachment entry, String text) async {
    if (!(currentServerInfo(ref)?.has('attachment_read') ?? false)) {
      return false;
    }
    final bytes = <Uint8List>[
      for (final item in entry.items)
        item.kind == AttachmentKind.video
            ? Uint8List(0)
            : await _files.open(item.file) ?? Uint8List(0),
    ];
    final plan = attachmentReadPlan(bytes);
    if (plan.send.isEmpty) return false;
    if (ref.read(attachmentReadConsentProvider) ==
        AttachmentReadConsent.unasked) {
      if (!mounted) return true;
      final agreed = await showAttachmentReadConsent(context);
      await ref.read(attachmentReadConsentProvider.notifier).set(agreed);
    }
    if (ref.read(attachmentReadConsentProvider) !=
        AttachmentReadConsent.agreed) {
      return false;
    }
    if (!mounted) return true;
    final skippedLine = {
      for (final reason in plan.skipped.values)
        reason == AttachmentSkip.type ? '이 형식은 아직 읽지 못해요' : '첨부가 너무 커요',
    }.join(' · ');
    final stop = Completer<void>();
    _readStop = stop;
    _clearInput();
    _setNote(
      _CallNote(
        text: '첨부를 읽는 중이에요',
        working: true,
        onStop: () {
          if (!stop.isCompleted) stop.complete();
        },
      ),
    );
    final outcome = await requestAttachmentRead(
      ref,
      [
        for (final i in plan.send)
          if (attachmentReadable(bytes[i]) case final ReadableAttachment ok)
            (kind: ok.kind, mime: ok.mime, data: base64Encode(bytes[i])),
      ],
      text: text,
      abortTrigger: stop.future,
      stopped: () => stop.isCompleted,
    );
    if (identical(_readStop, stop)) _readStop = null;
    if (!mounted) return true;
    switch (outcome) {
      case AttachmentReadDone(:final result):
        _setNote(skippedLine.isEmpty ? null : _CallNote(text: skippedLine));
        final readingId = _chat.attachmentRead(entry.id, result);
        _readings[readingId] = result;
        if (result.combined.trim().isEmpty) {
          if (text.length >= 2) await _submit(text);
          return true;
        }
        _lastAttachment = (notes: result.combined, phones: result.phones);
        await _attachmentIntake(text, result);
      case AttachmentReadNotDone(text: final line):
        // REQ-022: a fixed line (no content); the attachment stays on the device, the words go the usual way and
        // nothing is read again.
        _setNote(null);
        _chat.say(skippedLine.isEmpty ? line : '$line · $skippedLine');
        if (text.length >= 2) await _submit(text);
    }
    return true;
  }

  /// SPEC-SRV-002 REQ-019..021: the interpretation after a reading — the same words with the notes, as an
  /// attachment flow. With an approval card in the slot it answers nothing but the buttons (REQ-007).
  Future<void> _attachmentIntake(
    String text,
    AttachmentReadResult result,
  ) async {
    final extra = <String, Object?>{
      'attachmentNotes': result.combined,
      if (result.phones.isNotEmpty) 'attachmentPhones': result.phones,
      'fromAttachment': true,
    };
    if (ref.read(chatApprovalQueueProvider).firstOrNull case final head?) {
      await _readApprovalSentence(
        text,
        head,
        fromAttachment: true,
        extra: extra,
      );
      return;
    }
    final state = ref.read(conversationProvider);
    if (text.isNotEmpty) _chat.said(text, spoken: false);
    // Like any sentence on a new server: a countdown stops at once and the card stays for the answer.
    if (state.pending is CountdownPrompt) _handle?.pause();
    _dropIntentSlot();
    await _intake(
      text,
      spoken: false,
      attachmentNotes: result.combined,
      attachmentPhones: result.phones,
    );
  }

  /// SPEC-CHAT-005 REQ-003: the call button opens an empty confirm card; nothing is said or sent.
  void _openCall() => _chat.openConfirm(const PlanDraft(goal: ''));

  /// SPEC-CHAT-004 REQ-011: one entry; a task status card leaves its task in the task tab.
  void _deleteEntry(StoredChatEntry entry) {
    _chat.removeEntries([entry.id]);
    _deleteRuns([entry]);
    if (entry is ChatTaskStatus && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('업무는 업무 탭에 그대로 있어요')));
    }
  }

  /// SPEC-CHAT-004 REQ-012: every entry of the Seoul [day], after the confirmation (a route: a countdown
  /// pauses and stays paused).
  Future<void> _deleteDay(DateTime day) async {
    final ids = [
      for (final e in entriesOnDay(ref.read(conversationProvider).entries, day))
        e.id,
    ];
    if (ids.isEmpty) return;
    final ok = await confirmChatDelete(
      context,
      title: '${chatDayShortLabel(day)} 대화 ${ids.length}개를 지울까요?',
    );
    if (ok && mounted) {
      _deleteRuns(entriesOnDay(ref.read(conversationProvider).entries, day));
      _chat.removeEntries(ids);
    }
  }

  /// SPEC-AGENT-001 REQ-014 (OD-4 (A)): a run removed from the conversation is removed on the server too.
  void _deleteRuns(Iterable<StoredChatEntry> entries) {
    final repo = ref.read(runsRepositoryProvider);
    for (final e in entries) {
      if (e is ChatRun) unawaited(repo.delete(e.runId).catchError((_) {}));
    }
  }

  /// The voice mode's [그만하기]: stops listening and waits in text mode (the tab has nothing to close).
  void _stopVoice() {
    _controller.cancel();
    _controller.switchToText();
  }

  @override
  Widget build(BuildContext context) {
    final state = _controller.value;
    final chat = ref.watch(conversationProvider);
    final queue = ref.watch(chatApprovalQueueProvider);
    final headId = queue.firstOrNull?.approval.id;
    if (headId != _headId) {
      _headId = headId;
      _syncSettle();
    }
    // SPEC-CHAT-002 REQ-002: an approval alone is enough for the conversation layout.
    final conversation =
        !chat.isEmpty || queue.isNotEmpty || _routineForm != null;
    return KeyedSubtree(
      key: const Key('chat-screen'),
      child: Theme(
        data: KolbiTheme.immersive(),
        child: Builder(
          builder: (context) => Scaffold(
            key: const Key('assistant-screen'),
            // SPEC-CHAT-005 REQ-001: the conversation draws its own floating top bar.
            appBar: conversation
                ? null
                : AppBar(
                    automaticallyImplyLeading: false,
                    leading: _practicePill(context),
                    leadingWidth: 112,
                    title: const Text('콜비'),
                    centerTitle: true,
                    actions: [_menuButton(context)],
                  ),
            body: SafeArea(
              child: conversation
                  ? _chatMode(context, state, chat, queue)
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ?_belowTopBar(),
                        Expanded(
                          child: state.isText
                              ? _textMode(context, state)
                              : _voiceMode(context, state),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }

  /// The status chip's words, only while something is going on: listening, processing, or a typed request
  /// on its way (owner decision 2026-11-30). Waiting shows no chip, only the orb; the change back to
  /// waiting is still announced (see [_announce]).
  String? _chipLabel(AssistantState state) => switch (state.phase) {
    AssistantPhase.listening || AssistantPhase.processing => state.statusLabel,
    _ when _sending => const AssistantState(
      AssistantPhase.processing,
    ).statusLabel,
    _ => null,
  };

  /// The decorative orb (REQ-002); the screen states the same thing in the chip.
  Widget _orb(AssistantState state, double size) => KolbiOrb(
    key: const Key('assistant-orb'),
    size: size,
    state: switch (state.phase) {
      AssistantPhase.listening => KolbiOrbState.listening,
      AssistantPhase.processing => KolbiOrbState.processing,
      _ => KolbiOrbState.idle,
    },
  );

  /// The conversation menu (settings, clear all), in both the empty and the conversation layouts.
  Widget _menuButton(BuildContext context, {ColorScheme? scheme}) {
    final colors = scheme ?? Theme.of(context).colorScheme;
    return IconButton(
      key: const Key('chat-menu'),
      tooltip: '대화 메뉴',
      onPressed: _openChatMenu,
      style: IconButton.styleFrom(backgroundColor: colors.surfaceContainerHigh),
      icon: const Icon(Icons.more_horiz),
    );
  }

  /// SPEC-CHAT-003 REQ-004 (OD-2 (A)): the practice server pill where the today screen had its banner; a tap
  /// says what it means in one line. Nothing on a live server or before `/v1/config` answered.
  Widget? _practicePill(BuildContext context) {
    final practice = ref.watch(practiceServerProvider);
    if (!practice) return null;
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Semantics(
        button: true,
        label: '연습 서버, 설명 보기',
        excludeSemantics: true,
        child: InkWell(
          key: const Key('chat-practice-pill'),
          customBorder: const StadiumBorder(),
          onTap: () => ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              const SnackBar(
                key: Key('chat-practice-note'),
                content: Text('실제 전화는 걸리지 않고 가상의 상대와 통화해요'),
              ),
            ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: kMinTapTarget),
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.sm,
                  vertical: AppSpace.xs,
                ),
                decoration: ShapeDecoration(
                  color: scheme.tertiaryContainer,
                  shape: const StadiumBorder(),
                ),
                child: Text(
                  '연습 서버',
                  style: Theme.of(context).textTheme.labelMedium
                      ?.copyWith(color: scheme.onTertiaryContainer),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// SPEC-CHAT-003 REQ-004, REQ-006: the lines fixed under the top bar — reconnecting, then the pinned status
  /// line (drawn by the shell registry); null when there is nothing to show.
  Widget? _belowTopBar() {
    final disconnected = ref.watch(liveDisconnectedProvider);
    final pinned = ref.watch(chatPinnedStatusProvider).isEmpty
        ? null
        : const ChatPinnedBar();
    if (!disconnected && pinned == null) return null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (disconnected)
          Semantics(
            liveRegion: true,
            child: Container(
              key: const Key('chat-reconnecting'),
              color: Theme.of(context).colorScheme.errorContainer,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.lg,
                vertical: AppSpace.xs,
              ),
              child: Text(
                '연결이 끊겨 다시 잇는 중이에요',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onErrorContainer,
                ),
              ),
            ),
          ),
        ?pinned,
      ],
    );
  }

  /// SPEC-CHAT-005 design.md §3.1: the practice pill, the orb with the name or status pill, and the menu pill.
  Widget _topBar(
    BuildContext context,
    AssistantState state, {
    required bool compact,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final status = _chipLabel(state);
    return KolbiChatTopBar(
      compact: compact,
      leading: KeyedSubtree(
        key: const Key('chat-topbar-leading'),
        child: _practicePill(context) ?? const SizedBox(width: kMinTapTarget),
      ),
      trailing: _menuButton(context, scheme: scheme),
      orb: _orb(state, 32),
      title: status ?? '콜비',
      titleKey: status == null
          ? const Key('chat-topbar-name')
          : const Key('assistant-status-chip'),
    );
  }

  /// SPEC-CHAT-001 REQ-002: the conversation layout.
  Widget _chatMode(
    BuildContext context,
    AssistantState state,
    ConversationState chat,
    List<ChatApprovalItem> queue,
  ) {
    final registry = ref.watch(chatCardRegistryProvider);
    final view = chat.pendingView;
    final runs = ref.watch(runsControllerProvider);
    final runFocus = runForSlot(chat.entries, runs);
    final runPending = runs.values
        .where((r) => runSlotOf(r) == RunSlot.confirm)
        .length;
    Widget? card;
    if (queue.firstOrNull case final head?) {
      final controller = _chat;
      // SPEC-CHAT-002 REQ-002: the approval card holds the slot; the pending card stays in the controller, and
      // one that was never drawn spends its first presentation now, so it later starts paused / without a
      // search (design.md §2).
      if (chat.pending case final pending?) {
        _chat.claimFirstPresentation(pending.id);
      }
      card = registry.approval?.call(
        context,
        ChatApprovalView(
          item: head,
          waiting: queue.length - 1,
          link: _approvalLink,
          onDecided: (approve) =>
              _onApprovalDecided(controller, head.approval.id, approve),
          onShowTask:
              chat.entries.any(
                (e) => e is ChatTaskStatus && e.taskId == head.taskId,
              )
              ? () => _scroller.showTask(head.taskId)
              : null,
        ),
      );
    } else if (_routineForm case final request?) {
      // SPEC-CHAT-003 REQ-021: a waiting card like the others; an approval takes the slot first.
      card = registry.routineForm?.call(
        context,
        request,
        onSaved: _routineSaved,
        onCancel: _dropRoutineForm,
      );
    } else if (_mailCard case final mail?) {
      card = MailLookupStatusCard(
        state: mail,
        onAction: _onMailAction,
        onReconnect: (account) =>
            openMailConnection(context, ref, account: account),
      );
    } else if (_intentSlot case final slot?) {
      card = ChatIntentLine(
        key: const Key('chat-intent-slot'),
        text: slot.text,
        chips: slot.chips,
        onChip: _onIntentChip,
        working: slot.working,
        onStop: slot.stop ? _stopLookup : null,
      );
    } else if (view != null) {
      final callbacks = _chat.callbacksFor(
        view.entry.id,
        inputBusy: _inputBusy,
        attach: (handle) => _handle = handle,
        detach: (handle) {
          if (identical(_handle, handle)) _handle = null;
        },
      );
      card = switch (view.entry) {
        ProfilePrompt() => ChatProfileCard(
          key: ValueKey('chat-profile-${view.entry.id}'),
          prompt: view.entry as ProfilePrompt,
          callbacks: callbacks,
          onSaved: _nameSaved,
        ),
        _ => registry.pending(context, view, callbacks),
      };
    }
    // SPEC-SRV-002: the approval-card and in-call note sits above whatever holds the slot. The card keeps one
    // global key, so a note coming or going moves it without rebuilding it (its condition field stays).
    if (card != null) card = KeyedSubtree(key: _slotCardKey, child: card);
    if (_note case final note?) {
      final slotCard = card;
      card = Column(
        key: const Key('chat-call-note'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (note.user case final user?)
            Align(
              alignment: Alignment.centerRight,
              child: KolbiChatBubble.user(user),
            ),
          if (note.text case final text?)
            ChatIntentLine(
              key: const Key('chat-call-note-line'),
              text: text,
              chips: note.chips,
              onChip: _onNoteChip,
              working: note.working,
              stopLabel: note.onStop == null ? null : '그만 읽기',
              onStop: note.onStop,
            ),
          ?slotCard,
        ],
      );
    }
    return ChatThread(
      state: chat,
      now: ref.read(clockProvider)(),
      onDelete: _deleteEntry,
      onDeleteDay: _deleteDay,
      pendingCard: card,
      scroller: _scroller,
      entitiesFor: ref.watch(chatEntitySourceProvider),
      onEntity: _onEntity,
      routineCard: registry.routineCard,
      // SPEC-AGENT-001 owner review 1: one card per run, in the conversation only; the newest run that asks
      // something is the focused one a spoken approval answers.
      memoryNote: (context, entry) => MemoryNoteLine(
        key: ValueKey('memory-note-${entry.id}'),
        note: entry,
        onSave: () => _saveSuggested(entry),
      ),
      runCard: (context, entry) => ChatRunEntryCard(
        entry: entry,
        say: _chat.say,
        link: _runLink,
        focused: entry.runId == runFocus?.id,
        pendingCount: runPending,
      ),
      attachmentReading: (context, entry) => AttachmentReadingBlock(
        key: ValueKey('attachment-reading-${entry.id}'),
        entry: entry,
        read: _readings[entry.id],
      ),
      lookupAnswer: (context, entry) => LookupAnswerBlock(
        key: ValueKey('lookup-answer-${entry.id}'),
        result: entry.result,
        memoryLines: entry.memoryLines,
        onAction: (kind, candidate) =>
            _onLookupAction(kind, candidate, entry.result),
        onPhone: (candidate) =>
            _onLookupAction(LookupActionKind.callAsk, candidate, entry.result),
        onOpenLink: (url) => ref.read(urlOpenerProvider).open(url),
      ),
      mailLookup: (context, entry) => MailLookupCard(
        key: ValueKey('mail-lookup-${entry.id}'),
        reading: entry.reading,
        onAddToCalendar: (item) =>
            openMailItemCalendar(context, ref, entry.reading, item),
        onReconnect: (account) =>
            openMailConnection(context, ref, account: account),
      ),
      taskStatus: (context, entry) =>
          registry.taskStatus?.call(context, entry, _taskActions(queue)) ??
          const SizedBox.shrink(),
      // SPEC-CHAT-002 REQ-005: the read-back under a spoken approval's summary (memory only).
      afterEntry: (entry) => switch (chat.spokenEchoes[entry.id]) {
        final line? => KolbiChatNote(
          line,
          key: ValueKey('chat-spoken-echo-${entry.id}'),
        ),
        null => null,
      },
      topBar: ({required compact}) => _topBar(context, state, compact: compact),
      belowTopBar: _belowTopBar(),
      unseenTaskIds: ref.watch(chatUnseenResultsProvider),
      onTaskSeen: (id) =>
          ref.read(chatUnseenResultsProvider.notifier).remove(id),
      bottom: ({required tight}) => ChatInputArea(
        input: _input,
        tight: tight,
        onPlus: _openPlus,
        onCall: _openCall,
        listening: state.phase == AssistantPhase.listening,
        words: state.words,
        notices: [
          if (state.notice case final notice?)
            Text(notice, textAlign: TextAlign.center),
          if (_contactsSettings)
            TextButton(
              key: const Key('chat-contacts-settings'),
              onPressed: () => ref.read(contactsPortProvider).openSettings(),
              child: const Text('설정 열기'),
            ),
          if (_attachNotice case final notice?)
            Text(
              notice,
              key: const Key('chat-attach-notice'),
              textAlign: TextAlign.center,
            ),
          if (state.phase == AssistantPhase.consent)
            MicConsentSheet(
              onContinue: _controller.acceptConsent,
              withSpeechService: _needsSpeechServiceNotice(),
            ),
          if (state.phase == AssistantPhase.speechServiceNotice)
            SpeechServiceNotice(
              onContinue: _controller.acceptSpeechServiceNotice,
              onText: _controller.switchToText,
            ),
          if (state.phase == AssistantPhase.fallbackConsent)
            GeneralRecognizerNotice(
              onContinue: _controller.acceptGeneralRecognizer,
              onText: _controller.switchToText,
            ),
          if (state.phase == AssistantPhase.settingsNeeded)
            MicSettingsNotice(onOpenSettings: _controller.openSettings),
        ],
        sending: _sending || _attaching,
        onChanged: _inputChanged,
        onSend: _canSend || (_picked.isNotEmpty && !_sending && !_attaching)
            ? _send
            : null,
        onMic: _mic,
        hasAttachments: _picked.isNotEmpty,
        above: _picked.isEmpty
            ? null
            : KolbiAttachmentStrip(
                key: const Key('chat-attach-preview'),
                tight: tight,
                // SPEC-SRV-002 REQ-023: says the AI reads them only when the server can and the user agreed.
                notice:
                    (currentServerInfo(ref)?.has('attachment_read') ?? false) &&
                        ref.watch(attachmentReadConsentProvider) ==
                            AttachmentReadConsent.agreed
                    ? kAttachmentReadNotice
                    : kAttachmentNotice,
                items: [
                  for (final p in _picked)
                    KolbiAttachmentView(
                      kind: p.kind,
                      name: p.name,
                      size: attachmentSizeLabel(p.size),
                      bytes: p.kind == AttachmentKind.image ? p.bytes : null,
                    ),
                ],
                onRemove: _removePicked,
              ),
      ),
      files: _files,
    );
  }

  Widget _textMode(BuildContext context, AssistantState state) {
    final settings = ref.watch(settingsProvider);
    final router = GoRouter.of(context);
    return ResponsiveBody(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpace.lg,
          AppSpace.sm,
          AppSpace.lg,
          AppSpace.xxl,
        ),
        children: [
          // SPEC-CHAT-003 REQ-003: the first look of the empty conversation (the former today screen's part).
          const ChatWelcome(),
          const SizedBox(height: AppSpace.md),
          Center(child: _orb(state, 56)),
          if (state.notice case final notice?) ...[
            const SizedBox(height: AppSpace.md),
            Text(notice, textAlign: TextAlign.center),
          ],
          RequestBox(
            input: _input,
            sending: _sending,
            onChanged: () => setState(() {}),
            onSend: _canSend ? _sendTyped : null,
            onManual: () => settings.hasProfile
                ? openAssistantManual(router)
                : openAssistantSettings(router),
            onFill: _fill,
          ),
          const ChatProfilePrompt(),
        ],
      ),
    );
  }

  Widget _voiceMode(BuildContext context, AssistantState state) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final templates = ref.watch(requestTemplatesProvider).take(2);
    final listening = state.phase == AssistantPhase.listening;
    return Column(
      children: [
        Expanded(
          child: ResponsiveBody(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.lg,
                AppSpace.sm,
                AppSpace.lg,
                AppSpace.lg,
              ),
              children: [
                const ChatWelcome(),
                const SizedBox(height: AppSpace.lg),
                if (_chipLabel(state) case final label?) ...[
                  Center(
                    child: Chip(
                      key: const Key('assistant-status-chip'),
                      label: Text(label),
                    ),
                  ),
                  const SizedBox(height: AppSpace.lg),
                ],
                Center(
                  // While waiting, tapping the orb listens again; the tap target carries the label, the
                  // orb itself stays out of the semantics tree.
                  child: state.phase == AssistantPhase.idle
                      ? Semantics(
                          button: true,
                          label: '말하기 시작',
                          child: GestureDetector(
                            excludeFromSemantics: true,
                            onTap: _controller.tapOrb,
                            child: _orb(state, 160),
                          ),
                        )
                      : _orb(state, 160),
                ),
                const SizedBox(height: AppSpace.lg),
                Text(
                  '무엇을 도와드릴까요?',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: AppSpace.xs),
                Text(
                  '말씀해 주시면 제가 대신 처리할게요.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpace.lg),
                if (state.words.isNotEmpty)
                  Text(
                    state.words,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium,
                  ),
                if (state.notice case final notice?)
                  Text(notice, textAlign: TextAlign.center),
                if (state.phase == AssistantPhase.consent)
                  MicConsentSheet(
                    onContinue: _controller.acceptConsent,
                    withSpeechService: _needsSpeechServiceNotice(),
                  ),
                if (state.phase == AssistantPhase.speechServiceNotice)
                  SpeechServiceNotice(
                    onContinue: _controller.acceptSpeechServiceNotice,
                    onText: _controller.switchToText,
                  ),
                if (state.phase == AssistantPhase.fallbackConsent)
                  GeneralRecognizerNotice(
                    onContinue: _controller.acceptGeneralRecognizer,
                    onText: _controller.switchToText,
                  ),
                if (state.phase == AssistantPhase.settingsNeeded)
                  MicSettingsNotice(onOpenSettings: _controller.openSettings),
                const SizedBox(height: AppSpace.xl),
                Text(
                  '이렇게 부탁해 보세요',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpace.sm),
                Wrap(
                  spacing: AppSpace.sm,
                  runSpacing: AppSpace.sm,
                  children: [
                    for (final template in templates)
                      ActionChip(
                        label: Text(template.label),
                        onPressed: () {
                          // REQ-001: an example fills the text input; it is not sent.
                          _controller.switchToText();
                          _fill(template.goal);
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        ResponsiveBody(
          shrinkHeight: true,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.lg,
              AppSpace.sm,
              AppSpace.lg,
              AppSpace.md,
            ),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _controller.switchToText,
                    child: const Text('글로 입력', semanticsLabel: '글로 입력하기'),
                  ),
                ),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: FilledButton(
                    onPressed: listening ? _controller.finishSpeaking : null,
                    child: const Text('말하기 끝', semanticsLabel: '말하기 끝내고 보내기'),
                  ),
                ),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: TextButton(
                    onPressed: _stopVoice,
                    child: const Text('그만하기', semanticsLabel: '그만하기'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
