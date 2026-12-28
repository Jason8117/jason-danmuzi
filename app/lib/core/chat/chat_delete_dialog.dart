import 'package:material_ui/material_ui.dart';

/// The title of the "모두 지우기" confirmation (settings and the conversation menu, SPEC-CHAT-004 REQ-010).
const chatClearAllTitle = '대화 기록을 모두 지울까요?';

/// The body of the "모두 지우기" confirmation. SPEC-MEM-001 REQ-007 (AC-007b): toward a server that lists
/// `conversation_context`, it also says what stays — saved memories, and the context sent along with a run.
String chatClearAllMessage({required bool conversationContext}) => [
  '이 기기에 남은 AI 비서와의 대화가 모두 지워져요. 업무와 설정은 그대로예요.',
  if (conversationContext) ...[chatClearMemoryStays, chatClearRunContextStays],
].join('\n');

const chatClearMemoryStays = '기억은 남아요.';
const chatClearRunContextStays = '할 일에 함께 보낸 대화 내용은 할 일 기록을 지울 때 지워져요.';

/// SPEC-CHAT-004 REQ-010 / REQ-012: the confirmation before a history delete; true only for [지우기]. A route,
/// so a countdown under it pauses (SPEC-CHAT-001 REQ-010).
Future<bool> confirmChatDelete(
  BuildContext context, {
  required String title,
  String? message,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: message == null ? null : Text(message),
      actions: [
        TextButton(
          key: const Key('chat-delete-cancel'),
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('취소'),
        ),
        TextButton(
          key: const Key('chat-delete-confirm'),
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('지우기'),
        ),
      ],
    ),
  );
  return ok ?? false;
}
