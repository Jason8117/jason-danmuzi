import 'package:material_ui/material_ui.dart';

// SPEC-CHAT-003 REQ-001 (g): the conversation lives in a tab branch now, while sheets and dialogs open on the root
// navigator (over the floating tab pill). A root sheet therefore no longer makes the conversation's own route
// "not current", so the screens that must stop under a cover (the countdown, the spoken-approval timer, the place
// auto pick) ask [isRouteShown] instead of `ModalRoute.isCurrent` alone.

/// Watches the root navigator: anything above its first route (the tab shell) — a sheet, a dialog, the live call
/// screen — covers every tab.
class RootCoverObserver extends NavigatorObserver with ChangeNotifier {
  final _routes = <Route<dynamic>>[];

  /// The root navigator's key: go_router hands its observers to the branch navigators too, and only the root
  /// navigator's routes cover the shell.
  GlobalKey<NavigatorState>? rootKey;

  bool _onRoot(Route<dynamic>? route) {
    final root = rootKey?.currentState;
    return route != null && (root == null || route.navigator == root);
  }

  /// Something is drawn over the tab shell.
  bool get covered => _routes.length > 1;

  void _set(void Function() change) {
    final before = covered;
    change();
    if (covered != before) notifyListeners();
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_onRoot(route)) _set(() => _routes.add(route));
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _set(() => _routes.remove(route));

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _set(() => _routes.remove(route));

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      _set(() {
        final at = oldRoute == null ? -1 : _routes.indexOf(oldRoute);
        if (at >= 0 && newRoute != null && _onRoot(newRoute)) {
          _routes[at] = newRoute;
        } else {
          if (oldRoute != null) _routes.remove(oldRoute);
          if (_onRoot(newRoute)) _routes.add(newRoute!);
        }
      });
}

/// Hands the root navigator's cover state to the tab screens (placed by the tab shell).
class RootCoverScope extends InheritedNotifier<RootCoverObserver> {
  const RootCoverScope({
    super.key,
    required RootCoverObserver observer,
    required super.child,
  }) : super(notifier: observer);

  static bool coveredOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<RootCoverScope>()
          ?.notifier
          ?.covered ??
      false;
}

// @MX:ANCHOR: [AUTO] "This screen is what the user sees": the countdown tick, the spoken-approval settle timer and
// the place auto pick all stop when it is false.
// @MX:REASON: A countdown that keeps ticking under a root sheet would place a call nobody saw (CHAT-001 REQ-010);
// ModalRoute.isCurrent alone misses root sheets and other tabs since the conversation became a tab.
// @MX:SPEC: SPEC-CHAT-003 REQ-001 (g)
/// The route of [context] is current in its navigator, its tab is the selected one, and nothing covers the shell.
bool isRouteShown(BuildContext context) =>
    (ModalRoute.of(context)?.isCurrent ?? true) &&
    TickerMode.valuesOf(context).enabled &&
    !RootCoverScope.coveredOf(context);
