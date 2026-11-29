import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/app_settings.dart';
import '../../../core/widgets/trust_notice.dart';
import '../../../shell/navigation.dart';
import '../application/calls_controller.dart';

/// SCR-A02 states (plan.md §A.4). [notice] waits for the first-call trust notice (REQ-013).
enum _Phase { notice, counting, ready, paused, starting }

/// SCR-A02 "곧 전화할게요", `/assistant/dial` (SPEC-AUTOPILOT-001 REQ-008 .. REQ-014). Counts down five
/// seconds and then sends what an untouched plan card's [이대로 시작] sends; nothing is sent before that.
class AutoDialScreen extends ConsumerStatefulWidget {
  const AutoDialScreen({super.key, required this.start});

  final AutoDialStart start;

  @override
  ConsumerState<AutoDialScreen> createState() => _AutoDialScreenState();
}

class _AutoDialScreenState extends ConsumerState<AutoDialScreen>
    with WidgetsBindingObserver {
  _Phase _phase = _Phase.notice;
  int _left = autoDialCountdown.inSeconds;
  Timer? _timer;

  /// Set when the request goes out, and on dispose: after it nothing is ever created (REQ-009).
  bool _done = false;

  /// The app left `resumed` before the countdown could start (the trust notice was still up).
  bool _leftApp = false;

  PlanDraft get _draft => widget.start.draft;
  String get _target => _draft.targetName?.trim() ?? '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _begin());
  }

  @override
  void dispose() {
    _done = true;
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _begin() async {
    if (!mounted) return;
    // REQ-013: the first call on this device shows the trust notice before anything counts.
    final acknowledged = await ensureTrustAcknowledged(context, ref);
    if (!mounted || _done) return;
    if (!acknowledged || _leftApp) {
      _enter(_Phase.paused);
    } else if (MediaQuery.accessibleNavigationOf(context)) {
      _enter(_Phase.ready);
    } else {
      _enter(_Phase.counting);
      _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    }
  }

  // @MX:WARN: [AUTO] A periodic timer that ends in a phone call; it must stop on every way off this screen.
  // @MX:REASON: REQ-009 — dispose, pause, edit and cancel all cancel it, and _done blocks a late tick (AC-009 (5)).
  void _tick() {
    if (_done || _phase != _Phase.counting) return;
    setState(() => _left--);
    if (_left <= 0) _startCall();
  }

  void _enter(_Phase phase) {
    if (phase != _Phase.counting) _timer?.cancel();
    setState(() => _phase = phase);
    _announce();
  }

  /// REQ-011: the status is announced once when the screen opens and once per change of state, never per
  /// second.
  void _announce() => SemanticsService.sendAnnouncement(
    View.of(context),
    _status,
    TextDirection.ltr,
    assertiveness: Assertiveness.polite,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A screen reader turned on while counting: wait for a tap instead; the time left is dropped (REQ-011).
    if (_phase == _Phase.counting &&
        MediaQuery.accessibleNavigationOf(context)) {
      _timer?.cancel();
      _phase = _Phase.ready;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _announce();
      });
    }
  }

  /// REQ-012 (OD-7): anything but `resumed` stops the countdown, and coming back does not restart it.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) return;
    if (_phase == _Phase.counting) {
      _enter(_Phase.paused);
    } else if (_phase == _Phase.notice) {
      _leftApp = true;
    }
  }

  // @MX:ANCHOR: [AUTO] The one place SCR-A02 creates a task: the 0 s tick or [지금 걸기], at most once.
  // @MX:REASON: REQ-009 — _done is set before the request, so a second tap, a late tick or a rebuild sends nothing more.
  // @MX:SPEC: SPEC-AUTOPILOT-001 REQ-008
  Future<void> _startCall() async {
    if (_done || !mounted) return;
    // Sync audit 1 (M1): [지금 걸기] from the pause after a dismissed notice must not skip it
    // (SPEC-FOLLOWUP-001 REQ-014); the 0 s tick only runs after confirmation, so it never waits here.
    if (!ref.read(settingsProvider).trustNoticeAcknowledged) {
      if (!await ensureTrustAcknowledged(context, ref) || !mounted || _done) {
        return;
      }
    }
    _done = true;
    _timer?.cancel();
    setState(() => _phase = _Phase.starting);
    final settings = ref.read(settingsProvider);
    final router = GoRouter.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final created = await ref
          .read(callsControllerProvider.notifier)
          .create(
            newCallRequestFor(
              _draft,
              requesterName: settings.requesterName,
              callbackNumber: settings.callbackNumber,
            ),
          );
      HapticFeedback.lightImpact();
      // Gone meanwhile (back, another screen): the request stands, but nothing moves (plan.md §A.4).
      if (mounted) openTask(router, created.id);
    } catch (error) {
      if (!mounted) return;
      // REQ-014: never sent again automatically; the plan card takes over with the same draft.
      messenger.showSnackBar(SnackBar(content: Text(describeError(error))));
      replaceAutoDialWithPlan(router, _draft);
    }
  }

  /// [수정]/[취소]: nothing is created afterwards, and the counting text goes even if the navigation that
  /// follows does not take effect (sync audit 1, S4).
  void _leave() {
    _done = true;
    _timer?.cancel();
    setState(() => _phase = _Phase.paused);
  }

  String get _status => switch (_phase) {
    _Phase.notice => '$_target에 전화할 준비를 하고 있어요',
    _Phase.counting => '$_target에 $_left초 뒤 전화할게요',
    _Phase.ready => '$_target에 전화할 준비가 됐어요',
    _Phase.paused => '잠시 멈췄어요. 걸려면 [지금 걸기]를 눌러 주세요.',
    _Phase.starting => '$_target에 전화를 걸고 있어요',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final busy = _phase == _Phase.starting;
    final phone = _draft.phoneNumber;
    final router = GoRouter.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('곧 전화할게요')),
      body: ResponsiveBody(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.xl,
            AppSpace.sm,
            AppSpace.xl,
            AppSpace.xxl,
          ),
          children: [
            Row(
              key: const Key('auto-dial-countdown'),
              children: [
                if (_phase == _Phase.counting || busy)
                  ExcludeSemantics(child: _countdown(theme, reduceMotion)),
                if (_phase == _Phase.counting || busy)
                  const SizedBox(width: AppSpace.md),
                Expanded(
                  child: Text(
                    _status,
                    key: const Key('auto-dial-status'),
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.lg),
            SectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Row(label: '전화할 곳', child: Text(_target)),
                  if (phone != null)
                    _Row(
                      label: '전화번호',
                      child: Wrap(
                        spacing: AppSpace.sm,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(formatPhone(phone)),
                          if (_draft.phoneSource case final source?)
                            Text(
                              source.label,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: theme.colorScheme.primary,
                              ),
                            ),
                        ],
                      ),
                    ),
                  // §A.4: the auto-picked place's address, the last chance to spot another city.
                  if (widget.start.placeAddress case final address?)
                    _Row(label: '주소', child: Text(address)),
                  _Row(
                    label: '부탁할 일',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_draft.goal.trim()),
                        if (_draft.conditions.isNotEmpty)
                          Text(
                            '조건: ${_draft.conditions.join(' / ')}',
                            style: muted,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpace.md),
            Text('통화 첫마디에 AI 비서라고 밝혀요 · 돈이 드는 일은 먼저 물어요', style: muted),
          ],
        ),
      ),
      // Always on screen, even with large text: [취소] must never need a scroll during the countdown.
      bottomNavigationBar: SafeArea(
        child: ResponsiveBody(
          shrinkHeight: true,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.xl,
              AppSpace.sm,
              AppSpace.xl,
              AppSpace.md,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FilledButton(
                  key: const Key('auto-dial-now'),
                  onPressed: busy ? null : _startCall,
                  child: const Text('지금 걸기'),
                ),
                const SizedBox(height: AppSpace.sm),
                OutlinedButton(
                  key: const Key('auto-dial-edit'),
                  onPressed: busy
                      ? null
                      : () {
                          _leave();
                          editAutoDial(router, widget.start);
                        },
                  child: const Text('수정'),
                ),
                const SizedBox(height: AppSpace.xs),
                TextButton(
                  key: const Key('auto-dial-cancel'),
                  onPressed: busy
                      ? null
                      : () {
                          _leave();
                          cancelAutoDial(router);
                        },
                  child: const Text('취소'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The seconds left in a ring; numbers only with reduced motion, a spinner only while starting.
  Widget _countdown(ThemeData theme, bool reduceMotion) {
    const size = 48.0;
    final number = Text(
      busy ? '' : '$_left',
      style: theme.textTheme.titleLarge,
    );
    if (reduceMotion) {
      return SizedBox(
        width: size,
        height: size,
        child: Center(child: number),
      );
    }
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: size,
            height: size,
            child: CircularProgressIndicator(
              value: busy ? null : _left / autoDialCountdown.inSeconds,
              strokeWidth: 3,
            ),
          ),
          number,
        ],
      ),
    );
  }

  bool get busy => _phase == _Phase.starting;
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: kMinTapTarget),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
        child: Row(
          children: [
            SizedBox(
              width: 112,
              child: Text(
                label,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}
