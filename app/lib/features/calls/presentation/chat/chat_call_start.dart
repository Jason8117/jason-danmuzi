import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/config/app_settings.dart';
import '../../../../core/widgets/trust_notice.dart';
import '../../../../shell/chat_cards.dart';
import '../../../../shell/connections.dart' show busyTimesSourceProvider;
import '../../../../shell/server_info.dart';
import '../../application/calls_controller.dart';

/// REQ-010: the answer when the server did not answer (no response or the 20 s timeout); the task may exist.
const maybeCalledLine = '전화가 걸렸을 수도 있어요. 업무 탭에서 먼저 확인해 주세요';

/// Sync audit 1 N2: the same doubt for [예약하기].
const maybeScheduledLine = '예약이 만들어졌을 수도 있어요. 업무 탭에서 먼저 확인해 주세요';

/// SPEC-SRV-001 REQ-005: the server already took this start with another body under the same key.
const idempotencyReusedLine = '같은 시작 요청이 이미 처리됐어요. 업무 탭에서 확인해 주세요';

/// SPEC-SCHED-001 REQ-015 (3)(4): the schedule answers.
const scheduleNotAcceptedLine = '이 서버가 예약을 받지 못해 취소했어요';
const invalidCallAtLine = '예약 시각은 지금부터 30일 안에서 골라 주세요';
const tooManyScheduledLine = '예약은 20개까지 할 수 있어요';

// @MX:WARN: [AUTO] Sends the same request object a second time after a network error.
// @MX:REASON: Safe only because the server replays the same Idempotency-Key (SPEC-SRV-001 REQ-004/005); a server
// without the `idempotency` feature never gets a key and never gets a resend.
/// Where a new task's busy ranges come from (the shell's `busyTimesSourceProvider`, SPEC-INTG-001 REQ-018).
typedef BusyTimesSource = Future<List<TimeRange>?> Function(
  NewCallRequest request,
  ServerInfo? server,
);

/// The request with a fresh key when the server supports it, created once; a network error is retried once with
/// the very same object. Without the feature: no key, no retry (today's behaviour).
/// SPEC-INTG-001 REQ-018: [busy] is asked once, before the key, and the resend carries the same ranges; a
/// 400 `invalid_busy_times` is answered by one more request without them under a new key (no sentence shown).
Future<CallTask> createWithOneResend(
  CallsController calls,
  NewCallRequest request,
  ServerInfo? server, {
  BusyTimesSource? busy,
}) async {
  final ranges = busy == null ? null : await busy(request, server);
  final withBusy = ranges == null ? request : request.withBusyTimes(ranges);
  final keyed = server?.has('idempotency') == true;
  NewCallRequest key(NewCallRequest r) =>
      keyed ? r.withIdempotencyKey(newIdempotencyKey()) : r;
  final first = key(withBusy);
  try {
    try {
      return await calls.create(first);
    } on ApiException catch (error) {
      if (!keyed || !error.isNetwork) rethrow;
      return await calls.create(first);
    }
  } on ApiException catch (error) {
    if (error.code != 'invalid_busy_times' || withBusy.busyTimes == null) {
      rethrow;
    }
    return calls.create(key(request.withBusyTimes(null)));
  }
}

// @MX:ANCHOR: [AUTO] The one gate every call created from the conversation passes (confirm card start, the
// countdown's 0 s and [지금 걸기], each also after a "걸어" command).
// @MX:REASON: REQ-010, REQ-013, REQ-015 — the trust notice is checked here, the controller's sending mark
// keeps it to one request, the result lands even if the card is gone, and it never navigates.
// @MX:SPEC: SPEC-CHAT-001 REQ-013
/// Sends [request] after the trust notice; the result goes to [callbacks] only. Resent once with the same key
/// only when the server supports `idempotency` (SPEC-SRV-001 REQ-005).
Future<void> startCallFromChat(
  BuildContext context,
  WidgetRef ref, {
  required NewCallRequest Function(AppSettings settings) request,
  required ChatCardCallbacks callbacks,
}) async {
  // SPEC-FOLLOWUP-001 REQ-014: only the sheet's [확인했어요] acknowledges the notice.
  if (!ref.read(settingsProvider).trustNoticeAcknowledged) {
    if (!await ensureTrustAcknowledged(context, ref) || !context.mounted) {
      return;
    }
  }
  final settings = ref.read(settingsProvider);
  // Read before the await: the card may be gone when the answer arrives.
  final calls = ref.read(callsControllerProvider.notifier);
  if (!callbacks.beginStart()) return;
  final built = request(settings);
  try {
    final created = await createWithOneResend(
      calls,
      built,
      currentServerInfo(ref),
      busy: ref.read(busyTimesSourceProvider),
    );
    // REQ-015 (3): a server that dropped callAt made an ordinary task; it never had autoStart, so it waits
    // for approval. Cancel it once and say so.
    if (built.callAt != null && created.status != TaskStatus.scheduled) {
      try {
        await calls.cancel(created.id);
      } catch (_) {}
      callbacks.finishStart(const ChatStartFailed(scheduleNotAcceptedLine));
      return;
    }
    HapticFeedback.lightImpact();
    callbacks.finishStart(
      ChatStarted(
        taskId: created.id,
        targetName: created.targetName,
        scheduledAt: created.status == TaskStatus.scheduled
            ? created.callAt
            : null,
        person: created.targetKind == TargetKind.person,
      ),
    );
  } on ApiException catch (error) {
    if (error.code == 'network') {
      // The server may have created the task: say so and read the list once; never send a third time.
      callbacks.finishStart(
        ChatStartFailed(
          built.callAt != null ? maybeScheduledLine : maybeCalledLine,
        ),
      );
      try {
        await calls.refresh();
      } catch (_) {}
      return;
    }
    if (error.code == 'invalid_call_at') {
      callbacks.finishStart(const ChatStartFailed(invalidCallAtLine));
      return;
    }
    if (error.code == 'too_many_scheduled') {
      callbacks.finishStart(const ChatStartFailed(tooManyScheduledLine));
      return;
    }
    if (error.code == 'idempotency_key_reused') {
      callbacks.finishStart(const ChatStartFailed(idempotencyReusedLine));
      return;
    }
    callbacks.finishStart(
      ChatStartFailed(
        describeError(error),
        phoneProblem:
            error.code == 'invalid_phone' || error.code == 'blocked_number',
      ),
    );
  } catch (error) {
    callbacks.finishStart(ChatStartFailed(describeError(error)));
  }
}
