// SPEC-INTG-002 design.md §3.2: mail HTML as plain text. Pure. Hidden text is kept on purpose: it goes to the
// AI as data like the rest (risk I-8), never as an instruction.

final _dropBlocks = RegExp(
  r'<(script|style|head|title|noscript)\b[^>]*>[\s\S]*?</\1\s*>',
  caseSensitive: false,
);
final _comments = RegExp(r'<!--[\s\S]*?-->');
final _breaks = RegExp(
  r'<\s*(br|/p|/div|/tr|/li|/h[1-6]|/table|/blockquote|p|div|tr|li|h[1-6])\b[^>]*>',
  caseSensitive: false,
);
final _cells = RegExp(r'<\s*/?t[dh]\b[^>]*>', caseSensitive: false);
final _tags = RegExp(r'<[^>]*>');
final _numeric = RegExp(r'&#(x?)([0-9a-fA-F]+);');
const _named = {
  '&nbsp;': ' ',
  '&amp;': '&',
  '&lt;': '<',
  '&gt;': '>',
  '&quot;': '"',
  '&#39;': "'",
  '&apos;': "'",
};

/// Scripts, styles and the head go whole; block tags become line breaks; entities are decoded; blank runs shrink.
String htmlToText(String html) {
  var text = html
      .replaceAll(_comments, '')
      .replaceAll(_dropBlocks, '')
      .replaceAll(_breaks, '\n')
      .replaceAll(_cells, ' ')
      .replaceAll(_tags, '');
  _named.forEach((entity, value) => text = text.replaceAll(entity, value));
  text = text.replaceAllMapped(_numeric, (m) {
    final code = int.tryParse(m[2]!, radix: m[1]!.isEmpty ? 10 : 16);
    return code == null || code > 0x10FFFF ? '' : String.fromCharCode(code);
  });
  return text
      .split('\n')
      .map((line) => line.replaceAll(RegExp(r'[ \t ]+'), ' ').trim())
      .join('\n')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
}
