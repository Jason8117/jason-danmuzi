import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:material_ui/material_ui.dart';

import '../features/assistant/contacts/contact_pick_card.dart';
import '../features/calls/application/calls_controller.dart';
import '../features/calls/presentation/chat/chat_approval_card.dart';
import '../features/calls/presentation/chat/confirm_card.dart';
import '../features/calls/presentation/chat/countdown_card.dart';
import '../features/calls/presentation/chat/task_status_card.dart';
import '../features/places/chat/place_candidates_card.dart';
import '../features/routines/chat_routine_cards.dart';
import 'navigation.dart';
import '../core/chat/device_conversation_store.dart'
    show accountDataOwnerProvider;

// SPEC-CHAT-001 design.md §2.2: the assistant draws chat cards owned by other features through this registry,
// like the task kind registry (kind_registration.dart). Features never import each other (SHELL-001 REQ-018).

/// What a pending card answers to while it is on screen: commands, the input pausing it, and the user acting
/// (which keeps a place card from auto-picking). Attached on build, detached on dispose.
abstract class ChatCardHandle {
  /// Applies [command] like the matching button; returns a sentence for the assistant when it cannot.
  String? apply(ChatCommand command);

  /// The input changed or listening started: a running countdown stops (REQ-011).
  void pause() {}

  /// The user typed or sent a command: no auto-pick afterwards (REQ-019).
  void userActed() {}

  /// The candidates shown now (place card only), for "두 번째 거".
  List<ChatCandidate>? get candidates => null;

  /// Bumped whenever [candidates] changes.
  int get generation => 0;
}

/// How a create request from the conversation ended.
@immutable
sealed class ChatStartResult {
  const ChatStartResult();
}

final class ChatStarted extends ChatStartResult {
  const ChatStarted({
    required this.taskId,
    required this.targetName,
    this.scheduledAt,
    this.person = false,
  });

  final String taskId;
  final String targetName;

  /// SPEC-SCHED-001: set when the server kept the task as a schedule; the line then says it was scheduled.
  final DateTime? scheduledAt;

  /// A person target ("단무지에게"); places keep "에".
  final bool person;
}

final class ChatStartFailed extends ChatStartResult {
  const ChatStartFailed(this.message, {this.phoneProblem = false});

  /// The sentence for the assistant (or the phone field).
  final String message;

  /// `invalid_phone` / `blocked_number`: shown under the number field.
  final bool phoneProblem;
}

/// A pending card to put in place of the current one; the conversation gives it its id and time.
typedef PendingBuilder = PendingEntry Function(String id, DateTime createdAt);

/// The pending entry as the card should draw it.
@immutable
class ChatPendingView {
  const ChatPendingView({
    required this.entry,
    this.sending = false,
    this.phoneError,
  });

  final PendingEntry entry;

  /// The create request is out (REQ-010): every button is disabled.
  final bool sending;

  /// A number error from the last failed start, for the confirm card's number field.
  final String? phoneError;
}

/// What a card reports back. Each function holds the conversation controller (never disposed), so a result
/// that arrives after the card widget is gone still lands (design.md §3.2).
@immutable
class ChatCardCallbacks {
  const ChatCardCallbacks({
    required this.beginStart,
    required this.finishStart,
    required this.cancelled,
    required this.resolve,
    required this.say,
    required this.claimFirstPresentation,
    required this.inputBusy,
    required this.attach,
    required this.detach,
  });

  /// Marks the card as sending; false when it is already sending, sent or gone (then nothing is sent).
  final bool Function() beginStart;
  final void Function(ChatStartResult result) finishStart;

  /// [취소]: closes the card with the cancel summary; nothing is created.
  final void Function() cancelled;

  /// Closes the card with [summary] (if any) and opens [next] in its place (if any).
  final void Function({SummaryKind? summary, PendingBuilder? next}) resolve;

  /// One assistant line.
  final void Function(String text) say;

