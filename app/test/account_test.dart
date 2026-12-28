// SPEC-AUTH-001 AC-019 e, AC-020 b, AC-021 a/b/f/g, AC-022 a-c/f-i/l, AC-024 b/c: the app's login against a
// scripted accounts server (never a real provider: every sign-in is a fake).
import 'dart:async';
import 'dart:convert';
import 'dart:io' show File;

import 'package:callmate/app.dart';
import 'package:callmate/core/auth/login_port.dart';
import 'package:callmate/core/chat/attachment_files.dart';
import 'package:callmate/core/chat/attachment_read_consent.dart';
import 'package:callmate/core/chat/conversation_store.dart';
import 'package:callmate/core/chat/device_conversation_store.dart';
import 'package:callmate/core/config/app_settings.dart';
import 'package:callmate/core/config/build_mode.dart';
import 'package:callmate/core/memory/memory_store.dart' show memoryProvider;
import 'package:callmate/core/widgets/common.dart' show describeError;
import 'package:callmate/features/account/presentation/login_screens.dart';
import 'package:callmate/features/connections/calendar/calendar_port.dart';
import 'package:callmate/features/calls/application/calls_controller.dart'
    show callsControllerProvider, liveStatusProvider, pendingApprovalsProvider;
import 'package:callmate/features/assistant/conversation.dart'
    show conversationProvider;
import 'package:callmate/features/calls/data/calls_repository.dart'
    show
        apiClientProvider,
        callsRepositoryProvider,
        liveSocketConnectorProvider;
import 'package:callmate/features/routines/routines_controller.dart'
    show routinesControllerProvider;
import 'package:callmate/shell/run_feed.dart' show runsControllerProvider;
import 'package:callmate/shell/account_session.dart';
import 'package:callmate/shell/connections.dart';
import 'package:callmate/features/connections/calendar/google_calendar_adapter.dart'
    show PlatformGoogleSignIn;
import 'package:callmate/features/connections/mail/fake_mail.dart';
import 'package:callmate/shell/chat_cards.dart' show ChatStarted;
import 'package:callmate/shell/navigation.dart';
import 'package:callmate/shell/server_info.dart';
import 'package:callmate/shell/routes.dart' show RouteNames;
import 'package:callmate/shell/routine_feed.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'support/fake_connections.dart';
import 'support/fake_notification_scheduler.dart';
import 'support/fake_routines_repository.dart';
import 'support/fakes.dart' show approvalJson;
import 'support/shell_support.dart';

/// The accounts server: an ID token `<provider>-<user>` names the account `acct-<user>`.
class AccountsServer {
  final consented = <String>{};
  final withdrawn = <String>{};
  final requests = <http.Request>[];

  /// Account of each refresh token.
  final _refresh = <String, String>{};
  final _access = <String, String>{};
  var _n = 0;

  /// When set, the refresh waits for it.
  Completer<void>? holdRefresh;
  bool accountsMode = true;
  List<String> extraNext = const [];
  List<String> manualRevoke = const [];

  /// PR④: a server that confirms numbers; [phones] holds each account's masked number, [phoneCode] the code.
  bool phoneVerification = false;
  final phones = <String, String>{};
  String phoneCode = '123456';
  Duration phoneTtl = const Duration(minutes: 3);

  /// The next `/phone/start` answers with this error code.
  String? phoneStartError;

  /// Forces the next refreshes to answer with this error code.
  String? refreshError;

  /// Runs once the withdrawal is recorded, before its answer goes back.
  void Function()? onWithdraw;

  /// When set, the withdrawal's answer waits for it.
  Completer<void>? holdWithdraw;

  /// Each account's tasks and routines, as `/v1/tasks` and `/v1/routines` list them (real-provider shell).
  final tasks = <String, List<Map<String, dynamic>>>{};
  final routines = <String, List<Map<String, dynamic>>>{};

  /// When it returns an answer, that answer replaces the route's own (a Wi-Fi login page, a broken body).
  http.Response? Function(http.Request r)? answer;

  http.Response _json(Object body, [int status = 200]) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json'},
  );

  http.Response _error(String code, int status) =>
      _json({'error': code, 'message': code}, status);

  Map<String, dynamic> _pair(String account) {
    final n = ++_n;
    _refresh['r$n'] = account;
    _access['a$n'] = account;
    return {
      'accessToken': 'a$n',
      'accessExpiresAt': shellNow
          .add(const Duration(minutes: 30))
          .toIso8601String(),
      'refreshToken': 'r$n',
    };
  }

  Map<String, dynamic> _view(String account) => {
    'id': account,
    'provider': 'kakao',
    'phoneVerification': phoneVerification,
    'phone': ?phones[account],
    'consent': {'termsVersion': 't1', 'privacyVersion': 'p1'},
  };

  List<String> _next(String account) => [
    if (!consented.contains(account)) 'consent',
    if (phoneVerification && !phones.containsKey(account)) 'phone',
    ...extraNext,
    'name',
  ];

  String? _bearer(http.Request r) =>
      _access[(r.headers['Authorization'] ?? '').replaceFirst('Bearer ', '')];

  /// Paths that do not reach the server, and paths whose answer is lost on the way back.
  final unreachable = <String>{};
  final loseAnswer = <String>{};
  bool offline = false;

  late final client = MockClient((r) async {
    if (offline || unreachable.contains(r.url.path)) {
      throw http.ClientException('offline', r.url);
    }
    final answer = await _handle(r);
    if (loseAnswer.remove(r.url.path)) {
      throw http.ClientException('answer lost', r.url);
    }
    return answer;
  });

  Future<http.Response> _handle(http.Request r) async {
    requests.add(r);
    if (answer?.call(r) case final replaced?) return replaced;
    final body = r.body.isEmpty
        ? const <String, dynamic>{}
        : jsonDecode(r.body) as Map<String, dynamic>;
    switch (r.url.path) {
      case '/v1/auth/config':
        return accountsMode
            ? _json({
                'mode': 'accounts',
                'providers': ['kakao', 'google', 'fake'],
              })
            : _json({'mode': 'static'});
      case '/v1/auth/challenge':
        final user = body['practiceUser'];
        return _json({
          'challengeId': 'c${++_n}',
          'nonce': 'n$_n',
          if (user != null) 'idToken': 'fake-$user',
        });
      case '/v1/auth/login':
        final user = (body['idToken'] as String).split('-').last;
        if (user == 'bad') return _error('invalid_login', 401);
        final account = 'acct-${user.toLowerCase()}';
        final previous = body['previousRefreshToken'];
        return _json({
          ..._pair(account),
          'account': _view(account),
          'next': _next(account),
          if (previous != null && withdrawn.contains(_refresh[previous]))
            'previousLogin': 'withdrawn',
        });
      case '/v1/auth/refresh':
        await holdRefresh?.future;
        final account = _refresh.remove(body['refreshToken']);
        if (account == null) return _error('session_expired', 401);
        if (refreshError case final code?) return _error(code, 401);
        if (withdrawn.contains(account)) {
          return _error('account_withdrawn', 401);
        }
        return _json(_pair(account));
      case '/v1/auth/logout':
        return http.Response('', 204);
    }
    final account = _bearer(r);
    if (account == null) return _error('token_expired', 401);
    if (withdrawn.contains(account)) return _error('account_withdrawn', 401);
    if (r.url.path == '/v1/account/withdraw') {
      withdrawn.add(account);
      onWithdraw?.call();
      await holdWithdraw?.future;
      return _json({'manualRevoke': manualRevoke});
    }
    if (r.url.path == '/v1/account/phone/start') {
      if (phoneStartError case final code?) {
        phoneStartError = null;
        return _error(code, code == 'too_many_requests' ? 429 : 400);
      }
      return _json({'expiresAt': shellNow.add(phoneTtl).toIso8601String()});
    }
    if (r.url.path == '/v1/account/phone/verify') {
      if (body['code'] != phoneCode) return _error('code_mismatch', 400);
      phones[account] = '010-****-5678';
      return _json({..._view(account), 'next': _next(account)});
    }
    return switch (r.url.path) {
      '/v1/account' => _json({..._view(account), 'next': _next(account)}),
      '/v1/tasks' => _json({'tasks': tasks[account] ?? const []}),
      '/v1/routines' => _json({'routines': routines[account] ?? const []}),
      '/v1/account/consents' => () {
        consented.add(account);
        return http.Response('', 204);
      }(),
      _ => _json(<String, dynamic>{}),
    };
  }
}

class FakeSignIn implements ProviderSignIn {
  FakeSignIn(this.method, {this.configured = true});

  final String method;
  @override
  bool configured;

  /// The user who signs in next; null cancels, `bad` fails at the server, `throw` fails at the provider.
  String? user = 'A';
  final nonces = <String>[];

  @override
  Future<ProviderLogin> signIn(String nonce) async {
    nonces.add(nonce);
    final who = user;
    if (who == null) throw const LoginCancelled();
    if (who == 'throw') throw StateError('provider failed');
    return ProviderLogin('$method-$who');
  }
}

class Harness {
  Harness(this.tester);

  final WidgetTester tester;
  SharedPreferences get prefs => container.read(sharedPreferencesProvider);
  final server = AccountsServer();
  final secrets = MemorySecretStore();
  final scheduler = FakeNotificationScheduler();
  final kakao = FakeSignIn('kakao');
  final apple = FakeSignIn('apple', configured: false);
  final google = FakeSignIn('google');

  /// The live channel's sockets in the real-provider shell, in the order they were opened.
  final sockets = <FakeSocket>[];

  ProviderContainer get container =>
      ProviderScope.containerOf(tester.element(find.byType(CallMateApp)));
  AuthState get auth => container.read(authControllerProvider);
  AuthController get controller =>
      container.read(authControllerProvider.notifier);

  Future<void> start() async {
    await startAuth(container);
    await settle(tester);
  }

  Future<void> loginAs(String user, {FakeSignIn? via}) async {
    (via ?? kakao).user = user;
    await controller.login(LoginMethod.kakao);
    await settle(tester);
  }

  /// Logged in as [user] with consent done and a name.
  Future<void> ready(String user) async {
    server.consented.add('acct-${user.toLowerCase()}');
    await prefs.setString('requesterName', '이름$user');
    container.invalidate(settingsProvider);
    await loginAs(user);
    expect(auth.stage, AuthStage.ready);
  }

  ConversationStore get store => container.read(conversationStoreProvider);
  List<String> shown() => [for (final e in store.entries) e.id];
}

Future<Harness> pumpAccounts(
  WidgetTester tester, {
  Map<String, Object> prefs = const {'auth.installed': true},
  void Function(Harness h)? setup,
  List<CallTask> tasks = const [],
  Size size = const Size(800, 2400),
  double textScale = 1,
  void Function(CountingCallsRepository repo)? repository,
  List<Override> extra = const [],
  GoogleAuth? googleAuth,
  Override? callsRepository,
  bool realCalls = false,
}) async {
  final h = Harness(tester);
  setup?.call(h);
  await pumpShell(
    tester,
    prefs: prefs,
    tasks: tasks,
    size: size,
    textScale: textScale,
    setup: repository,
    callsRepository: callsRepository,
    realCalls: realCalls,
    overrides: [
      if (realCalls)
        liveSocketConnectorProvider.overrideWithValue((uri, headers) {
          final socket = FakeSocket(headers);
          h.sockets.add(socket);
          return socket;
        }),
      secretStoreProvider.overrideWithValue(h.secrets),
      authHttpClientProvider.overrideWithValue(h.server.client),
      providerSignInsProvider.overrideWithValue({
        LoginMethod.kakao: h.kakao,
        LoginMethod.apple: h.apple,
        LoginMethod.google: h.google,
      }),
      fakeLoginEnabledProvider.overrideWithValue(true),
      notificationSchedulerProvider.overrideWithValue(h.scheduler),
      ...connectionFakes(auth: googleAuth),
      ...extra,
    ],
  );
  return h;
}

String path(WidgetTester tester) => appRouter(tester).state.uri.toString();

