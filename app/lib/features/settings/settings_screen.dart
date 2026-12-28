import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/chat/chat_delete_dialog.dart';
import '../../core/chat/conversation_store.dart';
import '../../core/config/app_settings.dart';
import '../../core/config/build_mode.dart';
import '../../core/widgets/trust_notice.dart';
import '../../shell/account_session.dart' show authControllerProvider;
import '../../shell/server_info.dart'
    show conversationContextEnabledProvider, practiceServerProvider;

/// SPEC-AUTOPILOT-001 plan.md §A.6: the two call start modes, in display order.
const _modes = [
  (
    CallStartMode.auto,
    Key('call-start-mode-auto'),
    '자동 진행',
    '대상과 번호가 정해지면 5초 뒤 바로 걸어요. 그 사이 취소하거나 고칠 수 있어요.',
  ),
  (
    CallStartMode.confirm,
    Key('call-start-mode-confirm'),
    '직접 확인',
    '장소를 직접 고르고, 걸기 전에 계획을 확인한 뒤 [이대로 시작]을 눌러요.',
  ),
];

/// SPEC-CHAT-004 REQ-007 / OD-1: the retention choices, in display order.
const _retentions = [
  (ChatRetention.days7, '7일'),
  (ChatRetention.days30, '30일'),
  (ChatRetention.days90, '90일'),
  (ChatRetention.forever, '지울 때까지'),
];

