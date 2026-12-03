import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/clock.dart';
import '../../core/config/app_settings.dart';
import '../../shell/navigation.dart';

/// "12월 3일 수요일" for [now] in Seoul (moved from the today screen, SPEC-CHAT-003 REQ-003).
String todayDateLabel(DateTime now) =>
    DateFormat('M월 d일 EEEE', 'ko').format(now.toUtc().add(seoulOffset));

/// 05:00-10:59 morning, 11:00-16:59 afternoon, otherwise evening, in Seoul; then ", 이름 님." when a name is set.
String todayGreeting(DateTime now, String name) {
  final hour = now.toUtc().add(seoulOffset).hour;
  final part = hour >= 5 && hour < 11
      ? '좋은 아침이에요'
      : hour >= 11 && hour < 17
      ? '좋은 오후예요'
      : '좋은 저녁이에요';
  final trimmed = name.trim();
  return trimmed.isEmpty ? '$part.' : '$part, $trimmed 님.';
}

/// SPEC-CHAT-003 REQ-003 (OD-2 (A)): the empty conversation's first look — the Seoul date and the greeting. The
/// request box below it keeps the recent places and the examples; [ChatProfilePrompt] follows it without a name
/// (after the input, so the input stays on a small screen with large text).
class ChatWelcome extends ConsumerWidget {
  const ChatWelcome({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final now = ref.watch(clockProvider)();
    final name = ref.watch(settingsProvider.select((s) => s.requesterName));
    return Column(
      key: const Key('chat-welcome'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          todayDateLabel(now),
          style: theme.textTheme.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppSpace.xs),
        Text(todayGreeting(now, name), style: theme.textTheme.headlineSmall),
      ],
    );
  }
}

/// SPEC-CHAT-003 REQ-003: "먼저 내 이름을 알려주세요" while no name is set (the today screen's card, moved).
class ChatProfilePrompt extends ConsumerWidget {
  const ChatProfilePrompt({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasProfile = ref.watch(settingsProvider.select((s) => s.hasProfile));
    if (hasProfile) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.md),
      child: SectionCard(
        key: const Key('chat-profile-prompt'),
        title: '먼저 내 이름을 알려주세요',
        icon: Icons.badge_outlined,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('AI 비서가 "○○님을 대신해 전화드렸어요"라고 소개할 때 사용해요.'),
            const SizedBox(height: AppSpace.md),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: scheme.primaryContainer,
                foregroundColor: scheme.onPrimaryContainer,
              ),
              onPressed: () => openAssistantSettings(GoRouter.of(context)),
              child: const Text('내 정보 입력'),
            ),
          ],
        ),
      ),
    );
  }
}
