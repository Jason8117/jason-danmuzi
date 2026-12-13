import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

// SPEC-INTG-002 design.md §6: the app's own consent sheet before the Google screen, once per sentence version
// (REQ-003). True for [연결하기], false for [나중에] or a dismissed sheet.

const mailConsentIntro =
    'Gmail을 연결하면, 채팅에서 메일을 찾아 달라고 할 때만 Kolbi가 받은편지함을 검색해요.';
const mailConsentReads = '요청과 관계있는 메일 최대 5통의 보낸 사람·제목·날짜·본문 일부';
const mailConsentSends =
    'Kolbi 서버와 서버가 쓰는 AI 제공자(예약·일정을 읽기 위해). 서버는 메일을 저장하지 않아요.';
const mailConsentProviderLog = 'AI 제공자는 남용을 막기 위해 요청 기록을 최대 30일 보관할 수 있어요.';
const mailConsentNotDone = '메일 보내기·지우기, 첨부 내려받기, 묻지 않을 때 읽기';
const mailConsentDevice = '로그인 정보는 이 기기에만 있어요.';
const mailConsentDisconnect =
    '연결을 끊으면 Google이 Kolbi에 준 허가를 모두 거둬요. Google 캘린더도 함께 끊기니 필요하면 다시 연결해 주세요.';

Future<bool> showMailConsentSheet(
  BuildContext context,
  ConnectionInfo info,
) async {
  final allowed = await showModalBottomSheet<bool>(
    useRootNavigator: true,
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => _MailConsentSheet(info: info),
  );
  return allowed ?? false;
}

class _MailConsentSheet extends StatelessWidget {
  const _MailConsentSheet({required this.info});

  final ConnectionInfo info;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget part(String label, List<String> lines) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: theme.textTheme.labelLarge),
          const SizedBox(height: AppSpace.xs),
          for (final line in lines)
            Text(line, style: theme.textTheme.bodyMedium),
        ],
      ),
    );
    final small = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return SafeArea(
      child: SingleChildScrollView(
        child: Padding(
          key: const Key('mail-consent-sheet'),
          padding: const EdgeInsets.all(AppSpace.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('${info.title} 연결', style: theme.textTheme.titleMedium),
              const SizedBox(height: AppSpace.sm),
              const Text(mailConsentIntro),
              const SizedBox(height: AppSpace.md),
              part('읽는 것', const [mailConsentReads]),
              part('보내는 곳', const [mailConsentSends, mailConsentProviderLog]),
              part('하지 않는 것', const [mailConsentNotDone]),
              Text(mailConsentDevice, style: small),
              const SizedBox(height: AppSpace.xs),
              Text(mailConsentDisconnect, style: small),
              const SizedBox(height: AppSpace.lg),
              FilledButton(
                key: const Key('mail-consent-allow'),
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('연결하기'),
              ),
              const SizedBox(height: AppSpace.sm),
              TextButton(
                key: const Key('mail-consent-later'),
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('나중에'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
