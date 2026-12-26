import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kolbi_core/kolbi_core.dart' show ApiException;
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/clock.dart';
import '../../../shell/account_session.dart';

// SPEC-AUTH-001 REQ-015, REQ-016 (design.md §8, §9.3): the phone number check. After consent it is a step with
// [나중에 할게요]; later it opens from the account screen and from [번호 확인하기]. Like the other login screens it
// scrolls and no button has a fixed height (AC-021 c).

/// The texts of the number routes' answers; anything else goes through [describeError].
String phoneErrorText(Object error) => switch (error) {
  ApiException(code: 'invalid_phone') => '010으로 시작하는 휴대폰 번호를 넣어 주세요.',
  ApiException(code: 'code_mismatch') => '인증번호가 맞지 않아요. 다시 확인해 주세요.',
  ApiException(code: 'code_expired') => '인증번호를 쓸 수 있는 시간이 지났어요. 다시 받아 주세요.',
  ApiException(code: 'too_many_requests') => '문자를 너무 자주 받았어요. 잠시 뒤 다시 해 주세요.',
  ApiException(code: 'sms_failed') => '문자를 보내지 못했어요. 잠시 뒤 다시 해 주세요.',
  _ => describeError(error),
};

class PhoneScreen extends ConsumerStatefulWidget {
  /// [onboarding]: the step after consent, with [나중에 할게요]; otherwise a pushed screen that closes when done.
  const PhoneScreen({super.key, this.onboarding = false});

  final bool onboarding;

  @override
  ConsumerState<PhoneScreen> createState() => _PhoneScreenState();
}

class _PhoneScreenState extends ConsumerState<PhoneScreen> {
  final _number = TextEditingController();
  final _code = TextEditingController();
  DateTime? _expiresAt;
  Timer? _tick;
  String? _error;
  var _busy = false;

  @override
  void dispose() {
    _tick?.cancel();
    _number.dispose();
    _code.dispose();
    super.dispose();
  }

  Duration get _left {
    final at = _expiresAt;
    if (at == null) return Duration.zero;
    final left = at.difference(ref.read(clockProvider)());
    return left.isNegative ? Duration.zero : left;
  }

  Future<void> _send() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final at = await ref
          .read(authControllerProvider.notifier)
          .startPhone(_number.text.trim());
      if (!mounted) return;
      _tick?.cancel();
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
      _code.clear();
      setState(() {
        _expiresAt = at;
        _busy = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = phoneErrorText(error);
      });
    }
  }

  Future<void> _verify() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final router = GoRouter.of(context);
    final close = !widget.onboarding;
    try {
      final controller = ref.read(authControllerProvider.notifier);
      final result = await controller.verifyPhone(_code.text);
      // A pushed screen closes before the account changes: a route refresh started by the new account would
      // otherwise bring this address back. The step after consent moves on by the gate.
      if (close && router.canPop()) router.pop();
      controller.phoneConfirmed(result);
      if (!mounted) return;
      _tick?.cancel();
      setState(() => _busy = false);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = phoneErrorText(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final sent = _expiresAt != null;
    final left = _left;
    final minutes = left.inMinutes;
    final seconds = left.inSeconds % 60;
    // design.md §9.3: the screen reader hears the time left only every 30 seconds.
    final heard = Duration(seconds: (left.inSeconds + 29) ~/ 30 * 30);
    final heardText = heard.inSeconds % 60 == 0
        ? '남은 시간 ${heard.inMinutes}분'
        : '남은 시간 ${heard.inMinutes}분 30초';
    final children = <Widget>[
      Semantics(
        header: true,
        child: Text(
          '휴대폰 번호를 확인해 주세요',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
      ),
      const SizedBox(height: AppSpace.sm),
      const Text('실제 전화를 걸려면 이 휴대폰의 번호 확인이 필요해요. 문자로 받은 인증번호 6자리를 넣어 주세요.'),
      const SizedBox(height: AppSpace.md),
      TextField(
        key: const Key('phone-number-field'),
        controller: _number,
        keyboardType: TextInputType.phone,
        autofillHints: const [AutofillHints.telephoneNumber],
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9\- ]')),
        ],
        decoration: const InputDecoration(
          labelText: '휴대폰 번호',
          hintText: '010-1234-5678',
        ),
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: AppSpace.sm),
      OutlinedButton(
        key: const Key('phone-send'),
        onPressed: _busy || _number.text.trim().isEmpty ? null : _send,
        child: Text(sent ? '인증번호 다시 받기' : '인증번호 받기'),
      ),
      if (sent) ...[
        const SizedBox(height: AppSpace.md),
        TextField(
          key: const Key('phone-code-field'),
          controller: _code,
          keyboardType: TextInputType.number,
          autofillHints: const [AutofillHints.oneTimeCode],
          maxLength: 6,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(
            labelText: '인증번호 6자리',
            counterText: '',
          ),
          onChanged: (_) => setState(() {}),
        ),
        Semantics(
          key: const Key('phone-time-left'),
          liveRegion: true,
          label: left == Duration.zero ? '인증번호 시간이 지났어요' : heardText,
          child: ExcludeSemantics(
            child: Text(
              left == Duration.zero
                  ? '시간이 지났어요. 인증번호를 다시 받아 주세요.'
                  : '남은 시간 $minutes:${seconds.toString().padLeft(2, '0')}',
            ),
          ),
        ),
        const SizedBox(height: AppSpace.sm),
        FilledButton(
          key: const Key('phone-verify'),
          onPressed: _busy || _code.text.length != 6 || left == Duration.zero
              ? null
              : _verify,
          child: const Text('확인'),
        ),
      ],
      if (_error case final error?)
        Padding(
          padding: const EdgeInsets.only(top: AppSpace.sm),
          child: Text(error, key: const Key('phone-error')),
        ),
      if (widget.onboarding) ...[
        const SizedBox(height: AppSpace.lg),
        TextButton(
          key: const Key('phone-later'),
          onPressed: _busy
              ? null
              : ref.read(authControllerProvider.notifier).phoneLater,
          child: const Text('나중에 할게요'),
        ),
      ],
    ];
    return Scaffold(
      key: const Key('phone-screen'),
      appBar: widget.onboarding ? null : AppBar(title: const Text('휴대폰 번호')),
      body: SafeArea(
        child: ResponsiveBody(
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              AppSpace.lg,
              AppSpace.lg,
              AppSpace.lg,
              AppSpace.lg + MediaQuery.paddingOf(context).bottom,
            ),
            children: children,
          ),
        ),
      ),
    );
  }
}
