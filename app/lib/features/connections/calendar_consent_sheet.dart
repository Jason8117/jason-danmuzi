import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

/// SPEC-INTG-001 REQ-003: the app's own consent sheet before the OS dialog or the Google screen, once per
/// connection and sentence version. True for [연결하기], false for [나중에] or a dismissed sheet.
Future<bool> showCalendarConsentSheet(
  BuildContext context,
  ConnectionInfo info,
) async {
  final allowed = await showModalBottomSheet<bool>(
    useRootNavigator: true,
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => _ConsentSheet(info: info),
  );
  return allowed ?? false;
}

class _ConsentSheet extends StatelessWidget {
  const _ConsentSheet({required this.info});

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
          for (final line in lines.isEmpty ? const ['없음'] : lines)
            Text(line, style: theme.textTheme.bodyMedium),
        ],
      ),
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
              Text(
                '통화할 때 바쁜 시간 알려 주기는 연결 화면에서 끌 수 있어요',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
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
