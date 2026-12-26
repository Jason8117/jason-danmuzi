import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/login_port.dart';
import '../../../core/config/build_mode.dart';
import '../../../shell/account_session.dart';

// SPEC-AUTH-001 REQ-021 (design.md §9.3): intro, promise, login, consent and name. Every screen scrolls and no
// button has a fixed height, so the 2x text size fits a 320×568 screen (AC-021 c). No permission is asked for
// anywhere here (AC-021 e).

/// `KOLBI_FAKE_LOGIN=true` in a development build; tests override it.
final fakeLoginEnabledProvider = Provider<bool>((ref) => fakeLoginDefine);

/// design.md §7.1: after a withdrawal Apple could not be told about, how to unlink by hand.
const appleUnlinkLine =
    'Apple 계정 설정에서 콜비 로그인을 직접 끊어 주세요. 설정 > 내 이름 > 로그인 및 보안 > Apple로 로그인에서 콜비를 골라 [Apple로 로그인 사용 중단]을 눌러요.';

class _Title extends StatelessWidget {
  const _Title(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(text, style: Theme.of(context).textTheme.headlineSmall),
  );
}

/// A scrolling page with its actions under the text.
class _Page extends StatelessWidget {
  const _Page({required this.children, this.screenKey});

  final List<Widget> children;
  final Key? screenKey;

  @override
  Widget build(BuildContext context) => Scaffold(
    key: screenKey,
    body: SafeArea(
      child: ResponsiveBody(
        child: ListView(
          // The tab pill and the home indicator sit in the bottom padding (tab_scaffold.dart).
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

/// Waiting for the server's answer at start (design.md §9.3: before any address shows).
class AuthStartScreen extends StatelessWidget {
  const AuthStartScreen({super.key});

  @override
  Widget build(BuildContext context) => const Scaffold(
    key: Key('auth-start'),
    body: Center(child: CircularProgressIndicator()),
  );
}

/// O01 and O02: two pages, read out as "2장 중 1장" and "2장 중 2장".
class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  var _page = 0;

  static const _pages = [
    ('콜비는 전화를 대신 걸어 드려요', '예약, 문의, 확인 전화를 부탁하면 콜비가 걸고 결과를 알려 드려요.'),
    (
      '돈이 드는 일은 꼭 먼저 물어봐요',
      '결제나 예약금처럼 돈이 걸린 일은 직접 확인한 뒤에만 진행해요. 통화 내용은 언제든 볼 수 있어요.',
    ),
  ];

  void _next() {
    if (_page == 0) {
      setState(() => _page = 1);
      return;
    }
    // The gate moves on to the login screen once the intro is seen.
    ref.read(authControllerProvider.notifier).introSeen();
  }

  @override
  Widget build(BuildContext context) {
    final (title, body) = _pages[_page];
    return _Page(
      screenKey: const Key('welcome-screen'),
      children: [
        Semantics(
          label: '2장 중 ${_page + 1}장',
          child: ExcludeSemantics(child: Text('${_page + 1} / 2')),
        ),
        const SizedBox(height: AppSpace.md),
        _Title(title),
        const SizedBox(height: AppSpace.sm),
        Text(body),
        const SizedBox(height: AppSpace.xl),
        FilledButton(
          key: const Key('welcome-next'),
          onPressed: _next,
          child: Text(_page == 0 ? '다음' : '시작하기'),
        ),
      ],
    );
  }
}

/// O04 (design.md §9.3): Kakao, Apple on iPhone, Google; the last method above them; the practice users of a
/// development build; [이 휴대폰에 보관된 기록 지우기] without names or counts.
class LoginScreen extends ConsumerWidget {
  const LoginScreen({super.key});

  Future<void> _wipeKept(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: const Text('이 휴대폰에 보관된 대화 기록과 첨부 파일을 모두 지울까요? 되돌릴 수 없어요.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('취소'),
          ),
          TextButton(
            key: const Key('wipe-kept-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('지우기'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(authControllerProvider.notifier).wipeKeptRecords();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final controller = ref.read(authControllerProvider.notifier);
    final methods = loginMethodsFor(ref.watch(providerSignInsProvider));
    final last = controller.lastMethod;
    final notice = auth.notice;
    return _Page(
      screenKey: const Key('login-screen'),
      children: [
        const _Title('콜비에 로그인해 주세요'),
        const SizedBox(height: AppSpace.md),
        if (notice != null)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.sm),
            child: Text(notice.text, key: const Key('login-notice')),
          ),
        if (auth.appleUnlink)
          const Padding(
            padding: EdgeInsets.only(bottom: AppSpace.sm),
            child: Text(appleUnlinkLine, key: Key('apple-unlink')),
          ),
        if (auth.callContinues)
          const Padding(
            padding: EdgeInsets.only(bottom: AppSpace.sm),
            child: Text(callContinuesLine, key: Key('call-continues')),
          ),
        if (last != null && methods.contains(last))
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.sm),
            child: Text('지난번에는 ${last.label}로 로그인했어요'),
          ),
        for (final method in methods)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.sm),
            child: FilledButton(
              key: Key('login-${method.wire}'),
              onPressed: auth.busy ? null : () => controller.login(method),
              child: Text('${method.label}로 계속하기'),
            ),
          ),
        // design.md §11: the practice users. The kReleaseMode constant removes them from a release build;
        // KOLBI_DEV_SETTINGS does not bring them back (AC-023 e).
        if (!kReleaseMode)
          if (showFakeLogin(
            releaseMode: ref.watch(buildModeProvider).release,
            fakeLogin: ref.watch(fakeLoginEnabledProvider),
          ))
            for (final user in const ['A', 'B'])
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpace.sm),
                child: OutlinedButton(
                  key: Key('kolbi-fake-login-$user'),
                  onPressed: auth.busy
                      ? null
                      : () => controller.login(
                          LoginMethod.fake,
                          practiceUser: user,
                        ),
                  child: Text('시험 사용자 $user'),
                ),
              ),
        const SizedBox(height: AppSpace.lg),
        TextButton(
          key: const Key('wipe-kept'),
          onPressed: () => _wipeKept(context, ref),
          child: const Text('이 휴대폰에 보관된 기록 지우기'),
        ),
      ],
    );
  }
}

