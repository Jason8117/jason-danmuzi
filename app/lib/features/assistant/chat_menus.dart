import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:kolbi_core/kolbi_core.dart' show ChatEntity, ChatEntityKind;
import 'package:kolbi_ui/kolbi_ui.dart';

import '../../shell/chat_cards.dart' show ChatLocationPort, ChatLocationState;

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

/// design.md §12: a row of the connections sheet that is not ready yet.
typedef _Soon = ({String key, String name, IconData icon});

const _device = <_Soon>[
  (key: 'contacts', name: '연락처', icon: Icons.person_outline),
  (key: 'calendar', name: '캘린더', icon: Icons.calendar_today_outlined),
  (key: 'mail', name: '메일', icon: Icons.mail_outline),
  (key: 'maps', name: '지도', icon: Icons.map_outlined),
];

const _google = <_Soon>[
  (key: 'google-calendar', name: '구글 캘린더', icon: Icons.event_outlined),
  (key: 'gmail', name: 'Gmail', icon: Icons.alternate_email),
  (key: 'google-maps', name: '구글 지도', icon: Icons.place_outlined),
];

/// SPEC-CHAT-005 REQ-025: the connections sheet. Location is the one real row (read once, never asked);
/// the seven others are folded under "곧 연결할 수 있어요 (7)" and do nothing. Nothing is stored or sent.
Future<void> showChatConnectionsSheet(
  BuildContext context,
  ChatLocationPort location,
) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  builder: (context) => _ConnectionsSheet(location: location),
);

class _ConnectionsSheet extends StatefulWidget {
  const _ConnectionsSheet({required this.location});

  final ChatLocationPort location;

  @override
  State<_ConnectionsSheet> createState() => _ConnectionsSheetState();
}

class _ConnectionsSheetState extends State<_ConnectionsSheet> {
  late final Future<ChatLocationState> _state = widget.location.state();
  bool _open = false;

  Widget _soon(BuildContext context, _Soon row) => Semantics(
    label: '${row.name}, 준비 중',
    excludeSemantics: true,
    child: ListTile(
      key: Key('chat-connection-${row.key}'),
      enabled: false,
      leading: Icon(row.icon),
      title: Text(row.name),
      trailing: const Text('준비 중'),
    ),
  );

  Widget _group(BuildContext context, String label) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpace.lg,
      AppSpace.sm,
      AppSpace.lg,
      AppSpace.xs,
    ),
    child: Text(
      label,
      style: Theme.of(context).textTheme.labelLarge
          ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        child: Column(
          key: const Key('chat-connections-sheet'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpace.lg),
              child: Text('앱·서비스 연결', style: theme.textTheme.titleMedium),
            ),
            FutureBuilder<ChatLocationState>(
              future: _state,
              builder: (context, snapshot) {
                final state = snapshot.data;
                return ListTile(
                  key: const Key('chat-connection-location'),
                  leading: const Icon(Icons.location_on_outlined),
                  title: const Text('위치'),
                  subtitle: switch (state) {
                    null => const Align(
                      alignment: Alignment.centerLeft,
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                    ChatLocationState.on => const Text('켜짐 · 근처 가게 찾기에 써요'),
                    ChatLocationState.ask => const Text('근처 가게를 찾을 때 물어봐요'),
                    ChatLocationState.off => const Text('꺼짐'),
                    ChatLocationState.unavailable => const Text('지금은 쓸 수 없어요'),
                  },
                  trailing: state == ChatLocationState.off
                      ? TextButton(
                          key: const Key('chat-connection-location-settings'),
                          onPressed: widget.location.openSettings,
                          child: const Text('설정 열기'),
                        )
                      : null,
                );
              },
            ),
            // Read like an expansion tile: the screen reader hears whether it is open.
            Semantics(
              expanded: _open,
              child: ListTile(
                key: const Key('chat-connections-soon'),
                title: const Text('곧 연결할 수 있어요 (7)'),
                trailing: Icon(_open ? Icons.expand_less : Icons.expand_more),
                onTap: () => setState(() => _open = !_open),
              ),
            ),
            if (_open) ...[
              _group(context, '기기'),
              for (final row in _device) _soon(context, row),
              _group(context, 'Google'),
              for (final row in _google) _soon(context, row),
            ],
            Padding(
              padding: const EdgeInsets.all(AppSpace.lg),
              child: Text(
                '연결하지 않은 앱의 정보는 읽지 않아요',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
