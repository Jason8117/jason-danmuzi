import { type DailyUsage, type DayUsage, type QuotaKind, seoulDay } from "../../domain/userQuota.js";
import { type FinalFlushResult, WriteQueue } from "../writeQueue.js";
import { type AppDatabase, transaction } from "./database.js";
import type { SqliteStoreOptions } from "./recordStores.js";

const DAY_MS = 24 * 60 * 60 * 1000;

const dayBefore = (day: string): string => new Date(Date.parse(`${day}T00:00:00.000Z`) - DAY_MS).toISOString().slice(0, 10);

interface Row {
  subject: string;
  day: string;
  kind: string;
  count: number;
}

/**
 * SPEC-AUTH-001 REQ-012, design.md §5: the `usage` table. Limits are checked against the counts in memory, because a
 * call start may not wait; each change is written in the next turn, so a crash right after a call loses no count.
 */
export class SqliteDailyUsage implements DailyUsage {
  private day = "";
  private current!: DayUsage;
  private changed = new Set<Row>();
  /** One object per day in use, so a count taken before the day changed is settled on the same numbers. */
  private readonly days = new Map<string, DayUsage>();
  /** The rows behind each of those days, for handOver. */
  private readonly rowsOf = new Map<string, Map<string, Row>>();
  /** Days before this one are removed with the next write; yesterday stays for work settled after midnight. */
  private keepFrom = "";
  private readonly queue: WriteQueue;
  private readonly clock: () => Date;
  private readonly erased: SqliteStoreOptions["erased"];

  constructor(
    private readonly db: AppDatabase,
    options: SqliteStoreOptions & { clock?: () => Date },
  ) {
    this.clock = options.clock ?? (() => new Date());
    this.erased = options.erased;
    const commit = options.commit ?? (async (write) => write());
    this.queue = new WriteQueue(
      async () => {
        const batch = this.changed;
        this.changed = new Set();
        try {
          await commit(() => this.write(batch));
        } catch (error) {
          for (const row of batch) this.changed.add(row);
          throw error;
        }
      },
      { debounceMs: 0, ...options },
    );
    // The day a server before this one had reached; see today().
    const last = this.db.prepare("SELECT max(day) AS day FROM usage").get()?.day;
    if (typeof last === "string" && last === seoulDay(new Date(this.clock().getTime() + DAY_MS))) this.enter(last);
    this.today();
    // Counts of today or yesterday show that the clock goes on from where it was, so older days may go.
    const yesterday = dayBefore(this.day);
    if (this.db.prepare("SELECT 1 FROM usage WHERE day IN (?, ?) LIMIT 1").get(yesterday, this.day)) this.keepFrom = yesterday;
  }

  /**
   * A clock corrected back over midnight stays on the later day: the day's limits are not given out twice, and it is
   * over within a day. A larger step back means the clock had been wrong, so the real day counts again; staying would
   * lock every user out until the wrong date came. The real day's counts are still there, because a jump ahead
   * removes nothing: old days go only when one day follows the other.
   */
  today(): DayUsage {
    const day = seoulDay(this.clock());
    if (day !== this.day && day !== (this.day && dayBefore(this.day))) {
      if (this.day === dayBefore(day)) this.keepFrom = this.day;
      this.enter(day);
    }
    return this.current;
  }

  private enter(day: string): void {
    this.current = this.days.get(day) ?? this.load(day);
    this.day = day;
    this.days.delete(day);
    this.days.set(day, this.current);
    for (const old of this.days.keys()) {
      if (this.days.size > 3) {
        this.days.delete(old);
        this.rowsOf.delete(old);
      }
    }
  }

  flush(): Promise<void> {
    return this.queue.flush();
  }

  // @MX:NOTE: [AUTO] Inside the caller's transaction: the withdrawal's erase (user id to anonymous subject) and a new
  // account of the same (provider, sub) on the same day (back), so leaving and joining again gives no new limits.
  // @MX:SPEC: SPEC-AUTH-001 REQ-017
  /** Moves every count of `from` to `to`, in the table and in memory; counts `to` already has are added up. */
  handOver(from: string, to: string): void {
    const rows = this.db.prepare("SELECT day, kind, count FROM usage WHERE subject = ?").all(from) as unknown as Row[];
    const put = this.db.prepare(
      "INSERT INTO usage (subject, day, kind, count) VALUES (?, ?, ?, ?) ON CONFLICT (subject, day, kind) DO UPDATE SET count = count + excluded.count",
    );
    for (const row of rows) put.run(to, row.day, row.kind, row.count);
    this.db.prepare("DELETE FROM usage WHERE subject = ?").run(from);
    const key = (subject: string, kind: string) => JSON.stringify([subject, kind]);
    for (const day of this.rowsOf.values()) {
      for (const [name, row] of [...day]) {
        if (row.subject !== from) continue;
        day.delete(name);
        this.changed.delete(row);
        const target = day.get(key(to, row.kind));
        if (target) {
          target.count += row.count;
          this.changed.add(target);
        } else {
          row.subject = to;
          day.set(key(to, row.kind), row);
          this.changed.add(row);
        }
      }
    }
    if (this.changed.size > 0) this.queue.schedule();
  }

  finalFlush(): Promise<FinalFlushResult> {
    return this.queue.finalFlush();
  }

  private load(day: string): DayUsage {
    const key = (subject: string, kind: string) => JSON.stringify([subject, kind]);
    const rows = new Map<string, Row>();
    for (const row of this.db.prepare("SELECT subject, day, kind, count FROM usage WHERE day = ?").all(day) as unknown as Row[]) {
      rows.set(key(row.subject, row.kind), { ...row });
    }
    // Counts still waiting for a write are newer than the table (the clock was set back).
    for (const row of this.changed) if (row.day === day) rows.set(key(row.subject, row.kind), row);
    this.rowsOf.set(day, rows);
    return {
      used: (subject: string, kind: QuotaKind) => rows.get(key(subject, kind))?.count ?? 0,
      add: (subject, kind, count) => {
        // A late count of an erased user would put the user id back (design.md §7.1).
        if (this.erased?.hasUser(subject)) return;
        let row = rows.get(key(subject, kind));
        if (!row) rows.set(key(subject, kind), (row = { subject, day, kind, count: 0 }));
        row.count += count;
        this.changed.add(row);
        this.queue.schedule();
      },
    };
  }

  private write(batch: ReadonlySet<Row>): void {
    if (batch.size === 0) return;
    transaction(this.db, () => {
      const put = this.db.prepare(
        "INSERT INTO usage (subject, day, kind, count) VALUES (?, ?, ?, ?) ON CONFLICT (subject, day, kind) DO UPDATE SET count = excluded.count",
      );
      for (const row of batch) put.run(row.subject, row.day, row.kind, row.count);
      this.db.prepare("DELETE FROM usage WHERE day < ?").run(this.keepFrom);
    });
  }
}
