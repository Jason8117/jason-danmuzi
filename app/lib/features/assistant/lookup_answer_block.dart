import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

// SPEC-INTENT-001 REQ-018, REQ-019, REQ-024 (design.md §5.2): the answer block, the same line card as a result
// block. It reads no words: candidates, sources, the notice and the chips all come from the server's answer.

/// How many source links show unfolded under the answer (REQ-018).
const lookupShownSources = 3;

class LookupAnswerBlock extends StatefulWidget {
  const LookupAnswerBlock({
    super.key,
    required this.result,
    required this.onAction,
    required this.onPhone,
    required this.onOpenLink,
    this.memoryLines = const [],
  });

  final LookupResult result;

  /// SPEC-MEM-001 OD-10 (A): one "기억" line per saved fact the search query used (AC-015e).
  final List<String> memoryLines;

  /// A follow-up chip: [전화로 물어보기], [지도] or [예약 전화] for its candidate.
  final void Function(LookupActionKind kind, LookupCandidate candidate)
  onAction;

  /// A candidate's number chip: the same confirm card as [전화로 물어보기] (REQ-024).
  final void Function(LookupCandidate candidate) onPhone;
  final void Function(String url) onOpenLink;

  @override
  State<LookupAnswerBlock> createState() => _LookupAnswerBlockState();
}

class _LookupAnswerBlockState extends State<LookupAnswerBlock> {
  bool _allSources = false;

  static String _chipLabel(LookupActionKind kind) => switch (kind) {
    LookupActionKind.callAsk => '전화로 물어보기',
    LookupActionKind.openMap => '지도',
    LookupActionKind.bookingCall => '예약 전화',
  };

  static String _chipSemantics(LookupActionKind kind, String name) =>
      switch (kind) {
        LookupActionKind.callAsk => '$name 전화로 물어보기',
        LookupActionKind.openMap => '$name 지도에서 보기',
        LookupActionKind.bookingCall => '$name 예약 전화',
      };

  Widget _link(LookupSource source, {Key? key}) => Semantics(
    link: true,
    label:
        '출처 ${source.title.isEmpty ? source.domain : source.title}, ${source.domain}',
    excludeSemantics: true,
    child: InkWell(
      key: key ?? Key('lookup-source-${source.domain}'),
      onTap: () => widget.onOpenLink(source.url),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text.rich(
            TextSpan(
              children: [
                if (source.title.isNotEmpty)
                  TextSpan(text: '${source.title} · '),
                TextSpan(
                  text: source.domain,
                  style: const TextStyle(decoration: TextDecoration.underline),
                ),
              ],
            ),
            style: TextStyle(color: Theme.of(context).colorScheme.primary),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final r = widget.result;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final shown = _allSources
        ? r.sources
        : r.sources.take(lookupShownSources).toList();
    final more = r.sources.length - shown.length;
    return AppCard(
      key: const Key('lookup-answer-block'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (r.answer.isNotEmpty)
            Text(r.answer, style: theme.textTheme.bodyLarge),
          if (r.noSource) ...[
            const SizedBox(height: AppSpace.xs),
            Text('출처를 찾지 못한 답이에요', style: muted),
          ],
          if (widget.memoryLines.isNotEmpty) ...[
            const SizedBox(height: AppSpace.sm),
            KolbiMemoryLines(widget.memoryLines),
          ],
          for (final (i, c) in r.candidates.indexed) ...[
            const SizedBox(height: AppSpace.sm),
            Column(
              key: Key('lookup-candidate-$i'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(c.name, style: theme.textTheme.titleSmall),
                if (c.address case final address?) Text(address, style: muted),
                Wrap(
                  spacing: AppSpace.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (c.phone case final phone?)
                      ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: ActionChip(
                          key: Key('lookup-candidate-phone-$i'),
                          avatar: const Icon(Icons.call_outlined, size: 18),
                          label: Text(phone),
                          tooltip: '${c.name} 전화로 물어보기',
                          onPressed: () => widget.onPhone(c),
                        ),
                      ),
                    if (r.firstSourceOf(c) case final source?)
                      _link(source, key: Key('lookup-candidate-source-$i')),
                  ],
                ),
              ],
            ),
          ],
          if (shown.isNotEmpty) ...[
            const SizedBox(height: AppSpace.sm),
            Text('출처', style: muted),
            for (final source in shown) _link(source),
            if (more > 0)
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: TextButton(
                  key: const Key('lookup-more-sources'),
                  onPressed: () => setState(() => _allSources = true),
                  child: Text('출처 $more곳 더'),
                ),
              ),
          ],
          if (r.notice case final notice?) ...[
            const SizedBox(height: AppSpace.sm),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline, size: 18, color: muted?.color),
                const SizedBox(width: AppSpace.xs),
                Expanded(child: Text(notice.text, style: muted)),
              ],
            ),
          ],
          if (r.nextActions.isNotEmpty) ...[
            const SizedBox(height: AppSpace.sm),
            Wrap(
              spacing: AppSpace.sm,
              runSpacing: AppSpace.sm,
              children: [
                for (final (i, action) in r.nextActions.take(3).indexed)
                  if (r.candidates[action.candidate] case final c)
                    Semantics(
                      button: true,
                      label: _chipSemantics(action.kind, c.name),
                      excludeSemantics: true,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: ActionChip(
                          key: Key('lookup-action-$i'),
                          label: Text(
                            action.kind == LookupActionKind.callAsk
                                ? '${c.name} ${_chipLabel(action.kind)}'
                                : _chipLabel(action.kind),
                          ),
                          onPressed: () => widget.onAction(action.kind, c),
                        ),
                      ),
                    ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
