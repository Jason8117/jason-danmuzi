import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:material_ui/material_ui.dart';

import '../features/calls/presentation/chat/confirm_card.dart';
import '../features/calls/presentation/chat/countdown_card.dart';
import '../features/calls/presentation/chat/task_status_card.dart';
import '../features/places/chat/place_candidates_card.dart';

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
  const ChatStarted({required this.taskId, required this.targetName});

  final String taskId;
  final String targetName;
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

/// The chat cards other features own: the countdown and confirm cards (calls), the place candidates (places)
/// and the task status line (calls).
class ChatCardRegistry {
  const ChatCardRegistry({
    required this.countdown,
    this.confirm,
    this.places,
    this.taskStatus,
  });

  final ChatCardBuilder countdown;
  final ChatCardBuilder? confirm;
  final ChatCardBuilder? places;
  final Widget Function(BuildContext context, ChatTaskStatus entry)? taskStatus;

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
      ProfilePrompt() => null,
    };
    return builder?.call(context, view, callbacks) ?? const SizedBox.shrink();
  }
}

final chatCardRegistryProvider = Provider<ChatCardRegistry>(
  (ref) => ChatCardRegistry(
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
    places: (context, view, callbacks) => ChatPlacesCard(
      key: ValueKey('chat-places-${view.entry.id}'),
      prompt: view.entry as PlacesPrompt,
      callbacks: callbacks,
    ),
    taskStatus: (context, entry) =>
        ChatTaskStatusCard(key: ValueKey(entry.id), entry: entry),
  ),
);
