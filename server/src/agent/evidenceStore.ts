import { createHash, randomUUID } from "node:crypto";
import { copyFile, mkdir, readFile, rm } from "node:fs/promises";
import { join, resolve, sep } from "node:path";
import { fileURLToPath } from "node:url";
import type { EvidenceRef } from "./types.js";

// SPEC-AGENT-001 REQ-013, REQ-014 (F-WEB-05): evidence files live in one folder per run under the data folder.
// Fake tools leave a fixed placeholder PNG (no text drawn on it, no new dependency); the record says which step.

/** The fixed placeholder screenshot. "../../src/agent" resolves from both src/agent and dist/agent. */
export const PLACEHOLDER_PNG = fileURLToPath(new URL("../../src/agent/fixtures/placeholder.png", import.meta.url));

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const EXTENSIONS: Record<string, string> = { "image/png": "png", "text/plain": "txt" };

export interface EvidenceStoreOptions {
  clock?: () => Date;
  placeholderPath?: string;
}

// @MX:ANCHOR: [AUTO] The only code that turns a run id and an evidence id into a file path (G-9).
// @MX:REASON: Both ids must be UUIDs and the path must stay under the root, or an evidence request could read any file.
// @MX:SPEC: SPEC-AGENT-001 REQ-013
export class EvidenceStore {
  private readonly root: string;
  private readonly clock: () => Date;
  private readonly placeholder: string;

  constructor(root: string, options: EvidenceStoreOptions = {}) {
    this.root = resolve(root);
    this.clock = options.clock ?? (() => new Date());
    this.placeholder = options.placeholderPath ?? PLACEHOLDER_PNG;
  }

  /** Copies the placeholder into the run folder and describes it (size and SHA-256 of the copied file). */
  async addPlaceholder(runId: string): Promise<EvidenceRef> {
    const id = randomUUID();
    const ref = { id, kind: "screenshot" as const, mime: "image/png" };
    const path = this.pathOf(runId, ref);
    if (path === null) throw new Error("Invalid run id for evidence");
    await mkdir(join(this.root, runId), { recursive: true });
    await copyFile(this.placeholder, path);
    const bytes = await readFile(path);
    return { ...ref, bytes: bytes.length, sha256: createHash("sha256").update(bytes).digest("hex"), at: this.clock().toISOString() };
  }

  /** The file's bytes, or undefined for a bad id, another run's id or a missing file. */
  async read(runId: string, ref: Pick<EvidenceRef, "id" | "mime">): Promise<Buffer | undefined> {
    const path = this.pathOf(runId, ref);
    if (path === null) return undefined;
    try {
      return await readFile(path);
    } catch {
      return undefined;
    }
  }

  async deleteRun(runId: string): Promise<void> {
    if (!UUID.test(runId)) return;
    await rm(join(this.root, runId), { recursive: true, force: true });
  }

  private pathOf(runId: string, ref: Pick<EvidenceRef, "id" | "mime">): string | null {
    const extension = EXTENSIONS[ref.mime];
    if (!UUID.test(runId) || !UUID.test(ref.id) || extension === undefined) return null;
    const path = resolve(this.root, runId, `${ref.id}.${extension}`);
    return path.startsWith(this.root + sep) ? path : null;
  }
}
