/// SPEC-AUTH-001 REQ-019, design.md §9.1: where every request's token comes from (11 §6.1's port).
abstract interface class AuthTokenProvider {
  /// The token to send now, or null when there is none (logged out).
  Future<String?> token();

  /// The token last given was refused; the next [token] gets a new one when it can.
  Future<void> invalidate();
}

/// A login token: it goes in the `Authorization` header only, never in an address (the server refuses
/// `?token=` for it), and the client reports whether each request that carried it reached the server.
abstract interface class SessionTokens implements AuthTokenProvider {
  /// A response to a request that carried [token] arrived (any status).
  void reached(String token);

  /// A request that carried [token] did not reach the server, or was abandoned.
  void unreached(String token);

  /// The account the current token belongs to: a request is never sent again under another account's token
  /// (SPEC-AUTH-001 design.md §9.4).
  String? get accountId;
}

/// The development server's one shared token (`API_TOKEN`): the same header and live address as before.
class StaticTokenProvider implements AuthTokenProvider {
  const StaticTokenProvider(this.value);

  final String value;

  @override
  Future<String?> token() async => value.isEmpty ? null : value;

  /// Nothing to renew: the same token comes back, so a refused request is not sent again.
  @override
  Future<void> invalidate() async {}
}
