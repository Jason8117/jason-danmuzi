/** account_withdrawn: the app removes what it kept of that account, as after the refresh answer (design.md §9.4). */
export type StreamEnd = "token_expired" | "session_revoked" | "account_withdrawn";

export interface StreamSession {
  id: string;
  /** Original expiry of the access token used to connect; a refresh does not move it. */
  accessExpiresAt: number;
}

// @MX:ANCHOR: [AUTO] Every live connection of accounts mode is closed through here: at its token's expiry, and with its login.
// @MX:REASON: A connection is authenticated once; without this a logged-out phone would keep receiving calls (AC-007 a, AC-009 d).
// @MX:SPEC: SPEC-AUTH-001 REQ-007, REQ-009
export class SessionStreams {
  private readonly open = new Map<string, Set<(reason: StreamEnd) => void>>();
  /** Logins ended while a connection of theirs could still be between the auth hook and `attach`. */
  private readonly ended = new Map<string, { at: number; reason: StreamEnd }>();

  constructor(private readonly clock: () => number) {}

  /** Connections open now. */
  get size(): number {
    return [...this.open.values()].reduce((sum, streams) => sum + streams.size, 0);
  }

  /** Calls `end` at most once; returns what to call when the connection closed on its own. */
  attach(session: StreamSession, end: (reason: StreamEnd) => void): () => void {
    const left = session.accessExpiresAt - this.clock();
    const ended = this.ended.get(session.id);
    if (ended || left <= 0) {
      end(left <= 0 ? "token_expired" : ended!.reason);
      return () => undefined;
    }
    const finish = (reason: StreamEnd) => {
      detach();
      end(reason);
    };
    const timer = setTimeout(() => finish("token_expired"), left);
    timer.unref();
    const streams = this.open.get(session.id) ?? new Set();
    this.open.set(session.id, streams.add(finish));
    const detach = () => {
      clearTimeout(timer);
      streams.delete(finish);
      if (streams.size === 0 && this.open.get(session.id) === streams) this.open.delete(session.id);
    };
    return detach;
  }

  endSession(sessionId: string, reason: Exclude<StreamEnd, "token_expired"> = "session_revoked"): void {
    const now = this.clock();
    // An hour is far longer than a handshake.
    for (const [id, { at }] of this.ended) if (Math.abs(now - at) > 3_600_000) this.ended.delete(id);
    this.ended.set(sessionId, { at: now, reason });
    for (const finish of [...(this.open.get(sessionId) ?? [])]) finish(reason);
  }
}
