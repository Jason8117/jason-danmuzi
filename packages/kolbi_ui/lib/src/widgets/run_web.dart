import 'package:kolbi_core/kolbi_core.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

// SPEC-WEB-001 design.md §8 (REQ-019, REQ-020, REQ-025): the web parts of the run card — a read line that shows its
// full address on tap, the comparison table, the sources — and the text evidence view. Pure widgets: a link is a
// callback with an address that already passed runOpenableLink; nothing opens from here.

/// A read step's line; a tap shows the full address under it (design §8).
class RunWebStepLine extends StatefulWidget {
  const RunWebStepLine({super.key, required this.step});
  final RunStep step;

  @override
  State<RunWebStepLine> createState() => _RunWebStepLineState();
}

class _RunWebStepLineState extends State<RunWebStepLine> {
  var _open = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final url = widget.step.url;
    final line = Text(
      runWebStepLine(widget.step),
      style: theme.textTheme.bodyMedium,
    );
    if (url == null) return line;
    return Semantics(
      button: true,
      hint: '전체 주소 보기',
      child: InkWell(
        onTap: () => setState(() => _open = !_open),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            line,
            if (_open)
              Text(
                url,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The comparison table as stacked rows (no fixed column widths, so large text never overflows): each row's label
/// and source host, then one line per column with its check mark (D-13: icon + words + color).
class RunComparisonView extends StatelessWidget {
  const RunComparisonView({super.key, required this.table});
  final RunComparison table;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(table.title, style: theme.textTheme.titleSmall),
        ),
        for (final row in table.rows)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  row.label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (row.host case final host?) Text(host, style: muted),
                for (final (i, cell) in row.cells.indexed)
                  if (i < table.columns.length)
                    _CellLine(table.columns[i], cell),
              ],
            ),
          ),
        if (table.bestLine case final best?)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.sm),
            child: Text(
              best,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
      ],
    );
  }
}

class _CellLine extends StatelessWidget {
  const _CellLine(this.column, this.cell);
  final String column;
  final RunCell cell;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final small = theme.textTheme.bodySmall;
    final unverified = cell.check == RunCellCheck.unverified;
    final color = unverified
        ? theme.colorScheme.error
        : theme.colorScheme.onSurfaceVariant;
    return Wrap(
      spacing: AppSpace.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('$column: ${cell.text}', style: theme.textTheme.bodyMedium),
        if (unverified) ...[
          Icon(Icons.help_outline, size: 16, color: color),
          Text('확인 못 함', style: small?.copyWith(color: color)),
        ] else if (cell.check == RunCellCheck.verified) ...[
          Icon(Icons.check_circle_outline, size: 16, color: color),
          Text(
            cell.searchBasis ? '검색 결과 기준' : '확인함',
            style: small?.copyWith(color: color),
          ),
        ],
      ],
    );
  }
}

/// The sources a result used: five open, the rest behind one button. Only https links are tappable (AC-020a).
class RunSourcesView extends StatefulWidget {
  const RunSourcesView({super.key, required this.sources, this.onOpenLink});
  final List<RunSource> sources;
  final ValueChanged<String>? onOpenLink;

  @override
  State<RunSourcesView> createState() => _RunSourcesViewState();
}

class _RunSourcesViewState extends State<RunSourcesView> {
  static const _shown = 5;
  var _all = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sources = widget.sources;
    final visible = _all ? sources : sources.take(_shown).toList();
    final rest = sources.length - _shown;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text('출처', style: theme.textTheme.titleSmall),
        ),
        for (final s in visible) _link(theme, s),
        if (!_all && rest > 0)
          TextButton(
            onPressed: () => setState(() => _all = true),
            child: Text('출처 $rest곳 더 보기'),
          ),
      ],
    );
  }

  Widget _link(ThemeData theme, RunSource source) {
    final label = source.kind == null
        ? source.where
        : '${source.where} · ${source.kind!.label}';
    final open = widget.onOpenLink;
    final link = runOpenableLink(source.where);
    if (open == null || link == null) {
      return Text(label, style: theme.textTheme.bodyMedium);
    }
    return Semantics(
      link: true,
      child: InkWell(
        onTap: () => open(link),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: kMinTapTarget),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.primary,
                decoration: TextDecoration.underline,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// [기록 보기]의 글 증거 (AC-019c): the address and the time on top, then the page text, scrolling and following
/// the text size.
class RunTextEvidenceView extends StatelessWidget {
  const RunTextEvidenceView({super.key, required this.evidence});
  final RunTextEvidence evidence;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final at = evidence.fetchedAt;
    return Semantics(
      label: '읽은 글',
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (evidence.where case final where?)
              Text(where, style: theme.textTheme.titleSmall),
            if (at != null) Text('읽은 시각 ${chatClockLabel(at)}', style: muted),
            const SizedBox(height: AppSpace.sm),
            Text(evidence.body, style: theme.textTheme.bodyMedium),
          ],
        ),
      ),
    );
  }
}
