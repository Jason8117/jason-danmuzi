import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'navigation.dart';
import 'route_cover.dart';
import 'routes.dart';
import '../features/assistant/conversation.dart';
import '../features/calls/application/calls_controller.dart';
import 'chat_tab.dart';
import 'task_feed.dart';

/// Gives each tab's first screen the scroll controller the tab bar scrolls to the top (REQ-002).
class TabScrollScope extends InheritedWidget {
  const TabScrollScope({
    super.key,
    required this.controllers,
    required super.child,
  });

  final List<ScrollController> controllers;

  /// The controller for [tab], only when [context] is that tab's first screen (not a screen pushed on top).
  static ScrollController? rootControllerOf(BuildContext context, AppTab tab) {
    if (!(ModalRoute.of(context)?.isFirst ?? false)) return null;
    return context
        .dependOnInheritedWidgetOfExactType<TabScrollScope>()
        ?.controllers[tab.index];
  }

  @override
  bool updateShouldNotify(TabScrollScope oldWidget) =>
      controllers != oldWidget.controllers;
}

/// The four branch navigators, like `StatefulShellRoute.indexedStack`, plus [HeroMode] off in hidden
/// branches: each tab screen is a root Scaffold, so a snack bar's hero would otherwise exist once per branch.
class BranchStack extends StatelessWidget {
  const BranchStack({
    super.key,
    required this.currentIndex,
    required this.children,
  });

  final int currentIndex;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => IndexedStack(
    index: currentIndex,
    children: [
      for (final (index, child) in children.indexed)
        Offstage(
          offstage: index != currentIndex,
          child: TickerMode(
            enabled: index == currentIndex,
            child: HeroMode(enabled: index == currentIndex, child: child),
          ),
        ),
    ],
  );
}

/// SPEC-CHAT-003 REQ-001: the floating pill's own height (labels are clamped, so it never grows).
const double tabPillHeight = 60;

/// The gap under the pill, above the bottom safe area.
const double tabPillGap = 8;

/// REQ-001 (f): the pill's widest form, centred on wide screens.
const double tabPillMaxWidth = 480;

/// SPEC-CHAT-003 REQ-001: the shell around the four tabs with the floating pill tab bar (OD-1 (A)).
class TabScaffold extends ConsumerStatefulWidget {
  const TabScaffold({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<TabScaffold> createState() => _TabScaffoldState();
}

class _TabScaffoldState extends ConsumerState<TabScaffold> {
  final _controllers = [for (final _ in AppTab.values) ScrollController()];

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  /// design.md D1.2: another tab keeps its screens; the current tab goes to its first screen, and on the
  /// first screen scrolls to the top — the conversation to its newest line at the bottom (REQ-001 (e)).
  void _onTab(AppTab tab) {
    final shell = widget.navigationShell;
    if (tab.index != shell.currentIndex) {
      shell.goBranch(tab.index);
      return;
    }
    if (GoRouter.of(context).state.uri.path != tab.path) {
      shell.goBranch(tab.index, initialLocation: true);
      return;
    }
    if (tab == AppTab.chat) {
      ref.read(chatTabReselectProvider.notifier).bump();
      return;
    }
    scrollToOffset(
      _controllers[tab.index],
      0,
      motionDuration(context, AppMotion.medium),
    );
  }

  @override
  Widget build(BuildContext context) {
    final router = GoRouter.of(context);
    registerTabShell(router, widget.navigationShell);
    // SPEC-CHAT-003 REQ-010: chat tasks that end while the conversation is not on top mark the chat tab.
    ref.listen(
      callsControllerProvider,
      (before, after) =>
          trackChatResults(ref, before?.value, after.value ?? const {}, router),
    );
    ref.listen(conversationProvider, (_, _) {
      trackChatResults(
        ref,
        null,
        ref.read(callsControllerProvider).value ?? const {},
        router,
      );
    });
    if (isChatOnTop(router) && ref.read(chatResultDotProvider)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.read(chatResultDotProvider.notifier).clear();
      });
    }
    final badge = ref.watch(taskGroupsProvider.select((g) => g.badgeCount));
    final dot = ref.watch(chatResultDotProvider);
    final media = MediaQuery.of(context);
    // REQ-001 (d): while a keyboard is up, the pill steps aside on every tab.
    final pillShown = media.viewInsets.bottom <= 0;
    final current = AppTab.values[widget.navigationShell.currentIndex];
    // Not a Scaffold: each tab screen's own Scaffold stays the root one, so snack bars (the approval alert)
    // float above that screen's bottom padding, which holds the pill (REQ-001 (c)).
    return Material(
      child: Stack(
        children: [
          Positioned.fill(
            child: MediaQuery(
              data: pillShown
                  ? media.copyWith(
                      padding: media.padding.copyWith(
                        bottom:
                            media.padding.bottom + tabPillHeight + tabPillGap,
                      ),
                      viewPadding: media.viewPadding.copyWith(
                        bottom:
                            media.viewPadding.bottom +
                            tabPillHeight +
                            tabPillGap,
                      ),
                    )
                  : media,
              child: RootCoverScope(
                observer: rootCoverOf(GoRouter.of(context)),
                child: TabScrollScope(
                  controllers: _controllers,
                  child: widget.navigationShell,
                ),
              ),
            ),
          ),
          // Last child: screen readers reach the tab bar after the content (design.md §3).
          if (pillShown)
            Positioned(
              left: 0,
              right: 0,
              bottom: media.padding.bottom + tabPillGap,
              child: _TabPill(
                current: current,
                badge: badge,
                chatDot: dot,
                onTab: _onTab,
              ),
            ),
        ],
      ),
    );
  }
}

