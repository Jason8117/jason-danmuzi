import { createHash } from "node:crypto";

/** OD-5 (A): a key is remembered on its task for 24 hours. */
export const IDEMPOTENCY_WINDOW_MS = 24 * 60 * 60 * 1000;

const KEY_SHAPE = /^[\x21-\x7e]{1,128}$/;

/** 1-128 visible ASCII characters (design.md §2.2). Anything else, including a repeated header, is invalid. */
export function isValidIdempotencyKey(value: unknown): value is string {
  return typeof value === "string" && KEY_SHAPE.test(value);
}

function canonical(value: unknown): unknown {
  if (Array.isArray(value)) return value.map(canonical);
  if (value !== null && typeof value === "object") {
    return Object.fromEntries(
      Object.keys(value)
        .filter((key) => (value as Record<string, unknown>)[key] !== undefined)
        .sort()
        .map((key) => [key, canonical((value as Record<string, unknown>)[key])]),
    );
  }
  return value;
}

// @MX:NOTE: [AUTO] Synchronous on purpose: the key lookup and task creation must share one tick with no await
// between them, or two requests with the same key could both create a task (SPEC-SRV-001 REQ-004).
/** SHA-256 of the parsed body as key-sorted JSON (after zod trimming and defaults, before the tail strip). */
export function requestFingerprint(body: object): string {
  return createHash("sha256").update(JSON.stringify(canonical(body))).digest("hex");
}

export function withinIdempotencyWindow(createdAt: string, now: Date): boolean {
  const created = Date.parse(createdAt);
  return !Number.isNaN(created) && now.getTime() - created <= IDEMPOTENCY_WINDOW_MS;
}

/**
 * The app still sends `goal + "\n조건: a / b"` for old servers (REQ-006). When the separate conditions match that
 * exact tail, it is removed so the task stores the goal once and the conditions once.
 */
export function stripConditionsTail(goal: string, conditions: readonly string[]): string {
  if (conditions.length === 0) return goal;
  const tail = `\n조건: ${conditions.join(" / ")}`;
  if (!goal.endsWith(tail)) return goal;
  const head = goal.slice(0, -tail.length);
  return head.trim() ? head : goal;
}
