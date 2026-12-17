import { createHash, randomUUID } from "node:crypto";
import { lstat, mkdir, readFile, rm, writeFile } from "node:fs/promises";
import { join, resolve, sep } from "node:path";
import { fileURLToPath } from "node:url";
import { maskSensitiveDigits } from "../domain/approvalComment.js";
import { maskPhoneNumbers } from "../domain/intake.js";
import type { EvidenceRef } from "./types.js";

// SPEC-AGENT-001 REQ-013, REQ-014 (F-WEB-05): evidence files live in one folder per run under the data folder.
// Fake tools leave a fixed placeholder PNG (no text drawn on it, no new dependency); the record says which step.

/** The fixed placeholder screenshot. "../../src/agent" resolves from both src/agent and dist/agent. */
/**
 * SPEC-AUTH-001 review N-6: an evidence file is the owner's from its first byte ("wx": O_CREAT | O_EXCL, which also
 * refuses a link already at the path instead of following it).
 */
export async function writePrivateFile(path: string, bytes: Uint8Array | string): Promise<void> {
  await writeFile(path, bytes, { mode: 0o600, flag: "wx" });
}

/** Makes the folder (and missing parents) 0700; a link or a file in its place is refused, not followed. */
export async function privateFolder(path: string): Promise<void> {
  await mkdir(path, { recursive: true, mode: 0o700 });
  if (!(await lstat(path)).isDirectory()) throw new Error("An evidence folder is not a folder");
}

export const PLACEHOLDER_PNG = fileURLToPath(new URL("../../src/agent/fixtures/placeholder.png", import.meta.url));

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const EXTENSIONS: Record<string, string> = { "image/png": "png", "text/plain": "txt" };

/** Largest text evidence file, header included (SPEC-WEB-001 REQ-014). */
export const TEXT_EVIDENCE_BYTES = 200 * 1024;

/** Cuts UTF-8 text to at most `max` bytes without splitting a character. */
function cutUtf8(text: string, max: number): Buffer {
  const bytes = Buffer.from(text, "utf8");
  if (bytes.length <= max) return bytes;
  let end = max;
  while (end > 0 && ((bytes[end] ?? 0) & 0xc0) === 0x80) end--;
  return bytes.subarray(0, end);
}

export interface TextEvidenceInput {
  /** Host and path of the page (no query string). */
  where: string;
  fetchedAt: string;
  status?: number;
}

export interface EvidenceStoreOptions {
  clock?: () => Date;
  placeholderPath?: string;
  /** Runs a withdrawal erased (SPEC-AUTH-001 design.md §7.1): nothing is written for them. */
  erased?: { hasRun(runId: string): boolean };
}

// @MX:ANCHOR: [AUTO] The only code that turns a run id and an evidence id into a file path (G-9).
// @MX:REASON: Both ids must be UUIDs and the path must stay under the root, or an evidence request could read any file.
// @MX:SPEC: SPEC-AGENT-001 REQ-013
export class EvidenceStore {
  private readonly root: string;
  private readonly clock: () => Date;
  private readonly placeholder: string;
  private readonly erased: EvidenceStoreOptions["erased"];

  constructor(root: string, options: EvidenceStoreOptions = {}) {
    this.erased = options.erased;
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
    await this.write(runId, async () => writePrivateFile(path, await readFile(this.placeholder)));
    const bytes = await readFile(path);
    return { ...ref, bytes: bytes.length, sha256: createHash("sha256").update(bytes).digest("hex"), at: this.clock().toISOString() };
  }

  // @MX:NOTE: [AUTO] Masks here as well as in the caller, so no text evidence is ever stored unmasked (REQ-014).
  // @MX:SPEC: SPEC-WEB-001 REQ-014
  /** Writes a masked text copy (header: where, when, status) capped at 200 KB, and describes it. */
  async addText(runId: string, content: string, meta: TextEvidenceInput): Promise<EvidenceRef> {
    const id = randomUUID();
    const ref = { id, kind: "text" as const, mime: "text/plain" };
    const path = this.pathOf(runId, ref);
    if (path === null) throw new Error("Invalid run id for evidence");
    const header = [`url: ${meta.where}`, `fetched: ${meta.fetchedAt}`, ...(meta.status !== undefined ? [`status: ${meta.status}`] : []), "", ""].join("\n");
    const bytes = cutUtf8(maskSensitiveDigits(maskPhoneNumbers(header + content)), TEXT_EVIDENCE_BYTES);
    await this.write(runId, () => writePrivateFile(path, bytes));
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

  // @MX:NOTE: [AUTO] Checked before and after: mkdir(recursive) would bring back a folder the withdrawal removed meanwhile.
  // @MX:SPEC: SPEC-AUTH-001 REQ-017
  private async write(runId: string, put: () => Promise<void>): Promise<void> {
    if (this.erased?.hasRun(runId)) throw new Error("The run was erased");
    await privateFolder(join(this.root, runId));
    await put();
    if (this.erased?.hasRun(runId)) {
      await this.deleteRun(runId);
      throw new Error("The run was erased");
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
