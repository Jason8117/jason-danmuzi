import 'package:meta/meta.dart';

// SPEC-INTENT-001 REQ-013, REQ-024 (design.md §3.1, §5.3): a `POST /v1/lookup` answer. Reading never throws; a
// bad item is dropped on its own. The same JSON is what the conversation store keeps (kind `lookupAnswer`).

/// What the lookup is for: a search, or a question the model may answer without one.
enum LookupKind { lookup, answer }

/// REQ-019: the field an answer belongs to; the app shows a fixed notice for each.
enum LookupNotice {
  medical('진단이나 처방이 아니에요. 정확한 판단은 의료진에게 확인해 주세요'),
  legal('법률 자문이 아니에요. 중요한 일은 전문가에게 확인해 주세요'),
  financial('투자·금융 권유가 아니에요. 결정 전에 기관에 확인해 주세요');

  const LookupNotice(this.text);
  final String text;

  static LookupNotice? parse(Object? value) =>
      values.where((n) => n.name == value).firstOrNull;
}

/// REQ-013: the three follow-up chips, each about one candidate.
enum LookupActionKind {
  callAsk('call_ask'),
  openMap('open_map'),
  bookingCall('booking_call');

  const LookupActionKind(this.wire);
  final String wire;

  static LookupActionKind? parse(Object? value) =>
      values.where((k) => k.wire == value).firstOrNull;
}

String? _text(Object? value) =>
    value is String && value.trim().isNotEmpty ? value.trim() : null;

List<Map<String, Object?>> _maps(Object? value) => value is List
    ? [
        for (final item in value)
          if (item is Map) item.cast<String, Object?>(),
      ]
    : const [];

@immutable
class LookupSource {
  const LookupSource({
    required this.id,
    required this.url,
    required this.title,
  });

  final String id;
  final String url;
  final String title;

  /// The host shown under the answer (REQ-018).
  String get domain => Uri.tryParse(url)?.host ?? url;

  static LookupSource? tryParse(Map<String, Object?> json) {
    final id = _text(json['id']);
    final url = _text(json['url']);
    // Only https links are ever shown (REQ-018); the server already filtered, the app checks again.
    if (id == null || url == null || Uri.tryParse(url)?.scheme != 'https') {
      return null;
    }
    return LookupSource(id: id, url: url, title: _text(json['title']) ?? '');
  }

  Map<String, Object?> toJson() => {'id': id, 'url': url, 'title': title};
}

@immutable
class LookupCandidate {
  const LookupCandidate({
    required this.name,
    this.address,
    this.phone,
    this.sourceIds = const [],
  });

  final String name;
  final String? address;

  /// E.164; only for a candidate with its own source (REQ-013).
  final String? phone;
  final List<String> sourceIds;

  static LookupCandidate? tryParse(Map<String, Object?> json) {
    final name = _text(json['name']);
    if (name == null) return null;
    return LookupCandidate(
      name: name,
      address: _text(json['address']),
      phone: _text(json['phone']),
      sourceIds: json['sourceIds'] is List
          ? (json['sourceIds'] as List).whereType<String>().toList()
          : const [],
    );
  }

  Map<String, Object?> toJson() => {
    'name': name,
    'address': address,
    'phone': phone,
    'sourceIds': sourceIds,
  };
}

@immutable
class LookupNextAction {
  const LookupNextAction(this.kind, this.candidate);
  final LookupActionKind kind;
  final int candidate;

  Map<String, Object?> toJson() => {'kind': kind.wire, 'candidate': candidate};
}

@immutable
class LookupResult {
  const LookupResult({
    this.answer = '',
    this.candidates = const [],
    this.sources = const [],
    this.notice,
    this.nextActions = const [],
    this.noSource = false,
    this.searched = false,
    this.limitReached = false,
    this.question,
  });

  factory LookupResult.fromJson(Map<String, Object?> json) {
    final candidates = [
      for (final c in _maps(json['candidates'])) ?LookupCandidate.tryParse(c),
    ].take(5).toList();
    final sources = [
      for (final s in _maps(json['sources'])) ?LookupSource.tryParse(s),
    ].take(8).toList();
    return LookupResult(
      answer: json['answer'] is String ? json['answer']! as String : '',
      candidates: candidates,
      sources: sources,
      notice: LookupNotice.parse(json['notice']),
      nextActions: [
        for (final a in _maps(json['nextActions']))
          if ((LookupActionKind.parse(a['kind']), a['candidate'])
              case (final kind?, final int i)
              when i >= 0 && i < candidates.length)
            LookupNextAction(kind, i),
      ].take(3).toList(),
      noSource: json['noSource'] == true || sources.isEmpty,
      searched: json['searched'] == true,
      limitReached: json['limitReached'] == true,
      question: _text(json['question']),
    );
  }

  final String answer;
  final List<LookupCandidate> candidates;
  final List<LookupSource> sources;
  final LookupNotice? notice;
  final List<LookupNextAction> nextActions;

  /// REQ-018: "출처를 찾지 못한 답이에요".
  final bool noSource;
  final bool searched;
  final bool limitReached;

  /// App-side: the question looked up, kept with the stored block so [전화로 물어보기] can make it the call's
  /// goal after a restart (REQ-015). The server never sends it.
  final String? question;

  /// The first source of [candidate], shown on its row (REQ-018).
  LookupSource? firstSourceOf(LookupCandidate candidate) {
    for (final id in candidate.sourceIds) {
      for (final s in sources) {
        if (s.id == id) return s;
      }
    }
    return null;
  }

  Map<String, Object?> toJson() => {
    'answer': answer,
    'candidates': [for (final c in candidates) c.toJson()],
    'sources': [for (final s in sources) s.toJson()],
    'notice': notice?.name,
    'nextActions': [for (final a in nextActions) a.toJson()],
    'noSource': noSource,
    'question': question,
  };

  LookupResult copyWith({
    String? answer,
    List<LookupCandidate>? candidates,
    List<LookupSource>? sources,
    String? question,
  }) => LookupResult(
    answer: answer ?? this.answer,
    candidates: candidates ?? this.candidates,
    sources: sources ?? this.sources,
    notice: notice,
    nextActions: nextActions,
    noSource: noSource,
    searched: searched,
    limitReached: limitReached,
    question: question ?? this.question,
  );
}

/// OD-9 (A) / REQ-024: the stored URL keeps every query value except `utm_*` tracking values.
String withoutTrackingValues(String url) {
  final hash = url.indexOf('#');
  final fragment = hash < 0 ? '' : url.substring(hash);
  final rest = hash < 0 ? url : url.substring(0, hash);
  final mark = rest.indexOf('?');
  if (mark < 0) return url;
  final kept = rest
      .substring(mark + 1)
      .split('&')
      .where((part) => part.isNotEmpty && !part.startsWith('utm_'))
      .join('&');
  return '${rest.substring(0, mark)}${kept.isEmpty ? '' : '?$kept'}$fragment';
}
