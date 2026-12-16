import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

/// SPEC-INTG-002 REQ-003/005 (OD-7, OD-14): the Outlook calendar sheet names its own permission only and says what
/// ending the connection does. [otherOutlookLinked] adds that the account page ends Outlook mail too.
List<String> outlookCalendarConsentLines({required bool otherOutlookLinked}) =>
    [
      '요청하는 권한: 캘린더 읽기·쓰기(Calendars.ReadWrite), 로그인 유지, 기본 프로필 읽기',
      '로그인 정보는 이 기기에만 있어요.',
      '연결을 끊으면 이 기기에서 더 읽지 않아요. Microsoft 계정의 앱 권한 화면에서 Kolbi를 지워야 완전히 끊어져요.',
      if (otherOutlookLinked) '그러면 Outlook 메일도 함께 끊겨요.',
    ];

/// SPEC-INTG-001 REQ-003: the app's own consent sheet before the OS dialog or the Google screen, once per
/// connection and sentence version. True for [연결하기], false for [나중에] or a dismissed sheet. [extra] lines
/// follow the four parts (SPEC-INTG-002: the Outlook permission and disconnect sentences).
Future<bool> showCalendarConsentSheet(
  BuildContext context,
  ConnectionInfo info, {
  List<String> extra = const [],
}) async {
  final allowed = await showModalBottomSheet<bool>(
    useRootNavigator: true,
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => _ConsentSheet(info: info, extra: extra),
  );
  return allowed ?? false;
}

class _ConsentSheet extends StatelessWidget {
  const _ConsentSheet({required this.info, this.extra = const []});

  final ConnectionInfo info;
  final List<String> extra;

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
          for (final line in lines.isEmpty ? const ['없음'] : lines)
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
          key: const Key('calendar-consent-sheet'),
          padding: const EdgeInsets.all(AppSpace.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('${info.title} 연결', style: theme.textTheme.titleMedium),
              const SizedBox(height: AppSpace.md),
              part('읽는 것', info.reads),
              part('쓰는 것', info.writes),
              part('밖으로 보내는 것', info.sends),
              part('보내지 않는 것', info.notSent),
              for (final line in extra)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpace.xs),
                  child: Text(
                    line,
                    // Like the mail sheet: the permission reads as body text, the notes after it small.
                    style: line == extra.first
                        ? theme.textTheme.bodyMedium
                        : small,
                  ),
                ),
              Text('통화할 때 바쁜 시간 알려 주기는 연결 화면에서 끌 수 있어요', style: small),
              const SizedBox(height: AppSpace.lg),
              FilledButton(
                key: const Key('calendar-consent-allow'),
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('연결하기'),
              ),
              const SizedBox(height: AppSpace.sm),
              TextButton(
                key: const Key('calendar-consent-later'),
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
