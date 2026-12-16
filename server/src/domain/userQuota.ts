import { seoulIso } from "./seoulTime.js";

// SPEC-AUTH-001 REQ-012, design.md §5: what one user may use. Wired only in accounts mode (later PR); a service
// without a quota counts for the whole server alone, exactly as the static mode always did.

/** What is counted per user and Seoul day. */
export type QuotaKind = "calls" | "task_create" | "run_create" | "lookup" | "attachment" | "mail" | "web" | "intake" | "place_search";

export interface UserLimits {
  concurrentCalls: number;
  pendingScheduled: number;
  perDay: Record<QuotaKind, number>;
}

/** Owner decision OD-6. */
export const DEFAULT_USER_LIMITS: UserLimits = {
  concurrentCalls: 1,
  pendingScheduled: 5,
  perDay: { calls: 10, task_create: 30, run_create: 20, lookup: 30, attachment: 20, mail: 20, web: 50, intake: 200, place_search: 100 },
};

/** Units already counted; `settle` puts the number really used in their place (0 gives them all back). */
export interface QuotaHold {
  settle(used: number): void;
}

// @MX:ANCHOR: [AUTO] The per-user limit port of calls, tasks, runs, intake, lookups, readings, places and web work.
// @MX:REASON: Every method is synchronous: call starts and creations check and count in one step (fireScheduled, create),
// so two requests can never share the last unit. A stored implementation must keep its counts in memory too.
// @MX:SPEC: SPEC-AUTH-001 REQ-012
export interface UserQuota {
  readonly concurrentCalls: number;
  readonly pendingScheduled: number;
  /** True when `count` more units fit today; takes nothing. */
  hasRoom(userId: string, kind: QuotaKind, count?: number): boolean;
  /** Takes all of `count` (default 1), or nothing and returns undefined. */
  take(userId: string, kind: QuotaKind, count?: number): QuotaHold | undefined;
}

// @MX:DEBT: [AUTO] Counts live in memory.
// @MX:CEILING: A restart starts every user's day again, so it must not guard real accounts.
// @MX:UPGRADE: The accounts mode counts in the `usage` table (SPEC-AUTH-001 PR②a, AC-012 c).
export class MemoryUserQuota implements UserQuota {
  private day = "";
  private used = new Map<string, number>();

  constructor(
    private readonly limits: UserLimits = DEFAULT_USER_LIMITS,
    private readonly clock: () => Date = () => new Date(),
  ) {}

  get concurrentCalls(): number {
    return this.limits.concurrentCalls;
  }

  get pendingScheduled(): number {
    return this.limits.pendingScheduled;
  }

  hasRoom(userId: string, kind: QuotaKind, count = 1): boolean {
    return (this.today().get(`${kind} ${userId}`) ?? 0) + count <= this.limits.perDay[kind];
  }

  take(userId: string, kind: QuotaKind, count = 1): QuotaHold | undefined {
    if (!this.hasRoom(userId, kind, count)) return undefined;
    // The hold keeps its own day's counts, so settling after midnight never changes the new day.
    const counts = this.today();
    const key = `${kind} ${userId}`;
    const add = (n: number) => counts.set(key, (counts.get(key) ?? 0) + n);
    add(count);
    let held = count;
    return {
      settle: (actual) => {
        add(actual - held);
        held = actual;
      },
    };
  }

  private today(): Map<string, number> {
    const day = seoulIso(this.clock()).slice(0, 10);
    if (day !== this.day) {
      this.day = day;
      this.used = new Map();
    }
    return this.used;
  }
}
