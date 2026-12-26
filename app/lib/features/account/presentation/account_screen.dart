import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kolbi_core/kolbi_core.dart' show AccountView, ApiException;
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/login_port.dart';
import '../../../shell/account_session.dart';
import '../../../shell/routes.dart';

// SPEC-AUTH-001 REQ-022 (design.md §7, §9.3): the account screen, the logout dialog and the withdrawal.

bool _openTasks(WidgetRef ref) => ref.watch(openTasksProvider);

class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  Future<void> _logout(BuildContext context, WidgetRef ref) async {
    final wipe = await showDialog<bool>(
      context: context,
      builder: (context) => const _LogoutDialog(),
    );
    if (wipe == null) return;
    await ref.read(authControllerProvider.notifier).logout(wipeRecords: wipe);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final method = LoginMethod.parse(auth.account?.provider);
    return Scaffold(
      key: const Key('account-screen'),
      appBar: AppBar(title: const Text('계정')),
      body: ResponsiveBody(
        child: ListView(
          // The tab pill and the home indicator sit in the bottom padding (tab_scaffold.dart).
          padding: EdgeInsets.fromLTRB(
            AppSpace.lg,
            AppSpace.lg,
            AppSpace.lg,
            AppSpace.lg + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            ListTile(
              title: const Text('로그인 방법'),
              subtitle: Text(method?.label ?? '알 수 없음'),
            ),
            // design.md §9.3: only on a server that confirms numbers (AC-021 g).
            if (auth.account case AccountView(
              phoneVerification: true,
              :final phone,
            ))
              ListTile(
                key: const Key('account-phone'),
                title: const Text('휴대폰 번호'),
                subtitle: Text(phone ?? '확인하지 않았어요'),
                trailing: TextButton(
                  key: const Key('account-phone-change'),
                  onPressed: () => context.pushNamed(RouteNames.phone),
                  child: Text(phone == null ? '번호 확인하기' : '번호 바꾸기'),
                ),
              ),
            const SizedBox(height: AppSpace.md),
            OutlinedButton(
              key: const Key('account-logout'),
              onPressed: () => _logout(context, ref),
              child: const Text('로그아웃'),
            ),
            const SizedBox(height: AppSpace.sm),
            TextButton(
              key: const Key('account-withdraw'),
              onPressed: () => context.pushNamed(RouteNames.withdraw),
              child: const Text('탈퇴하기'),
            ),
          ],
        ),
      ),
    );
  }
}

/// design.md §9.3: the records stay hidden unless the box is ticked; a booked call still rings.
class _LogoutDialog extends ConsumerStatefulWidget {
  const _LogoutDialog();

  @override
  ConsumerState<_LogoutDialog> createState() => _LogoutDialogState();
}

class _LogoutDialogState extends ConsumerState<_LogoutDialog> {
  var _wipe = false;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('로그아웃할까요?'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_openTasks(ref))
            const Padding(
              padding: EdgeInsets.only(bottom: AppSpace.sm),
              child: Text('예약한 전화는 그대로 걸려요', key: Key('logout-booked')),
            ),
          const Text('이 휴대폰의 대화 기록은 숨겨서 보관해요. 휴대폰을 다른 사람에게 줄 때는 지워 주세요.'),
          CheckboxListTile(
            key: const Key('logout-wipe'),
            value: _wipe,
            onChanged: (v) => setState(() => _wipe = v ?? false),
            title: const Text('이 휴대폰의 기록도 지우기'),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('취소'),
      ),
      TextButton(
        key: const Key('logout-confirm'),
        onPressed: () => Navigator.pop(context, _wipe),
        child: const Text('로그아웃'),
      ),
    ],
  );
}

/// design.md §7: what is deleted and what stays, the other phones, then one box and the red button. Nothing has
/// to be typed.
class WithdrawScreen extends ConsumerStatefulWidget {
  const WithdrawScreen({super.key});

