import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kolbi_core/kolbi_core.dart';

import '../core/config/app_settings.dart';
import '../features/account/presentation/account_screen.dart';
import '../features/account/presentation/login_screens.dart';
import '../features/account/presentation/phone_screen.dart';
import '../features/connections/connections_screen.dart';
import '../features/assistant/assistant_screen.dart';
import '../features/calls/presentation/call_templates.dart';
import '../features/calls/presentation/live_call_screen.dart';
import '../features/calls/presentation/new_call_screen.dart';
import '../features/calls/presentation/plan_card_screen.dart';
import '../features/history/history_screen.dart';
import '../features/inbox/inbox_screen.dart';
import '../features/me/me_screen.dart';
import '../features/memory/memory_screen.dart';
import '../features/places/place_search_screen.dart';
import '../features/routines/routine_detail_screen.dart';
import '../features/settings/settings_screen.dart';
import 'account_session.dart';
import 'kind_registration.dart';
import 'navigation.dart';
import 'route_cover.dart';
import 'routes.dart';
import 'tab_scaffold.dart';

// @MX:ANCHOR: [AUTO] The app's only GoRouter: four tab branches (the conversation first), the live call outside
// the shell, and the old /assistant addresses as redirects (SPEC-CHAT-003 design.md §2).
// @MX:REASON: The tab-switching rules in navigation.dart rely on this layout (research R1); AC-018 pins it to the shell.
// @MX:SPEC: SPEC-SHELL-001 REQ-004, SPEC-CHAT-003 REQ-002
final routerProvider = Provider<GoRouter>((ref) {
  late final GoRouter router;
  // SPEC-AUTH-001 AC-021 a: one gate; inert on the development server.
  final gate = AuthGate();
  final refresh = AuthRefresh();
  ref.listen(authControllerProvider, (_, _) => refresh.changed());
  // SPEC-CHAT-003 REQ-001 (g): sheets and dialogs on the root navigator cover the tabs (route_cover.dart).
  final cover = RootCoverObserver();
  GoRouter? built;
  // A refresh (the login ended) sees the stack's base address; the screen pushed on top of it is the one to
  // come back to after login (SPEC-AUTH-001 AC-020 b, c).
  Uri shown(GoRouterState state) {
    final config = built?.routerDelegate.currentConfiguration;
    if (config == null || config.isEmpty || config.uri != state.uri) {
      return state.uri;
    }
    final top = config.last;
    return top is ImperativeRouteMatch ? top.matches.uri : state.uri;
  }

  router = GoRouter(
    observers: [cover],
    refreshListenable: refresh,
    redirect: (context, state) => gate.redirect(
      ref.read(authControllerProvider),
      shown(state),
      introSeen:
          ref.read(sharedPreferencesProvider).getBool(AuthKeys.introSeen) ??
          false,
    ),
    routes: [
      GoRoute(
        path: AuthPaths.start,
        builder: (context, state) => const AuthStartScreen(),
      ),
      GoRoute(
        path: AuthPaths.welcome,
        builder: (context, state) => const WelcomeScreen(),
      ),
      GoRoute(
        path: AuthPaths.login,
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: AuthPaths.consent,
        builder: (context, state) => const ConsentScreen(),
      ),
      GoRoute(
        path: AuthPaths.phone,
        builder: (context, state) => const PhoneScreen(onboarding: true),
      ),
      GoRoute(
        path: AuthPaths.name,
        builder: (context, state) => const NameScreen(),
      ),
      // SPEC-AUTH-001 REQ-015: over every tab, like the live call screen, so [번호 확인하기] opens it anywhere.
      GoRoute(
        path: '/verify-phone',
        name: RouteNames.phone,
        builder: (context, state) => const PhoneScreen(),
      ),
      StatefulShellRoute(
        builder: (context, state, navigationShell) =>
            TabScaffold(navigationShell: navigationShell),
        navigatorContainerBuilder: (context, navigationShell, children) =>
            BranchStack(
              currentIndex: navigationShell.currentIndex,
              children: children,
            ),
        branches: [
          StatefulShellBranch(
            routes: [
              // SPEC-CHAT-003 REQ-001: the conversation is the first tab (OD-1 (A)); no close button.
              GoRoute(
                path: '/',
                name: RouteNames.chat,
                builder: (context, state) => const AssistantScreen(),
              ),
              GoRoute(
                path: '/calls/new',
                name: RouteNames.newCall,
                builder: (context, state) => NewCallScreen(
                  template: state.extra is CallTemplate
                      ? state.extra! as CallTemplate
                      : null,
                  redial: state.extra is CallTask
                      ? state.extra! as CallTask
                      : null,
                ),
              ),
              // SPEC-INTAKE-001: the plan card needs a draft; without one there is nothing to show, so go home.
              GoRoute(
                path: '/plan',
                name: RouteNames.plan,
                redirect: (context, state) =>
                    state.extra is PlanDraft ? null : '/',
                builder: (context, state) =>
                    PlanCardScreen(draft: state.extra! as PlanDraft),
              ),
              // SPEC-PLACE-001 REQ-009: place selection; the plan card it opens is pushed over it.
              GoRoute(
                path: '/places',
                name: RouteNames.places,
                redirect: (context, state) =>
                    state.extra is PlaceSearchStart ? null : '/',
                builder: (context, state) =>
                    PlaceSearchScreen(start: state.extra! as PlaceSearchStart),
              ),
              GoRoute(
                path: '/chat/settings',
                name: RouteNames.chatSettings,
                builder: (context, state) => const SettingsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/inbox',
                name: RouteNames.inbox,
                builder: (context, state) => const InboxScreen(),
              ),
              GoRoute(
                path: '/calls/:id',
                name: RouteNames.task,
                builder: (context, state) =>
                    TaskDetailRoute(taskId: state.pathParameters['id']!),
              ),
              GoRoute(
                path: '/routines/:id',
                name: RouteNames.routine,
                builder: (context, state) =>
                    RoutineDetailScreen(routineId: state.pathParameters['id']!),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/history',
                name: RouteNames.history,
                builder: (context, state) => const HistoryScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/me',
                name: RouteNames.me,
                builder: (context, state) => const MeScreen(),
              ),
              GoRoute(
                path: '/settings',
                name: RouteNames.settings,
                builder: (context, state) => const SettingsScreen(),
              ),
              GoRoute(
                path: '/connections',
                name: RouteNames.connections,
                builder: (context, state) => const ConnectionsScreen(),
              ),
              // SPEC-MEM-001 REQ-014: "내 정보 > 기억".
              GoRoute(
                path: '/memory',
                name: RouteNames.memory,
                builder: (context, state) => const MemoryScreen(),
              ),
              // SPEC-AUTH-001 REQ-022: the account and the withdrawal, under "내 정보".
              GoRoute(
                path: '/account',
                name: RouteNames.account,
                builder: (context, state) => const AccountScreen(),
                routes: [
                  GoRoute(
                    path: 'withdraw',
                    name: RouteNames.withdraw,
                    builder: (context, state) => const WithdrawScreen(),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
      // SPEC-ASSIST-001 REQ-011: the live call screen covers the tab bar; it is pushed over the task screen.
      GoRoute(
        path: '/calls/:id/live',
        name: RouteNames.liveCall,
        builder: (context, state) =>
            LiveCallScreen(taskId: state.pathParameters['id']!),
      ),
      // SPEC-CHAT-003 design.md §2: the old assistant addresses land on the chat tab. A redirect loses `extra`
      // (go_router 18), so a typed request start travels through the chat request notifier instead.
      // Sync audit 1 N4: the request is posted here, not in the router's top-level `onEnter`. Moving it there
      // (go_router 18.1.4) sends every navigation, the first one included, through the onEnter handler, and the
      // shell suite then saw listeners fire before any Scaffold existed (11 failures). Posting a request twice is
      // harmless: the chat screen reads it once and clears it.
      GoRoute(
        path: '/assistant',
        name: RouteNames.assistant,
        redirect: (context, state) {
          if (state.uri.path == '/assistant' ||
              state.uri.path == '/assistant/dial') {
            final fill = state.extra is String ? state.extra! as String : null;
            final text = state.uri.queryParameters['mode'] == 'text';
            if (text || fill != null) {
              chatRequestsOf(router).value = ChatRequest(
                text: true,
                fill: fill,
              );
            }
          }
          return switch (state.uri.path) {
            '/assistant/new' => '/calls/new',
            '/assistant/settings' => '/chat/settings',
            _ => '/',
          };
        },
        routes: [
          for (final path in const [
            'plan',
            'places',
            'dial',
            'settings',
            'new',
          ])
            GoRoute(path: path, redirect: (context, state) => null),
        ],
      ),
    ],
  );
  built = router;
  cover.rootKey = router.routerDelegate.navigatorKey;
  attachRootCover(router, cover);
  ref.onDispose(() {
    router.dispose();
    refresh.dispose();
    cover.dispose();
  });
  return router;
});