  /// True only for the first widget that draws this pending entry; a redrawn card starts safe (REQ-001).
  final bool Function() claimFirstPresentation;

  /// The input holds text or the microphone is listening: a countdown must not start counting (REQ-011).
  final bool Function() inputBusy;
  final void Function(ChatCardHandle handle) attach;
  final void Function(ChatCardHandle handle) detach;
}

typedef ChatCardBuilder = Widget Function(
  BuildContext context,
  ChatPendingView view,
  ChatCardCallbacks callbacks,
);

// @MX:NOTE: [AUTO] SPEC-CHAT-002: the assistant answers the approval card in its slot through this link (the
// card's state attaches itself), so spoken "승인"/"거절" take exactly the path of the card's own buttons.
/// What the approval card in the slot answers to (SPEC-CHAT-002 plan.md §A.2). The assistant owns one link;
/// the card drawn for the head approval attaches, and a card being replaced only detaches itself.
class ChatApprovalLink {
  ChatApprovalTarget? _target;

  /// SPEC-CHAT-005 design.md §4.5: the slot's approval card wraps itself in a focus node with this node.
  final focusNode = FocusNode(debugLabel: 'chat-approval');

  /// REQ-013: counts the [승인하러 가기] presses; the slot card highlights itself once per change.
  final highlights = ValueNotifier<int>(0);

  /// [승인하러 가기]: the keyboard focus moves to the slot's approval card (never to its buttons) and the card
  /// is highlighted once.
  void highlight() {
    highlights.value++;
    focusNode.requestFocus();
  }

  /// The owner (the assistant screen) releases the focus node and the counter (sync audit 1 N1).
  void dispose() {
    focusNode.dispose();
    highlights.dispose();
  }

  void attach(ChatApprovalTarget target) => _target = target;

  void detach(ChatApprovalTarget target) {
    if (identical(_target, target)) _target = null;
  }

  /// The approval the attached card answers, or null.
  String? get approvalId => _target?.approvalId;

  /// A decision is being sent.
  bool get busy => _target?.busy ?? false;

  /// The condition field's value now (trimmed).
  String get condition => _target?.condition ?? '';

  /// Like [승인]; true when the answer was accepted.
  Future<bool> approve() async => await _target?.decide(true) ?? false;

  /// Like [거절]; true when the answer was accepted.
  Future<bool> reject() async => await _target?.decide(false) ?? false;

  /// SPEC-SRV-002 REQ-008: approve or reject as read by the AI — `via: "ai"`, never the condition field.
  Future<bool> decideByAi(bool approve) async =>
      await _target?.decideByAi(approve) ?? false;

  /// Adds [text] to the condition field like a quick reply; false when the field is full (OD-7).
  bool appendCondition(String text) => _target?.appendCondition(text) ?? false;
}

/// The approval card side of a [ChatApprovalLink].
abstract interface class ChatApprovalTarget {
  String get approvalId;
  bool get busy;
  String get condition;
  Future<bool> decide(bool approve);
  Future<bool> decideByAi(bool approve);
  bool appendCondition(String text);
}

/// The approval card for the slot: the head of the chat approval queue and how many wait behind it.
@immutable
class ChatApprovalView {
  const ChatApprovalView({
    required this.item,
    required this.waiting,
    required this.link,
    required this.onDecided,
    this.onShowTask,
  });

  final ChatApprovalItem item;
  final int waiting;
  final ChatApprovalLink link;

  /// A decision was accepted ([approve] true for 승인).
  final void Function(bool approve) onDecided;

  /// SPEC-CHAT-005 REQ-013: the header brings the task's card into view; null when the task has no card here.
  final VoidCallback? onShowTask;
}

/// SPEC-CHAT-005 plan.md §A.5: what the task card in the conversation may ask of the assistant. The shell
/// builds it; the card never opens a confirm card or moves the slot itself.
@immutable
class ChatTaskActions {
  const ChatTaskActions({
    required this.redial,
    required this.goToApproval,
    required this.onEntity,
    required this.entitiesFor,
    required this.isChatApproval,
    this.onHungUp,
    this.say,
    this.redialEditing,
    this.calendarAdded,
    this.setReminder,
  });

