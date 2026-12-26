import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/config/app_settings.dart';
import '../../../../core/widgets/trust_notice.dart';
import '../../../../shell/chat_cards.dart';
import '../../../../shell/phone_check.dart' show callbackNumberToSend;
import '../../../../shell/route_cover.dart';
import 'chat_call_start.dart';

/// Countdown states (design.md §5); sending is the controller's, shown through [ChatCountdownCard.sending].
enum _Phase { notice, counting, ready, paused }

const pausedLine = '잠시 멈췄어요. 걸려면 [지금 걸기]를 눌러 주세요.';

/// SPEC-CHAT-001 REQ-009 .. REQ-012: SCR-A02's countdown as a chat card. Counts five seconds and then sends
/// what an untouched plan card's [이대로 시작] sends, through the one gate; nothing is sent before that.
const _maskedNotice = '카드 번호처럼 보이는 숫자는 화면에서만 가렸어요. 전화로는 그대로 전해질 수 있어요';

class ChatCountdownCard extends ConsumerStatefulWidget {
  const ChatCountdownCard({
    super.key,
    required this.prompt,
    required this.sending,
    required this.callbacks,
  });

  final CountdownPrompt prompt;
  final bool sending;
  final ChatCardCallbacks callbacks;

  @override
  ConsumerState<ChatCountdownCard> createState() => _ChatCountdownCardState();
}

