import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:go_router/go_router.dart';
import 'package:kolbi_core/kolbi_core.dart';

import 'route_cover.dart';
import 'routes.dart';

// SPEC-SHELL-001 design.md D1.2: the only place moves between tabs are written. Features call these
// functions and named routes; they never call `go`, `goNamed` or `goBranch` themselves (AC-018).

final _shells = Expando<StatefulNavigationShell>('tab shell');
final _covers = Expando<RootCoverObserver>('root cover');

/// The root navigator's cover observer of [router] (attached by the router provider).
RootCoverObserver rootCoverOf(GoRouter router) =>
    _covers[router] ??= RootCoverObserver();

/// Called once by the router provider with the observer it gave the root navigator.
void attachRootCover(GoRouter router, RootCoverObserver observer) =>
    _covers[router] = observer;

/// Called by the tab scaffold on every build, so [openTab] switches branches the way a tab tap does.
void registerTabShell(GoRouter router, StatefulNavigationShell shell) =>
    _shells[router] = shell;

// @MX:ANCHOR: [AUTO] Every "open this task" path (rows, plan card, manual form, approval snack bar) lands here.
// @MX:REASON: Closing every pushed screen before go+push is what keeps a plan card from staying on today (research R1 X1, Y1-Y3).
// @MX:SPEC: SPEC-SHELL-001 REQ-005
/// Closes every pushed screen (the assistant included), selects the tasks tab and opens [taskId] on top of
/// its first screen, so back returns to the tasks list.
void openTask(GoRouter router, String taskId) {
  // Bounded: a pop that does not take effect must never spin forever.
  for (var i = 0; i < 32 && router.canPop(); i++) {
    router.pop();
  }
  router.goNamed(RouteNames.inbox);
  router.pushNamed(RouteNames.task, pathParameters: {'id': taskId});
}

/// SPEC-ROUTINE-001: the routine detail on the tasks tab, the same way as [openTask] (cards and reminder taps).
void openRoutine(GoRouter router, String routineId) {
  for (var i = 0; i < 32 && router.canPop(); i++) {
    router.pop();
  }
  router.goNamed(RouteNames.inbox);
  router.pushNamed(RouteNames.routine, pathParameters: {'id': routineId});
}

/// Selects [tab] keeping the screens stacked on it, like tapping it in the tab bar.
void openTab(GoRouter router, AppTab tab) {
  final shell = _shells[router];
  if (shell != null) {
    shell.goBranch(tab.index);
  } else {
    router.go(tab.path);
  }
}

/// SPEC-CHAT-003 REQ-002: what a caller asked the chat tab for (input mode and a request start for the input).
class ChatRequest {
  const ChatRequest({this.text = false, this.fill});

  /// Text mode; false asks the empty conversation to listen (the old "open the assistant" button).
  final bool text;

  /// A request start for the input ("{이름}에 "); never sent.
  final String? fill;
}

final _chatRequests = Expando<ValueNotifier<ChatRequest?>>('chat requests');

/// The chat tab reads and clears the latest [ChatRequest] (design.md §2: a request survives a redirect that
/// loses `extra`, so the old `/assistant` address works the same way).
ValueNotifier<ChatRequest?> chatRequestsOf(GoRouter router) =>
    _chatRequests[router] ??= ValueNotifier<ChatRequest?>(null);

/// The shell's selected branch is the chat tab (index 0); before the shell registers, the location decides.
bool _chatBranchSelected(GoRouter router) {
  final shell = _shells[router];
  return shell == null
      ? router.state.uri.path == AppTab.chat.path
      : shell.currentIndex == AppTab.chat.index;
}

// @MX:ANCHOR: [AUTO] "The chat tab is what the user sees": the approval alert, the new-result dot and the chat
// screen's own settle timer all ask this one question.
// @MX:REASON: A path prefix or router.canPop() misjudges sheets and stacked screens (audit 1 M1, audit 2 S1);
// sheets and dialogs never count, so a menu sheet over the chat keeps it "on top".
// @MX:SPEC: SPEC-CHAT-003 REQ-002
/// The chat branch is selected and its first screen `/` is the current location.
bool isChatOnTop(GoRouter router) =>
    _chatBranchSelected(router) && router.state.uri.path == AppTab.chat.path;

/// SPEC-CHAT-003 REQ-002 (OD-12 (A)): selects the chat tab with its own branch back on its first screen; other
/// tabs keep their screens. [text] and [fill] reach the chat input through [chatRequestsOf]. No `pop` loop:
/// `goBranch` moves on the next frame, so a pop here would close the wrong branch (design.md §2).
void openAssistant(GoRouter router, {bool text = false, String? fill}) {
  final shell = _shells[router];
  if (shell != null) {
    shell.goBranch(AppTab.chat.index, initialLocation: true);
  } else {
    router.go(AppTab.chat.path);
  }
  chatRequestsOf(router).value = ChatRequest(
    text: text || fill != null,
    fill: fill,
  );
}

/// SPEC-CHAT-002 REQ-010 with SPEC-CHAT-003 REQ-002: as it is when the chat tab is on top, otherwise the chat
/// branch returns to its first screen (a plan card over it closes) in text mode.
void openAssistantForApproval(GoRouter router) {
  if (isChatOnTop(router)) return;
  openAssistant(router, text: true);
}

// Everything the conversation opens is a route of the chat branch, so back returns to the conversation.

/// The plan card over the conversation; back returns to the conversation with its input.
void openAssistantPlan(GoRouter router, PlanDraft draft) =>
    router.pushNamed(RouteNames.plan, extra: draft);

/// Place selection over the conversation (SPEC-PLACE-001 REQ-009); back returns to the conversation.
void openAssistantPlaces(GoRouter router, PlaceSearchStart start) =>
    router.pushNamed(RouteNames.places, extra: start);

/// Settings over the conversation (the request needs the requester's name).
void openAssistantSettings(GoRouter router) =>
    router.pushNamed(RouteNames.chatSettings);

/// The manual form over the conversation.
void openAssistantManual(GoRouter router) =>
    router.pushNamed(RouteNames.newCall);

/// Settings from a screen that may sit over the conversation (the plan card): the chat branch's settings while
/// the chat tab is selected, the "내 정보" route elsewhere.
void openSettings(GoRouter router) => router.pushNamed(
  _chatBranchSelected(router) ? RouteNames.chatSettings : RouteNames.settings,
);

/// The live call screen over the task screen (SPEC-ASSIST-001 REQ-012).
void openLiveCall(GoRouter router, String taskId) =>
    router.pushNamed(RouteNames.liveCall, pathParameters: {'id': taskId});

/// The call ended: back to the task screen underneath (a pop, so it is not stacked twice); opened as the
/// first route there is none, so the task opens on the tasks tab instead.
void closeLiveCall(GoRouter router, String taskId) {
  if (router.canPop()) {
    router.pop();
  } else {
    openTask(router, taskId);
  }
}

/// The live call location of [taskId] (the approval alert stays quiet there too).
String liveCallLocation(GoRouter router, String taskId) =>
    router.namedLocation(RouteNames.liveCall, pathParameters: {'id': taskId});

/// The detail location of [taskId], for comparisons with the current location.
String taskLocation(GoRouter router, String taskId) =>
    router.namedLocation(RouteNames.task, pathParameters: {'id': taskId});
