import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kolbi_core/kolbi_core.dart';

import '../features/calls/application/calls_controller.dart'
    show liveStatusProvider;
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

/// SPEC-MEM-001 REQ-019: the server lists `conversation_context` — only then the 10-item window, the result lines,
/// the carry line and the run body's `said` / `context` go out.
final conversationContextEnabledProvider = Provider<bool>(
  (ref) =>
      ref.watch(serverInfoProvider).value?.has('conversation_context') ?? false,
);

/// SPEC-MEM-001 REQ-019 (design.md §3.1): the server lists `memory` — only then the saved facts go out, the
/// answer's memory fields are read and the memory screen can change anything.
final memoryFeatureProvider = Provider<bool>(
  (ref) => ref.watch(serverInfoProvider).value?.has('memory') ?? false,
);

/// SPEC-CHAT-003 REQ-004: whether `/v1/config` said practice (`realCalls: false`); false while unknown.
final practiceServerProvider = Provider<bool>(
  (ref) => ref.watch(serverInfoProvider).value?.realCalls == false,
);

/// SPEC-CHAT-003 REQ-004: the live channel is reconnecting (the chat tab's one-line notice).
final liveDisconnectedProvider = Provider<bool>(
  (ref) => ref.watch(liveStatusProvider) == LiveStatus.disconnected,
);
