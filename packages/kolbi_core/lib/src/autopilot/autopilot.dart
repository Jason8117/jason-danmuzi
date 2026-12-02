import 'package:meta/meta.dart';

import '../models/call_models.dart';
import '../models/intake_models.dart';
import '../models/place_models.dart';

// SPEC-AUTOPILOT-001: when the app proceeds to a call without asking. The screens only follow these two
// decisions (plan.md §A.0); the server's autoStart path and in-call approvals are unchanged.

/// How a request becomes a call (REQ-001). Stored on the device only; a missing value is [auto] (OD-8).
enum CallStartMode {
  /// A settled request counts down on SCR-A02, then starts like [이대로 시작].
  auto,

  /// Today's flow: the place list, then the plan card and [이대로 시작].
  confirm;

  /// Missing → [auto] (everyone, OD-8); an unknown value → [confirm], the safer one.
  static CallStartMode parse(String? value) => switch (value) {
    null || 'auto' => auto,
    _ => confirm,
  };
}

/// OD-1: the countdown on SCR-A02.
const autoDialCountdown = Duration(seconds: 5);

/// Where SCR-A02 was opened from; [CallStartMode.auto]'s [수정] goes back accordingly (REQ-010).
enum AutoDialOrigin { intake, place }

/// What SCR-A02 receives. Kept in screen memory only; [placeAddress] is for display, never stored (D-8).
@immutable
class AutoDialStart {
  const AutoDialStart({
    required this.draft,
    required this.origin,
    this.placeAddress,
    this.targetKind,
  });

  final PlanDraft draft;
  final AutoDialOrigin origin;

  /// SPEC-SCHED-001 REQ-015 (1): sent with the countdown's request.
  final TargetKind? targetKind;

  /// The auto-picked place's address, so a place in another city can be spotted before the call (§A.4).
  final String? placeAddress;
}

/// A practice server: `mode == practice` on newer servers (SPEC-SRV-001 REQ-021); otherwise `/v1/config` says
/// `simulated` and no real calls. An older server without `provider` also reads `realCalls` as false, so
/// `realCalls` alone is not enough (plan.md §A.2).
bool isPracticeServer(ServerInfo? server) {
  if (server == null) return false;
  final mode = server.mode;
  if (mode != null) return mode == 'practice';
  return server.provider == 'simulated' && !server.realCalls;
}

final _e164 = RegExp(r'^\+[1-9][0-9]{7,14}$');

/// Same limit as the plan card and the server's `CreateTaskBody`, in UTF-16 units.
const _maxGoalLength = 1000;

// @MX:ANCHOR: [AUTO] The only gate between an intake result and a call that starts without the plan card.
// @MX:REASON: Every condition here keeps a call from starting on a guess (REQ-004, REQ-005, OD-3, OD-4); widening one needs an owner decision.
// @MX:SPEC: SPEC-AUTOPILOT-001 REQ-004
/// True only when the target and number are settled (plan.md §A.2 rules 1-6). The requester's name is
/// checked before intake by the assistant, and the server checks the number again on create.
bool autoDialReady(IntakeResult r, ServerInfo? server) {
  final d = r.draft;
  final trusted =
      d.source == IntakeSource.llm ||
      (d.source == IntakeSource.heuristic && isPracticeServer(server));
  final phone = d.phoneNumber;
  final goal = d.goal.trim();
  return trusted &&
      r.missing.isEmpty &&
      (d.targetName?.trim().isNotEmpty ?? false) &&
      phone != null &&
      _e164.hasMatch(phone) &&
      !d.numberBlocked &&
      (d.phoneSource == PhoneSource.text ||
          d.phoneSource == PhoneSource.history) &&
      goal.length >= 5 &&
      goalWithConditions(goal, d.conditions).length <= _maxGoalLength;
}

// @MX:ANCHOR: [AUTO] Decides whether place selection calls a place the user did not choose.
// @MX:REASON: The gates (SPEC-AUTOPILOT-001 rules 0-2, 5-6) and the server's judgement each close a way to call the
// wrong place; SPEC-SRV-001 replaced the region-word and relevance rules with the server's firstRelevance.
// @MX:SPEC: SPEC-SRV-001 REQ-014
/// The place to call without showing the list, or null to show it: the first callable place in the server's order,
/// only on a real-call server, for an AI interpretation with a server or name search term, never for a person or
/// a request with a call time, with the position when "근처", from Kakao, and only when the server judged it relevant.
Place? autoPickFor(
  PlaceSearchStart s,
  PlaceSearchResult r,
  ServerInfo? server, {
  required bool usedPosition,
}) {
  if (server?.realCalls != true) return null; // 0
  if (s.draft.source != IntakeSource.llm) return null; // 1
  if (s.keywordFrom == PlaceKeywordFrom.sentence) return null; // 2
  if (s.targetKind == TargetKind.person) return null;
  if (s.scheduled) return null; // REQ-012
  if (s.nearby && !usedPosition) return null;
  if (r.source != PlaceSearchSource.kakao) return null; // 5
  final first = r.places.where((p) => p.callable).firstOrNull; // 6
  if (first == null) return null;
  return r.firstRelevance == PlaceRelevance.relevant ? first : null;
}

/// The request [이대로 시작] sends from an untouched plan card (plan_card_screen.dart:94-103), so the
/// countdown and the plan card start the same call (AC-008 (4)).
NewCallRequest newCallRequestFor(
  PlanDraft draft, {
  required String requesterName,
  String? callbackNumber,
  TargetKind? targetKind,
  DateTime? callAt,
}) => NewCallRequest(
  targetName: draft.targetName?.trim() ?? '',
  phoneNumber: draft.phoneNumber ?? '',
  goal: goalWithConditions(draft.goal.trim(), draft.conditions),
  context: draft.context?.trim() ?? '',
  language: draft.language,
  requesterName: requesterName,
  callbackNumber: callbackNumber,
  autoStart: true,
  conditions: draft.conditions,
  // SPEC-SCHED-001 REQ-015: with callAt the request leaves autoStart out (NewCallRequest.toJson).
  targetKind: targetKind,
  callAt: callAt,
);
