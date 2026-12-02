/// [word] followed by 을 or 를 (SPEC-SCHED-001 REQ-020 "연락처에서 어머니를 찾았어요").
String withObjectParticleKo(String word) {
  if (word.isEmpty) return word;
  final last = word.runes.last;
  if (last < 0xAC00 || last > 0xD7A3) return '$word을(를)';
  return (last - 0xAC00) % 28 == 0 ? '$word를' : '$word을';
}

/// [name] followed by 이 or 가, chosen by its last syllable's final consonant (design.md D5).
/// A name that does not end in a Hangul syllable gets "(이)가".
String withSubjectParticle(String name) {
  if (name.isEmpty) return name;
  final last = name.runes.last;
  if (last < 0xAC00 || last > 0xD7A3) return '$name(이)가';
  return (last - 0xAC00) % 28 == 0 ? '$name가' : '$name이';
}