/// The consent step (design.md §9.3): the over-14 box apart from the terms, neither ticked at first.
class ConsentScreen extends ConsumerStatefulWidget {
  const ConsentScreen({super.key});

  @override
  ConsumerState<ConsentScreen> createState() => _ConsentScreenState();
}

class _ConsentScreenState extends ConsumerState<ConsentScreen> {
  var _over14 = false;
  var _terms = false;

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final controller = ref.read(authControllerProvider.notifier);
    final ready = _over14 && _terms && !auth.busy;
    return _Page(
      screenKey: const Key('consent-screen'),
      children: [
        const _Title('시작하기 전에 확인해 주세요'),
        const SizedBox(height: AppSpace.md),
        const Text('콜비는 부탁한 전화를 걸기 위해 통화 내용과 상대 번호를 서버에 저장해요. 탈퇴하면 모두 지워요.'),
        const SizedBox(height: AppSpace.md),
        CheckboxListTile(
          key: const Key('consent-terms'),
          value: _terms,
          onChanged: (v) => setState(() => _terms = v ?? false),
          title: const Text('이용약관과 개인정보 처리방침에 동의해요'),
          controlAffinity: ListTileControlAffinity.leading,
        ),
        const SizedBox(height: AppSpace.sm),
        CheckboxListTile(
          key: const Key('consent-over14'),
          value: _over14,
          onChanged: (v) => setState(() => _over14 = v ?? false),
          title: const Text('만 14세 이상이에요'),
          controlAffinity: ListTileControlAffinity.leading,
        ),
        if (!_over14)
          const Padding(
            padding: EdgeInsets.only(top: AppSpace.xs),
            child: Text('콜비는 만 14세부터 쓸 수 있어요', key: Key('over14-hint')),
          ),
        if (auth.notice case final notice?)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.sm),
            child: Text(notice.text),
          ),
        const SizedBox(height: AppSpace.lg),
        FilledButton(
          key: const Key('consent-continue'),
          onPressed: ready ? controller.consent : null,
          child: const Text('계속'),
        ),
        const SizedBox(height: AppSpace.sm),
        TextButton(
          key: const Key('consent-quit'),
          onPressed: auth.busy ? null : controller.quitConsent,
          child: const Text('그만두기'),
        ),
      ],
    );
  }
}

/// O03: the name the assistant uses on calls.
class NameScreen extends ConsumerStatefulWidget {
  const NameScreen({super.key});

  @override
  ConsumerState<NameScreen> createState() => _NameScreenState();
}

class _NameScreenState extends ConsumerState<NameScreen> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _Page(
    screenKey: const Key('name-screen'),
    children: [
      const _Title('어떻게 불러 드릴까요?'),
      const SizedBox(height: AppSpace.sm),
      const Text('전화할 때 "○○님을 대신해 전화드렸어요"라고 말해요.'),
      const SizedBox(height: AppSpace.md),
      TextField(
        key: const Key('name-field'),
        controller: _name,
        decoration: const InputDecoration(labelText: '이름'),
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: AppSpace.lg),
      FilledButton(
        key: const Key('name-save'),
        onPressed: _name.text.trim().isEmpty
            ? null
            : () => ref
                  .read(authControllerProvider.notifier)
                  .saveName(_name.text),
        child: const Text('시작하기'),
      ),
    ],
  );
}
