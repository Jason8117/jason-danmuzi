import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shell/account_session.dart';

import 'package:kolbi_core/kolbi_core.dart';

import '../../../core/chat/device_conversation_store.dart'
    show accountDataOwnerProvider;
import '../../../core/config/app_settings.dart';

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
  // SPEC-AUTH-001 REQ-019: a logged-in server gets the login's tokens; the development server its one token.
  if (ref.watch(authControllerProvider.select((a) => a.accounts))) {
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

final callsRepositoryProvider = Provider<CallsRepository>(
  (ref) => CallsRepository(ref.watch(apiClientProvider)),
);

final serverInfoProvider = FutureProvider<ServerInfo>(
  (ref) => ref.watch(callsRepositoryProvider).serverInfo(),
);
