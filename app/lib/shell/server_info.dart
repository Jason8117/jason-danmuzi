import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kolbi_core/kolbi_core.dart';

import '../features/calls/data/calls_repository.dart';

// SPEC-AUTOPILOT-001 plan.md §A.2: the assistant and place selection read `/v1/config` through the shell,
// like request_intake and place_search; features never import each other (SPEC-SHELL-001 REQ-018).

/// The server info already read, or null (not read yet, failed). Reading it also starts the request.
ServerInfo? currentServerInfo(WidgetRef ref) =>
    ref.read(serverInfoProvider).value;

/// The server info, waiting at most [timeout]; a failure or a timeout reads as unknown (null).
Future<ServerInfo?> serverInfoWithin(WidgetRef ref, Duration timeout) async {
  try {
    return await ref.read(serverInfoProvider.future).timeout(timeout);
  } catch (_) {
    return null;
  }
}