  static const deleted = [
    '계정과 로그인 기록, 동의 기록',
    '통화 작업: 대화 글, 승인, 결과, 상대 번호',
    '실행 기록과 증거 파일',
    '반복 알림과 예약 전화',
    '이 휴대폰의 대화 기록, 첨부 파일, 이름과 연결 설정',
  ];

  static const kept = [
    '오늘 사용 횟수와 문자 횟수: 오늘까지',
    '카카오·Apple 연결을 끊는 데 필요한 값: 끊을 때까지, 길면 7일. 전화를 끊지 못했을 때의 통화 번호는 15분, Apple 연결을 끊은 시각은 하루',
    '다른 휴대폰에 탈퇴를 알리는 값: 90일. 누구의 것인지 적지 않아요',
    '같은 로그인이나 알림을 두 번 처리하지 않게 하는 값: 로그인은 만료까지, 알림은 30일',
  ];

  static const otherPhones = [
    '이 계정으로 로그인된 다른 휴대폰의 기록도 그 휴대폰에서 콜비를 열 때 지워져요.',
    '로그아웃했거나 다른 계정으로 바꿨거나 앞으로 90일 안에 콜비를 열지 않는 다른 휴대폰의 기록은 그 휴대폰에서 지워야 해요.',
  ];

  static const notOurs =
      '콜비가 지울 수 없는 것: 휴대폰 캘린더에 넣은 일정, 전화로 이미 잡은 예약, 전화사와 AI 제공자가 자기 정책대로 두는 기록';

  @override
  ConsumerState<WithdrawScreen> createState() => _WithdrawScreenState();
}

class _WithdrawScreenState extends ConsumerState<WithdrawScreen> {
  var _understood = false;
  var _busy = false;
  String? _error;

  Future<void> _withdraw() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authControllerProvider.notifier).withdraw();
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = identical(e, withdrawUnconfirmed)
              ? e.message
              : e.isNetwork
              ? '잠시 연결이 안 돼요. 다시 시도해 주세요.'
              : '탈퇴하지 못했어요. 잠시 뒤 다시 해 주세요.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget list(String title, List<String> items) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: theme.textTheme.titleMedium),
        ),
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.xs),
            child: Text('· $item'),
          ),
        const SizedBox(height: AppSpace.md),
      ],
    );
    return Scaffold(
      key: const Key('withdraw-screen'),
      appBar: AppBar(title: const Text('탈퇴하기')),
      body: ResponsiveBody(
        child: ListView(
          // The tab pill and the home indicator sit in the bottom padding (tab_scaffold.dart).
          padding: EdgeInsets.fromLTRB(
            AppSpace.lg,
            AppSpace.lg,
            AppSpace.lg,
            AppSpace.lg + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            if (_openTasks(ref))
              const Padding(
                padding: EdgeInsets.only(bottom: AppSpace.md),
                child: Text(
                  '예약한 전화는 취소하고, 진행 중인 통화는 끊은 뒤에 지워요.',
                  key: Key('withdraw-open-tasks'),
                ),
              ),
            list('지우는 것', WithdrawScreen.deleted),
            list('잠시 남는 것', WithdrawScreen.kept),
            list('다른 휴대폰', WithdrawScreen.otherPhones),
            const Text(WithdrawScreen.notOurs),
            const SizedBox(height: AppSpace.md),
            CheckboxListTile(
              key: const Key('withdraw-understood'),
              value: _understood,
              onChanged: (v) => setState(() => _understood = v ?? false),
              title: const Text('모두 지워지는 것을 이해했어요'),
              controlAffinity: ListTileControlAffinity.leading,
            ),
            if (_error case final error?)
              Padding(
                padding: const EdgeInsets.only(top: AppSpace.sm),
                child: Text(error),
              ),
            const SizedBox(height: AppSpace.md),
            FilledButton(
              key: const Key('withdraw-confirm'),
              style: FilledButton.styleFrom(
                backgroundColor: theme.colorScheme.error,
                foregroundColor: theme.colorScheme.onError,
              ),
              onPressed: _understood && !_busy ? _withdraw : null,
              child: const Text('탈퇴하고 모두 지우기'),
            ),
          ],
        ),
      ),
    );
  }
}
