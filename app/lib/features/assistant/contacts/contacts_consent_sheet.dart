import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

/// SPEC-SCHED-001 REQ-020: the purpose notice before the OS contacts dialog (04 DP-7).
const contactsPurpose = '연락처는 이 기기 안에서만 찾아요. 고른 번호만 전화에 써요';

/// True for [허락하기], false for [번호 직접 입력] or a dismissed sheet.
Future<bool> showContactsConsentSheet(BuildContext context) async {
  final allowed = await showModalBottomSheet<bool>(
    useRootNavigator: true,
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Padding(
        key: const Key('contacts-consent-sheet'),
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.contacts_outlined, size: 32),
            const SizedBox(height: AppSpace.md),
            const Text(contactsPurpose, textAlign: TextAlign.center),
            const SizedBox(height: AppSpace.lg),
            FilledButton(
              key: const Key('contacts-consent-allow'),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('허락하기'),
            ),
            const SizedBox(height: AppSpace.sm),
            TextButton(
              key: const Key('contacts-consent-manual'),
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('번호 직접 입력'),
            ),
          ],
        ),
      ),
    ),
  );
  return allowed ?? false;
}
