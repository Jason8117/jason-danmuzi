import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

// SPEC-SRV-002 REQ-019: "첨부에서 읽은 내용" under the attachment bubble. The summaries are the stored (masked)
// reading; the phone, date and amount chips come only from the server answer held in screen memory, so after a
// restart the block shows without chips (OD-11 (A)).

class AttachmentReadingBlock extends StatelessWidget {
  const AttachmentReadingBlock({super.key, required this.entry, this.read});

  final AttachmentReading entry;

  /// The server's answer for this reading, while the screen still holds it.
  final AttachmentReadResult? read;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final chips = [
      for (final item in read?.items ?? const <AttachmentReadItem>[]) ...[
        for (final phone in item.phones) ('전화', phone),
        for (final date in item.dates) ('날짜', date),
        for (final amount in item.amounts) ('금액', amount),
      ],
    ];
    return Semantics(
      container: true,
      label: '첨부에서 읽은 내용',
      child: AppCard(
        key: Key('chat-attachment-reading-${entry.id}'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('첨부에서 읽은 내용', style: theme.textTheme.titleSmall),
            const SizedBox(height: AppSpace.xs),
            if (entry.items.isEmpty)
              Text(entry.combined, style: theme.textTheme.bodyMedium)
            else
              for (final item in entry.items)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpace.xs),
                  child: Text(
                    '${item.kind == 'pdf' ? 'PDF' : '사진'} ${item.index + 1}: ${item.summary}',
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
            if (read?.notice case final notice?)
              Text(notice, style: theme.textTheme.labelSmall),
            if (chips.isNotEmpty) ...[
              const SizedBox(height: AppSpace.xs),
              Wrap(
                spacing: AppSpace.xs,
                runSpacing: AppSpace.xs,
                children: [
                  for (final (i, (label, value)) in chips.indexed)
                    Chip(
                      key: Key('chat-attachment-chip-$i'),
                      label: Text('$label $value'),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
