// SPEC-MEM-001 REQ-013, design.md §2.5: a fact that is a secret or a number run is never kept as a memory. Code
// decides, not the model. The same rule lives on the server (server/src/domain/sensitiveMemory.ts and the tokenizer
// in memoryTokens.ts); both read test/fixtures/sensitive_memory.json.

/// Why a fact is refused.
enum SensitiveReason {
  card,
  account,
  residentId('resident_id'),
  otp,
  password,
  digits;

  const SensitiveReason([this._wire]);
  final String? _wire;

  /// The server's name for the reason.
  String get wire => _wire ?? name;
}

/// Rule 1: six or more half- or full-width digits with only spaces, - . / · _ between them.
final _digitRun = RegExp(r'[0-9０-９](?:[\s\-./·_]*[0-9０-９]){5,}', unicode: true);

/// Rule 1 exception (owner decision 2026-12-27): a run that is exactly one date (YYYY-MM-DD, YYYY.MM.DD or
/// YYYY/MM/DD, one separator, half-width digits) is a date, not a number. A run with anything more stays refused.
final _dateRun = RegExp(
  r'^(?:19|20)[0-9]{2}([-./])(?:0?[1-9]|1[0-2])\1(?:0?[1-9]|[12][0-9]|3[01])$',
  unicode: true,
);

final _words = <String, SensitiveReason>{
  for (final (reason, words) in const [
    (SensitiveReason.password, '비밀번호|비번|패스워드|암호|핀번호|pin번호'),
    (SensitiveReason.otp, '인증번호|인증코드|otp|일회용비밀번호'),
    (SensitiveReason.card, '카드번호|cvc|cvv'),
    (SensitiveReason.account, '계좌번호|통장번호|계좌'),
    (SensitiveReason.residentId, '주민번호|주민등록번호|외국인등록번호|여권번호'),
  ])
    for (final word in words.split('|')) word: reason,
};

final _english = RegExp(
  r'\b(password|pin|otp|cvc|cvv)\b',
  caseSensitive: false,
);
const _englishReason = {
  'password': SensitiveReason.password,
  'pin': SensitiveReason.password,
  'otp': SensitiveReason.otp,
  'cvc': SensitiveReason.card,
  'cvv': SensitiveReason.card,
};

/// design.md §3.3 rule 3: one trailing particle, longest first (the server's list, in its order).
const _particles = [
  '이라고', '라고', '에서', '에게', '한테', '으로', '이랑', '처럼', '보다', '까지', '부터', //
  '은', '는', '이', '가', '을', '를', '에', '로', '도', '만', '와', '과', '랑', '의',
];

final _splitter = RegExp(r'[^\p{L}\p{N}]+', unicode: true);

// @MX:NOTE: [AUTO] Dart has no NFKC; this folds what the rules can meet in practice — full-width ASCII (digits,
// Latin letters, punctuation) and the ideographic space. The shared fixture pins that both sides agree.
String _fold(String text) => String.fromCharCodes([
  for (final rune in text.runes)
    if (rune >= 0xFF01 && rune <= 0xFF5E)
      rune - 0xFEE0
    else if (rune == 0x3000)
      0x20
    else
      rune,
]);

/// design.md §3.3 rules 1-3, as the server's `rawTokens`: normalise, lower case, split on anything that is not a
/// letter or digit, one trailing particle off (a token that is only a particle is dropped).
List<String> memoryRawTokens(String text) => [
  for (final piece in _fold(text).toLowerCase().split(_splitter))
    if (piece.isNotEmpty && !_particles.contains(piece)) _stripParticle(piece),
];

String _stripParticle(String piece) {
  final length = piece.runes.length;
  for (final particle in _particles) {
    if (piece.endsWith(particle) && length - particle.runes.length >= 2) {
      return piece.substring(0, piece.length - particle.length);
    }
  }
  return piece;
}

// @MX:ANCHOR: [AUTO] The app's sensitive-fact check: every memory the phone saves passes it (told, tap, typed, edit).
// @MX:REASON: REQ-013: a card, account, ID number, code or password is never stored; the server checks again.
// @MX:SPEC: SPEC-MEM-001 REQ-013
/// The refusal reason, or null for a normal fact. At each position the two-token join is checked before the token.
SensitiveReason? sensitiveMemoryReason(String text) {
  for (final run in _digitRun.allMatches(text)) {
    if (!_dateRun.hasMatch(run[0]!)) return SensitiveReason.digits;
  }
  final tokens = memoryRawTokens(text);
  for (var i = 0; i < tokens.length; i++) {
    final joined = i + 1 < tokens.length
        ? _words[tokens[i] + tokens[i + 1]]
        : null;
    final reason = joined ?? _words[tokens[i]];
    if (reason != null) return reason;
  }
  final english = _english.firstMatch(text);
  return english == null
      ? null
      : _englishReason[english.group(1)!.toLowerCase()];
}
