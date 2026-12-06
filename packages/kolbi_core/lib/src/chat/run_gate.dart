import 'package:meta/meta.dart';

import '../contacts/contact_match.dart';
import '../models/agent_models.dart';
import '../models/call_models.dart' show ApprovalKind, TaskStatus;
import 'chat_approval.dart';

// SPEC-AGENT-001 design.md §7 (REQ-022, REQ-023): the pure rules behind the run cards. The screen draws and
// sends; nothing here reaches the server.

/// Whether a spoken approval may answer a run confirm card, or why not.
enum RunConfirmGate {
  allowed(null),

  /// REQ-023: R3 (and any risk this app does not know) is button-only.
  needsButton('돈이 걸린 단계는 버튼으로 확정해 주세요'),

  /// AC-023c: a contact call whose number is not picked yet.
  pickFirst('번호를 먼저 골라 주세요'),
  tooMany(null),
  changed(null),
  tooSoon(null),
  busy(null);

  const RunConfirmGate(this._text);
  final String? _text;

  /// The assistant's sentence for a refusal (the call gate's own words where they are the same rule).
  String? get text =>
      _text ??
      switch (this) {
        tooMany => SpokenApproveGate.tooMany.text,
        changed => SpokenApproveGate.changed.text,
        tooSoon => SpokenApproveGate.tooSoon.text,
        busy => SpokenApproveGate.busy.text,
        _ => null,
      };
}

// @MX:ANCHOR: [AUTO] The only rule for a spoken approval of a run step (R3 never, R2 like a call approval).
// @MX:REASON: REQ-023: R3 is button-only on the device as on the server; R2 reuses spokenApproveGate so a run card
// never opens a looser voice path than a call approval; a contact call needs its number first.
// @MX:SPEC: SPEC-AGENT-001 REQ-023
RunConfirmGate runConfirmGate({
  required RiskLevel risk,
  required int queueLength,
  required bool settled,
  required bool sameAsSeen,
  required bool busy,
  bool numberReady = true,
}) {
  if (risk == RiskLevel.r3) return RunConfirmGate.needsButton;
  final call = spokenApproveGate(
    queueLength: queueLength,
    settled: settled,
    sameAsSeen: sameAsSeen,
    busy: busy,
    // A run step's own risk decides; a voice-approvable kind keeps the other conditions only.
    kind: ApprovalKind.other,
  );
  final gate = switch (call) {
    SpokenApproveGate.allowed => RunConfirmGate.allowed,
    SpokenApproveGate.tooMany => RunConfirmGate.tooMany,
    SpokenApproveGate.changed => RunConfirmGate.changed,
    SpokenApproveGate.tooSoon => RunConfirmGate.tooSoon,
    SpokenApproveGate.busy => RunConfirmGate.busy,
    SpokenApproveGate.needsButton => RunConfirmGate.needsButton,
  };
  if (gate == RunConfirmGate.allowed && !numberReady) {
    return RunConfirmGate.pickFirst;
  }
  return gate;
}

/// AC-022e: what the device found for a contact-source call.
enum ContactLookupKind {
  found(null),
  choose(null),
  notFound('contact_not_found'),
  permissionDenied('contact_permission_denied');

  const ContactLookupKind(this.reason);

  /// The handoff reason sent with `decision: "handoff"`; null when there is a number to send.
  final String? reason;
}

@immutable
class ContactLookup {
  const ContactLookup(this.kind, [this.candidates = const []]);
  final ContactLookupKind kind;
  final List<ContactCandidate> candidates;
}

/// One match is shown, several are picked from, none or no permission hand the call to the user (N-3).
ContactLookup contactLookupFor(
  List<ContactCandidate> matches, {
  required bool permitted,
}) {
  if (!permitted)
    return const ContactLookup(ContactLookupKind.permissionDenied);
  if (matches.isEmpty) return const ContactLookup(ContactLookupKind.notFound);
  return ContactLookup(
    matches.length == 1 ? ContactLookupKind.found : ContactLookupKind.choose,
    matches,
  );
}

/// What a run asks of the user in the conversation's "지금 할 일" slot.
enum RunSlot { none, plan, confirm, handoff }

RunSlot runSlotOf(AgentRun run) => switch (run.status) {
  RunStatus.awaitingPlanApproval => RunSlot.plan,
  RunStatus.awaitingConfirm when run.pendingConfirm != null => RunSlot.confirm,
  RunStatus.waitingUser => RunSlot.handoff,
  _ => RunSlot.none,
};

/// N-7: a call of this run is connecting or connected, so cancelling hangs it up at once.
bool runHasLiveCall(
  AgentRun run,
  TaskStatus? Function(String taskId) statusOf,
) {
  for (final step in run.steps) {
    final id = step.callTaskId;
    if (id == null) continue;
    final status = statusOf(id);
    if (status == TaskStatus.dialing ||
        status == TaskStatus.ringing ||
        status == TaskStatus.inProgress) {
      return true;
    }
  }
  return false;
}

/// The cancel confirmation's sentence (OD-7 N-7).
String runCancelText(bool liveCall) =>
    liveCall ? '이 일을 멈출까요? 연결된 통화는 바로 끊겨요.' : '이 일을 멈출까요? 아직 하지 않은 단계는 하지 않아요.';

/// The step line note for a risk (design.md §7). Owner review 1: a step whose whole content the card shows is
/// approved by [시작] and goes as shown; an R2 step decided later and every R3 step still ask right before.
String? runStepNote(RunStep step) {
  if (step.startPreview != null) {
    return switch (step.tool) {
      'phone.call' => '시작하면 이대로 전화해요',
      'web.submit' => '시작하면 이대로 제출해요',
      _ => '시작하면 이대로 보내요',
    };
  }
  return step.risk == RiskLevel.r2 || step.risk == RiskLevel.r3
      ? '실행 전에 다시 물어요'
      : null;
}

/// design.md §7: a step the AI marked to re-plan after.
const runReplanNote = '알아본 뒤 다음 단계를 정해요';
