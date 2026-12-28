import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/chat/attachment_read_consent.dart';
import '../../core/config/app_settings.dart';
import '../../core/config/build_mode.dart';
import '../../shell/account_session.dart';
import '../../shell/routes.dart';
import '../../shell/tab_scaffold.dart';

/// "010-1234-5678" → "010-****-5678": the first three and last four digits, the middle hidden.
String maskCallbackNumber(String number) {
  final digits = number.replaceAll(RegExp(r'\D'), '');
  if (digits.length < 8) return digits.isEmpty ? '' : '*' * digits.length;
  final middle = digits.length - 7;
  return '${digits.substring(0, 3)}-${'*' * middle}-${digits.substring(digits.length - 4)}';
}

/// SCR-M01: profile card, then the design.md D6 groups (SPEC-SHELL-001 REQ-017). The profile card and
/// "서버 연결(개발용)" open settings, "연결 앱 · 스킬" opens the connections (SPEC-INTG-001 REQ-002); every other
/// item is shown, disabled, as "곧 쓸 수 있어요".
class MeScreen extends ConsumerWidget {
  const MeScreen({super.key});

  static const _groups = [
    ('비서', [_connections, '연락처', _memory, '맡기는 방식']),
    ('권한과 안전', ['권한 설정', '알림', '안전하게 쓰는 법']),
    ('앱', ['화면 · 언어', _server, '문의 · 신고', '계정']),
  ];
  static const _server = '서버 연결(개발용)';
  static const _connections = '연결 앱 · 스킬';
  static const _memory = '기억';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final accounts = ref.watch(
      authControllerProvider.select((a) => a.accounts),
    );
    final devSettings = ref.watch(buildModeProvider).showsDevSettings;
    void openSettings() => context.pushNamed(RouteNames.settings);
    return Scaffold(
      key: const Key('me-screen'),
      appBar: AppBar(title: const Text('내 정보')),
      body: ResponsiveBody(
        child: ListView(
          controller: TabScrollScope.rootControllerOf(context, AppTab.me),
          padding: EdgeInsets.fromLTRB(
            AppSpace.lg,
            AppSpace.xs,
            AppSpace.lg,
            AppSpace.xxl + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            _ProfileCard(settings: settings, onTap: openSettings),
            for (final (title, items) in _groups) ...[
              _GroupTitle(title),
              AppCard(
                child: Column(
                  children: [
                    for (final item in items)
                      // SPEC-AUTH-001 AC-023 a: no server row in a release build.
                      if (item != _server || devSettings)
                        _MeItem(
                          key: Key('me-item-$item'),
                          label: item,
                          onTap: switch (item) {
                            _server => openSettings,
                            // SPEC-AUTH-001 REQ-022: only a logged-in server has an account.
                            '계정' when accounts => () => context.pushNamed(
                              RouteNames.account,
                            ),
                            _connections => () => context.pushNamed(
                              RouteNames.connections,
                            ),
                            // SPEC-MEM-001 REQ-014: the memory screen.
                            _memory => () => context.pushNamed(
                              RouteNames.memory,
                            ),
                            _ => null,
                          },
                        ),
                  ],
                ),
              ),
            ],
            // SPEC-SRV-002 REQ-017: the attachment-reading consent can be switched off here.
            const _GroupTitle('첨부'),
            AppCard(
              child: SwitchListTile(
                key: const Key('me-attachment-read'),
                contentPadding: EdgeInsets.zero,
                title: const Text('AI가 사진·PDF 읽기'),
                subtitle: const Text(
                  '보낸 첨부를 AI 제공자에게 보내 읽어요. 우리 서버에는 남기지 않아요.',
                ),
                value:
                    ref.watch(attachmentReadConsentProvider) ==
                    AttachmentReadConsent.agreed,
                onChanged: (on) =>
                    ref.read(attachmentReadConsentProvider.notifier).set(on),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.settings, required this.onTap});

  final AppSettings settings;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final number = maskCallbackNumber(settings.callbackNumber);
    return Card(
      key: const Key('me-profile'),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.lg),
          child: Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: scheme.primaryContainer,
                child: Icon(
                  Icons.person_rounded,
                  color: scheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: AppSpace.md),
              Expanded(
                child: settings.hasProfile
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            settings.requesterName,
                            style: theme.textTheme.titleMedium,
                          ),
                          if (number.isNotEmpty)
                            Text(
                              number,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                        ],
                      )
                    : Text('내 정보를 입력해 주세요', style: theme.textTheme.titleMedium),
              ),
              Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

class _GroupTitle extends StatelessWidget {
  const _GroupTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.xs,
        AppSpace.xl,
        AppSpace.xs,
        AppSpace.sm,
      ),
      child: Semantics(
        header: true,
        child: Text(
          title,
          style: theme.textTheme.titleSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _MeItem extends StatelessWidget {
  const _MeItem({super.key, required this.label, this.onTap});

  final String label;

  /// Null: shown but not available yet.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final enabled = onTap != null;
    // Disabled items keep readable colors (not the faded disabled style), so they pass the contrast check.
    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      label: enabled ? label : '$label, 곧 쓸 수 있어요',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: kMinTapTarget),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
            child: Row(
              children: [
                Expanded(child: Text(label, style: theme.textTheme.bodyLarge)),
                if (enabled)
                  Icon(
                    Icons.chevron_right_rounded,
                    color: scheme.onSurfaceVariant,
                  )
                else
                  Text(
                    '곧 쓸 수 있어요',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
