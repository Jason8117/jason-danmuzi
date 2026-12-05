import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

// SPEC-SRV-002 REQ-017 (OD-8 (A)): asked once, before the first attachment goes to the AI provider.

const attachmentConsentText =
    '사진·PDF를 AI 제공자에게 보내 읽어요. 우리 서버에는 남기지 않아요. 카드·신분증처럼 민감한 사진은 보내지 마세요';

/// True for [보내서 읽기], false for [기기에만 두기] (or the sheet closed).
Future<bool> showAttachmentReadConsent(BuildContext context) async =>
    await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (context) {
        final theme = Theme.of(context);
        return SafeArea(
          child: Padding(
            key: const Key('attachment-consent-sheet'),
            padding: const EdgeInsets.fromLTRB(
              AppSpace.lg,
              0,
              AppSpace.lg,
              AppSpace.lg,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('첨부를 AI가 읽을까요?', style: theme.textTheme.titleMedium),
                const SizedBox(height: AppSpace.sm),
                Text(attachmentConsentText, style: theme.textTheme.bodyMedium),
                const SizedBox(height: AppSpace.lg),
                FilledButton(
                  key: const Key('attachment-consent-agree'),
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('보내서 읽기'),
                ),
                const SizedBox(height: AppSpace.sm),
                OutlinedButton(
                  key: const Key('attachment-consent-device'),
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('기기에만 두기'),
                ),
              ],
            ),
          ),
        );
      },
    ) ??
    false;
