import type { MemoryItem } from "../domain/intent.js";
import { memoryHits } from "../domain/memoryWebGate.js";

// @MX:NOTE: [AUTO] SPEC-MEM-001 design.md §3.6, §3.8-3: runs before planGate and never takes part in risk. A search
// value (web.search query / site, phone.call placeQuery) may carry only "places" / "preferences" facts; the other
// phone args may carry no saved fact at all. Words the user typed in `said` are never counted (§3.8-2 (가)).

/** The fixed server note of the one replan after a blocked plan (never model text, never memory text). */
export const MEMORY_BLOCKED_NOTE =
  "memory_category_blocked: a step used a saved fact the user did not type here (a web search may use only places / preferences facts; a phone step's goal, target and other args none). Plan again without it.";

const SEARCH_ARGS: Readonly<Record<string, readonly string[]>> = { "web.search": ["query", "site"], "phone.call": ["placeQuery"] };

const isRecord = (value: unknown): value is Record<string, unknown> => typeof value === "object" && value !== null && !Array.isArray(value);

const stringsOf = (value: unknown): string[] =>
  typeof value === "string" ? [value] : Array.isArray(value) ? value.filter((item): item is string => typeof item === "string") : [];

/** Whether the raw plan answer may go on to planGate, and which allowed facts its search values used. */
export function memoryStepGate(answer: unknown, memory: readonly MemoryItem[], said: string): { ok: boolean; allowed: string[] } {
  const allowed = new Set<string>();
  if (memory.length === 0 || !isRecord(answer) || !Array.isArray(answer.steps)) return { ok: true, allowed: [] };
  for (const step of answer.steps) {
    if (!isRecord(step) || !isRecord(step.args) || typeof step.action !== "string") continue;
    const searched = SEARCH_ARGS[step.action] ?? [];
    for (const [key, value] of Object.entries(step.args)) {
      for (const text of stringsOf(value)) {
        const hits = memoryHits(text, memory, said);
        if (searched.includes(key)) {
          if (hits.blocked.length > 0) return { ok: false, allowed: [] };
          for (const id of hits.allowed) allowed.add(id);
        } else if (step.action === "phone.call" && hits.blocked.length + hits.allowed.length > 0) {
          return { ok: false, allowed: [] };
        }
      }
    }
  }
  return { ok: true, allowed: [...allowed] };
}
