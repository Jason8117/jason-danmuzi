import { seoulIso } from "./seoulTime.js";

// SPEC-AUTH-001 REQ-012, design.md §5: what one user may use. Given to the services only in accounts mode; a service
// without a quota counts for the whole server alone, exactly as the static mode always did.

/** What is counted per user and Seoul day. */
export type QuotaKind = "calls" | "task_create" | "run_create" | "lookup" | "attachment" | "mail" | "web" | "intake" | "place_search";

/** What the `usage` table counts: the quota kinds and the phone codes sent (SPEC-AUTH-001 design.md §5, §8). */
export type UsageKind = QuotaKind | "sms";

/** Kinds with a server-wide daily limit too. Web work is counted for the server by its own DailyCounter. */
export type ServerQuotaKind = "calls" | "lookup" | "attachment" | "mail";
const SERVER_KINDS: ReadonlySet<QuotaKind> = new Set<ServerQuotaKind>(["calls", "lookup", "attachment", "mail"]);

/** The `usage` subject of the whole server; never a user id (those are UUIDs). */
export const SERVER_SUBJECT = "server";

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

/** One Seoul day's counts. An object kept past midnight still counts for its own day. */
export interface DayUsage {
  used(subject: string, kind: UsageKind): number;
  add(subject: string, kind: UsageKind, count: number): void;
}

/** SPEC-AUTH-001 design.md §5 `usage(subject, day, kind, count)`. Synchronous: limits are checked inside sync steps. */
export interface DailyUsage {
  today(): DayUsage;
}

/** The Seoul date of `at`, "2026-12-02". */
export const seoulDay = (at: Date): string => seoulIso(at).slice(0, 10);

/** Counts that end with the process (tests); the accounts mode keeps them in the database. */
export class MemoryDailyUsage implements DailyUsage {
  private day = "";
  private current: DayUsage = this.emptyDay();

  constructor(private readonly clock: () => Date = () => new Date()) {}

  today(): DayUsage {
    const day = seoulDay(this.clock());
    if (day !== this.day) {
      this.day = day;
      this.current = this.emptyDay();
    }
    return this.current;
  }

  private emptyDay(): DayUsage {
    const counts = new Map<string, number>();
    const used = (subject: string, kind: UsageKind) => counts.get(`${kind} ${subject}`) ?? 0;
    return { used, add: (subject, kind, count) => void counts.set(`${kind} ${subject}`, used(subject, kind) + count) };
  }
}

/** Units already counted; `settle` puts the number really used in their place (0 gives them all back). */
export interface QuotaHold {
  settle(used: number): void;
}

// @MX:ANCHOR: [AUTO] The per-user limit port of calls, tasks, runs, intake, lookups, readings, places and web work.
// @MX:REASON: Every method is synchronous: call starts and creations check and count in one step (fireScheduled, create),
// so two requests can never share the last unit.
// @MX:SPEC: SPEC-AUTH-001 REQ-012
export interface UserQuota {
  readonly concurrentCalls: number;
  readonly pendingScheduled: number;
  /** True when `count` more units fit today; takes nothing. */
  hasRoom(userId: string, kind: QuotaKind, count?: number): boolean;
  /** Takes all of `count` (default 1), or nothing and returns undefined. */
  take(userId: string, kind: QuotaKind, count?: number): QuotaHold | undefined;
  /** Every user's units today, for the server-wide limit; deleting records never lowers it. */
  usedByServer(kind: ServerQuotaKind): number;
  /**
   * SPEC-AUTH-001 design.md §5 "번호로도 센다": `subject` is not a user (a confirmed number's anonymous value); it has the
   * per-user daily limit of `kind` and is never counted for the server, which `take` already did.
   */
  subjectHasRoom(subject: string, kind: QuotaKind): boolean;
  addToSubject(subject: string, kind: QuotaKind): void;
}

export class DailyUserQuota implements UserQuota {
  constructor(
    private readonly limits: UserLimits,
    readonly usage: DailyUsage,
  ) {}

  get concurrentCalls(): number {
    return this.limits.concurrentCalls;
  }

  get pendingScheduled(): number {
    return this.limits.pendingScheduled;
  }

  hasRoom(userId: string, kind: QuotaKind, count = 1): boolean {
    return this.usage.today().used(userId, kind) + count <= this.limits.perDay[kind];
  }

  take(userId: string, kind: QuotaKind, count = 1): QuotaHold | undefined {
    if (userId === SERVER_SUBJECT) throw new Error("The server subject is not a user");
    if (!this.hasRoom(userId, kind, count)) return undefined;
    // The hold keeps its own day's counts, so settling after midnight never changes the new day.
    const day = this.usage.today();
    const add = (n: number) => {
      if (n === 0) return;
      day.add(userId, kind, n);
      if (SERVER_KINDS.has(kind)) day.add(SERVER_SUBJECT, kind, n);
    };
    add(count);
    let held = count;
    return {
      settle: (actual) => {
        add(actual - held);
        held = actual;
      },
    };
  }

  usedByServer(kind: ServerQuotaKind): number {
    return this.usage.today().used(SERVER_SUBJECT, kind);
  }

  subjectHasRoom(subject: string, kind: QuotaKind): boolean {
    return this.hasRoom(subject, kind);
  }

  addToSubject(subject: string, kind: QuotaKind): void {
    if (subject === SERVER_SUBJECT) throw new Error("The server subject is counted by take");
    this.usage.today().add(subject, kind, 1);
  }
}

/** Limits counted in memory only (tests). Real accounts use the stored counts (store/sqlite/usage.ts, AC-012 c). */
export class MemoryUserQuota extends DailyUserQuota {
  constructor(limits: UserLimits = DEFAULT_USER_LIMITS, clock: () => Date = () => new Date()) {
    super(limits, new MemoryDailyUsage(clock));
  }
}
