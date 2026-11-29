import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/config/app_settings.dart';
import '../../../../core/widgets/trust_notice.dart';
import '../../../../shell/chat_cards.dart';
import '../../application/calls_controller.dart';

/// REQ-010: the answer when the server did not answer (no response or the 20 s timeout); the task may exist.
const maybeCalledLine = '전화가 걸렸을 수도 있어요. 업무 탭에서 먼저 확인해 주세요';

// @MX:ANCHOR: [AUTO] The one gate every call created from the conversation passes (confirm card start, the
// countdown's 0 s and [지금 걸기], each also after a "걸어" command).
// @MX:REASON: REQ-010, REQ-013, REQ-015 — the trust notice is checked here, the controller's sending mark
// keeps it to one request, the result lands even if the card is gone, and it never navigates.
// @MX:SPEC: SPEC-CHAT-001 REQ-013
/// Sends [request] once, after the trust notice; the result goes to [callbacks] only. Never retried.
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
  try {
    final created = await calls.create(request(settings));
    HapticFeedback.lightImpact();
    callbacks.finishStart(
      ChatStarted(taskId: created.id, targetName: created.targetName),
    );
  } on ApiException catch (error) {
    if (error.code == 'network') {
      // The server may have created the task: say so and read the list once; never send again by itself.
      callbacks.finishStart(const ChatStartFailed(maybeCalledLine));
      try {
        await calls.refresh();
      } catch (_) {}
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
