import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shell/account_session.dart';

import 'package:kolbi_core/kolbi_core.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../../core/chat/device_conversation_store.dart'
    show accountDataOwnerProvider, accountsModeProvider;
import '../../../core/config/app_settings.dart';
import '../../../core/config/build_mode.dart';

export 'package:kolbi_core/kolbi_core.dart'
    show
        CallsEvent,
        TasksSnapshot,
        TaskUpdated,
        TaskDeleted,
        CallsRepository,
        ApprovalVia,
        GuidanceDelivery,
        GuidanceResult;

final apiClientProvider = Provider<ApiClient>((ref) {
  final settings = ref.watch(settingsProvider);
  // SPEC-AUTH-001 AC-023 b: a release build with no usable address calls nothing.
  if (ref.watch(appUpdateRequiredProvider)) {
    return ApiClient(baseUrl: settings.serverUrl, client: NoServerClient());
  }
  // SPEC-AUTH-001 REQ-019: a logged-in server gets the login's tokens; the development server its one token.
  // Third review M-A: the mode only. Watching the login controller here made a cycle (login controller →
  // call list → this client → login controller) that stops a debug build on "your login ended".
  // Review Nit4: a release build only talks to a logged-in server, so not even the moment before the login
  // starts sends the development token (KOLBI_DEV_SETTINGS included).
  if (ref.watch(accountsModeProvider) || ref.watch(buildModeProvider).release) {
    // SPEC-AUTH-001 AC-022 c: a new client per account, so every repository and list built on it is new too.
    ref.watch(accountDataOwnerProvider);
    return ApiClient(
      baseUrl: settings.serverUrl,
      tokens: ref.watch(sessionTokensProvider),
      client: ref.watch(authHttpClientProvider),
    );
  }
  final client = ApiClient(
    baseUrl: settings.serverUrl,
    token: settings.apiToken,
  );
  ref.onDispose(client.close);
  return client;
});

/// Opens the login live channel's socket; null is the platform's WebSocket. Tests put a fake socket here so the
/// whole app runs with its real providers and only the network faked (SPEC-AUTH-001 third review M-A).
final liveSocketConnectorProvider =
    Provider<WebSocketChannel Function(Uri uri, Map<String, String> headers)?>(
      (ref) => null,
    );

final callsRepositoryProvider = Provider<CallsRepository>(
  (ref) => CallsRepository(
    ref.watch(apiClientProvider),
    connector: ref.watch(liveSocketConnectorProvider),
  ),
);

final serverInfoProvider = FutureProvider<ServerInfo>(
  (ref) => ref.watch(callsRepositoryProvider).serverInfo(),
);
