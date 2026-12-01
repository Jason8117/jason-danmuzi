import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

/// SPEC-CHAT-002 REQ-008, design.md §4 (OD-2 (A)): a chat task's call text under its status card. On a call it
/// shows the last three lines and [전체 보기]; after the call it folds to "통화 글 보기 (N줄)"; while planning it
/// is not drawn. Drawn from the task snapshot only, never stored, and new lines are not announced.
///
/// SPEC-CHAT-005 design.md §4.3: drawn inside the task card, on a darker panel with a fade at its top when lines
/// are hidden; [lineBuilder] draws each line's words (chips), the rules above stay as they were.
class ChatCallTranscript extends StatefulWidget {
  const ChatCallTranscript({
    super.key,
    required this.task,
    this.trailing,
    this.lineBuilder,
  });

  final CallTask task;

  /// Passed to [TranscriptView.lineBuilder].
  final Widget Function(
    BuildContext context,
    TranscriptEntry entry,
    TextStyle? style,
  )?
  lineBuilder;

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
      final view = TranscriptView(
        entries: shown,
        calleeName: task.targetName,
        agentName: '콜비',
        lineBuilder: widget.lineBuilder,
      );
      children = [
        if (shown.isNotEmpty)
          _Panel(
            // Lines are hidden above: the top of the panel fades out.
            faded: shown.length < entries.length,
            child: view,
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
          _Panel(
            faded: false,
            child: TranscriptView(
              entries: entries,
              calleeName: task.targetName,
              agentName: '콜비',
              lineBuilder: widget.lineBuilder,
            ),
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
        padding: const EdgeInsets.only(top: AppSpace.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }
}

/// The in-card window: a darker panel, its top 24 fading when [faded] (design.md §4.3).
class _Panel extends StatelessWidget {
  const _Panel({required this.faded, required this.child});

  final bool faded;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final panel = DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      // The fading band is kept free of words, so every shown line stays fully readable.
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpace.sm,
          faded ? 24 : AppSpace.sm,
          AppSpace.sm,
          AppSpace.sm,
        ),
        child: child,
      ),
    );
    if (!faded) return panel;
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: const [Color(0x00000000), Color(0xFF000000)],
        stops: [0, (24 / bounds.height).clamp(0, 1).toDouble()],
      ).createShader(bounds),
      child: panel,
    );
  }
}
