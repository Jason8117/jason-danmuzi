import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

/// SPEC-CHAT-002 REQ-008, design.md §4 (OD-2 (A)): a chat task's call text under its status card. On a call it
/// shows the last three lines and [전체 보기]; after the call it folds to "통화 글 보기 (N줄)"; while planning it
/// is not drawn. Drawn from the task snapshot only, never stored, and new lines are not announced.
class ChatCallTranscript extends StatefulWidget {
  const ChatCallTranscript({super.key, required this.task, this.trailing});

  final CallTask task;

  /// Drawn at the end of the bundle's button row while on a call ([통화 끊기]).
  final Widget? trailing;

  @override
  State<ChatCallTranscript> createState() => _ChatCallTranscriptState();
}

class _ChatCallTranscriptState extends State<ChatCallTranscript> {
  static const _lastLines = 3;

  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final task = widget.task;
    final live = task.status.isLiveCall;
    final entries = task.transcript;
    final ended =
        task.status == TaskStatus.summarizing || task.status.isTerminal;
    if (!live && !(ended && entries.isNotEmpty)) {
      return const SizedBox.shrink();
    }
    final id = task.id;
    final toggleKey = Key('chat-live-toggle-$id');
    final List<Widget> children;
    if (live) {
      final shown = _open || entries.length <= _lastLines
          ? entries
          : entries.sublist(entries.length - _lastLines);
      children = [
        if (shown.isNotEmpty)
          TranscriptView(
            entries: shown,
            calleeName: task.targetName,
            agentName: '콜비',
          ),
        Row(
          children: [
            if (entries.length > _lastLines)
              TextButton(
                key: toggleKey,
                onPressed: () => setState(() => _open = !_open),
                child: Text(_open ? '접기' : '전체 보기'),
              ),
            const Spacer(),
            ?widget.trailing,
          ],
        ),
      ];
    } else {
      children = [
        if (_open)
          TranscriptView(
            entries: entries,
            calleeName: task.targetName,
            agentName: '콜비',
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            key: toggleKey,
            onPressed: () => setState(() => _open = !_open),
            child: Text(_open ? '접기' : '통화 글 보기 (${entries.length}줄)'),
          ),
        ),
      ];
    }
    return Semantics(
      key: Key('chat-live-$id'),
      container: true,
      explicitChildNodes: true,
      label: '통화 글',
      child: Padding(
        padding: const EdgeInsets.only(left: AppSpace.lg, bottom: AppSpace.xs),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }
}
