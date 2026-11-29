import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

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
Future<IntakeOutcome> requestIntakeResult(WidgetRef ref, String text) async {
  try {
    // The input has no language picker; the plan card can switch the call language.
    final result = await ref
        .read(callsRepositoryProvider)
        .intake(text, CallLanguage.ko);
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

/// [requestIntakeResult] with the error in a snack bar; null after an error.
Future<IntakeResult?> requestIntake(
  WidgetRef ref,
  ScaffoldMessengerState messenger,
  String text,
) async {
  final outcome = await requestIntakeResult(ref, text);
  if (outcome.error case final error?) {
    messenger.showSnackBar(SnackBar(content: Text(error)));
  }
  return outcome.result;
}
