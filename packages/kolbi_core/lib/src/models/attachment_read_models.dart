import 'package:meta/meta.dart';

// SPEC-SRV-002 REQ-015, REQ-019: what `POST /v1/attachments/read` answers. The phone, date and amount chips live in
// screen memory only; what is stored is [AttachmentReading] (chat_entries.dart) with numbers masked.

/// One attachment as the server read it.
@immutable
class AttachmentReadItem {
  const AttachmentReadItem({
    required this.index,
    required this.kind,
    required this.summary,
    this.phones = const [],
    this.dates = const [],
    this.amounts = const [],
  });

  final int index;

  /// `image` or `pdf`.
  final String kind;
  final String summary;
  final List<String> phones;
  final List<String> dates;
  final List<String> amounts;

  static AttachmentReadItem? tryParse(Object? json) {
    if (json is! Map) return null;
    final index = json['index'];
    final kind = json['kind'];
    final summary = json['summary'];
    if (index is! int || index < 0 || (kind != 'image' && kind != 'pdf')) {
      return null;
    }
    if (summary is! String || summary.trim().isEmpty) return null;
    List<String> strings(Object? value) => value is List
        ? value.whereType<String>().toList(growable: false)
        : const [];
    return AttachmentReadItem(
      index: index,
      kind: kind as String,
      summary: summary,
      phones: strings(json['phones']).take(3).toList(growable: false),
      dates: strings(json['dates']),
      amounts: strings(json['amounts']),
    );
  }
}

/// The whole reading; [limitReached] when the server's daily count was used up (nothing was read).
@immutable
class AttachmentReadResult {
  const AttachmentReadResult({
    this.items = const [],
    this.combined = '',
    this.notice,
    this.limitReached = false,
  });

  final List<AttachmentReadItem> items;
  final String combined;
  final String? notice;
  final bool limitReached;

  /// Every phone number read, in order, without repeats (3 at most, the server's own limit per item).
  List<String> get phones =>
      {for (final item in items) ...item.phones}
          .take(3)
          .toList(growable: false);

  factory AttachmentReadResult.fromJson(Map<String, Object?> json) =>
      AttachmentReadResult(
        items: json['items'] is List
            ? (json['items'] as List)
                  .map(AttachmentReadItem.tryParse)
                  .whereType<AttachmentReadItem>()
                  .toList(growable: false)
            : const [],
        combined: json['combined'] is String ? json['combined'] as String : '',
        notice: json['notice'] is String ? json['notice'] as String : null,
        limitReached: json['limitReached'] == true,
      );
}
