import { type DailyUsage, type DayUsage, type QuotaKind, seoulDay } from "../../domain/userQuota.js";
import { type FinalFlushResult, WriteQueue } from "../writeQueue.js";
import { type AppDatabase, transaction } from "./database.js";
import type { SqliteStoreOptions } from "./recordStores.js";

const DAY_MS = 24 * 60 * 60 * 1000;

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
  /** Days before this one are removed with the next write; yesterday stays for work settled after midnight. */
  private keepFrom = "";
  private readonly queue: WriteQueue;
  private readonly clock: () => Date;

  constructor(
    private readonly db: AppDatabase,
    options: SqliteStoreOptions & { clock?: () => Date },
  ) {
    this.clock = options.clock ?? (() => new Date());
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
    this.today();
  }

  today(): DayUsage {
    const now = this.clock();
    const day = seoulDay(now);
    if (day !== this.day) {
      this.current = this.load(day);
      this.day = day;
      this.keepFrom = seoulDay(new Date(now.getTime() - DAY_MS));
    }
    return this.current;
  }

  flush(): Promise<void> {
    return this.queue.flush();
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
    return {
      used: (subject: string, kind: QuotaKind) => rows.get(key(subject, kind))?.count ?? 0,
      add: (subject, kind, count) => {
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