/// OD-6: shown while a newer app version's record is hidden on this device.
const chatNewerRecordNotice = '이 기기에 새 버전 앱의 대화 기록이 있어 지금 대화는 저장되지 않아요. 모두 지우면 다시 저장돼요';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _formKey = GlobalKey<FormState>();
  late final AppSettings _initial = ref.read(settingsProvider);
  late final _name = TextEditingController(text: _initial.requesterName);
  late final _callback = TextEditingController(text: _initial.callbackNumber);
  late final _server = TextEditingController(text: _initial.serverUrl);
  late final _token = TextEditingController(text: _initial.apiToken);
  bool _obscureToken = true;
  bool _testing = false;
  String? _testResult;
  bool _testOk = false;

  @override
  void dispose() {
    for (final c in [_name, _callback, _server, _token]) {
      c.dispose();
    }
    super.dispose();
  }

  AppSettings get _draft => AppSettings(
        serverUrl: _server.text.trim().replaceAll(RegExp(r'/+$'), ''),
        apiToken: _token.text.trim(),
        requesterName: _name.text.trim(),
        callbackNumber: _callback.text.trim(),
      );

  Future<void> _testConnection() async {
    setState(() {
      _testing = true;
      _testResult = null;
    });
    final draft = _draft;
    final client = ApiClient(baseUrl: draft.serverUrl, token: draft.apiToken);
    try {
      final info = ServerInfo.fromJson(await client.get('/v1/config') as Map<String, dynamic>);
      _testOk = true;
      _testResult = info.realCalls
          ? '연결됨 · 실제 전화 모드 (${info.brain == 'openai' ? 'AI 계획' : '기본 계획'})'
          : '연결됨 · 시뮬레이션 모드 (실제 전화는 걸리지 않아요)';
    } catch (error) {
      _testOk = false;
      _testResult = describeError(error);
    } finally {
      client.close();
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    await ref.read(settingsProvider.notifier).save(_draft);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('저장했어요.')));
    if (context.canPop()) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mode = ref.watch(settingsProvider.select((s) => s.callStartMode));

    return Scaffold(
      appBar: AppBar(title: const Text('설정')),
      body: ResponsiveBody(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: EdgeInsets.fromLTRB(AppSpace.xl, AppSpace.sm, AppSpace.xl, AppSpace.xxxl + MediaQuery.paddingOf(context).bottom),
            children: [
              SectionCard(
                title: '내 정보',
                icon: Icons.person_outline,
                child: Column(
                  children: [
                    TextFormField(
                      controller: _name,
                      decoration: const InputDecoration(labelText: '이름', hintText: '예: 김민수', helperText: 'AI 비서가 "○○님을 대신해" 전화한다고 소개해요.'),
                      validator: (v) => (v == null || v.trim().isEmpty) ? '이름을 입력해 주세요.' : null,
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _callback,
                      keyboardType: TextInputType.phone,
                      // SPEC-AUTH-001 owner decision 2026-12-26: a server that confirms numbers says the confirmed one.
                      decoration: InputDecoration(
                        labelText: '회신 받을 번호 (선택)',
                        hintText: '010-0000-0000',
                        helperText: ref.watch(authControllerProvider).account?.phoneVerification == true &&
                                !ref.watch(practiceServerProvider)
                            ? '확인한 휴대폰 번호를 회신 번호로 써요. 여기 적은 번호는 보내지 않아요.'
                            : '상대가 다시 연락할 번호를 물으면 알려줘요.',
                        helperMaxLines: 3,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              // SPEC-AUTH-001 AC-023 a: the server address, token and connection test are development settings only.
              if (ref.watch(buildModeProvider).showsDevSettings) ...[
                SectionCard(
                  title: '서버',
                  icon: Icons.dns_outlined,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextFormField(
                        controller: _server,
                        keyboardType: TextInputType.url,
                        decoration: const InputDecoration(labelText: '서버 주소', hintText: 'https://callmate.example.com'),
                        validator: (v) {
                          final uri = Uri.tryParse(v?.trim() ?? '');
                          return (uri == null || !uri.hasScheme || uri.host.isEmpty) ? 'http(s)://로 시작하는 주소를 입력해 주세요.' : null;
                        },
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _token,
                        obscureText: _obscureToken,
                        decoration: InputDecoration(
                          labelText: 'API 토큰',
                          helperText: '서버의 API_TOKEN 값. 로컬 시뮬레이션 서버는 비워둬도 돼요.',
                          suffixIcon: IconButton(
                            tooltip: _obscureToken ? '토큰 보기' : '토큰 숨기기',
                            icon: Icon(_obscureToken ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                            onPressed: () => setState(() => _obscureToken = !_obscureToken),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      OutlinedButton.icon(
                        onPressed: _testing ? null : _testConnection,
                        icon: _testing
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.wifi_tethering),
                        label: const Text('연결 테스트'),
                      ),
                      if (_testResult != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          _testResult!,
                          style: theme.textTheme.bodyMedium?.copyWith(color: _testOk ? theme.colorScheme.primary : theme.colorScheme.error),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],
              // SPEC-AUTOPILOT-001 REQ-002: one choice for both steps, stored at once (not by [저장]).
              SectionCard(
                title: '전화 거는 방식',
                icon: Icons.call_outlined,
                child: RadioGroup<CallStartMode>(
                  groupValue: mode,
                  onChanged: (value) {
                    if (value != null) {
                      ref.read(settingsProvider.notifier).setCallStartMode(value);
                    }
                  },
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (value, key, title, subtitle) in _modes)
                        RadioListTile<CallStartMode>(
                          key: key,
                          value: value,
                          selected: value == mode,
                          contentPadding: EdgeInsets.zero,
                          title: Text(title),
                          subtitle: Text(subtitle),
                        ),
                      const SizedBox(height: AppSpace.xs),
                      Text(
                        '어느 방식이든 돈이 들거나 약속을 정하는 일은 통화 중에 먼저 물어봐요.',
                        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              // SPEC-FOLLOWUP-001 REQ-015: always visible, not only before the first call.
              const SectionCard(
                title: 'AI 비서와 기록',
                icon: Icons.shield_outlined,
                child: TrustStatementList(),
              ),
              const SizedBox(height: 24),
              FilledButton(onPressed: _save, child: const Text('저장')),
              const SizedBox(height: 24),
              // SPEC-CHAT-004 REQ-007: below [저장] — stored at once and never part of it.
              const _ChatHistorySection(),
            ],
          ),
        ),
      ),
    );
  }
}

/// SPEC-CHAT-004 REQ-007, REQ-010, OD-6: "대화 기록" — the retention and [대화 기록 모두 지우기].
class _ChatHistorySection extends ConsumerWidget {
  const _ChatHistorySection();

  Future<void> _choose(WidgetRef ref, ChatRetention value) async {
    await ref.read(settingsProvider.notifier).setChatRetention(value);
    // REQ-008: a shorter retention removes what is now too old, at once.
    ref.read(chatHistoryProvider).purge();
  }

  /// REQ-010: every `chatHistory.*` record, after the confirmation; tasks and settings stay (REQ-013).
  Future<void> _clear(BuildContext context, WidgetRef ref) async {
    final ok = await confirmChatDelete(
      context,
      title: chatClearAllTitle,
      message: chatClearAllMessage(
        conversationContext: ref.read(conversationContextEnabledProvider),
      ),
    );
    if (ok) ref.read(chatHistoryProvider).clearAll();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final retention = ref.watch(settingsProvider.select((s) => s.chatRetention));
    // Read again whenever the history changes (a clear lifts the newer-record notice).
    ref.watch(chatStoreChangeProvider);
    final hidden = ref.read(conversationStoreProvider).hiddenNewerRecord;
    return SectionCard(
      title: '대화 기록',
      icon: Icons.history,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (hidden) ...[
            Text(
              chatNewerRecordNotice,
              key: const Key('chat-history-newer-notice'),
              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error),
            ),
            const SizedBox(height: AppSpace.sm),
          ],
          Text('보존 기간', style: theme.textTheme.titleSmall),
          RadioGroup<ChatRetention>(
            groupValue: retention,
            onChanged: (value) {
              if (value != null) _choose(ref, value);
            },
            child: Column(
              children: [
                for (final (value, label) in _retentions)
                  RadioListTile<ChatRetention>(
                    key: Key('chat-retention-${value.key}'),
                    value: value,
                    selected: value == retention,
                    contentPadding: EdgeInsets.zero,
                    title: Text(label),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.sm),
          OutlinedButton.icon(
            key: const Key('chat-history-clear'),
            onPressed: () => _clear(context, ref),
            icon: const Icon(Icons.delete_outline),
            label: const Text('대화 기록 모두 지우기'),
          ),
        ],
      ),
    );
  }
}
