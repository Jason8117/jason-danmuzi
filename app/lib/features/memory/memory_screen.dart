import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/memory/memory_store.dart';
import '../../shell/server_info.dart';
import '../../core/memory/memory_copy.dart';
import '../../core/memory/memory_edit_dialog.dart';

// @MX:NOTE: [AUTO] SPEC-MEM-001 design.md §5.3: the only place a fact is typed, edited or wiped by hand. Every change
// goes through the store (the sensitive rule and the limits again), so this screen can never save what the chat
// refuses. Without the server's `memory` feature it only lists (REQ-019, AC-019a).
// @MX:SPEC: SPEC-MEM-001 REQ-014, REQ-015
/// SPEC-MEM-001 REQ-014: "내 정보 > 기억".
class MemoryScreen extends ConsumerWidget {
  const MemoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(memoryProvider);
    final feature = ref.watch(memoryFeatureProvider);
    final controller = ref.read(memoryProvider.notifier);
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Scaffold(
      key: const Key('memory-screen'),
      appBar: AppBar(title: const Text('기억')),
      body: ResponsiveBody(
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            AppSpace.lg,
            AppSpace.md,
            AppSpace.lg,
            AppSpace.xl + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            if (!feature)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpace.md),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    memoryUnavailableLine,
                    key: const Key('memory-unavailable'),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ),
              ),
            SwitchListTile(
              key: const Key('memory-enabled'),
              contentPadding: EdgeInsets.zero,
              title: const Text('기억 쓰기'),
              subtitle: const Text('끄면 기억을 보내지도, 새로 기억하자고 하지도 않아요'),
              value: state.enabled,
              onChanged: feature ? controller.setEnabled : null,
            ),
            const SizedBox(height: AppSpace.sm),
            Text(
              memorySearchNote,
              key: const Key('memory-search-note'),
              style: muted,
            ),
            const SizedBox(height: AppSpace.md),
            if (state.items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpace.lg),
                child: Text(
                  memoryEmptyLine,
                  key: const Key('memory-empty'),
                  style: theme.textTheme.bodyMedium,
                ),
              )
            else
              for (final category in MemoryCategory.values)
                if (state.inCategory(category) case final items
                    when items.isNotEmpty)
                  _CategoryCard(
                    category: category,
                    items: items,
                    editable: feature,
                  ),
            const SizedBox(height: AppSpace.sm),
            if (feature)
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  key: const Key('memory-add'),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('직접 더하기'),
                  onPressed: () => _add(context, ref),
                ),
              ),
            const SizedBox(height: AppSpace.lg),
            Text(memoryStaysLine, style: muted),
            if (feature && state.items.isNotEmpty) ...[
              const SizedBox(height: AppSpace.md),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  key: const Key('memory-clear-all'),
                  style: TextButton.styleFrom(
                    foregroundColor: theme.colorScheme.error,
                  ),
                  onPressed: () => _clearAll(context, ref),
                  child: const Text('모든 기억 지우기'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final edit = await showMemoryEditDialog(context, title: '기억 더하기');
    if (edit == null) return;
    final change = ref
        .read(memoryProvider.notifier)
        .add(edit.category, edit.text);
    if (change case MemoryRejected(:final reason)) {
      messenger?.showSnackBar(
        SnackBar(content: Text(memoryRejectionLine(reason))),
      );
    }
  }

  Future<void> _clearAll(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(memoryClearAllTitle),
        content: const Text(memoryClearAllMessage),
        actions: [
          TextButton(
            key: const Key('memory-clear-cancel'),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('취소'),
          ),
          FilledButton(
            key: const Key('memory-clear-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('모두 지우기'),
          ),
        ],
      ),
    );
    if (ok == true) ref.read(memoryProvider.notifier).clear();
  }
}

class _CategoryCard extends ConsumerWidget {
  const _CategoryCard({
    required this.category,
    required this.items,
    required this.editable,
  });

  final MemoryCategory category;
  final List<MemoryItem> items;
  final bool editable;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Padding(
      key: Key('memory-category-${category.wire}'),
      padding: const EdgeInsets.only(bottom: AppSpace.md),
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(category.label, style: theme.textTheme.titleSmall),
              ),
              for (final item in items)
                _ItemRow(item: item, editable: editable),
            ],
          ),
        ),
      ),
    );
  }
}

class _ItemRow extends ConsumerWidget {
  const _ItemRow({required this.item, required this.editable});

  final MemoryItem item;
  final bool editable;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Padding(
      key: Key('memory-item-${item.id}'),
      padding: const EdgeInsets.only(top: AppSpace.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(item.text, style: theme.textTheme.bodyMedium),
          Text(
            memoryMetaLine(item),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (editable)
            Wrap(
              spacing: AppSpace.sm,
              children: [
                TextButton(
                  key: Key('memory-edit-${item.id}'),
                  onPressed: () => _edit(context, ref),
                  child: Semantics(
                    label: '${item.text} 고치기',
                    excludeSemantics: true,
                    child: const Text('고치기'),
                  ),
                ),
                TextButton(
                  key: Key('memory-delete-${item.id}'),
                  onPressed: () =>
                      ref.read(memoryProvider.notifier).remove(item.id),
                  child: Semantics(
                    label: '${item.text} 지우기',
                    excludeSemantics: true,
                    child: const Text('지우기'),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Future<void> _edit(BuildContext context, WidgetRef ref) async {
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
