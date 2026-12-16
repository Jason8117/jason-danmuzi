import 'package:kolbi_core/kolbi_core.dart';

// SPEC-INTG-002 design.md §3.1: one mailbox, searched only when the user asks in chat (REQ-006, REQ-007).

/// The Gmail read-only scope; nothing else of Gmail is ever asked for (REQ-002).
const gmailReadonlyScope = 'https://www.googleapis.com/auth/gmail.readonly';

/// Why a search failed: permission (401/403, the row reads "다시 연결해 주세요"), network, or the server.
enum MailFailureKind { permission, network, server }

class MailFailure implements Exception {
  const MailFailure(this.kind);
  final MailFailureKind kind;

  @override
  String toString() => 'MailFailure(${kind.name})';
}

/// A mailbox the app may search. [search] gets a [clampMailQuery] result and returns at most 5 messages.
abstract interface class MailPort {
  MailAccountKind get kind;

  /// Throws [MailFailure].
  Future<List<MailMessage>> search(MailQuery query);
}
