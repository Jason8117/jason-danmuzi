import 'package:meta/meta.dart';

// SPEC-ROUTINE-001 design.md D7 (OD-5). The same rule and example table as server/src/routines/openUrl.ts;
// change both together. Text checks run before any parsing so the two parsers (Dart Uri, WHATWG URL) agree.

enum OpenUrlVerdict { allowed, rejected, none }

@immutable
class OpenUrlCheck {
  const OpenUrlCheck._(this.verdict, [this.url]);

  final OpenUrlVerdict verdict;

  /// The trimmed address when [verdict] is allowed.
  final String? url;

  bool get allowed => verdict == OpenUrlVerdict.allowed;
}

/// Lower-case schemes never opened, even as `scheme://` (D7 rule 5). `https` is not here: rule 3 alone admits it.
const deniedOpenUrlSchemes = {
  // Web, script and local resources.
  'http',
  'javascript',
  'vbscript',
  'data',
  'blob',
  'file',
  'filesystem',
  'content',
  'about',
  'chrome',
  'chrome-extension', 'view-source', 'ws', 'wss', 'ftp',
  // Android intents.
  'intent', 'android-app',
  // Phone, messages, mail and video calls.
  'tel',
  'telprompt',
  'sms',
  'smsto',
  'mms',
  'mmsto',
  'imessage',
  'mailto',
  'facetime',
  'facetime-audio',
  'facetime-group',
  'facetime-prompt',
  'facetime-audio-prompt',
  'sip',
  'sips',
  'callto',
  'wtai',
  // App install, settings and shortcuts.
  'itms',
  'itmss',
  'itms-apps',
  'itms-appss',
  'itms-services',
  'market',
  'shortcuts',
  'prefs',
  'app-prefs',
  'app-settings',
};

const _rejected = OpenUrlCheck._(OpenUrlVerdict.rejected);
final _forbiddenChars = RegExp(r'[\u0000-\u001F\u007F\s\\]');
final _appPrefix = RegExp(r'^([^:/?#]+)://');
final _scheme = RegExp(r'^[a-z][a-z0-9+.-]{1,31}$');
final _port = RegExp(r':(\d+)$');

bool _portInRange(String authority) {
  final digits = _port.firstMatch(authority)?[1];
  if (digits == null) return true;
  final trimmed = digits.replaceFirst(RegExp(r'^0+(?=\d)'), '');
  return trimmed.length <= 5 && int.parse(trimmed) <= 65535;
}

// @MX:ANCHOR: [AUTO] The app-side gate before anything is opened from a notification (REQ-006, REQ-021).
// @MX:REASON: The server checks the same table before saving; this second check covers old data and hand-edited files.
/// Whether [value] may be opened when its reminder is tapped. Never throws.
OpenUrlCheck openUrlCheck(String? value) {
  final trimmed = (value ?? '').trim();
  if (trimmed.isEmpty) return const OpenUrlCheck._(OpenUrlVerdict.none);
  if (trimmed.length > 2048 || _forbiddenChars.hasMatch(trimmed))
    return _rejected;

  if (trimmed.toLowerCase().startsWith('https://')) {
    final rest = trimmed.substring('https://'.length);
    final end = rest.indexOf(RegExp(r'[/?#]'));
    final authority = end == -1 ? rest : rest.substring(0, end);
    if (authority.isEmpty || authority.contains('@')) return _rejected;
    // A "%" in the host or a port above 65535: WHATWG URL rejects most of these and Dart Uri accepts them, so the
    // text decides for both (sync audit 1 S3).
    if (authority.contains('%') || !_portInRange(authority)) return _rejected;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.host.isEmpty) return _rejected;
    return OpenUrlCheck._(OpenUrlVerdict.allowed, trimmed);
  }

  final prefix = _appPrefix.firstMatch(trimmed);
  if (prefix == null) return _rejected;
  final scheme = prefix[1]!.toLowerCase();
  if (!_scheme.hasMatch(scheme) ||
      scheme == 'https' ||
      deniedOpenUrlSchemes.contains(scheme)) {
    return _rejected;
  }
  if (Uri.tryParse(trimmed) == null) return _rejected;
  return OpenUrlCheck._(OpenUrlVerdict.allowed, trimmed);
}
