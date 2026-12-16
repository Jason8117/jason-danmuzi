import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:kolbi_core/kolbi_core.dart' show ChatEntity, ChatEntityKind;
import 'package:kolbi_ui/kolbi_ui.dart';

import '../../shell/connections_list.dart';

import 'package:material_ui/material_ui.dart';

// SPEC-CHAT-005 design.md §3.1, §6.3, §10, §12: the conversation's bottom sheets in one place — the entry and
// day menus, the [+] sheet, the menu pill's sheet, the chip sheet and the connections sheet.

const chatCopyLabel = '복사';
const chatDeleteEntryLabel = '이 메시지 지우기';
const chatDeleteDayLabel = '이 날짜 지우기';

/// What an entry's menu returned.
enum ChatEntryAction { copy, delete }

/// The entry menu: [복사] (only when [canCopy]) and [이 메시지 지우기].
Future<ChatEntryAction?> showChatEntryMenu(
  BuildContext context, {
  required bool canCopy,
}) => showModalBottomSheet<ChatEntryAction>(
  useRootNavigator: true,
  context: context,
  builder: (context) => SafeArea(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (canCopy)
          ListTile(
            key: const Key('chat-entry-copy'),
            leading: const Icon(Icons.copy_rounded),
            title: const Text(chatCopyLabel),
            onTap: () => Navigator.of(context).pop(ChatEntryAction.copy),
          ),
        ListTile(
          key: const Key('chat-entry-delete'),
          leading: const Icon(Icons.delete_outline),
          title: const Text(chatDeleteEntryLabel),
          onTap: () => Navigator.of(context).pop(ChatEntryAction.delete),
        ),
      ],
    ),
  ),
);

/// The day header's menu; true for [이 날짜 지우기].
Future<bool> showChatDayMenu(BuildContext context) async =>
    await showModalBottomSheet<bool>(
      useRootNavigator: true,
      context: context,
      builder: (context) => SafeArea(
        child: ListTile(
          key: const Key('chat-day-delete'),
          leading: const Icon(Icons.delete_outline),
          title: const Text(chatDeleteDayLabel),
          onTap: () => Navigator.of(context).pop(true),
        ),
      ),
    ) ??
    false;

/// Copies [text] and says so.
Future<void> copyChatText(BuildContext context, String text) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  await Clipboard.setData(ClipboardData(text: text));
  messenger?.showSnackBar(const SnackBar(content: Text('복사했어요')));
}

/// What the [+] sheet returned.
enum ChatPlusAction { media, camera, file, connections }

/// design.md §10: [사진·동영상], [카메라] (only when [canUseCamera]), [파일], [앱·서비스 연결].
Future<ChatPlusAction?> showChatPlusSheet(
  BuildContext context, {
  required bool canUseCamera,
}) => showModalBottomSheet<ChatPlusAction>(
  useRootNavigator: true,
  context: context,
  isScrollControlled: true,
  builder: (context) {
    Widget item(Key key, IconData icon, String label, ChatPlusAction action) =>
        ListTile(
          key: key,
          leading: Icon(icon),
          title: Text(label),
          onTap: () => Navigator.of(context).pop(action),
        );
    return SafeArea(
      child: SingleChildScrollView(
        child: Column(
          key: const Key('chat-plus-sheet'),
          mainAxisSize: MainAxisSize.min,
          children: [
            item(
              const Key('chat-attach-media'),
              Icons.photo_library_outlined,
              '사진·동영상',
              ChatPlusAction.media,
            ),
            if (canUseCamera)
              item(
                const Key('chat-attach-camera'),
                Icons.photo_camera_outlined,
                '카메라',
                ChatPlusAction.camera,
              ),
            item(
              const Key('chat-attach-file'),
              Icons.insert_drive_file_outlined,
              '파일',
              ChatPlusAction.file,
            ),
            item(
              const Key('chat-attach-connections'),
              Icons.hub_outlined,
              '앱·서비스 연결',
              ChatPlusAction.connections,
            ),
          ],
        ),
      ),
    );
  },
);

/// What the menu pill's sheet returned.
enum ChatMenuAction { settings, clearAll }

/// design.md §3.1: [비서 설정] and [대화 모두 지우기].
Future<ChatMenuAction?> showChatMenuSheet(BuildContext context) =>
    showModalBottomSheet<ChatMenuAction>(
      useRootNavigator: true,
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const Key('chat-open-settings'),
              leading: const Icon(Icons.tune_rounded),
              title: const Text('비서 설정'),
              onTap: () => Navigator.of(context).pop(ChatMenuAction.settings),
            ),
            ListTile(
              key: const Key('chat-clear-all'),
              leading: const Icon(Icons.delete_sweep_outlined),
              title: const Text('대화 모두 지우기'),
              onTap: () => Navigator.of(context).pop(ChatMenuAction.clearAll),
            ),
          ],
        ),
      ),
    );

/// Shown between bubbles more than an hour apart ("오후 2:23").
class ChatTimeDividerLine extends StatelessWidget {
  const ChatTimeDividerLine(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// What a chip's sheet returned.
enum ChatTokenAction { copy, call }

/// design.md §6.3: [복사] for every chip, and [콜비에게 이 번호로 전화 부탁] for a phone number.
Future<ChatTokenAction?> showChatTokenSheet(
  BuildContext context,
  ChatEntity entity,
) => showModalBottomSheet<ChatTokenAction>(
  useRootNavigator: true,
  context: context,
  builder: (context) => SafeArea(
    child: Column(
      key: const Key('chat-token-sheet'),
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(
          key: const Key('chat-token-copy'),
          leading: const Icon(Icons.copy_rounded),
          title: const Text(chatCopyLabel),
          subtitle: Text(entity.value),
          onTap: () => Navigator.of(context).pop(ChatTokenAction.copy),
        ),
        if (entity.kind == ChatEntityKind.phone)
          ListTile(
            key: const Key('chat-token-call'),
            leading: const Icon(Icons.call_rounded),
            title: const Text('콜비에게 이 번호로 전화 부탁'),
            onTap: () => Navigator.of(context).pop(ChatTokenAction.call),
          ),
      ],
    ),
  ),
);

/// SPEC-CHAT-005 REQ-025 → SPEC-INTG-001 REQ-002: the connections sheet now shows the shell's connections list
/// (the same one as "내 정보 → 연결 앱 · 스킬"). Opening it asks nothing: the location row only reads the state.
Future<void> showChatConnectionsSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      useRootNavigator: true,
      context: context,
      isScrollControlled: true,
      // SPEC-INTG-002: with the Microsoft group the list can outgrow the screen; the sheet stops short of the top
      // so the scrim above it still closes it.
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.85,
      ),
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            key: const Key('chat-connections-sheet'),
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.all(AppSpace.lg),
                child: Text(
                  '앱·서비스 연결',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              const ConnectionsList(),
            ],
          ),
        ),
      ),
    );