/// Ceiling for the tab labels' text scale (04 DOD-9 allows at most 1.5).
const _maxLabelScale = 1.3;

/// Every cell's icon area.
const double _iconBox = 28;

class _TabPill extends StatelessWidget {
  const _TabPill({
    required this.current,
    required this.badge,
    required this.chatDot,
    required this.onTab,
  });

  final AppTab current;
  final int badge;
  final bool chatDot;
  final ValueChanged<AppTab> onTab;

  @override
  Widget build(BuildContext context) {
    // The chat tab is always dark (KolbiTheme.immersive, OD-K10); the pill follows it there (design.md §3).
    final theme = current == AppTab.chat
        ? KolbiTheme.immersive()
        : Theme.of(context);
    return Theme(
      data: theme,
      child: Builder(builder: _pill),
    );
  }

  Widget _pill(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    _TabItem item(
      AppTab tab,
      String label,
      IconData icon,
      IconData selectedIcon, {
      int badge = 0,
      bool dot = false,
      String? semantics,
    }) => _TabItem(
      key: Key('tab-${tab.name}'),
      label: label,
      semanticsLabel: semantics ?? label,
      icon: icon,
      selectedIcon: selectedIcon,
      selected: tab == current,
      badge: badge,
      dot: dot,
      onTap: () => onTab(tab),
    );
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: tabPillMaxWidth),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
          child: Material(
            key: const Key('tab-pill'),
            color: scheme.surfaceContainerLowest,
            elevation: 3,
            shadowColor: Colors.black38,
            shape: StadiumBorder(
              side: BorderSide(color: scheme.outlineVariant),
            ),
            clipBehavior: Clip.antiAlias,
            child: SizedBox(
              height: tabPillHeight,
              // DOD-9: tab labels stop growing well inside the 1.5x ceiling, so they never wrap.
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: _maxLabelScale,
                child: Row(
                  children: [
                    Expanded(
                      child: item(
                        AppTab.chat,
                        '대화',
                        Icons.chat_bubble_outline_rounded,
                        Icons.chat_bubble_rounded,
                        dot: chatDot,
                        semantics: chatDot ? '대화, 새 결과 있음' : '대화',
                      ),
                    ),
                    Expanded(
                      child: item(
                        AppTab.tasks,
                        '업무',
                        Icons.assignment_outlined,
                        Icons.assignment_rounded,
                        badge: badge,
                        semantics: badge > 0 ? '업무, 승인 대기 $badge개' : '업무',
                      ),
                    ),
                    Expanded(
                      child: item(
                        AppTab.history,
                        '기록',
                        Icons.history_rounded,
                        Icons.manage_history_rounded,
                      ),
                    ),
                    Expanded(
                      child: item(
                        AppTab.me,
                        '내 정보',
                        Icons.person_outline_rounded,
                        Icons.person_rounded,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TabItem extends StatelessWidget {
  const _TabItem({
    super.key,
    required this.label,
    required this.semanticsLabel,
    required this.icon,
    required this.selectedIcon,
    required this.selected,
    required this.badge,
    required this.dot,
    required this.onTap,
  });

  final String label;
  final String semanticsLabel;
  final IconData icon;
  final IconData selectedIcon;
  final bool selected;
  final int badge;
  final bool dot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = selected ? scheme.primary : scheme.onSurfaceVariant;
    Widget glyph = Icon(selected ? selectedIcon : icon, color: color);
    if (dot) {
      glyph = Stack(
        clipBehavior: Clip.none,
        children: [
          glyph,
          Positioned(
            right: -2,
            top: -1,
            child: Container(
              key: const Key('tab-chat-dot'),
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: scheme.error,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ],
      );
    }
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      label: semanticsLabel,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox.square(
              dimension: _iconBox,
              child: Center(
                child: KolbiTabBadge(count: badge, child: glyph),
              ),
            ),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(
                color: color,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
