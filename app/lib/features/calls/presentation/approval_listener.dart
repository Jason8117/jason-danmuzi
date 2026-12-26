import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/chat/device_conversation_store.dart'
    show accountDataOwnerProvider, accountsModeProvider, activeAccountProvider;
import '../../../core/router/app_router.dart';
import '../../../shell/chat_approvals.dart';
import '../../../shell/navigation.dart';
import '../application/calls_controller.dart';

final scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

/// Surfaces a mid-call approval request wherever the user is in the app,
/// because the other party is on hold until they answer.
class ApprovalListener extends ConsumerStatefulWidget {
  const ApprovalListener({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<ApprovalListener> createState() => _ApprovalListenerState();
}

class _ApprovalListenerState extends ConsumerState<ApprovalListener> {
  final _announced = <String>{};

  // SPEC-CHAT-002 REQ-011, design.md §6: each banner's controller by approval ID, and the one on screen now.
  final _banners = <String, ScaffoldFeatureController<SnackBar, SnackBarClosedReason>>{};
  String? _visibleBanner;
  late final GoRouter _router = ref.read(routerProvider);
  bool _recheckScheduled = false;

  @override
  void initState() {
    super.initState();
    _router.routerDelegate.addListener(_scheduleRecheck);
  }

  @override
  void dispose() {
    _router.routerDelegate.removeListener(_scheduleRecheck);
    super.dispose();
  }

  // SPEC-CHAT-003 REQ-002: the chat tab is what the user sees (one shell rule; sheets never count).
  bool get _assistantOnTop => isChatOnTop(_router);

  /// The location or the chat approval queue changed: after the frame, close the banner of the slot's head if
  /// the assistant is on top, and bring a banner skipped there once the assistant is gone.
  void _scheduleRecheck() {
    if (_recheckScheduled) return;
    _recheckScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _recheckScheduled = false;
      if (!mounted) return;
      _closeHeadBanner();
      _onPendingChanged(null, ref.read(pendingApprovalsProvider));
    });
  }

  /// Idempotent: closes the visible banner only when it is the head approval's and the assistant is on top
  /// (Flutter can close only the banner on screen; a queued one is checked when it becomes visible).
  void _closeHeadBanner() {
    final visible = _visibleBanner;
    if (visible == null || !_assistantOnTop) return;
    if (ref.read(chatApprovalQueueProvider).firstOrNull?.approval.id != visible) return;
    _banners[visible]?.close();
  }

  /// SPEC-AUTH-001 third review N1: the login ended (the login screen is up); no banner until it is back.
  bool get _loginGone => ref.read(accountsModeProvider) && ref.read(activeAccountProvider) == null;

  void _onPendingChanged(List<PendingApproval>? _, List<PendingApproval> next) {
    if (_loginGone) return;
    for (final (:task, :approval) in next) {
      if (_announced.contains(approval.id)) continue;
      final router = ref.read(routerProvider);
      // SPEC-CHAT-002 REQ-011: the open assistant shows a chat approval in its slot; skipped, it is not counted
      // as announced, so leaving the assistant unanswered still brings the banner.
      if (isChatOnTop(router) && isChatApproval(ref, task.id, approval.id)) {
        continue;
      }
      _announced.add(approval.id);

      // The task's own screens show the card already: the task screen and its live call screen (ASSIST REQ-011).
      final path = router.state.uri.path;
      if (path == taskLocation(router, task.id) || path == liveCallLocation(router, task.id)) continue;

      HapticFeedback.heavyImpact();
      final id = approval.id;
      final controller = scaffoldMessengerKey.currentState?.showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 12),
          behavior: SnackBarBehavior.floating,
          content: Text('${task.targetName} 통화: ${approval.question}'),
          // SPEC-CHAT-002 REQ-010 (OD-3): the conversation's approval card, not the task screen.
          action: SnackBarAction(
            label: '답하기',
            onPressed: () => openApprovalInChat(ref, router, task.id, approval.id),
          ),
          onVisible: () {
            _visibleBanner = id;
            _closeHeadBanner();
          },
        ),
      );
      if (controller == null) continue;
      _banners[id] = controller;
      controller.closed.then((_) {
        if (identical(_banners[id], controller)) _banners.remove(id);
        if (_visibleBanner == id) _visibleBanner = null;
      });
    }
  }

  void _closeAll() {
    for (final banner in [..._banners.values]) {
      banner.close();
    }
    _announced.clear();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(pendingApprovalsProvider, _onPendingChanged);
    ref.listen(chatApprovalQueueProvider, (_, _) => _scheduleRecheck());
    // SPEC-AUTH-001 AC-022 c: another account (or none): the last one's banners go.
    ref.listen(accountDataOwnerProvider, (_, _) => _closeAll());
    // Third review N1: an expired login keeps the owner (the same login returns to its call) but its banners
    // go with the login; they come back once it is logged in again.
    ref.listen(activeAccountProvider, (_, _) {
      _closeAll();
      _scheduleRecheck();
    });
    return widget.child;
  }
}
