import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/memory/memory_store.dart';
import '../../shell/routes.dart';
import '../../core/memory/memory_copy.dart';
import '../../core/memory/memory_edit_dialog.dart';

/// SPEC-MEM-001 design.md §5.2: a memory line in the conversation, as an assistant bubble with its buttons. A
/// read-back follows the stored fact (an edit shows the new words, a deleted fact shows "지운 기억이에요").
/// [onSave] is [기억하기] on a suggestion; it is apart from the errand card (no extra confirm step, OD-3 (A)).
class MemoryNoteLine extends ConsumerWidget {
  const MemoryNoteLine({super.key, required this.note, required this.onSave});

  final MemoryNote note;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final memory = ref.watch(memoryProvider);
    final saved = note.memoryId == null ? null : memory.byId(note.memoryId!);
    void openScreen() => GoRouter.of(context).pushNamed(RouteNames.memory);
    final (String text, List<Widget> buttons) = switch (note.note) {
      MemoryNoteKind.saved when saved == null => (memoryDeletedLine, const []),
      MemoryNoteKind.saved => (
        memorySavedLine(saved!.text),
        [
          OutlinedButton(
            key: Key('memory-note-edit-${note.id}'),
            onPressed: () => _edit(context, ref, saved),
            child: const Text('고치기'),
          ),
          TextButton(
            key: Key('memory-note-delete-${note.id}'),
            onPressed: () => ref.read(memoryProvider.notifier).remove(saved.id),
            child: const Text('지우기'),
          ),
        ],
      ),
      MemoryNoteKind.suggested => (
        memorySuggestLine(note.text),
        [
          OutlinedButton(
            key: Key('memory-note-save-${note.id}'),
            onPressed: memory.enabled ? onSave : null,
            child: const Text('기억하기'),
          ),
        ],
      ),
      MemoryNoteKind.refused => (memoryRefusedLine, const []),
      MemoryNoteKind.full => (memoryFullLine, [_openButton(openScreen)]),
      MemoryNoteKind.off => (memoryOffLine, [_openButton(openScreen)]),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        KolbiChatBubble.assistant(text),
        if (buttons.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.xs),
            child: Wrap(
              spacing: AppSpace.sm,
              runSpacing: AppSpace.xs,
              children: buttons,
            ),
          ),
      ],
    );
  }

  Widget _openButton(VoidCallback open) => OutlinedButton(
    key: Key('memory-note-open-${note.id}'),
    onPressed: open,
    child: const Text('기억 화면 열기'),
  );

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref,
    MemoryItem item,
  ) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final edit = await showMemoryEditDialog(
      context,
      title: '기억 고치기',
      text: item.text,
      category: item.category,
    );
    if (edit == null) return;
    final change = ref
        .read(memoryProvider.notifier)
        .update(item.id, text: edit.text, category: edit.category);
    if (change case MemoryRejected(:final reason)) {
      messenger?.showSnackBar(
        SnackBar(content: Text(memoryRejectionLine(reason))),
      );
    }
  }
}
