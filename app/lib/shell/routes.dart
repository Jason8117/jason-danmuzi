/// Route names; features navigate by these names, never by path literals (SPEC-SHELL-001 REQ-004).
abstract final class RouteNames {
  /// SPEC-CHAT-003 REQ-001: the chat tab's first screen (the former today screen's place).
  static const chat = 'chat';
  static const newCall = 'new-call';
  static const plan = 'plan';
  static const inbox = 'inbox';
  static const task = 'task';

  /// SPEC-ROUTINE-001 REQ-018: the routine detail (SCR-T07) on the tasks branch.
  static const routine = 'routine';
  static const history = 'history';
  static const me = 'me';
  static const settings = 'settings';

  /// SPEC-INTG-001 REQ-002: the connections screen under "내 정보".
  static const connections = 'connections';

  /// SPEC-MEM-001 REQ-014: the memory screen under "내 정보 > 기억".
  static const memory = 'memory';

  /// SPEC-CHAT-003 design.md §2: the old `/assistant` address, now only a redirect to the chat tab.
  static const assistant = 'assistant';

  /// SPEC-PLACE-001 REQ-009: place selection (SCR-H02) over the conversation, on the chat branch.
  static const places = 'places';

  /// SPEC-CHAT-003 design.md §2: settings over the conversation (`/settings` belongs to "내 정보").
  static const chatSettings = 'chat-settings';

  /// SPEC-AUTH-001 REQ-022: the account screen and the withdrawal under "내 정보".
  static const account = 'account';
  static const withdraw = 'withdraw';

  /// SPEC-AUTH-001 REQ-015: the phone number check pushed from the account screen and from [번호 확인하기].
  static const phone = 'phone';

  /// SPEC-ASSIST-001 REQ-011: the live call screen, outside the tab shell.
  static const liveCall = 'live-call';
}

/// The four tabs, in branch order (SPEC-CHAT-003 REQ-001: the conversation is the first tab).
enum AppTab {
  chat('/'),
  tasks('/inbox'),
  history('/history'),
  me('/me');

  const AppTab(this.path);

  /// The tab's first screen.
  final String path;
}
