import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

/// What the dialog returns.
typedef MemoryEdit = ({String text, MemoryCategory category});

/// SPEC-MEM-001 design.md §5.3: [고치기] and [+ 직접 더하기] — the fact and its category. Null when cancelled.
/// The store checks the text again (REQ-013); the dialog only keeps it within [memoryTextChars].
Future<MemoryEdit?> showMemoryEditDialog(
  BuildContext context, {
  String text = '',
  MemoryCategory category = MemoryCategory.about_me,
  required String title,
}) => showDialog<MemoryEdit>(
  context: context,
  builder: (context) =>
      _MemoryEditDialog(text: text, category: category, title: title),
);

class _MemoryEditDialog extends StatefulWidget {
  const _MemoryEditDialog({
    required this.text,
    required this.category,
    required this.title,
  });

  final String text;
  final MemoryCategory category;
  final String title;

  @override
  State<_MemoryEditDialog> createState() => _MemoryEditDialogState();
}

class _MemoryEditDialogState extends State<_MemoryEditDialog> {
  late final _text = TextEditingController(text: widget.text);
  late MemoryCategory _category = widget.category;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _done() =>
      Navigator.of(context).pop((text: _text.text.trim(), category: _category));

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('memory-edit-text'),
          controller: _text,
          autofocus: true,
          maxLines: 3,
          minLines: 1,
          inputFormatters: [CodePointLengthLimitingFormatter(memoryTextChars)],
          decoration: const InputDecoration(
            labelText: '기억할 내용',
            hintText: '예: 창가 자리를 좋아함',
          ),
          onSubmitted: (_) => _done(),
        ),
        const SizedBox(height: AppSpace.md),
        Wrap(
          spacing: AppSpace.sm,
          runSpacing: AppSpace.xs,
          children: [
            for (final c in MemoryCategory.values)
              ChoiceChip(
                key: Key('memory-edit-category-${c.wire}'),
                label: Text(c.label),
                selected: _category == c,
                onSelected: (_) => setState(() => _category = c),
              ),
          ],
        ),
      ],
    ),
    actions: [
      TextButton(
        key: const Key('memory-edit-cancel'),
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('취소'),
      ),
      FilledButton(
        key: const Key('memory-edit-save'),
        onPressed: _done,
        child: const Text('저장'),
      ),
    ],
  );
}
