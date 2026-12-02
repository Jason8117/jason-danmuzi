import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shell/chat_cards.dart';

/// [draft] with the number the user picked from the contacts; the name stays the intake's (REQ-020).
PlanDraft draftWithContactNumber(PlanDraft draft, String phone) => PlanDraft(
  goal: draft.goal,
  targetName: draft.targetName,
  phoneNumber: phone,
  conditions: draft.conditions,
  context: draft.context,
  language: draft.language,
  numberBlocked: draft.numberBlocked,
  source: draft.source,
  targetKind: draft.targetKind,
);

/// "엄마의 전화번호를 알려 주세요" (SPEC-SRV-001 REQ-011).
String askNumberLine(PlanDraft draft) {
  final name = draft.targetName?.trim() ?? '';
  return name.isEmpty ? '전화할 분의 번호를 알려 주세요' : '$name의 전화번호를 알려 주세요';
}

/// SPEC-SCHED-001 REQ-020: several contacts matched. Names and masked numbers only; the list lives in this
/// pending entry and is never stored (REQ-022).
class ChatContactPickCard extends StatelessWidget {
  const ChatContactPickCard({
    super.key,
    required this.prompt,
    required this.callbacks,
  });

  final ContactPickPrompt prompt;
  final ChatCardCallbacks callbacks;

  ConfirmPrompt _confirm(
    String id,
    DateTime at,
    PlanDraft draft, {
    bool focus = false,
  }) => ConfirmPrompt(
    id: id,
    createdAt: at,
    draft: draft,
    focusNumber: focus,
    scheduleMode: prompt.scheduleMode,
    callAt: prompt.callAt,
    targetKind: prompt.targetKind,
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      key: const Key('chat-contact-pick'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, candidate) in prompt.candidates.indexed)
            ListTile(
              key: Key('chat-contact-pick-$i'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.person_outline),
              title: Text(candidate.displayName),
              trailing: Text(
                maskPhoneMiddle(candidate.phone),
                style: theme.textTheme.bodyMedium,
              ),
              onTap: () => callbacks.resolve(
                next: (id, at) => _confirm(
                  id,
                  at,
                  draftWithContactNumber(prompt.draft, candidate.phone),
                ),
              ),
            ),
          const SizedBox(height: AppSpace.sm),
          TextButton(
            key: const Key('chat-contact-manual'),
            onPressed: () {
              callbacks.say(askNumberLine(prompt.draft));
              callbacks.resolve(
                next: (id, at) => _confirm(id, at, prompt.draft, focus: true),
              );
            },
            child: const Text('번호 직접 입력'),
          ),
        ],
      ),
    );
  }
}
