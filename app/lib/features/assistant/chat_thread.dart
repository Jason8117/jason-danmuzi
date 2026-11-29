import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'conversation.dart';

/// The sentence a pending card is announced with when it opens (design.md §8). The countdown announces its
/// own first status instead.
String? pendingHeader(PendingEntry entry) => switch (entry) {
  ProfilePrompt() => '전화할 때 상대에게 알려 드릴 이름을 먼저 알려 주세요',
  ConfirmPrompt() => '이렇게 전화할게요. 고칠 곳이 있으면 눌러서 바꿔 주세요',
  PlacesPrompt() => '이 중에서 골라 주세요. 번호로 말해도 돼요',
  CountdownPrompt() => null,
};

/// SPEC-CHAT-001 REQ-002, design.md §7: the conversation layout — the history (oldest first), the "지금 할 일"
/// slot fixed above the input, and the input area. The slot and the input stay out of the scroll, so a
/// pending card never scrolls away and its buttons stay on screen.
class ChatThread extends StatefulWidget {
  const ChatThread({
    super.key,
    required this.state,
    required this.pendingCard,
    required this.taskStatus,
    required this.bottom,
  });

  final ConversationState state;
  final Widget? pendingCard;
  final Widget Function(BuildContext context, ChatTaskStatus entry) taskStatus;
  final Widget bottom;

  @override
  State<ChatThread> createState() => _ChatThreadState();
}

class _ChatThreadState extends State<ChatThread> {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _toBottom();
  }

  @override
  void didUpdateWidget(ChatThread oldWidget) {
    super.didUpdateWidget(oldWidget);
    final before = oldWidget.state;
    final now = widget.state;
    if (before.entries.length != now.entries.length ||
        before.working?.id != now.working?.id ||
        before.pending?.id != now.pending?.id) {
      _toBottom();
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// REQ-022: every new line scrolls to the bottom; without animation (reduced motion) within the frame.
  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final end = _scroll.position.maxScrollExtent;
      if (MediaQuery.disableAnimationsOf(context)) {
        _scroll.jumpTo(end);
      } else {
        _scroll.animateTo(
          end,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    return LayoutBuilder(
      builder: (context, constraints) => Column(
        key: const Key('chat-thread'),
        children: [
          Expanded(
            child: ResponsiveBody(
              child: ListView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.lg,
                  AppSpace.sm,
                  AppSpace.lg,
                  AppSpace.sm,
                ),
                children: [
                  for (final entry in state.entries)
                    switch (entry) {
                      UserSaid(:final text, :final spoken) =>
                        KolbiChatBubble.user(text, spoken: spoken),
                      AssistantSaid(:final text) => KolbiChatBubble.assistant(
                        text,
                      ),
                      Summary(:final text) => KolbiChatNote(text),
                      ChatTaskStatus() => widget.taskStatus(context, entry),
                    },
                  if (state.working case final working?)
                    KolbiChatBubble.working(working.text),
                ],
              ),
            ),
          ),
          // The slot and the input share at most 85% of the height: the input is measured first and the
          // card takes what is left (its body scrolls), so neither overflows at 360x640 with text x2.
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: constraints.maxHeight * 0.85,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.pendingCard case final card?)
                  Flexible(
                    key: const Key('chat-pending-slot'),
                    child: ResponsiveBody(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpace.md,
                        ),
                        child: card,
                      ),
                    ),
                  ),
                widget.bottom,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The input row of the conversation: the status (orb and chip), the text field, the microphone and send.
/// It keeps the request box's keys, so the shell's assistant tests find the same input.
class ChatInputArea extends StatelessWidget {
  const ChatInputArea({
    super.key,
    required this.input,
    required this.statusLabel,
    required this.orb,
    required this.listening,
    required this.words,
    required this.notices,
    required this.sending,
    required this.onChanged,
    required this.onSend,
    required this.onMic,
  });

  final TextEditingController input;
  final String statusLabel;
  final Widget orb;
  final bool listening;
  final String words;
  final List<Widget> notices;
  final bool sending;
  final VoidCallback onChanged;
  final VoidCallback? onSend;
  final VoidCallback onMic;

  static const _decoration = InputDecoration(
    hintText: '무엇을 도와드릴까요?',
    counterText: '',
  );

  @override
  Widget build(BuildContext context) {
    final current = ModalRoute.of(context)?.isCurrent ?? true;
    final theme = Theme.of(context);
    return SafeArea(
      top: false,
      child: ResponsiveBody(
        shrinkHeight: true,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.md,
            AppSpace.xs,
            AppSpace.md,
            AppSpace.sm,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ...notices,
              if (listening && words.isNotEmpty)
                Text(words, style: theme.textTheme.titleMedium),
              Row(
                children: [
                  SizedBox(width: 24, height: 24, child: orb),
                  const SizedBox(width: AppSpace.sm),
                  Flexible(
                    child: Chip(
                      key: const Key('assistant-status-chip'),
                      label: Text(statusLabel),
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  Expanded(
                    child: KeyedSubtree(
                      key: const Key('assistant-intake-field'),
                      // Covered by another screen, the input is a look-alike, as in the request box.
                      child: current
                          ? TextField(
                              key: const Key('home-intake-field'),
                              controller: input,
                              minLines: 1,
                              maxLines: 4,
                              maxLength: 1000,
                              textInputAction: TextInputAction.send,
                              decoration: _decoration,
                              onChanged: (_) => onChanged(),
                              onSubmitted: (_) => onSend?.call(),
                            )
                          : InputDecorator(
                              decoration: _decoration,
                              isEmpty: input.text.isEmpty,
                              child: Text(
                                input.text,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(width: AppSpace.xs),
                  IconButton(
                    key: const Key('chat-mic'),
                    tooltip: listening ? '말하기 끝내고 보내기' : '말로 부탁하기',
                    // Off while a request is interpreted; a running dictation can still be ended.
                    onPressed: sending && !listening ? null : onMic,
                    icon: Icon(
                      listening ? Icons.stop_rounded : Icons.mic_none_rounded,
                    ),
                  ),
                  KeyedSubtree(
                    key: const Key('assistant-intake-send'),
                    child: IconButton.filled(
                      key: const Key('home-intake-send'),
                      tooltip: '보내기',
                      onPressed: onSend,
                      icon: sending
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.send_rounded),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
