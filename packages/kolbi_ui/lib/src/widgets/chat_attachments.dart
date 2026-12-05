import 'dart:typed_data';

import 'package:kolbi_core/kolbi_core.dart' show AttachmentKind;
import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

// SPEC-CHAT-005 design.md §11.2: attachments in the preview strip above the input and in the user's bubble.

/// The words under a preview strip and an attachment bubble.
const kAttachmentNotice = 'AI는 아직 첨부를 읽지 못해요';

/// SPEC-SRV-002 REQ-023: the notice when the server reads attachments and the user agreed.
const kAttachmentReadNotice = '보내면 AI가 사진·PDF를 읽어요';

/// One attachment as drawn: [size] is already a label ("3.4MB"); [bytes] draws an image; [missing] means
/// the file is not on this device.
@immutable
class KolbiAttachmentView {
  const KolbiAttachmentView({
    required this.kind,
    required this.name,
    required this.size,
    this.bytes,
    this.missing = false,
  });

  final AttachmentKind kind;
  final String name;
  final String size;
  final Uint8List? bytes;
  final bool missing;
}

/// A 64x64 picture or video tile, or a file row (Periwinkle/Midnight like the user's bubble).
class KolbiAttachmentTile extends StatelessWidget {
  const KolbiAttachmentTile(this.item, {super.key});

  final KolbiAttachmentView item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    if (item.kind == AttachmentKind.file || item.missing) {
      final background = dark ? AppColors.periwinkle : scheme.primaryContainer;
      final foreground = dark ? AppColors.midnight : scheme.onPrimaryContainer;
      return DecoratedBox(
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.md,
            vertical: AppSpace.sm,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                switch (item.kind) {
                  AttachmentKind.image => Icons.image_outlined,
                  AttachmentKind.video => Icons.videocam_outlined,
                  AttachmentKind.file => Icons.insert_drive_file_outlined,
                },
                size: 18,
                color: foreground,
              ),
              const SizedBox(width: AppSpace.xs),
              Flexible(
                child: Text(
                  '${item.name} · ${item.size}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: foreground,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    final picture = item.kind == AttachmentKind.image && item.bytes != null
        ? Image.memory(
            item.bytes!,
            width: 64,
            height: 64,
            cacheWidth: 240,
            fit: BoxFit.cover,
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => const SizedBox(width: 64, height: 64),
          )
        : SizedBox(
            width: 64,
            height: 64,
            child: ColoredBox(
              color: scheme.surfaceContainerHigh,
              child: Icon(
                item.kind == AttachmentKind.video
                    ? Icons.play_circle_outline
                    : Icons.image_outlined,
                color: scheme.onSurface,
              ),
            ),
          );
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: picture,
    );
  }
}

String _describe(List<KolbiAttachmentView> items, String? notice) {
  final photos = items.where((i) => i.kind == AttachmentKind.image).length;
  final videos = items.where((i) => i.kind == AttachmentKind.video).length;
  final parts = [
    if (photos > 0) '사진 $photos개',
    if (videos > 0) '동영상 $videos개',
    for (final i in items)
      if (i.kind == AttachmentKind.file) '${i.name} ${i.size}',
  ];
  final head = '첨부 ${items.length}개: ${parts.join(', ')}';
  return notice == null ? head : '$head. $notice';
}

/// The preview strip: one row that scrolls sideways (its height never grows), each item with a 48x48
/// [빼기] named "{이름} 빼기" (key `chat-attach-remove-{i}`), and the notice under it.
class KolbiAttachmentStrip extends StatelessWidget {
  const KolbiAttachmentStrip({
    super.key,
    required this.items,
    required this.onRemove,
    this.tight = false,
    this.notice = kAttachmentNotice,
  });

  final List<KolbiAttachmentView> items;
  final void Function(int index) onRemove;

  /// The line under the strip ([kAttachmentNotice] or, when attachments are read, [kAttachmentReadNotice]).
  final String notice;

  /// Keeps the notice to one line (small screen with the keyboard open).
  final bool tight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 72,
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.3,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(width: AppSpace.xs),
              itemBuilder: (context, i) => Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 220),
                    child: KolbiAttachmentTile(items[i]),
                  ),
                  Semantics(
                    button: true,
                    label: '${items[i].name} 빼기',
                    onTap: () => onRemove(i),
                    excludeSemantics: true,
                    child: IconButton(
                      key: Key('chat-attach-remove-$i'),
                      tooltip: '빼기',
                      onPressed: () => onRemove(i),
                      icon: const Icon(Icons.cancel_outlined),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpace.xs),
          child: Text(
            notice,
            maxLines: tight ? 1 : null,
            overflow: tight ? TextOverflow.ellipsis : null,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

/// The user's attachment bubble on the right: pictures in a wrap, file rows, then the notice.
class KolbiAttachmentBubble extends StatelessWidget {
  const KolbiAttachmentBubble({
    super.key,
    required this.items,
    this.time,
    this.notice = kAttachmentNotice,
  });

  final List<KolbiAttachmentView> items;
  final String? time;

  /// The line under the bubble; null hides it (SPEC-SRV-002: the AI already read these attachments).
  final String? notice;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.labelSmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final missing = items.any((i) => i.missing);
    return Semantics(
      label: _describe(items, notice),
      container: true,
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Wrap(
                alignment: WrapAlignment.end,
                spacing: AppSpace.xs,
                runSpacing: AppSpace.xs,
                children: [for (final i in items) KolbiAttachmentTile(i)],
              ),
              if (missing)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text('파일이 이 기기에 없어요', style: muted),
                ),
              if (notice case final notice?)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(notice, style: muted),
                ),
              if (time case final time?)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(time, style: muted),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