  /// SPEC-CHAT-003 REQ-015: [조건 바꿔 다시] — a confirm card for the draft with "부탁할 일" open for editing.
  final void Function(PlanDraft draft)? redialEditing;

  /// SPEC-CHAT-003 REQ-014: an event went into a calendar from a chip (the "캘린더에 일정을 넣었어요" line).
  final VoidCallback? calendarAdded;

  /// SPEC-CHAT-003 REQ-018: [알림 만들기] — the reminder form card in the slot.
  final void Function(FollowUpReminder reminder)? setReminder;

  /// SPEC-SCHED-001 REQ-016: one assistant line (the schedule card's cancel and reschedule answers).
  final void Function(String text)? say;

  /// [다시 걸기]: a confirm card for [draft] (never a countdown, never a request by itself).
  final void Function(PlanDraft draft) redial;

  /// [승인하러 가기]: the approval comes to the slot and takes the keyboard focus.
  final void Function(String taskId, String approvalId) goToApproval;

  /// A chip was tapped.
  final void Function(ChatEntity entity) onEntity;

  /// The chip spans of a text ([chatEntitySourceProvider]).
  final List<ChatEntity> Function(String text) entitiesFor;

  /// The task's pending approval is in the conversation's approval queue.
  final bool Function(String taskId) isChatApproval;

  /// The hang-up was accepted (the conversation's summary).
  final VoidCallback? onHungUp;
}

/// The chat cards other features own: the countdown and confirm cards (calls), the place candidates (places),
/// the task status line (calls) and the in-call approval card (calls, SPEC-CHAT-002).
class ChatCardRegistry {
  const ChatCardRegistry({
    required this.countdown,
    this.confirm,
    this.places,
    this.taskStatus,
    this.approval,
    this.contactPick,
    this.routineForm,
    this.routineCard,
  });

  /// SPEC-CHAT-003 REQ-021: the reminder form card for the slot (routines feature).
  final Widget Function(
    BuildContext context,
    ChatRoutineFormRequest request, {
    required void Function(Routine saved) onSaved,
    required VoidCallback onCancel,
  })?
  routineForm;

  /// SPEC-CHAT-003 REQ-022: the routine card of a history entry (routines feature).
  final Widget Function(BuildContext context, ChatRoutine entry)? routineCard;

  final ChatCardBuilder countdown;
  final ChatCardBuilder? confirm;
  final ChatCardBuilder? places;

  /// SPEC-SCHED-001 REQ-020: the contact pick card.
  final ChatCardBuilder? contactPick;
  final Widget Function(
    BuildContext context,
    ChatTaskStatus entry,
    ChatTaskActions actions,
  )?
  taskStatus;
  final Widget Function(BuildContext context, ChatApprovalView view)? approval;

  /// The card for [view]; the name form belongs to the assistant itself and is not drawn here.
  Widget pending(
    BuildContext context,
    ChatPendingView view,
    ChatCardCallbacks callbacks,
  ) {
    final builder = switch (view.entry) {
      CountdownPrompt() => countdown,
      ConfirmPrompt() => confirm,
      PlacesPrompt() => places,
      ContactPickPrompt() => contactPick,
      ProfilePrompt() => null,
    };
    return builder?.call(context, view, callbacks) ?? const SizedBox.shrink();
  }
}

/// SPEC-CHAT-003 REQ-018, REQ-021: what the reminder form card starts with (the reminder rule's draft or a server
/// [알림 만들기] suggestion). Null schedule: the form's defaults.
@immutable
class ChatRoutineFormRequest {
  const ChatRoutineFormRequest({
    required this.title,
    this.schedule,
    this.openUrl,
  });

