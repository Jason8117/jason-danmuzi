// SPEC-AUTH-001 REQ-002, design.md §1: who a request acts for. Every record, event and limit is decided by `userId`.

export interface Principal {
  tenantId: string;
  appId: string;
  /** static mode: OWNER_USER_ID. accounts mode: the account's UUID. */
  userId: string;
  scopes: readonly string[];
  via: "static-token" | "user-session";
  /** accounts mode: the login behind the request, and when the access token it came with expires (milliseconds). */
  session?: { id: string; accessExpiresAt: number };
}

/** The one user of a static server, and the owner of every record stored before records had one (REQ-014). */
export const OWNER_USER_ID = "owner";