void main() {
  group('the development server is unchanged', () {
    testWidgets('static mode: no gate, no login screen', (tester) async {
      final h = await pumpAccounts(
        tester,
        setup: (h) => h.server.accountsMode = false,
      );
      await h.start();
      expect(h.auth.mode, AuthMode.static_);
      expect(find.byKey(const Key('login-screen')), findsNothing);
      appRouter(tester).go('/history');
      await settle(tester);
      expect(path(tester), '/history');
    });
  });

  group('AC-021: the login screens', () {
    testWidgets(
      'a: any address before login → intro, login, consent, name → that address',
      (tester) async {
        final semantics = tester.ensureSemantics();
        final h = await pumpAccounts(tester);
        await h.start();
        appRouter(tester).go('/history');
        await settle(tester);
        expect(find.byKey(const Key('welcome-screen')), findsOneWidget);
        expect(find.bySemanticsLabel('2장 중 1장'), findsOneWidget);
        await tapAndSettle(tester, find.byKey(const Key('welcome-next')));
        expect(find.bySemanticsLabel('2장 중 2장'), findsOneWidget);
        await tapAndSettle(tester, find.byKey(const Key('welcome-next')));
        expect(find.byKey(const Key('login-screen')), findsOneWidget);

        await tapAndSettle(tester, find.byKey(const Key('login-kakao')));
        expect(
          h.kakao.nonces,
          hasLength(1),
          reason: 'the raw challenge nonce goes to Kakao',
        );
        expect(find.byKey(const Key('consent-screen')), findsOneWidget);

        // f: the over-14 box is apart, unticked, and [계속] waits for it.
        final over14 = tester.widget<CheckboxListTile>(
          find.byKey(const Key('consent-over14')),
        );
        expect(over14.value, isFalse);
        await tapAndSettle(tester, find.byKey(const Key('consent-terms')));
        expect(
          tester
              .widget<FilledButton>(find.byKey(const Key('consent-continue')))
              .onPressed,
          isNull,
        );
        expect(find.text('콜비는 만 14세부터 쓸 수 있어요'), findsOneWidget);
        await tapAndSettle(tester, find.byKey(const Key('consent-over14')));
        expect(find.byKey(const Key('over14-hint')), findsNothing);
        await tapAndSettle(tester, find.byKey(const Key('consent-continue')));

        // g: next names `name`; this phone has none.
        expect(find.byKey(const Key('name-screen')), findsOneWidget);
        await tester.enterText(find.byKey(const Key('name-field')), '김민수');
        await tapAndSettle(tester, find.byKey(const Key('name-save')));
        expect(path(tester), '/history');
        expect(h.auth.stage, AuthStage.ready);
        expect(
          h.scheduler.requestCalls,
          0,
          reason: 'e: no permission is asked for',
        );
        semantics.dispose();
      },
    );

    testWidgets(
      'b: two buttons without Apple; cancel says nothing; a failure says the one line',
      (tester) async {
        final h = await pumpAccounts(
          tester,
          prefs: const {'auth.installed': true, 'auth.introSeen': true},
        );
        await h.start();
        expect(find.byKey(const Key('login-kakao')), findsOneWidget);
        expect(find.byKey(const Key('login-google')), findsOneWidget);
        expect(find.byKey(const Key('login-apple')), findsNothing);

        h.kakao.user = null;
        await tapAndSettle(tester, find.byKey(const Key('login-kakao')));
        expect(find.byKey(const Key('login-notice')), findsNothing);
        h.kakao.user = 'throw';
        await tapAndSettle(tester, find.byKey(const Key('login-kakao')));
        expect(find.text('로그인하지 못했어요. 다른 방법으로 해 주세요'), findsOneWidget);
        h.kakao.user = 'bad';
        await tapAndSettle(tester, find.byKey(const Key('login-kakao')));
        expect(find.text('로그인하지 못했어요. 다른 방법으로 해 주세요'), findsOneWidget);
      },
    );

    test(
      'b: with Apple configured the three buttons go Kakao, Apple, Google',
      () {
        final signIns = {
          LoginMethod.google: FakeSignIn('google'),
          LoginMethod.apple: FakeSignIn('apple'),
          LoginMethod.kakao: FakeSignIn('kakao'),
        };
        expect(loginMethodsFor(signIns), [
          LoginMethod.kakao,
          LoginMethod.apple,
          LoginMethod.google,
        ]);
      },
    );

    testWidgets('f: quitting consent removes the account just made', (
      tester,
    ) async {
      final h = await pumpAccounts(
        tester,
        prefs: const {'auth.installed': true, 'auth.introSeen': true},
      );
      await h.start();
      await h.loginAs('A');
      expect(h.auth.stage, AuthStage.consent);
      await tapAndSettle(tester, find.byKey(const Key('consent-quit')));
      expect(h.server.withdrawn, {'acct-a'});
      expect(h.auth.stage, AuthStage.loggedOut);
      expect(h.secrets.values, isEmpty);
    });

    testWidgets('g: unknown steps are skipped; a phone with a name goes home', (
      tester,
    ) async {
      final h = await pumpAccounts(
        tester,
        prefs: const {'auth.installed': true, 'auth.introSeen': true},
      );
      h.server.extraNext = ['phone', 'something-new'];
      await h.start();
      await h.ready('A');
      expect(path(tester), '/');
    });

    testWidgets('the practice users of a development build log in', (
      tester,
    ) async {
      final h = await pumpAccounts(
        tester,
        prefs: const {'auth.installed': true, 'auth.introSeen': true},
      );
      await h.start();
      expect(find.byKey(const Key('kolbi-fake-login-A')), findsOneWidget);
      await tapAndSettle(tester, find.byKey(const Key('kolbi-fake-login-B')));
      expect(h.auth.account?.id, 'acct-b');
    });

    test(
      'design.md §11: the practice buttons show only outside a release build',
      () {
        expect(showFakeLogin(releaseMode: true, fakeLogin: true), isFalse);
        expect(showFakeLogin(releaseMode: false, fakeLogin: false), isFalse);
        expect(showFakeLogin(releaseMode: false, fakeLogin: true), isTrue);
      },
    );
  });

  group('AC-019 e, AC-020 b: start and an ended login', () {
    testWidgets('e: a new install drops a login left in the Keychain', (
      tester,
    ) async {
      final h = await pumpAccounts(
        tester,
        prefs: const {'auth.introSeen': true},
      );
      h.secrets.values[SessionTokenProvider.loginKey] = jsonEncode(
        const StoredLogin(
          accountId: 'acct-a',
          provider: 'kakao',
          refreshToken: 'r-old',
        ).toJson(),
      );
      await h.start();
      expect(h.secrets.values, isEmpty);
      expect(h.auth.stage, AuthStage.loggedOut);
      expect(h.prefs.getBool('auth.installed'), isTrue);
    });

    testWidgets('a stored login comes back at the next start', (tester) async {
      final h = await pumpAccounts(
        tester,
        prefs: const {'auth.installed': true, 'auth.introSeen': true},
      );
      await h.start();
      await h.ready('A');
      await h.start();
      expect(h.auth.stage, AuthStage.ready);
      expect(h.auth.account?.id, 'acct-a');
    });

    testWidgets(
      'b: session_expired → login screen, records kept, the same account sees them again',
      (tester) async {
        final h = await pumpAccounts(
          tester,
          prefs: const {'auth.installed': true, 'auth.introSeen': true},
        );
        await h.start();
        await h.ready('A');
        h.store.add(
          UserSaid(id: 'a1', createdAt: shellNow, text: '내 말', spoken: false),
        );
        h.server.refreshError = 'session_expired';
        await h.container.read(sessionTokensProvider).invalidate();
        await expectLater(
          h.container.read(authClientProvider).account(),
          throwsA(isA<ApiException>()),
        );
        await settle(tester);
        expect(find.text('다시 로그인해 주세요. 기록은 그대로 있어요.'), findsOneWidget);
        expect(h.prefs.containsKey('chatHistory.acct-a'), isTrue);
        h.server.refreshError = null;
        await h.loginAs('A');
        expect(h.shown(), ['a1']);
      },
    );
  });

  group('AC-022: device data per account', () {
    testWidgets(
      'b: logout clears name, connections and notifications; the record stays unless chosen',
      (tester) async {
        final h = await pumpAccounts(
          tester,
          prefs: const {'auth.installed': true, 'auth.introSeen': true},
        );
        await h.start();
        await h.ready('A');
        await h.prefs.setBool(googleLinkedKey, true);
        h.store.add(
          UserSaid(id: 'a1', createdAt: shellNow, text: '내 말', spoken: false),
        );
        appRouter(tester).go('/account');
        await settle(tester);
        await tapAndSettle(tester, find.byKey(const Key('account-logout')));
        expect(
          find.text('이 휴대폰의 대화 기록은 숨겨서 보관해요. 휴대폰을 다른 사람에게 줄 때는 지워 주세요.'),
          findsOneWidget,
        );
        await tapAndSettle(tester, find.byKey(const Key('logout-confirm')));
        expect(h.auth.stage, AuthStage.loggedOut);
        expect(h.secrets.values, isEmpty);
        expect(h.prefs.getString('requesterName'), isNull);
        expect(
          h.prefs.getKeys().where((k) => k.startsWith('connections.')),
          isEmpty,
        );
        expect(h.scheduler.replaceAllCalls.last, isEmpty);
        expect(h.prefs.containsKey('chatHistory.acct-a'), isTrue);

        await h.ready('A');
        appRouter(tester).go('/account');
        await settle(tester);
        await tapAndSettle(tester, find.byKey(const Key('account-logout')));
        // SPEC-MEM-001 design.md §5.4: the carry line goes with the record.
        await h.prefs.setString('chatCarry.acct-a', '{}');
        // SPEC-MEM-001 design.md §5.4 (AC-018a): the saved facts go too.
        await h.prefs.setString('memory.acct-a', '{}');
        await tapAndSettle(tester, find.byKey(const Key('logout-wipe')));
        await tapAndSettle(tester, find.byKey(const Key('logout-confirm')));
        expect(h.prefs.containsKey('chatHistory.acct-a'), isFalse);
        expect(h.prefs.containsKey('chatCarry.acct-a'), isFalse);
        expect(h.prefs.containsKey('memory.acct-a'), isFalse);
      },
    );

    testWidgets(
      'c, f: B never sees A; B clearing and restarting keeps A\'s hidden record and files',
      (tester) async {
        final h = await pumpAccounts(
          tester,
          prefs: const {'auth.installed': true, 'auth.introSeen': true},
        );
        await h.start();
        await h.ready('A');
        h.store.add(
          UserSaid(id: 'a1', createdAt: shellNow, text: 'A의 말', spoken: false),
        );
        final aFiles = h.container.read(
          attachmentStoreForProvider('acct-a'),
        ) as MemoryAttachmentFileStore;
        aFiles.files['a1-0.jpg'] = Uint8List(3);
        await h.controller.logout(wipeRecords: false);
        await h.ready('B');
        expect(h.shown(), isEmpty);
        expect(h.prefs.getString('requesterName'), '이름B');
        h.container.read(chatHistoryProvider).clearAll();
        h.container.read(chatHistoryProvider).start();
        await h.container.read(attachmentFileStoreProvider).whenIdle();
        expect(h.prefs.containsKey('chatHistory.acct-a'), isTrue);
        expect(aFiles.files.keys, ['a1-0.jpg']);
        await h.controller.logout(wipeRecords: false);
        await h.ready('A');
        expect(h.shown(), ['a1']);
      },
    );

    testWidgets(
      'c: A\'s login expires and B logs in → A\'s name and connections are gone',
      (tester) async {
        final h = await pumpAccounts(
          tester,
          prefs: const {'auth.installed': true, 'auth.introSeen': true},
        );
        await h.start();
        await h.ready('A');
        await h.prefs.setBool(googleLinkedKey, true);
        h.server.refreshError = 'session_expired';
        await h.container.read(sessionTokensProvider).invalidate();
        await expectLater(
          h.container.read(authClientProvider).account(),
          throwsA(isA<ApiException>()),
        );
        await settle(tester);
        expect(
          h.prefs.getString('requesterName'),
          '이름A',
          reason: 'an expired login keeps its settings',
        );
        h.server.refreshError = null;
        h.server.consented.add('acct-b');
        await h.loginAs('B');
        expect(h.prefs.getString('requesterName'), isNull);
        expect(
          h.prefs.getKeys().where((k) => k.startsWith('connections.')),
          isEmpty,
        );
        expect(h.auth.stage, AuthStage.name);
      },
    );

    testWidgets(
      'e: the device profile\'s record goes to the first account at consent, once',
      (tester) async {
        final h = await pumpAccounts(
          tester,
          prefs: {
            'auth.installed': true,
            'auth.introSeen': true,
            'requesterName': '김민수',
            localProfileIdKey: 'dev',
            // SPEC-MEM-001 design.md §5.4: the device profile's facts move with it.
            'memory.dev': '{"version":1}',
            'chatHistory.dev': encodeChatRecord('dev', [
              UserSaid(
                id: 'd1',
                createdAt: shellNow,
                text: '옛 말',
                spoken: false,
              ),
            ]),
          },
        );
        await h.start();
        await h.loginAs('A');
        expect(
          h.prefs.containsKey('chatHistory.dev'),
          isTrue,
          reason: 'not before consent',
        );
        await h.controller.consent();
        await settle(tester);
        expect(h.shown(), ['d1']);
        expect(h.prefs.containsKey('chatHistory.dev'), isFalse);
        expect(h.prefs.getString('memory.acct-a'), '{"version":1}');
        expect(h.prefs.containsKey('memory.dev'), isFalse);
        await h.controller.logout(wipeRecords: false);
        await h.ready('B');
        expect(h.shown(), isEmpty);
      },
    );

    testWidgets('g: the login screen\'s wipe asks first', (tester) async {
      final h = await pumpAccounts(
        tester,
        prefs: {
          'auth.installed': true,
          'auth.introSeen': true,
          'chatHistory.acct-a': encodeChatRecord('acct-a', [
            UserSaid(id: 'a1', createdAt: shellNow, text: 'A', spoken: false),
          ]),
          'chatCarry.acct-a': '{}',
          'memory.acct-a': '{}',
        },
      );
      await h.start();
      await tapAndSettle(tester, find.byKey(const Key('wipe-kept')));
      await tapAndSettle(tester, find.text('취소'));
      expect(h.prefs.containsKey('chatHistory.acct-a'), isTrue);
      await tapAndSettle(tester, find.byKey(const Key('wipe-kept')));
      await tapAndSettle(tester, find.byKey(const Key('wipe-kept-confirm')));
      expect(h.prefs.containsKey('chatHistory.acct-a'), isFalse);
      expect(h.prefs.containsKey('chatCarry.acct-a'), isFalse);
      expect(h.prefs.containsKey('memory.acct-a'), isFalse);
    });

    testWidgets(
      'h: a kept record past its account\'s retention goes at start; "지울 때까지" stays',
      (tester) async {
        final old = shellNow.subtract(const Duration(days: 31));
        final h = await pumpAccounts(
          tester,
          prefs: {
            'auth.installed': true,
            'auth.introSeen': true,
            'chatHistory.acct-a': encodeChatRecord('acct-a', [
              UserSaid(id: 'a1', createdAt: old, text: 'A', spoken: false),
            ]),
            'chatHistory.acct-c': encodeChatRecord('acct-c', [
              UserSaid(id: 'c1', createdAt: old, text: 'C', spoken: false),
            ]),
            'auth.retention.acct-c': 'forever',
          },
        );
        await h.start();
        expect(DeviceConversationStore(h.prefs, 'acct-a').entries, isEmpty);
        expect(
          DeviceConversationStore(h.prefs, 'acct-c').entries,
          hasLength(1),
        );
      },
    );

    testWidgets(
      'a: the withdrawal screen lists, asks for the box, and names Apple\'s unlink',
      (tester) async {
        final h = await pumpAccounts(
          tester,
          prefs: const {'auth.installed': true, 'auth.introSeen': true},
        );
        h.server.manualRevoke = ['apple'];
        await h.start();
        await h.ready('A');
        appRouter(tester).go('/account/withdraw');
        await settle(tester);
        expect(find.textContaining('90일'), findsWidgets);
        expect(find.textContaining('그 휴대폰에서 콜비를 열 때 지워져요'), findsOneWidget);
        expect(find.textContaining('그 휴대폰에서 지워야 해요'), findsOneWidget);
        expect(
          tester
              .widget<FilledButton>(find.byKey(const Key('withdraw-confirm')))
              .onPressed,
          isNull,
        );
        await tapAndSettle(
          tester,
          find.byKey(const Key('withdraw-understood')),
        );
        await tapAndSettle(tester, find.byKey(const Key('withdraw-confirm')));
        expect(h.server.withdrawn, {'acct-a'});
        expect(find.text('탈퇴했어요. 서버의 기록은 곧 지워져요'), findsOneWidget);
        expect(find.byKey(const Key('apple-unlink')), findsOneWidget);
      },
    );

    testWidgets(
      'd: logout without the server still logs out here and says so',
      (tester) async {
        final h = await pumpAccounts(
          tester,
          prefs: const {'auth.installed': true, 'auth.introSeen': true},
        );
        await h.start();
        await h.ready('A');
        h.server.offline = true;
        await h.controller.logout(wipeRecords: false);
        await settle(tester);
        expect(h.auth.stage, AuthStage.loggedOut);
        expect(h.secrets.values, isEmpty);
        expect(find.text('서버에 닿지 않아 이 휴대폰에서만 로그아웃했어요.'), findsOneWidget);
      },
    );

    testWidgets(
      'k: the withdrawal answer is lost → the check finds account_withdrawn → wiped',
      (tester) async {
        final h = await pumpAccounts(
          tester,
          prefs: const {'auth.installed': true, 'auth.introSeen': true},
        );
        await h.start();
        await h.ready('A');
        h.store.add(
          UserSaid(id: 'a1', createdAt: shellNow, text: 'A', spoken: false),
        );
        // SPEC-MEM-001 design.md §5.4 (AC-018b): withdrawal takes the saved facts, without asking.
        await h.prefs.setString('memory.acct-a', '{}');
        h.server.loseAnswer.add('/v1/account/withdraw');
        await h.controller.withdraw();
        await settle(tester);
        expect(h.server.withdrawn, {'acct-a'});
        expect(h.prefs.containsKey('chatHistory.acct-a'), isFalse);
        expect(h.prefs.containsKey('memory.acct-a'), isFalse);
        expect(h.secrets.values, isEmpty);
        expect(find.text('탈퇴가 끝났어요. 이 휴대폰에 있던 기록도 지웠어요.'), findsOneWidget);
      },
    );

    testWidgets(
      'k: answer and check both lost → nothing wiped; the next start finishes it',
      (tester) async {
        final h = await pumpAccounts(
          tester,
          prefs: const {'auth.installed': true, 'auth.introSeen': true},
        );
        await h.start();
        await h.ready('A');
        h.store.add(
          UserSaid(id: 'a1', createdAt: shellNow, text: 'A', spoken: false),
        );
        appRouter(tester).go('/account/withdraw');
        await settle(tester);
        await tapAndSettle(
          tester,
          find.byKey(const Key('withdraw-understood')),
        );
        h.server.loseAnswer.add('/v1/account/withdraw');
        h.server.unreachable.addAll(['/v1/account', '/v1/auth/refresh']);
        await tapAndSettle(tester, find.byKey(const Key('withdraw-confirm')));
        expect(h.server.withdrawn, {'acct-a'});
        expect(
          find.text('탈퇴했는지 확인하지 못했어요. 인터넷에 연결되면 다시 확인할게요'),
          findsOneWidget,
        );
        expect(h.prefs.containsKey('chatHistory.acct-a'), isTrue);
        expect(h.secrets.values, isNotEmpty);
        h.server.unreachable.clear();
        await h.container.read(sessionTokensProvider).invalidate();
        await h.start();
        expect(h.prefs.containsKey('chatHistory.acct-a'), isFalse);
        expect(h.auth.stage, AuthStage.loggedOut);
      },
    );

    testWidgets(
      'i: withdrawn on another phone → this phone wipes A at the next request',
      (tester) async {
        final h = await pumpAccounts(
          tester,
          prefs: const {'auth.installed': true, 'auth.introSeen': true},
        );
        await h.start();
        await h.ready('A');
        h.store.add(
          UserSaid(id: 'a1', createdAt: shellNow, text: 'A', spoken: false),
        );
        h.server.withdrawn.add('acct-a');
        await h.container.read(sessionTokensProvider).invalidate();
        await expectLater(
          h.container.read(authClientProvider).account(),
          throwsA(isA<ApiException>()),
        );
        await settle(tester);
        expect(find.text('탈퇴가 끝났어요. 이 휴대폰에 있던 기록도 지웠어요.'), findsOneWidget);
        expect(find.text('다시 로그인해 주세요. 기록은 그대로 있어요.'), findsNothing);
        expect(h.prefs.containsKey('chatHistory.acct-a'), isFalse);
        expect(h.prefs.getString('requesterName'), isNull);
        expect(h.secrets.values, isEmpty);
      },
    );

    testWidgets(
      'l: A\'s late account_withdrawn after B logged in wipes A only',
      (tester) async {
        final h = await pumpAccounts(
          tester,
          prefs: const {'auth.installed': true, 'auth.introSeen': true},
        );
        await h.start();
        await h.ready('A');
        h.store.add(
          UserSaid(id: 'a1', createdAt: shellNow, text: 'A', spoken: false),
        );
        // A's refresh goes out and its answer is late.
        h.server.withdrawn.add('acct-a');
        h.server.holdRefresh = Completer<void>();
        await h.container.read(sessionTokensProvider).invalidate();
        final late = h.container.read(authClientProvider).account();
        await tester.pump();
        // B logs in on this phone meanwhile.
        h.server.consented.add('acct-b');
        h.kakao.user = 'B';
        final login = h.controller.login(LoginMethod.kakao);
        await tester.pump();
        h.server.holdRefresh!.complete();
        await login;
        await expectLater(late, throwsA(isA<ApiException>()));
        await settle(tester);
        h.store.add(
          UserSaid(id: 'b1', createdAt: shellNow, text: 'B', spoken: false),
        );
        await h.prefs.setString('requesterName', '이름B');
        expect(h.prefs.containsKey('chatHistory.acct-a'), isFalse);
        expect(h.auth.account?.id, 'acct-b');
        expect(h.prefs.getString(AuthKeys.settingsOwner), 'acct-b');
        expect(h.shown(), ['b1']);
        expect(
          jsonDecode(
            h.secrets.values[SessionTokenProvider.loginKey]!,
          )['accountId'],
          'acct-b',
        );
      },
    );

    testWidgets(
      'l: A withdrawn while B\'s record is kept → B\'s record and files stay',
      (tester) async {
        final h = await pumpAccounts(
          tester,
          prefs: {
            'auth.installed': true,
            'auth.introSeen': true,
            'chatHistory.acct-b': encodeChatRecord('acct-b', [
              UserSaid(id: 'b1', createdAt: shellNow, text: 'B', spoken: false),
            ]),
          },
        );
        await h.start();
        await h.ready('A');
        final bFiles = h.container.read(
          attachmentStoreForProvider('acct-b'),
        ) as MemoryAttachmentFileStore;
        bFiles.files['b1-0.jpg'] = Uint8List(1);
        h.server.withdrawn.add('acct-a');
        await h.container.read(sessionTokensProvider).invalidate();
        await expectLater(
          h.container.read(authClientProvider).account(),
          throwsA(isA<ApiException>()),
        );
        await settle(tester);
        expect(
          DeviceConversationStore(h.prefs, 'acct-b').entries,
          hasLength(1),
        );
        expect(bFiles.files.keys, ['b1-0.jpg']);
      },
    );
  });

  // SPEC-MEM-001 AC-018 a, b (design.md §5.4): the saved facts follow the conversation record's owner.
  group('SPEC-MEM-001 AC-018 a, b: memory per account', () {
    const aFact = 'A의 집은 정자동';
    const bFact = 'B는 창가 자리를 좋아함';
    const server = ServerInfo(
      realCalls: false,
      brain: 'openai',
      features: {
        'intent',
        'intake_target',
        'lookup',
        'agent_runs',
        'conversation_context',
        'memory',
      },
    );

    Future<(Harness, CountingCallsRepository)> start(
      WidgetTester tester,
    ) async {
      late CountingCallsRepository repo;
      final h = await pumpAccounts(
        tester,
        prefs: const {'auth.installed': true, 'auth.introSeen': true},
        repository: (r) => (repo = r).serverInfoValue = server,
      );
      await h.start();
      return (h, repo);
    }

    List<String> facts(Harness h) => [
      for (final item in h.container.read(memoryProvider).items) item.text,
    ];

    Future<void> openMemory(WidgetTester tester) async {
      appRouter(tester).pushNamed(RouteNames.memory);
      await settle(tester);
      expect(find.byKey(const Key('memory-screen')), findsOneWidget);
    }

    Future<void> leaveMemory(WidgetTester tester) async {
      appRouter(tester).go('/');
      await settle(tester);
    }

    /// The `memory` the next intake carries, as the server would read it.
    Future<String> sentMemory(
      WidgetTester tester,
      CountingCallsRepository repo,
    ) async {
      await leaveMemory(tester);
      await tester.enterText(find.byKey(const Key('home-intake-field')), '안녕');
      await tester.pump();
      await tester.tap(find.byKey(const Key('home-intake-send')));
      await settle(tester);
      return jsonEncode(repo.intakeContexts.last['memory']);
    }

    testWidgets(
      'a: B logs in after A → neither the memory screen nor the intake body has A\'s fact',
      (tester) async {
        final (h, repo) = await start(tester);
        await h.ready('A');
        h.container
            .read(memoryProvider.notifier)
            .add(MemoryCategory.places, aFact);
        expect(facts(h), [aFact]);
        await h.controller.logout(wipeRecords: false);
        await h.ready('B');

        expect(facts(h), isEmpty);
        await openMemory(tester);
        expect(find.text(aFact), findsNothing);
        expect(find.byKey(const Key('memory-empty')), findsOneWidget);
        final sent = await sentMemory(tester, repo);
        expect(sent, '[]', reason: 'memory on, nothing of B saved');
        expect(sent, isNot(contains(aFact)));
      },
    );

    testWidgets(
      'b: a logout that keeps the record hides A\'s fact; A logging in again sees it, never B\'s',
      (tester) async {
        final (h, repo) = await start(tester);
        await h.ready('A');
        h.container
            .read(memoryProvider.notifier)
            .add(MemoryCategory.places, aFact);
        await h.controller.logout(wipeRecords: false);
        expect(
          h.prefs.containsKey('memory.acct-a'),
          isTrue,
          reason: 'kept hidden like the conversation record',
        );

        await h.ready('B');
        h.container
            .read(memoryProvider.notifier)
            .add(MemoryCategory.preferences, bFact);
        await h.controller.logout(wipeRecords: false);
        await h.ready('A');

        expect(facts(h), [aFact]);
        await openMemory(tester);
        expect(find.text(aFact), findsOneWidget);
        expect(find.text(bFact), findsNothing);
        final sent = await sentMemory(tester, repo);
        expect(sent, contains(aFact));
        expect(sent, isNot(contains(bFact)));
      },
    );
  });

  group('PR④: the phone number check (AC-021 g, h, AC-022)', () {
    Future<Harness> consented(
      WidgetTester tester, {
      Size? size,
      double textScale = 1,
    }) async {
      final h = await pumpAccounts(
        tester,
        size: size ?? const Size(800, 2400),
        textScale: textScale,
        prefs: const {'auth.installed': true, 'auth.introSeen': true},
        setup: (h) => h.server.phoneVerification = true,
      );
      await h.start();
      await h.loginAs('A');
      await tapAndSettle(tester, find.byKey(const Key('consent-terms')));
      await tapAndSettle(tester, find.byKey(const Key('consent-over14')));
      await tapAndSettle(tester, find.byKey(const Key('consent-continue')));
      return h;
    }

    /// Consent and a name done, the number left for later: home.
    Future<void> laterReady(Harness h) async {
      h.server.consented.add('acct-a');
      await h.prefs.setString('requesterName', '이름A');
      h.container.invalidate(settingsProvider);
      await h.loginAs('A');
      expect(h.auth.stage, AuthStage.phone);
      await tapAndSettle(h.tester, find.byKey(const Key('phone-later')));
      expect(h.auth.stage, AuthStage.ready);
    }

    Future<void> sendAndType(WidgetTester tester, String code) async {
      Future<void> show(String key) => tester.scrollUntilVisible(
        find.byKey(Key(key)),
        100,
        scrollable: find
            .descendant(
              of: find.byKey(const Key('phone-screen')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await show('phone-number-field');
      await tester.enterText(
        find.byKey(const Key('phone-number-field')),
        '010-1234-5678',
      );
      await tester.pump();
      await show('phone-send');
      await tapAndSettle(tester, find.byKey(const Key('phone-send')));
      await show('phone-code-field');
      await tester.enterText(find.byKey(const Key('phone-code-field')), code);
      await tester.pump();
    }

    testWidgets(
      'h: after consent the number step; [나중에 할게요] goes on to the name',
      (tester) async {
        final h = await consented(tester);
        expect(h.auth.stage, AuthStage.phone);
        expect(path(tester), '/phone');
        expect(find.byKey(const Key('phone-screen')), findsOneWidget);
        // No code field before a code was sent; [확인] needs six digits.
        expect(find.byKey(const Key('phone-code-field')), findsNothing);
        await tapAndSettle(tester, find.byKey(const Key('phone-later')));
        expect(h.auth.stage, AuthStage.name);
        expect(find.byKey(const Key('name-screen')), findsOneWidget);
        expect(
          h.server.requests.where(
            (r) => r.url.path.startsWith('/v1/account/phone'),
          ),
          isEmpty,
        );
      },
    );

    testWidgets(
      'h: a sent code, a wrong one, then the right one goes on and the account shows the masked number',
      (tester) async {
        final h = await consented(tester);
        await sendAndType(tester, '12345');
        final verify = find.byKey(const Key('phone-verify'));
        expect(tester.widget<FilledButton>(verify).onPressed, isNull);
        final start = h.server.requests.lastWhere(
          (r) => r.url.path == '/v1/account/phone/start',
        );
        expect(jsonDecode(start.body), {'phoneNumber': '010-1234-5678'});
        final field = tester.widget<TextField>(
          find.byKey(const Key('phone-code-field')),
        );
        expect(field.autofillHints, [AutofillHints.oneTimeCode]);

        await tester.enterText(
          find.byKey(const Key('phone-code-field')),
          '000000',
        );
        await tapAndSettle(tester, verify);
        expect(find.text('인증번호가 맞지 않아요. 다시 확인해 주세요.'), findsOneWidget);
        expect(h.auth.stage, AuthStage.phone);

        await tester.enterText(
          find.byKey(const Key('phone-code-field')),
          '123456',
        );
        await tapAndSettle(tester, verify);
        expect(h.auth.stage, AuthStage.name);
        expect(h.auth.account?.phone, '010-****-5678');
        await tester.enterText(find.byKey(const Key('name-field')), '김민수');
        await tapAndSettle(tester, find.byKey(const Key('name-save')));
        appRouter(tester).go('/account');
        await settle(tester);
        expect(find.text('010-****-5678'), findsOneWidget);
        expect(find.text('번호 바꾸기'), findsOneWidget);
      },
    );

    testWidgets(
      'the screen reader hears the time left in steps of 30 seconds, not every second',
      (tester) async {
        final semantics = tester.ensureSemantics();
        final h = await consented(tester);
        h.server.phoneTtl = const Duration(minutes: 2, seconds: 47);
        await sendAndType(tester, '');
        expect(find.text('남은 시간 2:47'), findsOneWidget);
        expect(
          tester.getSemantics(find.byKey(const Key('phone-time-left'))),
          isSemantics(label: '남은 시간 3분', isLiveRegion: true),
        );
        semantics.dispose();
      },
    );

    testWidgets(
      'an error of the number routes says what to do, without the code',
      (tester) async {
        final h = await consented(tester);
        h.server.phoneStartError = 'invalid_phone';
        await tester.enterText(
          find.byKey(const Key('phone-number-field')),
          '02-123-4567',
        );
        await tapAndSettle(tester, find.byKey(const Key('phone-send')));
        expect(find.text('010으로 시작하는 휴대폰 번호를 넣어 주세요.'), findsOneWidget);
        h.server.phoneStartError = 'too_many_requests';
        await tapAndSettle(tester, find.byKey(const Key('phone-send')));
        expect(find.text('문자를 너무 자주 받았어요. 잠시 뒤 다시 해 주세요.'), findsOneWidget);
        expect(find.byKey(const Key('phone-code-field')), findsNothing);
      },
    );

    testWidgets(
      'AC-022: [번호 확인하기] on the account screen checks it later and comes back',
      (tester) async {
        final h = await pumpAccounts(
          tester,
          prefs: const {'auth.installed': true, 'auth.introSeen': true},
          setup: (h) => h.server.phoneVerification = true,
        );
        await h.start();
        await laterReady(h);
        appRouter(tester).go('/account');
        await settle(tester);
        expect(find.text('확인하지 않았어요'), findsOneWidget);
        await tapAndSettle(
          tester,
          find.byKey(const Key('account-phone-change')),
        );
        expect(find.byKey(const Key('phone-screen')), findsOneWidget);
        expect(find.byKey(const Key('phone-later')), findsNothing);
        await sendAndType(tester, '123456');
        await tapAndSettle(tester, find.byKey(const Key('phone-verify')));
        expect(find.byKey(const Key('account-screen')), findsOneWidget);
        expect(find.text('010-****-5678'), findsOneWidget);
        expect(h.auth.stage, AuthStage.ready);
      },
    );

    testWidgets(
      'g: a server that confirms no numbers: no step and no number line',
      (tester) async {
        final h = await pumpAccounts(
          tester,
          prefs: const {'auth.installed': true, 'auth.introSeen': true},
        );
        await h.start();
        await h.ready('A');
        appRouter(tester).go('/account');
        await settle(tester);
        expect(find.byKey(const Key('account-phone')), findsNothing);
        expect(find.text('번호 바꾸기'), findsNothing);
      },
    );

    testWidgets(
      'design §9.5: the number line in the conversation carries [번호 확인하기]',
      (tester) async {
        final h = await pumpAccounts(
          tester,
          prefs: const {'auth.installed': true, 'auth.introSeen': true},
          setup: (h) => h.server.phoneVerification = true,
        );
        await h.start();
        await laterReady(h);
        final conversation = h.container.read(conversationProvider.notifier);
        conversation.say('전화를 걸려면 휴대폰 번호를 먼저 확인해 주세요.');
        conversation.say('다른 말');
        await settle(tester);
        expect(find.byKey(const Key('phone-check-open')), findsOneWidget);
        await tapAndSettle(tester, find.byKey(const Key('phone-check-open')));
        expect(find.byKey(const Key('phone-screen')), findsOneWidget);
      },
    );

    testWidgets(
      'AC-016 b, design §9.5: the plan card sends no typed callback number and offers [번호 확인하기]',
      (tester) async {
        late CountingCallsRepository repo;
        final h = await pumpAccounts(
          tester,
          prefs: const {
            'auth.installed': true,
            'auth.introSeen': true,
            'trustNoticeAcknowledged': true,
          },
          setup: (h) => h.server.phoneVerification = true,
          // PR④ re-review S-A: only a real-call server leaves the typed number out.
          repository: (r) {
            repo = r;
            r.serverInfoValue = const ServerInfo(
              realCalls: true,
              brain: 'openai',
            );
          },
        );
        await h.start();
        await laterReady(h);
        await h.prefs.setString('callbackNumber', '010-9999-0000');
        h.container.invalidate(settingsProvider);
        repo.createError = const ApiException(
          'phone_verification_required',
          'Phone verification required',
          statusCode: 403,
        );
        final draft = IntakeResult.fromJson({
          'draft': {
            'targetName': '라 파스타',
            'phoneNumber': '+8221234567',
            'goal': '영업시간 문의',
            'conditions': <String>[],
            'language': 'ko',
          },
          'missing': <String>[],
          'phoneSource': 'history',
          'source': 'heuristic',
        }).draft;
        appRouter(tester).go('/plan', extra: draft);
        await settle(tester);
        await tapAndSettle(tester, find.byKey(const Key('plan-start')));
        expect(
          repo.createRequests.single.toJson(),
          isNot(contains('callbackNumber')),
        );
        expect(find.text('전화를 걸려면 휴대폰 번호를 먼저 확인해 주세요.'), findsOneWidget);
        await tester.tap(find.widgetWithText(SnackBarAction, '번호 확인하기'));
        await settle(tester);
        expect(find.byKey(const Key('phone-screen')), findsOneWidget);
      },
    );

    group('PR④ review M1: one callback rule on every way to start a call', () {
      const draftJson = {
        'targetName': '라 파스타',
        'phoneNumber': '+8221234567',
        'goal': '영업시간 문의',
        'conditions': <String>[],
        'language': 'ko',
      };
      final intake = IntakeResult.fromJson({
        'draft': draftJson,
        'missing': <String>[],
        'phoneSource': 'history',
        'source': 'llm',
      });
      final scheduled = IntakeResult.fromJson({
        'draft': draftJson,
        'missing': <String>[],
        'phoneSource': 'history',
        'source': 'llm',
        'callAt': '2026-11-27T10:00:00+09:00',
        'callAtRequested': true,
      });

      /// Logged in with the typed callback number 010-9999-0000 on a server that confirms numbers; [realCalls] is
      /// what its `/v1/config` says (a practice server with FAKE_SMS also confirms numbers).
      Future<(Harness, CountingCallsRepository)> loggedIn(
        WidgetTester tester, {
        bool realCalls = true,
        String mode = 'confirm',
        IntakeResult? result,
        bool scheduling = false,
      }) async {
        late CountingCallsRepository repo;
        final h = await pumpAccounts(
          tester,
          prefs: {
            'auth.installed': true,
            'auth.introSeen': true,
            'trustNoticeAcknowledged': true,
            'androidSpeechServiceNoticeAcknowledged': true,
            'callStartMode': mode,
          },
          setup: (h) => h.server.phoneVerification = true,
          repository: (r) {
            repo = r;
            r.serverInfoValue = ServerInfo(
              realCalls: realCalls,
              brain: 'openai',
              features: {
                if (scheduling) ...{
                  'idempotency',
                  'intake_target',
                  'scheduled_calls',
                },
              },
            );
          },
        );
        await h.start();
        await laterReady(h);
        await h.prefs.setString('callbackNumber', '010-9999-0000');
        h.container.invalidate(settingsProvider);
        repo.intakeResult = result ?? intake;
        return (h, repo);
      }

      Future<void> ask(WidgetTester tester) async {
        await openChat(tester, text: true);
        await tester.enterText(
          find.byKey(const Key('home-intake-field')),
          '라 파스타 영업시간 물어봐 줘',
        );
        await tester.pump();
        await tester.ensureVisible(find.byKey(const Key('home-intake-send')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('home-intake-send')));
        await settle(tester);
      }

      final paths =
          <
            String,
            Future<CountingCallsRepository> Function(WidgetTester, bool)
          >{
            'the chat confirm card [지금 걸기]': (tester, realCalls) async {
              final (_, repo) = await loggedIn(tester, realCalls: realCalls);
              await ask(tester);
              await tapAndSettle(
                tester,
                find.byKey(const Key('chat-confirm-start')),
              );
              return repo;
            },
            'the chat confirm card [예약하기]': (tester, realCalls) async {
              final (_, repo) = await loggedIn(
                tester,
                realCalls: realCalls,
                result: scheduled,
                scheduling: true,
              );
              await ask(tester);
              await tester.ensureVisible(
                find.byKey(const Key('chat-confirm-schedule')),
              );
              await tapAndSettle(
                tester,
                find.byKey(const Key('chat-confirm-schedule')),
              );
              return repo;
            },
            'the chat countdown': (tester, realCalls) async {
              final (_, repo) = await loggedIn(
                tester,
                realCalls: realCalls,
                mode: 'auto',
              );
              await ask(tester);
              expect(find.byKey(const Key('chat-countdown')), findsOneWidget);
              for (var i = 0; i < 6; i++) {
                await tester.pump(const Duration(seconds: 1));
              }
              await settle(tester);
              return repo;
            },
            'the new call screen': (tester, realCalls) async {
              final (_, repo) = await loggedIn(tester, realCalls: realCalls);
              await pushLocation(tester, '/calls/new');
              await tester.enterText(
                find.widgetWithText(TextFormField, '어디에 전화할까요?'),
                '라 파스타',
              );
              await tester.enterText(
                find.widgetWithText(TextFormField, '전화번호'),
                '02-1234-5678',
              );
              await tester.enterText(
                find.widgetWithText(TextFormField, '무엇을 해결할까요?'),
                '영업시간 문의',
              );
              await tapAndSettle(tester, find.text('통화 계획 만들기'));
              return repo;
            },
            'the plan card': (tester, realCalls) async {
              final (_, repo) = await loggedIn(tester, realCalls: realCalls);
              appRouter(tester).go('/plan', extra: intake.draft);
              await settle(tester);
              await tapAndSettle(tester, find.byKey(const Key('plan-start')));
              return repo;
            },
          };

      for (final MapEntry(key: name, value: run) in paths.entries) {
        testWidgets(
          '$name: no typed callback number to a real-call server that confirms numbers',
          (tester) async {
            final repo = await run(tester, true);
            expect(repo.createRequests, hasLength(1));
            expect(
              repo.createRequests.single.toJson(),
              isNot(contains('callbackNumber')),
            );
          },
        );

        testWidgets(
          '$name: the typed one to a practice server, also when it confirms numbers (design §8)',
          (tester) async {
            final repo = await run(tester, false);
            expect(repo.createRequests, hasLength(1));
            expect(
              repo.createRequests.single.toJson()['callbackNumber'],
              '010-9999-0000',
            );
          },
        );
      }

      testWidgets(
        'a chat start refused with phone_verification_required offers [번호 확인하기]',
        (tester) async {
          final (_, repo) = await loggedIn(tester);
          repo.createError = const ApiException(
            'phone_verification_required',
            'Phone verification required',
            statusCode: 403,
          );
          await ask(tester);
          await tapAndSettle(
            tester,
            find.byKey(const Key('chat-confirm-start')),
          );
          expect(find.textContaining('휴대폰 번호를 먼저 확인'), findsWidgets);
          expect(find.byKey(const Key('phone-check-open')), findsOneWidget);
          await tapAndSettle(tester, find.byKey(const Key('phone-check-open')));
          expect(find.byKey(const Key('phone-screen')), findsOneWidget);
        },
      );
    });

    testWidgets(
      'PR④ review S5: a run that stopped for an unconfirmed number offers [번호 확인하기] on its card',
      (tester) async {
        final h = await pumpAccounts(
          tester,
          prefs: const {'auth.installed': true, 'auth.introSeen': true},
          setup: (h) => h.server.phoneVerification = true,
        );
        await h.start();
        await laterReady(h);
        final stopped = AgentRun.fromJson({
          'id': 'run-p',
          'version': 2,
          'planVersion': 1,
          'status': 'failed',
          'failureCode': 'phone_verification_required',
          'request': '라 파스타에 전화해 줘',
          'steps': [
            {
              'id': 's',
              'index': 0,
              'tool': 'phone.call',
              'purpose': '라 파스타에 전화',
              'risk': 'R2',
              'status': 'failed',
            },
          ],
          'records': <Object>[],
          'createdAt': '2026-11-26T03:00:00Z',
          'updatedAt': '2026-11-26T03:00:00Z',
        });
        h.container.read(runsControllerProvider.notifier).upsert(stopped);
        h.container.read(conversationProvider.notifier).recordRun(stopped);
        await settle(tester);
        expect(find.byKey(const Key('chat-run-run-p')), findsOneWidget);
        expect(find.byKey(const Key('phone-check-open')), findsOneWidget);
        await tapAndSettle(tester, find.byKey(const Key('phone-check-open')));
        expect(find.byKey(const Key('phone-screen')), findsOneWidget);
      },
    );

    group('owner decision 2026-12-26: [나중에 할게요] is remembered per account', () {
      Future<Harness> later(WidgetTester tester) async {
        final h = await pumpAccounts(
          tester,
          prefs: const {'auth.installed': true, 'auth.introSeen': true},
          setup: (h) => h.server.phoneVerification = true,
        );
        await h.start();
        await laterReady(h);
        return h;
      }

      testWidgets('the app started again does not ask again', (tester) async {
        final h = await later(tester);
        expect(h.prefs.getBool('auth.phoneLater.acct-a'), isTrue);
        await h.start();
        expect(h.auth.stage, AuthStage.ready);
      });

      testWidgets('another account on the phone is still asked', (
        tester,
      ) async {
        final h = await later(tester);
        await h.controller.logout(wipeRecords: false);
        await settle(tester);
        h.server.consented.add('acct-b');
        await h.loginAs('B');
        expect(h.auth.stage, AuthStage.phone);
      });

      testWidgets('logging in again asks again', (tester) async {
        final h = await later(tester);
        await h.controller.logout(wipeRecords: false);
        await settle(tester);
        await h.loginAs('A');
        expect(h.auth.stage, AuthStage.phone);
      });

      testWidgets('a logout that wipes and a withdrawal take it away', (
        tester,
      ) async {
        final h = await later(tester);
        await h.controller.logout(wipeRecords: true);
        await settle(tester);
        expect(h.prefs.getBool('auth.phoneLater.acct-a'), isNull);

        await h.loginAs('A');
        await tapAndSettle(tester, find.byKey(const Key('phone-later')));
        expect(h.prefs.getBool('auth.phoneLater.acct-a'), isTrue);
        await h.controller.withdraw();
        await settle(tester);
        expect(h.prefs.getBool('auth.phoneLater.acct-a'), isNull);
      });
    });

    for (final realCalls in [true, false]) {
      testWidgets('owner decision 2026-12-26: the settings say the confirmed number is the callback number only with real calls '
          '(realCalls: $realCalls)', (tester) async {
        const line = '확인한 휴대폰 번호를 회신 번호로 써요';
        final h = await pumpAccounts(
          tester,
          prefs: const {'auth.installed': true, 'auth.introSeen': true},
          setup: (h) => h.server.phoneVerification = true,
          repository: (r) => r.serverInfoValue = ServerInfo(
            realCalls: realCalls,
            brain: 'openai',
          ),
        );
        await h.start();
        await laterReady(h);
        appRouter(tester).go('/settings');
        await settle(tester);
        expect(
          find.textContaining(line),
          realCalls ? findsOneWidget : findsNothing,
        );
        expect(
          find.text('상대가 다시 연락할 번호를 물으면 알려줘요.'),
          realCalls ? findsNothing : findsOneWidget,
        );
      });
    }

    testWidgets(
      'a server that confirms no numbers keeps the settings line about the typed callback number',
      (tester) async {
        final h = await pumpAccounts(
          tester,
          prefs: const {'auth.installed': true, 'auth.introSeen': true},
        );
        await h.start();
        await h.ready('A');
        appRouter(tester).go('/settings');
        await settle(tester);
        expect(find.textContaining('확인한 휴대폰 번호'), findsNothing);
        expect(find.text('상대가 다시 연락할 번호를 물으면 알려줘요.'), findsOneWidget);
      },
    );

    testWidgets('c, d: the number step at 320×568 with 2× text', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await consented(tester, size: const Size(320, 568), textScale: 2);
      expect(
        tester.getSemantics(find.text('휴대폰 번호를 확인해 주세요')),
        isSemantics(isHeader: true),
      );
      await sendAndType(tester, '123456');
      expect(tester.takeException(), isNull);
      for (final key in ['phone-send', 'phone-verify', 'phone-later']) {
        await tester.scrollUntilVisible(
          find.byKey(Key(key)),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(tester.takeException(), isNull, reason: key);
      }
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      semantics.dispose();
    });
  });

  group('AC-024: Google connections keep their own account', () {
    test(
      'b: a silent sign-in that gives another account is not used',
      () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final inner = ScriptedGoogleAuth()..accountId = 'google-b';
        final auth = AccountBoundGoogleAuth(inner, prefs);
        await auth.authenticate(scopeHint: const ['mail']);
        expect(prefs.getString(googleAccountIdKey), 'google-b');
        expect(await auth.silentToken(const ['mail']), 'fake-token-123');
        inner.accountId =
            'google-a'; // the Google login switched the device's account
        expect(await auth.silentToken(const ['mail']), isNull);
      },
    );

    testWidgets('c: disconnecting Google keeps the Kolbi login', (
      tester,
    ) async {
      final h = await pumpAccounts(
        tester,
        prefs: const {'auth.installed': true, 'auth.introSeen': true},
      );
      await h.start();
      await h.ready('A');
      await h.container.read(boundGoogleAuthProvider).disconnect();
      await settle(tester);
      expect(h.auth.stage, AuthStage.ready);
      expect(h.secrets.values[SessionTokenProvider.loginKey], isNotNull);
    });

    test('GoogleAuth fakes name their account', () {
      final GoogleAuth auth = ScriptedGoogleAuth();
      expect(auth.accountId, isNotNull);
    });
  });

  group(
    'AC-020 c, d: a call that goes on through an ended or renewed login',
    () {
      // A live call with a pending approval (the live call screen shows its card).
      List<CallTask> liveCall() => [
        CallTask.fromJson(
          shellTaskJson('p', '피자 하우스', approvals: [approvalJson()]),
        ),
      ];
      const question = '예약금 1만 원 결제가 필요합니다. 진행할까요?';

      testWidgets(
        'c: session_expired during a call → "전화는 계속되고 있어요"; the same login returns to the call and its card',
        (tester) async {
          final h = await pumpAccounts(
            tester,
            prefs: const {'auth.installed': true, 'auth.introSeen': true},
            tasks: liveCall(),
          );
          await h.start();
          await h.ready('A');
          openLiveCall(appRouter(tester), 'p');
          await settle(tester);
          expect(find.byKey(const Key('live-call-screen')), findsOneWidget);
          expect(find.text(question), findsWidgets);

          h.server.refreshError = 'session_expired';
          await h.container.read(sessionTokensProvider).invalidate();
          await expectLater(
            h.container.read(authClientProvider).account(),
            throwsA(isA<ApiException>()),
          );
          await settle(tester);
          expect(find.byKey(const Key('login-screen')), findsOneWidget);
          expect(find.byKey(const Key('call-continues')), findsOneWidget);
          expect(find.textContaining('전화는 계속되고 있어요'), findsOneWidget);

          h.server.refreshError = null;
          await tapAndSettle(tester, find.byKey(const Key('login-kakao')));
          expect(find.byKey(const Key('live-call-screen')), findsOneWidget);
          expect(find.text(question), findsWidgets);
        },
      );

      testWidgets(
        'd: 4401 token_expired on the live channel → renewed at once; no disconnected state, the call and its card stay',
        (tester) async {
          final sockets = <FakeSocket>[];
          var invalidations = 0;
          final h = await pumpAccounts(
            tester,
            prefs: const {'auth.installed': true, 'auth.introSeen': true},
            tasks: liveCall(),
            repository: (repo) => repo.openLive = () => LiveChannel.withTarget(
              () async => LiveTarget(Uri.parse('ws://fake.invalid/v1/live'), {
                'Authorization': 'Bearer t${sockets.length}',
              }),
              invalidate: () async => invalidations++,
              connector: (uri, headers) {
                final socket = FakeSocket(headers);
                sockets.add(socket);
                return socket;
              },
            ),
          );
          await h.start();
          await h.ready('A');
          openLiveCall(appRouter(tester), 'p');
          await settle(tester);
          expect(find.byKey(const Key('live-call-screen')), findsOneWidget);
          final opened = sockets.length;
          expect(opened, greaterThan(0));
          final statuses = <LiveStatus>[];
          h.container.listen(
            liveStatusProvider,
            (_, next) => statuses.add(next),
            fireImmediately: true,
          );
          expect(statuses.last, LiveStatus.connected);

          sockets.last.serverClose(LiveChannel.authCloseCode);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 100));
          expect(invalidations, 1);
          expect(sockets.length, opened + 1);
          expect(sockets.last.headers['Authorization'], 'Bearer t$opened');
          await tester.pump(const Duration(seconds: 4));
          await settle(tester);

          expect(statuses, isNot(contains(LiveStatus.disconnected)));
          expect(h.container.read(liveDisconnectedProvider), isFalse);
          expect(find.byKey(const Key('live-call-screen')), findsOneWidget);
          expect(find.text(question), findsWidgets);
          expect(h.auth.stage, AuthStage.ready);
        },
      );
    },
  );

  group('AC-021 c, d: small screen, text twice as large, screen reader', () {
    Future<void> check(WidgetTester tester, String screen) async {
      expect(tester.takeException(), isNull, reason: '$screen: overflow');
      final headers = find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.header == true,
      );
      expect(headers, findsWidgets, reason: '$screen: a header');
      expect(
        tester.getSemantics(headers.first),
        isSemantics(isHeader: true),
        reason: '$screen: read as a header',
      );
      await expectLater(
        tester,
        meetsGuideline(androidTapTargetGuideline),
        reason: '$screen: 48 tap targets',
      );
      await expectLater(
        tester,
        meetsGuideline(labeledTapTargetGuideline),
        reason: '$screen: named buttons',
      );
    }

    testWidgets('every login and account screen at 320×568 with 2× text', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final h = await pumpAccounts(
        tester,
        size: const Size(320, 568),
        textScale: 2,
        prefs: const {'auth.installed': true},
      );
      await h.start();
      await check(tester, 'welcome 1');
      await tapAndSettle(tester, find.byKey(const Key('welcome-next')));
      await check(tester, 'welcome 2');
      await tapAndSettle(tester, find.byKey(const Key('welcome-next')));
      expect(find.byKey(const Key('login-screen')), findsOneWidget);
      await check(tester, 'login');
      await tapAndSettle(tester, find.byKey(const Key('login-kakao')));
      expect(find.byKey(const Key('consent-screen')), findsOneWidget);
      await check(tester, 'consent');
      await tapAndSettle(tester, find.byKey(const Key('consent-terms')));
      await tapAndSettle(tester, find.byKey(const Key('consent-over14')));
      await tapAndSettle(tester, find.byKey(const Key('consent-continue')));
      expect(find.byKey(const Key('name-screen')), findsOneWidget);
      await check(tester, 'name');
      await tester.enterText(find.byKey(const Key('name-field')), '김민수');
      await tapAndSettle(tester, find.byKey(const Key('name-save')));
      expect(h.auth.stage, AuthStage.ready);
      appRouter(tester).go('/account');
      await settle(tester);
      expect(find.byKey(const Key('account-screen')), findsOneWidget);
      await check(tester, 'account');
      await tapAndSettle(tester, find.byKey(const Key('account-logout')));
      expect(find.byKey(const Key('logout-confirm')), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'logout dialog');
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await tapAndSettle(tester, find.text('취소'));
      appRouter(tester).go('/account/withdraw');
      await settle(tester);
      expect(find.byKey(const Key('withdraw-screen')), findsOneWidget);
      await check(tester, 'withdraw');
      for (final key in ['withdraw-understood', 'withdraw-confirm']) {
        await tester.scrollUntilVisible(
          find.byKey(Key(key)),
          200,
          scrollable: find
              .descendant(
                of: find.byKey(const Key('withdraw-screen')),
                matching: find.byType(Scrollable),
              )
              .first,
        );
      }
      await tapAndSettle(tester, find.byKey(const Key('withdraw-understood')));
      await tapAndSettle(tester, find.byKey(const Key('withdraw-confirm')));
      expect(h.server.withdrawn, {'acct-a'});
      await check(tester, 'login after withdrawal');
      semantics.dispose();
    });
  });

  group('AC-024 a, d: Google login and Google mail', () {
    test('a: the Google login asks for no mail or calendar scope', () async {
      final hints = <List<String>>[];
      final signIn = PlatformGoogleSignIn.withSignIn((scopeHint) async {
        hints.add(scopeHint);
        return 'google-id-token';
      });
      final login = await signIn.signIn('nonce');
      expect(login.idToken, 'google-id-token');
      expect(hints, [isEmpty]);
    });

    testWidgets('d: someone logged in with Kakao connects Google mail', (
      tester,
    ) async {
      final google = ScriptedGoogleAuth();
      final h = await pumpAccounts(
        tester,
        prefs: const {
          'auth.installed': true,
          'auth.introSeen': true,
          'trustNoticeAcknowledged': true,
        },
        googleAuth: google,
        extra: [gmailMailPortProvider.overrideWithValue(FakeMailPort())],
      );
      await h.start();
      await h.ready('A');
      expect(h.auth.account?.provider, 'kakao');
      await tapAndSettle(tester, find.byKey(tabMe));
      await tapAndSettle(tester, find.byKey(const Key('me-item-연결 앱 · 스킬')));
      await tapAndSettle(tester, find.byKey(const Key('connection-gmail')));
      await tapAndSettle(tester, find.byKey(const Key('connection-connect')));
      await tapAndSettle(tester, find.byKey(const Key('mail-consent-allow')));
      expect(google.scopesAsked.single, [
        'https://www.googleapis.com/auth/gmail.readonly',
      ]);
      expect(h.prefs.getBool('connections.gmail.linked'), isTrue);
      expect(h.prefs.getString(googleAccountIdKey), 'google-b');
      expect(h.auth.stage, AuthStage.ready);
      expect(h.auth.account?.id, 'acct-a');
    });
  });

  group('AC-022 m: the app stops in the middle of a wipe', () {
    testWidgets(
      'a file that would not go keeps the mark; the next start finishes it',
      (tester) async {
        final h = await pumpAccounts(
          tester,
          prefs: const {'auth.installed': true, 'auth.introSeen': true},
        );
        await h.start();
        await h.ready('A');
        h.store.add(
          UserSaid(id: 'a1', createdAt: shellNow, text: 'A', spoken: false),
        );
        final files = h.container.read(
          attachmentStoreForProvider('acct-a'),
        ) as MemoryAttachmentFileStore;
        files.files['a1-0.jpg'] = Uint8List(1);
        files.files['a1-1.jpg'] = Uint8List(1);
        files.failRemoves = 1;
        h.server.withdrawn.add('acct-a');
        await h.container.read(sessionTokensProvider).invalidate();
        await expectLater(
          h.container.read(authClientProvider).account(),
          throwsA(isA<ApiException>()),
        );
        await settle(tester);
        expect(h.prefs.containsKey('chatHistory.acct-a'), isFalse);
        expect(files.files, isNotEmpty, reason: 'the wipe stopped half way');
        expect(h.prefs.getStringList(AuthKeys.wiping), ['acct-a']);

        await h
            .start(); // the next app start, logged out, no server answer needed
        expect(files.files, isEmpty);
        expect(h.prefs.getStringList(AuthKeys.wiping), isEmpty);
      },
    );

    testWidgets(
      'stopped before anything went (only the mark is on disk) → wiped at start',
      (tester) async {
        final h = await pumpAccounts(
          tester,
          prefs: {
            'auth.installed': true,
            'auth.introSeen': true,
            AuthKeys.wiping: ['acct-a'],
            'chatHistory.acct-a': encodeChatRecord('acct-a', [
              UserSaid(id: 'a1', createdAt: shellNow, text: 'A', spoken: false),
            ]),
            'chatHistory.acct-b': encodeChatRecord('acct-b', [
              UserSaid(id: 'b1', createdAt: shellNow, text: 'B', spoken: false),
            ]),
          },
        );
        final files = h.container.read(
          attachmentStoreForProvider('acct-a'),
        ) as MemoryAttachmentFileStore;
        files.files['a1-0.jpg'] = Uint8List(1);
        await h.start();
        expect(h.prefs.containsKey('chatHistory.acct-a'), isFalse);
        expect(files.files, isEmpty);
        expect(h.prefs.containsKey('chatHistory.acct-b'), isTrue);
        expect(h.prefs.getStringList(AuthKeys.wiping), isEmpty);
      },
    );
  });

  group('PR③a review', () {
    const loggedIn = {'auth.installed': true, 'auth.introSeen': true};

    testWidgets(
      'M1: a static server after begin() leaves /start for the page asked for',
      (tester) async {
        final h = await pumpAccounts(
          tester,
          setup: (h) => h.server.accountsMode = false,
        );
        final home = path(tester);
        h.controller.begin(); // main() before the first frame
        await settle(tester);
        expect(path(tester), AuthPaths.start);
        await h.start();
        expect(h.auth.mode, AuthMode.static_);
        expect(path(tester), home);
      },
    );

    for (final retention in [ChatRetention.forever, ChatRetention.days90]) {
      testWidgets(
        'M2: the logged-in account keeps its own retention (${retention.key}) at the next start',
        (tester) async {
          final h = await pumpAccounts(tester, prefs: loggedIn);
          await h.start();
          await h.ready('A');
          await h.container
              .read(settingsProvider.notifier)
              .setChatRetention(retention);
          await settle(tester);
          h.store.add(
            UserSaid(
              id: 'a1',
              createdAt: shellNow.subtract(const Duration(days: 41)),
              text: 'A',
              spoken: false,
            ),
          );
          await settle(tester);
          expect(
            DeviceConversationStore(h.prefs, 'acct-a').entries,
            hasLength(1),
          );
          await h.start(); // the next app start
          expect(
            DeviceConversationStore(h.prefs, 'acct-a').entries,
            hasLength(1),
          );
          expect(h.auth.account?.id, 'acct-a');
          // Written now too, so a later logout or crash keeps the same choice.
          expect(
            h.prefs.getString(AuthKeys.retention('acct-a')),
            retention.key,
          );
        },
      );
    }

    testWidgets(
      'M2: a login whose retention was never written (an earlier build) is not purged as a kept record',
      (tester) async {
        final h = await pumpAccounts(tester, prefs: loggedIn);
        await h.start();
        await h.ready('A');
        await h.container
            .read(settingsProvider.notifier)
            .setChatRetention(ChatRetention.forever);
        await settle(tester);
        await h.prefs.remove(AuthKeys.retention('acct-a'));
        h.store.add(
          UserSaid(
            id: 'a1',
            createdAt: shellNow.subtract(const Duration(days: 41)),
            text: 'A',
            spoken: false,
          ),
        );
        await settle(tester);
        await h.start();
        expect(
          DeviceConversationStore(h.prefs, 'acct-a').entries,
          hasLength(1),
        );
      },
    );

    testWidgets(
      'M3: a late account_withdrawn after this phone\'s withdrawal keeps the completion and Apple lines',
      (tester) async {
        final h = await pumpAccounts(tester, prefs: loggedIn);
        h.server.manualRevoke = ['apple'];
        await h.start();
        await h.ready('A');
        Future<void>? late;
        // The server closes the stream with 4401 account_withdrawn right after its second step: the live
        // channel's refresh goes out before the withdrawal's answer and comes back after it.
        h.server.onWithdraw = () {
          h.server.holdRefresh = Completer<void>();
          final tokens = h.container.read(sessionTokensProvider);
          late = tokens
              .invalidate()
              .then((_) => tokens.token())
              .then((_) {}, onError: (Object _) {});
        };
        appRouter(tester).go('/account/withdraw');
        await settle(tester);
        await tester.scrollUntilVisible(
          find.byKey(const Key('withdraw-confirm')),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        await tapAndSettle(
          tester,
          find.byKey(const Key('withdraw-understood')),
        );
        await tapAndSettle(tester, find.byKey(const Key('withdraw-confirm')));
        expect(find.text('탈퇴했어요. 서버의 기록은 곧 지워져요'), findsOneWidget);
        expect(late, isNotNull);
        h.server.holdRefresh!.complete();
        await late;
        await settle(tester);
        expect(h.auth.notice, AuthNotice.withdrewHere);
        expect(h.auth.appleUnlink, isTrue);
        expect(find.text('탈퇴했어요. 서버의 기록은 곧 지워져요'), findsOneWidget);
        expect(find.byKey(const Key('apple-unlink')), findsOneWidget);
      },
    );

    testWidgets(
      'M3: the Apple line survives a state change on the login screen',
      (tester) async {
        final h = await pumpAccounts(tester, prefs: loggedIn);
        h.server.manualRevoke = ['apple'];
        await h.start();
        await h.ready('A');
        await h.controller.withdraw();
        await settle(tester);
        await h.controller.introSeen(); // any copyWith
        await settle(tester);
        expect(h.auth.appleUnlink, isTrue);
        expect(find.byKey(const Key('apple-unlink')), findsOneWidget);
      },
    );

    testWidgets(
      'S2: a Wi-Fi login page instead of the refresh answer does not leave the app loading',
      (tester) async {
        final h = await pumpAccounts(tester, prefs: loggedIn);
        await h.start();
        await h.ready('A');
        h.server.answer = (r) => r.url.path == '/v1/auth/config'
            ? null
            : http.Response(
                '<html>login</html>',
                200,
                headers: {'content-type': 'text/html'},
              );
        h.controller.begin();
        await h.start();
        expect(h.auth.mode, AuthMode.accounts);
        expect(path(tester), isNot(AuthPaths.start));
      },
    );

    testWidgets(
      'S2: any other failure at start still leaves the loading screen',
      (tester) async {
        final h = await pumpAccounts(tester, prefs: loggedIn);
        await h.start();
        await h.ready('A');
        // A refresh answer without its fields: not an ApiException.
        h.server.answer = (r) => r.url.path == '/v1/auth/refresh'
            ? http.Response(
                '{}',
                200,
                headers: {'content-type': 'application/json'},
              )
            : null;
        h.controller.begin();
        await h.start();
        expect(h.auth.mode, AuthMode.accounts);
        expect(path(tester), isNot(AuthPaths.start));
      },
    );

    testWidgets(
      'S3: a development build that cannot reach the server keeps a stored login',
      (tester) async {
        final h = await pumpAccounts(tester, prefs: loggedIn);
        await h.start();
        await h.ready('A');
        h.server.offline = true;
        h.controller.begin();
        await h.start();
        expect(h.auth.mode, AuthMode.accounts);
        expect(h.auth.stage, AuthStage.ready);
        expect(h.auth.account?.id, 'acct-a');
      },
    );

    testWidgets(
      'S3: without a stored login, an unreachable server is the development server',
      (tester) async {
        final h = await pumpAccounts(tester, prefs: loggedIn);
        h.server.offline = true;
        await h.start();
        expect(h.auth.mode, AuthMode.static_);
      },
    );

    testWidgets(
      'N4: a stored login started offline says it could not connect',
      (tester) async {
        final h = await pumpAccounts(tester, prefs: loggedIn);
        await h.start();
        await h.ready('A');
        h.server.unreachable.addAll(['/v1/account', '/v1/auth/refresh']);
        await h.start();
        expect(h.auth.stage, AuthStage.ready);
        expect(h.auth.notice, AuthNotice.offline);
      },
    );

    testWidgets(
      'S4: another account logging in does not return to the page the last one was on',
      (tester) async {
        final h = await pumpAccounts(tester, prefs: loggedIn);
        await h.start();
        await h.ready('A');
        appRouter(tester).go('/history');
        await settle(tester);
        expect(path(tester), '/history');
        h.server.refreshError = 'session_expired';
        await h.container.read(sessionTokensProvider).invalidate();
        await expectLater(
          h.container.read(authClientProvider).account(),
          throwsA(isA<ApiException>()),
        );
        await settle(tester);
        expect(find.byKey(const Key('login-screen')), findsOneWidget);
        h.server.refreshError = null;
        h.server.consented.add('acct-b');
        await h.loginAs('B');
        if (h.auth.stage == AuthStage.name) {
          await h.controller.saveName('이름B');
          await settle(tester);
        }
        expect(h.auth.account?.id, 'acct-b');
        expect(path(tester), '/');
      },
    );

    testWidgets('S4: the same account still comes back to its page', (
      tester,
    ) async {
      final h = await pumpAccounts(tester, prefs: loggedIn);
      await h.start();
      await h.ready('A');
      appRouter(tester).go('/history');
      await settle(tester);
      h.server.refreshError = 'session_expired';
      await h.container.read(sessionTokensProvider).invalidate();
      await expectLater(
        h.container.read(authClientProvider).account(),
        throwsA(isA<ApiException>()),
      );
      await settle(tester);
      h.server.refreshError = null;
      await h.loginAs('A');
      expect(path(tester), '/history');
    });

    testWidgets(
      'N9: logout while a refresh learns account_withdrawn keeps "탈퇴가 끝났어요" and writes no retention',
      (tester) async {
        final h = await pumpAccounts(tester, prefs: loggedIn);
        await h.start();
        await h.ready('A');
        h.server.withdrawn.add('acct-a');
        h.server.holdRefresh = Completer<void>();
        await h.container.read(sessionTokensProvider).invalidate();
        final logout = h.controller.logout(wipeRecords: false);
        await tester.pump();
        h.server.holdRefresh!.complete();
        await logout;
        await settle(tester);
        expect(h.prefs.containsKey(AuthKeys.retention('acct-a')), isFalse);
        expect(h.auth.notice, AuthNotice.withdrawn);
        expect(find.text('탈퇴가 끝났어요. 이 휴대폰에 있던 기록도 지웠어요.'), findsOneWidget);
      },
    );
  });

  group('PR③a second review', () {
    const loggedIn = {'auth.installed': true, 'auth.introSeen': true};

    testWidgets(
      'M-new A: after A logs out and B logs in, none of A\'s calls, approvals, runs or routines show',
      (tester) async {
        final calls = {
          'acct-a': [
            CallTask.fromJson(
              shellTaskJson('pa', 'A피자집', approvals: [pendingApproval()]),
            ),
            CallTask.fromJson(shellTaskJson('pb', 'A세탁소', status: 'completed')),
          ],
        };
        // Holds every list after A's first: what shows while the next account's lists load.
        final gate = ListGate();
        final routines = {
          'acct-a': [
            fakeRoutine(
              'ra',
              'A의 루틴',
              RoutineSchedule(freq: RoutineFreq.daily, time: '21:00'),
            ),
          ],
        };
        final h = await pumpAccounts(
          tester,
          prefs: loggedIn,
          callsRepository: callsRepositoryProvider.overrideWith(
            (ref) => AccountCallsRepository(
              ref.watch(apiClientProvider),
              calls,
              gate,
            ),
          ),
          extra: [
            routinesRepositoryProvider.overrideWith(
              (ref) => AccountRoutinesRepository(
                ref.watch(apiClientProvider),
                routines,
                gate,
              ),
            ),
          ],
        );
        await h.start();
        await h.ready('A');
        appRouter(tester).go('/inbox');
        await settle(tester);
        await h.container.read(callsControllerProvider.future);
        await h.container.read(routinesControllerProvider.future);
        h.container.read(runsControllerProvider.notifier).upsert(aRun());
        await settle(tester);
        expect(h.container.read(callsControllerProvider).value, hasLength(2));
        expect(h.container.read(pendingApprovalsProvider), isNotEmpty);
        expect(h.container.read(runsControllerProvider), isNotEmpty);
        expect(
          h.container.read(routinesControllerProvider).value,
          hasLength(1),
        );
        expect(find.textContaining('A피자집'), findsWidgets);

        gate.hold = Completer<void>();
        await h.controller.logout(wipeRecords: false);
        await settle(tester);
        // Logged out, the lists not answered yet: nothing of A is held for the next account.
        expect(
          h.container.read(callsControllerProvider).value?.keys ?? const [],
          isNot(contains('pa')),
        );
        expect(h.container.read(pendingApprovalsProvider), isEmpty);
        expect(h.container.read(runsControllerProvider), isEmpty);
        expect(
          h.container.read(routinesControllerProvider).value?.keys ?? const [],
          isNot(contains('ra')),
        );
        h.server.consented.add('acct-b');
        await h.loginAs('B');
        if (h.auth.stage == AuthStage.name) {
          await h.controller.saveName('이름B');
          await settle(tester);
        }
        expect(h.auth.account?.id, 'acct-b');
        gate.hold!.complete();
        await settle(tester);
        await h.container.read(callsControllerProvider.future);
        await h.container.read(routinesControllerProvider.future);
        await settle(tester);
        expect(h.container.read(callsControllerProvider).value, isEmpty);
        expect(h.container.read(pendingApprovalsProvider), isEmpty);
        expect(h.container.read(runsControllerProvider), isEmpty);
        expect(
          h.container.read(routinesControllerProvider).value ?? {},
          isEmpty,
        );
        // The live call screen is pushed over the task screen, as the app opens it.
        for (final (page, push) in [
          ('/', false),
          ('/inbox', false),
          ('/history', false),
          ('/routines/ra', false),
          ('/calls/pa', false),
          ('/calls/pa/live', true),
        ]) {
          if (push) {
            unawaited(appRouter(tester).push(page));
          } else {
            appRouter(tester).go(page);
          }
          await settle(tester);
          for (final text in ['A피자집', 'A세탁소', 'A의 루틴', aRunRequest]) {
            expect(
              find.textContaining(text),
              findsNothing,
              reason: '$page: $text',
            );
          }
        }
      },
    );

    testWidgets(
      'M-new B: another data owner gives a new API client and a list read again, the old one not kept',
      (tester) async {
        late CountingCallsRepository repo;
        final h = await pumpAccounts(
          tester,
          prefs: loggedIn,
          tasks: [CallTask.fromJson(shellTaskJson('pa', 'A피자집'))],
          repository: (r) => repo = r,
        );
        await h.start();
        await h.ready('A');
        await h.container.read(callsControllerProvider.future);
        expect(h.container.read(callsControllerProvider).value, contains('pa'));
        final client = h.container.read(apiClientProvider);
        final reads = repo.listCalls;
        repo.tasks = const [];
        repo.listGate = Completer<void>();
        // Only the owner changes: the settings and the token provider stay the same objects.
        h.container.read(accountDataOwnerProvider.notifier).set('acct-x');
        await tester.pump();
        expect(identical(h.container.read(apiClientProvider), client), isFalse);
        expect(
          h.container.read(callsControllerProvider).value ?? const {},
          isEmpty,
        );
        repo.listGate!.complete();
        await h.container.read(callsControllerProvider.future);
        expect(repo.listCalls, greaterThan(reads));
      },
    );

    testWidgets(
      'S-a: withdrawing after the login already ended goes to the login screen',
      (tester) async {
        final h = await pumpAccounts(tester, prefs: loggedIn);
        await h.start();
        await h.ready('A');
        h.server.refreshError = 'session_revoked';
        await h.container.read(sessionTokensProvider).invalidate();
        await expectLater(h.controller.withdraw(), throwsA(anything));
        await settle(tester);
        expect(h.container.read(sessionTokensProvider).login, isNull);
        expect(h.auth.stage, AuthStage.loggedOut);
        expect(find.byKey(const Key('login-screen')), findsOneWidget);
      },
    );

    testWidgets(
      'S-b: the server\'s account_withdrawn during this phone\'s withdrawal wipes before the tokens go',
      (tester) async {
        final h = await pumpAccounts(tester, prefs: loggedIn);
        await h.start();
        await h.ready('A');
        h.store.add(
          UserSaid(id: 'a1', createdAt: shellNow, text: 'A', spoken: false),
        );
        h.server.holdWithdraw = Completer<void>();
        Future<void>? late;
        final tokens = h.container.read(sessionTokensProvider);
        h.server.onWithdraw = () {
          late = tokens
              .invalidate()
              .then((_) => tokens.token())
              .then((_) {}, onError: (Object _) {});
        };
        final withdrawal = h.controller.withdraw();
        for (var i = 0; i < 20 && late == null; i++) {
          await tester.pump();
        }
        expect(late, isNotNull);
        await late;
        // The tokens are gone and the withdrawal's answer has not come: the app stops here.
        expect(h.secrets.values[SessionTokenProvider.loginKey], isNull);
        expect(
          h.prefs.containsKey('chatHistory.acct-a') &&
              !(h.prefs.getStringList(AuthKeys.wiping) ?? const []).contains(
                'acct-a',
              ),
          isFalse,
          reason: 'the record is still there and nothing says to wipe it',
        );
        h.server.holdWithdraw!.complete();
        await withdrawal;
        await settle(tester);
      },
    );

    testWidgets(
      'N-1: any other failure at start with a stored login is the offline start',
      (tester) async {
        final h = await pumpAccounts(tester, prefs: loggedIn);
        await h.start();
        await h.ready('A');
        h.server.answer = (r) => r.url.path == '/v1/auth/refresh'
            ? http.Response(
                '{}',
                200,
                headers: {'content-type': 'application/json'},
              )
            : null;
        h.controller.begin();
        await h.start();
        expect(h.auth.stage, AuthStage.ready);
        expect(h.auth.account?.id, 'acct-a');
        expect(h.auth.notice, AuthNotice.offline);
      },
    );

    testWidgets(
      'N-2: a request ended by another login says nothing in the chat',
      (tester) async {
        final h = await pumpAccounts(tester, prefs: loggedIn);
        await h.start();
        await h.ready('A');
        final chat = h.container.read(conversationProvider.notifier);
        final before = h.container.read(conversationProvider).entries.length;
        chat.say(
          describeError(
            const ApiException(ApiException.loginChangedCode, 'changed'),
          ),
        );
        expect(h.container.read(conversationProvider).entries.length, before);
      },
    );
  });

  // Third review M-A: the whole app with its real providers (the calls repository over the API client over the
  // login); only HTTP and the live socket are fake.
  group('PR③a third review: the real provider graph', () {
    const loggedIn = {'auth.installed': true, 'auth.introSeen': true};
    const question = '예약금 1만 원 결제가 필요합니다. 진행할까요?';
    Map<String, dynamic> liveTask(String id, String name) =>
        shellTaskJson(id, name, approvals: [approvalJson()]);

    testWidgets(
      'login → session_expired during a call → the login screen; the same login returns to the call',
      (tester) async {
        final h = await pumpAccounts(tester, prefs: loggedIn, realCalls: true);
        h.server.tasks['acct-a'] = [liveTask('p', '피자 하우스')];
        await h.start();
        await h.ready('A');
        await h.container.read(callsControllerProvider.future);
        openLiveCall(appRouter(tester), 'p');
        await settle(tester);
        expect(find.byKey(const Key('live-call-screen')), findsOneWidget);
        // The live channel is the app's own, over the login (only its socket is fake).
        expect(h.sockets, isNotEmpty);
        expect(h.sockets.last.headers['Authorization'], startsWith('Bearer a'));

        h.server.refreshError = 'session_expired';
        await h.container.read(sessionTokensProvider).invalidate();
        await expectLater(
          h.container.read(authClientProvider).account(),
          throwsA(isA<ApiException>()),
        );
        await settle(tester);
        expect(h.secrets.values[SessionTokenProvider.loginKey], isNull);
        expect(h.auth.stage, AuthStage.loggedOut);
        expect(find.byKey(const Key('login-screen')), findsOneWidget);
        expect(find.byKey(const Key('call-continues')), findsOneWidget);
        // N1: the approval banner does not stay over the login screen.
        expect(find.textContaining('피자 하우스 통화:'), findsNothing);

        h.server.refreshError = null;
        await tapAndSettle(tester, find.byKey(const Key('login-kakao')));
        expect(find.byKey(const Key('live-call-screen')), findsOneWidget);
        expect(find.text(question), findsWidgets);
      },
    );

    testWidgets(
      'login → account_withdrawn from another phone → records and tokens gone, "탈퇴가 끝났어요"',
      (tester) async {
        final h = await pumpAccounts(tester, prefs: loggedIn, realCalls: true);
        h.server.tasks['acct-a'] = [liveTask('p', '피자 하우스')];
        await h.start();
        await h.ready('A');
        await h.container.read(callsControllerProvider.future);
        h.store.add(
          UserSaid(id: 'a1', createdAt: shellNow, text: 'A', spoken: false),
        );
        expect(h.prefs.containsKey('chatHistory.acct-a'), isTrue);

        h.server.withdrawn.add('acct-a');
        await h.container.read(sessionTokensProvider).invalidate();
        await expectLater(
          h.container.read(authClientProvider).account(),
          throwsA(isA<ApiException>()),
        );
        await settle(tester);
        expect(h.secrets.values[SessionTokenProvider.loginKey], isNull);
        expect(h.prefs.containsKey('chatHistory.acct-a'), isFalse);
        expect(h.auth.notice, AuthNotice.withdrawn);
        expect(find.text('탈퇴가 끝났어요. 이 휴대폰에 있던 기록도 지웠어요.'), findsOneWidget);
      },
    );

    testWidgets(
      'S-A: the withdrawal itself gets account_withdrawn (another phone did it) → "탈퇴가 끝났어요", no error',
      (tester) async {
        final h = await pumpAccounts(tester, prefs: loggedIn, realCalls: true);
        await h.start();
        await h.ready('A');
        h.store.add(
          UserSaid(id: 'a1', createdAt: shellNow, text: 'A', spoken: false),
        );
        appRouter(tester).go('/account/withdraw');
        await settle(tester);
        await tapAndSettle(
          tester,
          find.byKey(const Key('withdraw-understood')),
        );
        h.server.withdrawn.add('acct-a');
        await tapAndSettle(tester, find.byKey(const Key('withdraw-confirm')));
        expect(h.auth.notice, AuthNotice.withdrawn);
        expect(h.prefs.containsKey('chatHistory.acct-a'), isFalse);
        expect(h.secrets.values[SessionTokenProvider.loginKey], isNull);
        expect(find.text('탈퇴가 끝났어요. 이 휴대폰에 있던 기록도 지웠어요.'), findsOneWidget);
        expect(find.text('다시 로그인해 주세요. 기록은 그대로 있어요.'), findsNothing);
        expect(find.byKey(const Key('login-screen')), findsOneWidget);
      },
    );

    // M-A, the search for more cycles: every tab and screen with the real graph, then this phone's withdrawal
    // and a logout that wipes.
    testWidgets(
      'every screen, the withdrawal from this phone and a wiping logout: no provider cycle',
      (tester) async {
        final h = await pumpAccounts(tester, prefs: loggedIn, realCalls: true);
        h.server.tasks['acct-a'] = [liveTask('p', '피자 하우스')];
        await h.start();
        await h.ready('A');
        for (final page in [
          '/',
          '/inbox',
          '/history',
          '/me',
          '/settings',
          '/connections',
          '/chat/settings',
          '/account',
          '/calls/p',
        ]) {
          appRouter(tester).go(page);
          await settle(tester);
          expect(tester.takeException(), isNull, reason: page);
        }
        await h.controller.logout(wipeRecords: true);
        await settle(tester);
        expect(h.auth.stage, AuthStage.loggedOut);
        await h.ready('A');
        appRouter(tester).go('/account/withdraw');
        await settle(tester);
        await tapAndSettle(
          tester,
          find.byKey(const Key('withdraw-understood')),
        );
        await tapAndSettle(tester, find.byKey(const Key('withdraw-confirm')));
        expect(h.auth.notice, AuthNotice.withdrewHere);
        expect(h.server.withdrawn, {'acct-a'});
        expect(h.secrets.values[SessionTokenProvider.loginKey], isNull);
      },
    );

    // N2: a call started from A's conversation whose answer comes after the login changed.
    for (final next in ['logged out', 'B']) {
      testWidgets(
        'N2: a late start answer after A → $next is not written there',
        (tester) async {
          final h = await pumpAccounts(tester, prefs: loggedIn);
          await h.start();
          await h.ready('A');
          final conversation = h.container.read(conversationProvider.notifier);
          conversation.openConfirm(
            const PlanDraft(goal: '예약', source: IntakeSource.llm),
          );
          final id = h.container.read(conversationProvider).pending!.id;
          final callbacks = conversation.callbacksFor(
            id,
            inputBusy: () => false,
            attach: (_) {},
            detach: (_) {},
          );
          expect(callbacks.beginStart(), isTrue);
          await h.controller.logout(wipeRecords: false);
          await settle(tester);
          if (next == 'B') await h.ready('B');
          callbacks.finishStart(
            const ChatStarted(taskId: 'ta', targetName: 'A피자집'),
          );
          await settle(tester);
          expect(
            h.store.entries.whereType<ChatTaskStatus>(),
            isEmpty,
            reason: 'the answer belongs to A',
          );
          expect(h.container.read(conversationProvider).sending, isFalse);
          // The same login back: a late answer is written (it is A's).
          await h.controller.logout(wipeRecords: false);
          await h.ready('A');
          conversation.openConfirm(
            const PlanDraft(goal: '예약', source: IntakeSource.llm),
          );
          final again = conversation.callbacksFor(
            h.container.read(conversationProvider).pending!.id,
            inputBusy: () => false,
            attach: (_) {},
            detach: (_) {},
          );
          expect(again.beginStart(), isTrue);
          again.finishStart(const ChatStarted(taskId: 'tb', targetName: 'B분식'));
          expect(
            [
              for (final e in h.store.entries.whereType<ChatTaskStatus>())
                e.taskId,
            ],
            ['tb'],
          );
        },
      );
    }

    testWidgets('N3: attachments added for A while B logs in stay out of B', (
      tester,
    ) async {
      final h = await pumpAccounts(tester, prefs: loggedIn);
      await h.start();
      await h.ready('A');
      final aFiles = h.container.read(
        attachmentStoreForProvider('acct-a'),
      ) as MemoryAttachmentFileStore;
      aFiles.holdCopies = Completer<void>();
      final added = h.container
          .read(conversationProvider.notifier)
          .addAttachments([
            PickedAttachment(
              kind: AttachmentKind.image,
              name: 'a.jpg',
              size: 3,
              mime: 'image/jpeg',
              bytes: Uint8List(3),
            ),
          ]);
      await tester.pump();
      await h.controller.logout(wipeRecords: false);
      await h.ready('B');
      aFiles.holdCopies!.complete();
      expect(await added, isNull);
      await settle(tester);
      expect(h.store.entries.whereType<UserAttachment>(), isEmpty);
    });

    testWidgets('login A → logout → login B: nothing of A on B\'s screens', (
      tester,
    ) async {
      final h = await pumpAccounts(tester, prefs: loggedIn, realCalls: true);
      h.server.tasks['acct-a'] = [liveTask('pa', 'A피자집')];
      await h.start();
      await h.ready('A');
      await h.container.read(callsControllerProvider.future);
      expect(h.container.read(callsControllerProvider).value, contains('pa'));

      await h.controller.logout(wipeRecords: false);
      await settle(tester);
      h.server.consented.add('acct-b');
      await h.loginAs('B');
      if (h.auth.stage == AuthStage.name) {
        await h.controller.saveName('이름B');
        await settle(tester);
      }
      expect(h.auth.account?.id, 'acct-b');
      await h.container.read(callsControllerProvider.future);
      await settle(tester);
      expect(h.container.read(callsControllerProvider).value, isEmpty);
      for (final page in ['/', '/inbox', '/history', '/calls/pa']) {
        appRouter(tester).go(page);
        await settle(tester);
        expect(find.textContaining('A피자집'), findsNothing, reason: page);
      }
    });
  });

  // Owner decision 2026-12-26: the attachment-read consent is each account's own (it was one per device in
  // SPEC-SRV-002). The real provider graph, so a cycle through it would show.
  group('attachment-read consent per account', () {
    const loggedIn = {'auth.installed': true, 'auth.introSeen': true};
    AttachmentReadConsent consent(Harness h) =>
        h.container.read(attachmentReadConsentProvider);

    testWidgets(
      'A agrees → B logs in and is asked again; A back keeps A\'s; the device\'s old value goes to no account',
      (tester) async {
        final h = await pumpAccounts(
          tester,
          prefs: {...loggedIn, 'attachmentReadConsent': true},
          realCalls: true,
        );
        await h.start();
        await h.ready('A');
        expect(consent(h), AttachmentReadConsent.unasked);
        await h.container
            .read(attachmentReadConsentProvider.notifier)
            .set(true);
        expect(consent(h), AttachmentReadConsent.agreed);
        expect(h.prefs.getBool('attachmentReadConsent.acct-a'), isTrue);

        await h.controller.logout(wipeRecords: false);
        await settle(tester);
        await h.ready('B');
        expect(consent(h), AttachmentReadConsent.unasked);
        await h.container
            .read(attachmentReadConsentProvider.notifier)
            .set(false);
        expect(consent(h), AttachmentReadConsent.deviceOnly);

        await h.controller.logout(wipeRecords: false);
        await settle(tester);
        await h.ready('A');
        expect(consent(h), AttachmentReadConsent.agreed);
        expect(h.prefs.getBool('attachmentReadConsent'), isTrue);
      },
    );

    testWidgets(
      'withdrawal and a logout that wipes the records take the account\'s consent too',
      (tester) async {
        final h = await pumpAccounts(tester, prefs: loggedIn, realCalls: true);
        await h.start();
        await h.ready('A');
        await h.container
            .read(attachmentReadConsentProvider.notifier)
            .set(true);
        await h.controller.logout(wipeRecords: true);
        await settle(tester);
        expect(h.prefs.containsKey('attachmentReadConsent.acct-a'), isFalse);

        await h.ready('B');
        await h.container
            .read(attachmentReadConsentProvider.notifier)
            .set(true);
        await h.controller.logout(wipeRecords: false);
        await settle(tester);
        await h.ready('A');
        await h.container
            .read(attachmentReadConsentProvider.notifier)
            .set(true);
        await h.controller.withdraw();
        await settle(tester);
        expect(h.prefs.containsKey('attachmentReadConsent.acct-a'), isFalse);
        expect(h.prefs.getBool('attachmentReadConsent.acct-b'), isTrue);

        await h.controller.wipeKeptRecords();
        expect(h.prefs.containsKey('attachmentReadConsent.acct-b'), isFalse);
      },
    );

    testWidgets('the development server keeps the device\'s old value', (
      tester,
    ) async {
      final h = await pumpAccounts(
        tester,
        prefs: {...loggedIn, 'attachmentReadConsent': false},
        setup: (h) => h.server.accountsMode = false,
        realCalls: true,
      );
      await h.start();
      expect(h.auth.mode, AuthMode.static_);
      expect(consent(h), AttachmentReadConsent.deviceOnly);
    });
  });

  // PR③b, AC-023 (design.md §9.5, §11): the release build, chosen as values (kReleaseMode is false in a test;
  // that the practice buttons are compiled out is checked in the build output, plan §D).
  group('AC-023: the release build', () {
    const loggedIn = {'auth.installed': true, 'auth.introSeen': true};
    const releaseUrl = 'https://api.kolbi.example';
    const updateLine = '앱을 최신 버전으로 업데이트해 주세요';
    final forbidden = RegExp(r'서버 주소|API|토큰|https?:|[A-Za-z]');

    Future<Harness> pumpRelease(
      WidgetTester tester, {
      String url = releaseUrl,
      bool devSettings = false,
      Map<String, Object> prefs = loggedIn,
      bool realCalls = false,
      void Function(Harness h)? setup,
    }) {
      ApiException.releaseText = true;
      addTearDown(() => ApiException.releaseText = false);
      return pumpAccounts(
        tester,
        prefs: prefs,
        realCalls: realCalls,
        setup: setup,
        extra: [
          buildModeProvider.overrideWithValue(
            BuildMode(release: true, devSettings: devSettings),
          ),
          buildServerUrlProvider.overrideWithValue(url),
        ],
      );
    }

    testWidgets(
      'a: no server address, token, connection test or server row; the stored ones are ignored and removed',
      (tester) async {
        final h = await pumpRelease(
          tester,
          prefs: {
            ...loggedIn,
            'serverUrl': 'http://10.0.0.5:8787',
            'apiToken': 'dev-secret',
          },
        );
        await h.start();
        // The release build needs an accounts server: it does not ask which kind this is.
        expect([
          for (final r in h.server.requests) r.url.path,
        ], isNot(contains('/v1/auth/config')));
        expect(h.auth.mode, AuthMode.accounts);
        final settings = h.container.read(settingsProvider);
        expect(settings.serverUrl, releaseUrl);
        expect(settings.apiToken, isEmpty);
        expect(h.prefs.containsKey('serverUrl'), isFalse);
        expect(h.prefs.containsKey('apiToken'), isFalse);
        await h.ready('A');
        expect(h.server.requests.last.url.host, 'api.kolbi.example');

        appRouter(tester).go('/me');
        await settle(tester);
        expect(find.byKey(const Key('me-item-서버 연결(개발용)')), findsNothing);
        appRouter(tester).go('/settings');
        await settle(tester);
        for (final text in ['서버', '서버 주소', 'API 토큰', '연결 테스트']) {
          expect(find.text(text), findsNothing, reason: text);
        }
        expect(find.text('저장'), findsOneWidget);
        await tester.enterText(find.byType(TextFormField).first, '이름A2');
        await tapAndSettle(tester, find.text('저장'));
        expect(h.prefs.containsKey('serverUrl'), isFalse);
        expect(h.prefs.containsKey('apiToken'), isFalse);
        expect(h.prefs.getString('requesterName'), '이름A2');
      },
    );

    for (final url in ['', 'http://api.kolbi.example', 'not a url']) {
      testWidgets(
        'b: CALLMATE_SERVER_URL "$url" → no server call, an update notice',
        (tester) async {
          final h = await pumpRelease(tester, url: url, realCalls: true);
          await h.start();
          appRouter(tester).go('/history');
          await settle(tester);
          expect(find.text(updateLine), findsOneWidget);
          expect(find.byKey(const Key('login-screen')), findsNothing);
          // The login is not even started: no account step can follow.
          expect(h.auth.mode, AuthMode.starting);
          await expectLater(
            h.container.read(apiClientProvider).get('/v1/tasks'),
            throwsA(
              isA<ApiException>().having((e) => e.code, 'code', 'network'),
            ),
          );
          expect(h.server.requests, isEmpty);
        },
      );
    }

    testWidgets(
      'c: an error on a release screen names no address, token or code and offers no server settings',
      (tester) async {
        final h = await pumpRelease(
          tester,
          realCalls: true,
          setup: (h) => h.server.answer = (r) => r.url.path == '/v1/tasks'
              ? http.Response(
                  jsonEncode({
                    'error': 'internal_error',
                    'message': 'Database is locked',
                  }),
                  500,
                  headers: {'content-type': 'application/json'},
                )
              : null,
        );
        await h.start();
        await h.ready('A');
        for (final page in ['/inbox', '/history']) {
          appRouter(tester).go(page);
          await settle(tester);
          expect(find.text('서버 설정'), findsNothing, reason: page);
          expect(find.text('다시 시도'), findsOneWidget, reason: page);
          final shown = [
            for (final w in tester.widgetList<Text>(find.byType(Text)))
              w.data ?? '',
          ];
          for (final text in shown) {
            expect(text, isNot(matches(forbidden)), reason: '$page: $text');
          }
        }
      },
    );

    testWidgets(
      'e: KOLBI_FAKE_LOGIN and KOLBI_DEV_SETTINGS on: no practice buttons, no request to the fake provider',
      (tester) async {
        final h = await pumpRelease(tester, devSettings: true);
        await h.start();
        expect(find.byKey(const Key('login-screen')), findsOneWidget);
        expect(find.byKey(const Key('kolbi-fake-login-A')), findsNothing);
        expect(find.byKey(const Key('kolbi-fake-login-B')), findsNothing);
        expect(find.textContaining('시험 사용자'), findsNothing);
        await h.controller.login(LoginMethod.fake, practiceUser: 'A');
        await settle(tester);
        expect(
          [for (final r in h.server.requests) r.url.path],
          isNot(
            anyOf(contains('/v1/auth/challenge'), contains('/v1/auth/login')),
          ),
        );
        expect(h.auth.account, isNull);
      },
    );

    test(
      'b: the login client of an app that must be updated sends nothing',
      () async {
        ProviderContainer with_(String url) {
          final c = ProviderContainer(
            overrides: [
              buildModeProvider.overrideWithValue(
                const BuildMode(release: true),
              ),
              buildServerUrlProvider.overrideWithValue(url),
            ],
          );
          addTearDown(c.dispose);
          return c;
        }

        final blocked = with_('http://api.kolbi.example')
            .read(authHttpClientProvider);
        expect(blocked, isA<NoServerClient>());
        await expectLater(
          blocked.get(Uri.parse('http://api.kolbi.example/v1/auth/config')),
          throwsA(isA<http.ClientException>()),
        );
        expect(
          with_(releaseUrl).read(authHttpClientProvider),
          isNot(isA<NoServerClient>()),
        );
      },
    );

    testWidgets(
      'KOLBI_DEV_SETTINGS in a release build: a request before the login starts carries no development token',
      (tester) async {
        final h = await pumpRelease(
          tester,
          devSettings: true,
          realCalls: true,
          prefs: {
            ...loggedIn,
            'serverUrl': 'http://127.0.0.1:9',
            'apiToken': 'dev-secret',
          },
        );
        expect(h.container.read(apiClientProvider).token, isEmpty);
        try {
          await h.container.read(apiClientProvider).get('/v1/tasks');
        } catch (_) {}
        final tasks = [
          for (final r in h.server.requests)
            if (r.url.path == '/v1/tasks') r,
        ];
        expect(tasks, isNotEmpty);
        for (final r in tasks) {
          expect(r.url.queryParameters, isNot(contains('token')));
          expect(r.headers['authorization'], isNot('Bearer dev-secret'));
        }
      },
    );

    testWidgets(
      'KOLBI_DEV_SETTINGS in a release build: the development settings show',
      (tester) async {
        final h = await pumpRelease(tester, devSettings: true);
        await h.start();
        await h.ready('A');
        appRouter(tester).go('/settings');
        await settle(tester);
        expect(find.text('서버 주소'), findsOneWidget);
        expect(find.text('API 토큰'), findsOneWidget);
      },
    );

    test('the login, account and withdrawal lines are the SPEC\'s (design.md §7.1, §9.2, §9.3)', () {
      expect(AuthNotice.expired.text, '다시 로그인해 주세요. 기록은 그대로 있어요.');
      expect(AuthNotice.failed.text, '로그인하지 못했어요. 다른 방법으로 해 주세요');
      expect(AuthNotice.withdrewHere.text, '탈퇴했어요. 서버의 기록은 곧 지워져요');
      expect(AuthNotice.withdrawing.text, '탈퇴를 마무리하고 있어요. 잠시 뒤 다시 로그인해 주세요');
      expect(callContinuesLine, startsWith('전화는 계속되고 있어요'));
      expect(appleUnlinkLine, startsWith('Apple 계정 설정에서 콜비 로그인을 직접 끊어 주세요'));
      for (final line in [
        for (final n in AuthNotice.values) n.text,
        appleUnlinkLine,
      ]) {
        expect(line, isNot(contains('CallMate')), reason: line);
      }
    });

    test('the settings and the practice buttons as functions of the build', () {
      expect(const BuildMode(release: false).showsDevSettings, isTrue);
      expect(const BuildMode(release: true).showsDevSettings, isFalse);
      expect(
        const BuildMode(release: true, devSettings: true).showsDevSettings,
        isTrue,
      );
      expect(
        releaseServerUrl('https://api.kolbi.example/'),
        'https://api.kolbi.example',
      );
      for (final bad in [
        '',
        'http://api.kolbi.example',
        'https://',
        'api.kolbi.example',
        'ftp://x',
      ]) {
        expect(releaseServerUrl(bad), isNull, reason: bad);
      }
    });
  });

  // SPEC-AUTH-001 plan §C 3, 4 and design.md §9.1: the platform files the login needs.
  test(
    'platform files: Kakao return address, Keychain group, Apple, backups',
    () {
      final plist = File('ios/Runner/Info.plist').readAsStringSync();
      expect(plist, contains(r'<string>kakao$(KAKAO_NATIVE_APP_KEY)</string>'));
      expect(
        plist,
        contains(r'<string>msauth.$(PRODUCT_BUNDLE_IDENTIFIER)</string>'),
      );
      expect(plist, contains('<string>kakaokompassauth</string>'));
      final entitlements = File('ios/Runner/Runner.entitlements')
          .readAsStringSync();
      final groups = RegExp(r'<string>([^<]+)</string>').allMatches(
        entitlements.substring(entitlements.indexOf('keychain-access-groups')),
      );
      expect(
        groups.first[1],
        r'$(AppIdentifierPrefix)$(PRODUCT_BUNDLE_IDENTIFIER)',
      );
      expect(entitlements, contains('com.apple.developer.applesignin'));
      for (final config in ['Debug', 'Release']) {
        final text = File('ios/Flutter/$config.xcconfig').readAsStringSync();
        expect(
          text,
          contains('KAKAO_NATIVE_APP_KEY =\n'),
          reason: 'no key in the repository',
        );
      }
      final manifest = File('android/app/src/main/AndroidManifest.xml')
          .readAsStringSync();
      expect(
        manifest,
        contains('android:fullBackupContent="@xml/backup_rules"'),
      );
      expect(
        manifest,
        contains('android:dataExtractionRules="@xml/data_extraction_rules"'),
      );
      expect(manifest, contains(r'android:scheme="kakao${kakaoNativeAppKey}"'));
      for (final rules in ['backup_rules', 'data_extraction_rules']) {
        final text = File('android/app/src/main/res/xml/$rules.xml')
            .readAsStringSync();
        // flutter_secure_storage 11 keeps its wrapped key and its settings in files of their own (review N1).
        for (final file in [
          'FlutterSecureStorage.xml',
          'FlutterSecureKeyStorage.xml',
          'FlutterSecureStorageConfiguration.xml',
          'FlutterSecureStorageConfiguration:FlutterSecureStorage.xml',
          'FlutterSharedPreferences.xml',
        ]) {
          expect(
            RegExp('path="${RegExp.escape(file)}"').allMatches(text).length,
            rules == 'backup_rules' ? 1 : 2,
            reason: '$rules: $file',
          );
        }
      }
    },
  );
}