  final String title;
  final RoutineSchedule? schedule;
  final String? openUrl;
}

final chatCardRegistryProvider = Provider<ChatCardRegistry>(
  (ref) => ChatCardRegistry(
    routineForm: (context, request, {required onSaved, required onCancel}) =>
        ChatRoutineFormCard(
          title: request.title,
          schedule: request.schedule,
          openUrl: request.openUrl,
          onSaved: onSaved,
          onCancel: onCancel,
        ),
    routineCard: (context, entry) =>
        ChatRoutineCard(key: ValueKey(entry.id), entry: entry),
    countdown: (context, view, callbacks) => ChatCountdownCard(
      key: ValueKey('chat-countdown-${view.entry.id}'),
      prompt: view.entry as CountdownPrompt,
      sending: view.sending,
      callbacks: callbacks,
    ),
    confirm: (context, view, callbacks) => ChatConfirmCard(
      key: ValueKey('chat-confirm-${view.entry.id}'),
      prompt: view.entry as ConfirmPrompt,
      sending: view.sending,
      phoneError: view.phoneError,
      callbacks: callbacks,
    ),
    contactPick: (context, view, callbacks) => ChatContactPickCard(
      key: ValueKey('chat-contact-pick-${view.entry.id}'),
      prompt: view.entry as ContactPickPrompt,
      callbacks: callbacks,
    ),
    places: (context, view, callbacks) => ChatPlacesCard(
      key: ValueKey('chat-places-${view.entry.id}'),
      prompt: view.entry as PlacesPrompt,
      callbacks: callbacks,
    ),
    taskStatus: (context, entry, actions) => ChatTaskStatusCard(
      key: ValueKey(entry.id),
      entry: entry,
      actions: actions,
    ),
    approval: (context, view) => ChatApprovalCard(
      key: ValueKey('chat-approval-${view.item.approval.id}'),
      item: view.item,
      waiting: view.waiting,
      link: view.link,
      onDecided: view.onDecided,
      onDetail: () => openTask(GoRouter.of(context), view.item.taskId),
      onShowTask: view.onShowTask,
    ),
  ),
);

// @MX:NOTE: [AUTO] Owner principle 2026-12-01: no on-device finder over free text. The spans come from the server's
// AI (SPEC-SRV-001 REQ-018/019): request texts, outcome summaries and transcript lines, each only for its exact text.
/// The chip spans for a piece of conversation text (SPEC-CHAT-005 REQ-018, SPEC-SRV-001 REQ-020).
final chatEntitySourceProvider =
    Provider<List<ChatEntity> Function(String text)>((ref) {
      final tasks = ref.watch(chatTaskListProvider);
      final intake = ref.watch(chatIntakeEntitiesProvider);
      return (text) =>
          entitiesForText(text, tasks: tasks.values, intake: intake);
    });

/// The request texts' spans from `/v1/intake`, in screen memory only; never written to the conversation store
/// (SPEC-CHAT-005 REQ-020, SPEC-SRV-001 design.md §6.3).
class ChatIntakeEntities extends Notifier<Map<String, List<ChatEntity>>> {
  @override
  Map<String, List<ChatEntity>> build() {
    // SPEC-AUTH-001 AC-022 c: the names and numbers one account's requests carried stay with it.
    ref.watch(accountDataOwnerProvider);
    return const {};
  }

  void remember(String text, List<ChatEntity> entities) {
    if (entities.isEmpty) return;
    state = {...state, text: entities};
  }
}

final chatIntakeEntitiesProvider =
    NotifierProvider<ChatIntakeEntities, Map<String, List<ChatEntity>>>(
      ChatIntakeEntities.new,
    );

/// SPEC-CHAT-005 REQ-017: the task list as the assistant reads it (the assistant never imports the calls
/// feature itself).
final chatTaskListProvider = Provider<Map<String, CallTask>>(
  (ref) => ref.watch(callsControllerProvider).value ?? const {},
);