class _ChatCountdownCardState extends ConsumerState<ChatCountdownCard>
    with WidgetsBindingObserver
    implements ChatCardHandle {
  _Phase _phase = _Phase.notice;
  int _left = autoDialCountdown.inSeconds;
  Timer? _timer;

  /// [취소]/[수정] or gone: never counts again.
  bool _closed = false;

  /// The trust notice opened by [_tryCount] is up (the notice phase or a "걸어" command).
  bool _noticeUp = false;

  /// The app left `resumed` while the trust notice was up.
  bool _leftApp = false;

  /// The screen-reader value last seen; only an off → on change stops a countdown (REQ-012).
  bool? _lastReader;

  PlanDraft get _draft => widget.prompt.start.draft;
  String get _target => _draft.targetName?.trim() ?? '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.callbacks.attach(this);
    // REQ-010: a card drawn again (the assistant reopened) starts paused.
    final first = widget.callbacks.claimFirstPresentation();
    if (!first) _phase = _Phase.paused;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.sending) return;
      if (first) {
        _tryCount(fromCommand: false);
      } else {
        _announce();
      }
    });
  }

  @override
  void didUpdateWidget(ChatCountdownCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.sending) _timer?.cancel();
  }

  @override
  void dispose() {
    _closed = true;
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    widget.callbacks.detach(this);
    super.dispose();
  }

  // SPEC-CHAT-003: a root sheet, a dialog or another tab covers the conversation too.
  bool get _covered => !isRouteShown(context);

  /// The notice first (REQ-013), then counting — unless the input is busy (REQ-011) or, when the user did not
  /// ask, a screen reader is on (REQ-012).
  Future<void> _tryCount({required bool fromCommand}) async {
    if (!ref.read(settingsProvider).trustNoticeAcknowledged) {
      if (!fromCommand) _enter(_Phase.notice);
      _leftApp = false;
      _noticeUp = true;
      final acknowledged = await ensureTrustAcknowledged(context, ref);
      _noticeUp = false;
      if (!mounted || _closed || widget.sending) return;
      if (!acknowledged || _leftApp) return _enter(_Phase.paused);
    }
    if (!fromCommand && MediaQuery.accessibleNavigationOf(context)) {
      return _enter(_Phase.ready);
    }
    if (widget.callbacks.inputBusy()) return _enter(_Phase.paused);
    _left = autoDialCountdown.inSeconds;
    _enter(_Phase.counting);
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  // @MX:WARN: [AUTO] A periodic timer that ends in a phone call.
  // @MX:REASON: REQ-010 — a covered route pauses before a second is taken, so a sheet or dialog never sees
  // 0 s; dispose, pause, edit and cancel all stop it.
  void _tick() {
    if (_closed || widget.sending || _phase != _Phase.counting) return;
    if (_covered) return _enter(_Phase.paused);
    setState(() => _left--);
    if (_left <= 0) _startCall();
  }

  void _enter(_Phase phase) {
    if (phase != _Phase.counting) _timer?.cancel();
    if (!mounted) return;
    setState(() => _phase = phase);
    _announce();
  }

  /// REQ-012: once when the card opens and once per change of state, never per second.
  void _announce() => SemanticsService.sendAnnouncement(
    View.of(context),
    _status,
    TextDirection.ltr,
    assertiveness: Assertiveness.polite,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // SPEC-CHAT-003: a cover (root sheet, dialog, another tab) pauses at once, not only at the next tick.
    if (_phase == _Phase.counting && !widget.sending && _covered) {
      _timer?.cancel();
      _phase = _Phase.paused;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _announce();
      });
    }
    final reader = MediaQuery.accessibleNavigationOf(context);
    if (_lastReader == false && reader && _phase == _Phase.counting) {
      _timer?.cancel();
      _phase = _Phase.ready;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _announce();
      });
    }
    _lastReader = reader;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) return;
    if (_phase == _Phase.counting) {
      _enter(_Phase.paused);
    } else if (_noticeUp) {
      _leftApp = true;
    }
  }

  /// 0 s or [지금 걸기]: the gate checks the notice and the sending mark.
  void _startCall() {
    if (_closed || widget.sending) return;
    _timer?.cancel();
    if (_phase == _Phase.counting) setState(() => _phase = _Phase.paused);
    startCallFromChat(
      context,
      ref,
      request: (settings) => newCallRequestFor(
        _draft,
        requesterName: settings.requesterName,
        callbackNumber: callbackNumberToSend(ref, settings),
        targetKind: widget.prompt.start.targetKind,
      ),
      callbacks: widget.callbacks,
    );
  }

  void _leave() {
    _closed = true;
    _timer?.cancel();
    setState(() => _phase = _Phase.paused);
  }

  void _cancel() {
    _leave();
    widget.callbacks.cancelled();
  }

  /// [수정] (REQ-009): the confirm card of the same draft, or the same search again without auto-pick.
  void _edit() {
    _leave();
    final start = widget.prompt.start;
    final placeStart = widget.prompt.placeStart;
    widget.callbacks.resolve(
      next: start.origin == AutoDialOrigin.place && placeStart != null
          ? (id, at) => PlacesPrompt(
              id: id,
              createdAt: at,
              start: placeStart,
              autoPick: false,
            )
          : (id, at) => ConfirmPrompt(
              id: id,
              createdAt: at,
              draft: start.draft,
              targetKind: start.targetKind,
            ),
    );
  }

  // ChatCardHandle

  @override
  String? apply(ChatCommand command) {
    if (widget.sending) return null;
    switch (command) {
      case ChatCancel():
        _cancel();
      case ChatEdit():
        _edit();
      // REQ-017: a new countdown, never a call; while counting nothing changes.
      case ChatStart() when _phase != _Phase.counting:
        _tryCount(fromCommand: true);
      default:
        break;
    }
    return null;
  }

  @override
  void pause() {
    if (_phase == _Phase.counting) _enter(_Phase.paused);
  }

  @override
  void userActed() {}

  @override
  List<ChatCandidate>? get candidates => null;

  @override
  int get generation => 0;

  String get _status => widget.sending
      ? '$_target에 전화를 걸고 있어요'
      : switch (_phase) {
          _Phase.notice => '$_target에 전화할 준비를 하고 있어요',
          _Phase.counting => '$_target에 $_left초 뒤 전화할게요',
          _Phase.ready => '$_target에 전화할 준비가 됐어요',
          _Phase.paused => pausedLine,
        };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final busy = widget.sending;
    final phone = _draft.phoneNumber;
    final ring = _phase == _Phase.counting || busy;
    // SPEC-CHAT-002 REQ-015 (OD-9 (A)): card-number-like runs are hidden on screen only; the request sent
    // keeps the original.
    final goal = maskCardNumbersForDisplay(_draft.goal.trim());
    final rawConditions = _draft.conditions.join(' / ');
    final conditions = maskCardNumbersForDisplay(rawConditions);
    final masked = goal != _draft.goal.trim() || conditions != rawConditions;
    return KolbiChatCard(
      key: const Key('chat-countdown'),
      title: '곧 전화할게요',
      leading: ring
          ? ExcludeSemantics(
              child: _countdown(theme, MediaQuery.disableAnimationsOf(context)),
            )
          : null,
      status: Text(
        _status,
        key: const Key('chat-countdown-status'),
        style: theme.textTheme.titleSmall,
      ),
      body: Column(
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
          if (widget.prompt.start.placeAddress case final address?)
            _Row(label: '주소', child: Text(address)),
          _Row(
            label: '부탁할 일',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(goal),
                if (_draft.conditions.isNotEmpty)
                  Text('조건: $conditions', style: muted),
                if (masked)
                  Text(
                    _maskedNotice,
                    key: const Key('chat-masked-notice'),
                    style: muted,
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.xs),
          Text('통화 첫마디에 AI 비서라고 밝혀요 · 돈이 드는 일은 먼저 물어요', style: muted),
        ],
      ),
      actions: [
        FilledButton(
          key: const Key('chat-dial-now'),
          onPressed: busy ? null : _startCall,
          child: const Text('지금 걸기'),
        ),
        OutlinedButton(
          key: const Key('chat-dial-edit'),
          onPressed: busy ? null : _edit,
          child: const Text('수정'),
        ),
        TextButton(
          key: const Key('chat-dial-cancel'),
          onPressed: busy ? null : _cancel,
          child: const Text('취소'),
        ),
      ],
    );
  }

  /// The seconds left in a ring; numbers only with reduced motion, a spinner while sending.
  Widget _countdown(ThemeData theme, bool reduceMotion) {
    const size = 40.0;
    final busy = widget.sending;
    final number = Text(
      busy ? '' : '$_left',
      style: theme.textTheme.titleMedium,
    );
    if (reduceMotion) {
      return SizedBox(
        width: size,
        height: size,
        child: Center(child: number),
      );
    }
    return SizedBox(
      key: const Key('chat-countdown-ring'),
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
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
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
    );
  }
}
