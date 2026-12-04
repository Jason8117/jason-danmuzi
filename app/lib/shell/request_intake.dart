import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';

import '../features/calls/data/calls_repository.dart';
import '../features/calls/presentation/call_templates.dart';
import 'task_feed.dart';

// SPEC-ASSIST-001: the assistant's request box needs the call feature's intake, templates and recent places.
// Features never import each other (SPEC-SHELL-001 REQ-018), so the shell hands them over, as task_feed does.

/// The request templates ("이런 부탁도 할 수 있어요"), in display order.
final requestTemplatesProvider = Provider<List<CallTemplate>>(
  (ref) => callTemplates,
);

/// "최근 장소"; null while the task list loads or after it failed (the group is then hidden).
final recentPlacesProvider = Provider<List<Counterparty>?>(
  (ref) => switch (ref.watch(taskListProvider)) {
    AsyncData(:final value) => recentCounterparties(value),
    _ => null,
  },
);

/// What a one-line request to `POST /v1/intake` came back with: the result, or the sentence for its error.
typedef IntakeOutcome = ({IntakeResult? result, String? error});

/// Sends a one-line request to `POST /v1/intake` (SPEC-INTAKE-001 REQ-017) and shows nothing itself, so the
/// conversation can say the error as an assistant line (SPEC-CHAT-001 REQ-006). A server without the endpoint
/// gets a blank draft with nothing missing (REQ-022). The whole result is returned because `missing` decides
/// whether place selection opens (SPEC-PLACE-001 REQ-009).
/// SPEC-INTENT-001 REQ-001: [context] is [intakeContextFor]'s `history`, `pending` and `tasks`.
Future<IntakeOutcome> requestIntakeResult(
  WidgetRef ref,
  String text, {
  Map<String, Object?> context = const {},
}) async {
  try {
    // The input has no language picker; the plan card can switch the call language.
    final result = await ref
        .read(callsRepositoryProvider)
        .intake(text, CallLanguage.ko, context: context);
    return (result: result, error: null);
  } on ApiException catch (error) {
    if (error.statusCode == 404) {
      return (result: IntakeResult(draft: PlanDraft.blank(text)), error: null);
    }
    return (result: null, error: describeError(error));
  } catch (error) {
    return (result: null, error: describeError(error));
  }
}

/// SPEC-SRV-002 REQ-001/006: [통화에 전하기] through the call feature's repository; errors are thrown as they come
/// (the screen picks the sentence by the error code).
Future<GuidanceDelivery> requestGuidance(
  WidgetRef ref,
  String taskId,
  String text,
) async =>
    (await ref.read(callsRepositoryProvider).guidance(taskId, text)).delivery;

/// SPEC-SRV-002 REQ-018, REQ-022: how an attachment read ended.
sealed class AttachmentReadOutcome {
  const AttachmentReadOutcome();
}

final class AttachmentReadDone extends AttachmentReadOutcome {
  const AttachmentReadDone(this.result);
  final AttachmentReadResult result;
}

/// Why nothing was read: the sentence for the line, and whether the user pressed [그만 읽기].
final class AttachmentReadNotDone extends AttachmentReadOutcome {
  const AttachmentReadNotDone(this.text, {this.stopped = false});
  final String text;
  final bool stopped;
}

/// `POST /v1/attachments/read` through the call feature's repository (features never import each other).
Future<AttachmentReadOutcome> requestAttachmentRead(
  WidgetRef ref,
  List<({String kind, String mime, String data})> items, {
  String? text,
  Future<void>? abortTrigger,
  bool Function()? stopped,
}) async {
  try {
    final result = await ref
        .read(callsRepositoryProvider)
        .readAttachments(items, text: text, abortTrigger: abortTrigger);
    return result.limitReached
        ? const AttachmentReadNotDone('오늘 첨부 읽기 횟수를 다 썼어요')
        : AttachmentReadDone(result);
  } catch (error) {
    if (stopped?.call() ?? false) {
      return const AttachmentReadNotDone('읽기를 멈췄어요', stopped: true);
    }
    return AttachmentReadNotDone(switch (error) {
      ApiException(statusCode: 413) => '첨부가 너무 커요',
      ApiException(statusCode: 415) => '이 형식은 아직 읽지 못해요',
      _ => '첨부를 읽지 못했어요',
    });
  }
}

/// SPEC-INTENT-001 REQ-012, REQ-016: how a lookup ended.
sealed class LookupOutcome {
  const LookupOutcome();
}

final class LookupAnswered extends LookupOutcome {
  const LookupAnswered(this.result);
  final LookupResult result;
}

/// The server could not answer (503, a timeout, the network); [stopped] when the user pressed [그만 찾기].
final class LookupNotAnswered extends LookupOutcome {
  const LookupNotAnswered({this.stopped = false});
  final bool stopped;
}

/// `POST /v1/lookup` through the call feature's repository (features never import each other).
Future<LookupOutcome> requestLookup(
  WidgetRef ref,
  String query,
  LookupKind kind, {
  Future<void>? abortTrigger,
  List<String> personNames = const [],
}) async {
  try {
    return LookupAnswered(
      await ref
          .read(callsRepositoryProvider)
          .lookup(
            query,
            kind,
            abortTrigger: abortTrigger,
            personNames: personNames,
          ),
    );
  } on ApiException catch (error) {
    return LookupNotAnswered(stopped: error.code == 'aborted');
  } catch (_) {
    return const LookupNotAnswered();
  }
}