/// A WebSocket that never touches the network: the server side is [serverClose].
class FakeSocket implements WebSocketChannel {
  FakeSocket(this.headers);

  final Map<String, String> headers;
  final _incoming = StreamController<dynamic>();

  @override
  int? closeCode;
  @override
  String? closeReason;
  @override
  String? get protocol => null;
  @override
  Future<void> get ready => Future.value();
  @override
  Stream<dynamic> get stream => _incoming.stream;
  @override
  late final WebSocketSink sink = _FakeSink(_incoming);

  void serverClose(int code) {
    closeCode = code;
    _incoming.close();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSink implements WebSocketSink {
  _FakeSink(this._incoming);

  final StreamController<dynamic> _incoming;

  @override
  Future<void> close([int? closeCode, String? closeReason]) async {
    if (!_incoming.isClosed) await _incoming.close();
  }

  @override
  void add(dynamic data) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const aRunRequest = 'A의 실행 요청';

AgentRun aRun() => AgentRun.fromJson({
  'id': 'run-a',
  'version': 1,
  'planVersion': 1,
  'status': 'awaiting_plan_approval',
  'request': aRunRequest,
  'steps': [
    {
      'id': 's',
      'index': 0,
      'tool': 'web.read',
      'purpose': 'A의 단계',
      'risk': 'R0',
      'status': 'pending',
    },
  ],
  'records': <Object>[],
  'createdAt': '2026-11-26T03:00:00Z',
  'updatedAt': '2026-11-26T03:00:00Z',
});

String? _accountOf(ApiClient api) => api.tokens is SessionTokens
    ? (api.tokens as SessionTokens).accountId
    : null;

class ListGate {
  Completer<void>? hold;
}

/// Each account's calls, chosen by the login the given client carries at the time of the request.
class AccountCallsRepository extends CountingCallsRepository {
  AccountCallsRepository(this.api, this.byAccount, this.gate) : super(const []);

  final ApiClient api;
  final Map<String, List<CallTask>> byAccount;
  final ListGate gate;

  @override
  Future<List<CallTask>> list() async {
    listCalls++;
    final account = _accountOf(api);
    await gate.hold?.future;
    return byAccount[account] ?? const [];
  }
}

class AccountRoutinesRepository extends FakeRoutinesRepository {
  AccountRoutinesRepository(this.api, this.byAccount, this.gate);

  final ApiClient api;
  final Map<String, List<Routine>> byAccount;
  final ListGate gate;

  @override
  Future<List<Routine>> list() async {
    final account = _accountOf(api);
    await gate.hold?.future;
    return byAccount[account] ?? const [];
  }
}
