import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_settings.dart';
import '../../shell/chat_cards.dart';

/// SPEC-CHAT-001 REQ-005 (OD-13): the requester's name, asked in the conversation instead of opening settings.
/// [저장하고 계속] stores the same keys as the settings form and continues with the same request.
class ChatProfileCard extends ConsumerStatefulWidget {
  const ChatProfileCard({
    super.key,
    required this.prompt,
    required this.callbacks,
    required this.onSaved,
  });

  final ProfilePrompt prompt;
  final ChatCardCallbacks callbacks;

  /// Called with the waiting request once the name is stored.
  final ValueChanged<String> onSaved;

  @override
  ConsumerState<ChatProfileCard> createState() => _ChatProfileCardState();
}

class _ChatProfileCardState extends ConsumerState<ChatProfileCard>
    implements ChatCardHandle {
  final _name = TextEditingController();
  final _callback = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    widget.callbacks.attach(this);
    widget.callbacks.claimFirstPresentation();
  }

  @override
  void dispose() {
    widget.callbacks.detach(this);
    _name.dispose();
    _callback.dispose();
    super.dispose();
  }

  bool get _canSave => !_saving && _name.text.trim().isNotEmpty;

  // REQ-014: saving the name never touches the trust notice (save() keeps it as it is).
  Future<void> _save() async {
    if (!_canSave) return;
    setState(() => _saving = true);
    final settings = ref.read(settingsProvider);
    await ref
        .read(settingsProvider.notifier)
        .save(
          settings.copyWith(
            requesterName: _name.text.trim(),
            callbackNumber: _callback.text.trim(),
          ),
        );
    final text = widget.prompt.text;
    widget.callbacks.resolve(summary: SummaryKind.profileSaved);
    widget.onSaved(text);
  }

  @override
  String? apply(ChatCommand command) {
    switch (command) {
      case ChatSave():
        if (_name.text.trim().isEmpty) return '이름을 먼저 적어 주세요';
        _save();
      case ChatCancel():
        widget.callbacks.cancelled();
      default:
        break;
    }
    return null;
  }

  @override
  void pause() {}

  @override
  void userActed() {}

  @override
  List<ChatCandidate>? get candidates => null;

  @override
  int get generation => 0;

  @override
  Widget build(BuildContext context) {
    return KolbiChatCard(
      key: const Key('chat-profile'),
      title: '전화할 때 상대에게 알려 드릴 이름을 먼저 알려 주세요',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('chat-profile-name'),
            controller: _name,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(labelText: '이름'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: AppSpace.sm),
          TextField(
            key: const Key('chat-profile-callback'),
            controller: _callback,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: '회신 번호(선택)'),
          ),
        ],
      ),
      actions: [
        FilledButton(
          key: const Key('chat-profile-save'),
          onPressed: _canSave ? _save : null,
          child: const Text('저장하고 계속'),
        ),
        TextButton(
          key: const Key('chat-profile-cancel'),
          onPressed: widget.callbacks.cancelled,
          child: const Text('취소'),
        ),
      ],
    );
  }
}
