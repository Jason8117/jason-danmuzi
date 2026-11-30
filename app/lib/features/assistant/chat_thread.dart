import 'package:flutter/semantics.dart' show CustomSemanticsAction;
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
    required this.now,
    required this.onDelete,
    required this.onDeleteDay,
    this.afterEntry,
  });

  final ConversationState state;
  final Widget? pendingCard;
  final Widget Function(BuildContext context, ChatTaskStatus entry) taskStatus;
  final Widget bottom;

  /// The app clock's time, for the day headers' year (SPEC-CHAT-004 REQ-012).
  final DateTime now;

  /// SPEC-CHAT-004 REQ-011: [이 메시지 지우기] on a history entry.
  final void Function(StoredChatEntry entry) onDelete;

  /// SPEC-CHAT-004 REQ-012: [이 날짜 지우기] on a day header; [day] is a Seoul day ([chatDayOf]).
  final void Function(DateTime day) onDeleteDay;

  /// SPEC-CHAT-002 REQ-005: a line drawn right under a history entry (a spoken approval's read-back); null
  /// draws nothing extra.
  final Widget? Function(StoredChatEntry entry)? afterEntry;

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
                  for (final (i, entry) in state.entries.indexed) ...[
                    // SPEC-CHAT-004 REQ-012: a header only where the Seoul day changes.
                    if (i == 0 ||
                        chatDayOf(state.entries[i - 1].createdAt) !=
                            chatDayOf(entry.createdAt))
                      ChatDayHeader(
                        day: chatDayOf(entry.createdAt),
                        now: widget.now,
                        onDelete: widget.onDeleteDay,
                      ),
                    ChatHistoryItem(
                      key: ValueKey('chat-entry-${entry.id}'),
                      entry: entry,
                      onDelete: widget.onDelete,
                      child: switch (entry) {
                        UserSaid(:final text, :final spoken) =>
                          KolbiChatBubble.user(text, spoken: spoken),
                        AssistantSaid(:final text) => KolbiChatBubble.assistant(
                          text,
                        ),
                        Summary(:final text) => KolbiChatNote(text),
                        ChatTaskStatus() => widget.taskStatus(context, entry),
                      },
                    ),
                    ?widget.afterEntry?.call(entry),
                  ],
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
                    // Only as tall as the card, so it sits on the input row (owner web review 2026-11-30:
                    // without it the Align filled the slot and drew the card at its top).
                    child: ResponsiveBody(
                      shrinkHeight: true,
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

const _deleteEntry = '이 메시지 지우기';
const _deleteDay = '이 날짜 지우기';

/// A one-item menu sheet; true when its item was chosen.
Future<bool> _menu(BuildContext context, Key key, String label) async {
  final chosen = await showModalBottomSheet<bool>(
    context: context,
    builder: (context) => SafeArea(
      child: ListTile(
        key: key,
        leading: const Icon(Icons.delete_outline),
        title: Text(label),
        onTap: () => Navigator.of(context).pop(true),
      ),
    ),
  );
  return chosen ?? false;
}

// @MX:NOTE: [AUTO] The same delete is reached three ways — the ⋮ button, a long press and the screen reader's
// custom action — so none of them is the only path (SPEC-CHAT-004 REQ-011, four accessibility guidelines).
/// SPEC-CHAT-004 REQ-011: one history entry with its ⋮ menu, long press and custom action [이 메시지 지우기].
/// Pending cards never get one.
class ChatHistoryItem extends StatelessWidget {
  const ChatHistoryItem({
    super.key,
    required this.entry,
    required this.onDelete,
    required this.child,
  });

  final StoredChatEntry entry;
  final void Function(StoredChatEntry entry) onDelete;
  final Widget child;

  Future<void> _open(BuildContext context) async {
    if (await _menu(context, const Key('chat-entry-delete'), _deleteEntry)) {
      onDelete(entry);
    }
  }

  @override
  Widget build(BuildContext context) => Semantics(
    customSemanticsActions: {
      const CustomSemanticsAction(label: _deleteEntry): () => onDelete(entry),
    },
    // The screen reader uses the custom action instead of the long press.
    child: GestureDetector(
      excludeFromSemantics: true,
      onLongPress: () => _open(context),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(child: child),
          IconButton(
            key: Key('chat-entry-menu-${entry.id}'),
            tooltip: '메시지 메뉴',
            onPressed: () => _open(context),
            icon: const Icon(Icons.more_vert),
          ),
        ],
      ),
    ),
  );
}

/// SPEC-CHAT-004 REQ-012: "11월 29일 일요일" with its ⋮ menu and custom action [이 날짜 지우기].
class ChatDayHeader extends StatelessWidget {
  const ChatDayHeader({
    super.key,
    required this.day,
    required this.now,
    required this.onDelete,
  });

  final DateTime day;
  final DateTime now;
  final void Function(DateTime day) onDelete;

  String get _id =>
      '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';

  Future<void> _open(BuildContext context) async {
    if (await _menu(context, const Key('chat-day-delete'), _deleteDay)) {
      onDelete(day);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      key: Key('chat-day-$_id'),
      header: true,
      customSemanticsActions: {
        const CustomSemanticsAction(label: _deleteDay): () => onDelete(day),
      },
      child: Padding(
        padding: const EdgeInsets.only(top: AppSpace.sm),
        child: Row(
          children: [
            Expanded(
              child: Text(
                chatDayLabel(day, now),
                textAlign: TextAlign.center,
                style: theme.textTheme.labelLarge,
              ),
            ),
            IconButton(
              key: Key('chat-day-menu-$_id'),
              tooltip: '날짜 메뉴',
              onPressed: () => _open(context),
              icon: const Icon(Icons.more_vert),
            ),
          ],
        ),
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

  /// The status chip's words; null while nothing is going on, so only the orb shows (owner decision
  /// 2026-11-30).
  final String? statusLabel;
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
                  if (statusLabel case final label?)
                    Flexible(
                      child: Chip(
                        key: const Key('assistant-status-chip'),
                        label: Text(label),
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
