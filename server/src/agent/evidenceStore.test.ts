import { createHash } from "node:crypto";
import { existsSync, lstatSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, statSync, symlinkSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { afterEach, beforeEach, describe, expect, it } from "vitest";
import { EvidenceStore, PLACEHOLDER_PNG } from "./evidenceStore.js";

// SPEC-AGENT-001 M2: evidence files (REQ-013, AC-013; path checks G-9).

const RUN = "22222222-2222-4222-8222-222222222222";
const OTHER = "33333333-3333-4333-8333-333333333333";

describe("EvidenceStore", () => {
  let root: string;
  let store: EvidenceStore;
  beforeEach(() => {
    root = mkdtempSync(join(tmpdir(), "evidence-"));
    store = new EvidenceStore(root, { clock: () => new Date("2026-12-06T01:02:03.000Z") });
  });
  afterEach(() => rmSync(root, { recursive: true, force: true }));

  it("copies the fixed placeholder PNG into the run folder; size and SHA-256 match the file (AC-013)", async () => {
    const ref = await store.addPlaceholder(RUN);
    expect(ref).toMatchObject({ kind: "screenshot", mime: "image/png", at: "2026-12-06T01:02:03.000Z" });
    expect(ref.id).toMatch(/^[0-9a-f-]{36}$/);
    const file = readFileSync(join(root, RUN, `${ref.id}.png`));
    expect(file.equals(readFileSync(PLACEHOLDER_PNG))).toBe(true);
    expect(ref.bytes).toBe(file.length);
    expect(ref.sha256).toBe(createHash("sha256").update(file).digest("hex"));
  });

  it("reads back the same bytes only for the right run and a well-formed id (G-9)", async () => {
    const ref = await store.addPlaceholder(RUN);
    expect((await store.read(RUN, ref))?.equals(readFileSync(PLACEHOLDER_PNG))).toBe(true);
    expect(await store.read(OTHER, ref)).toBeUndefined();
    expect(await store.read(RUN, { ...ref, id: "../../etc/passwd" })).toBeUndefined();
    expect(await store.read(RUN, { ...ref, id: "44444444-4444-4444-8444-444444444444" })).toBeUndefined();
    expect(await store.read("../x", ref)).toBeUndefined();
  });

  it("deletes a run folder; a missing folder is fine", async () => {
    await store.addPlaceholder(RUN);
    await store.deleteRun(RUN);
    expect(existsSync(join(root, RUN))).toBe(false);
    await expect(store.deleteRun(RUN)).resolves.toBeUndefined();
    await expect(store.deleteRun("../..")).resolves.toBeUndefined();
    expect(existsSync(root)).toBe(true);
  });
});

// PR②c review N-6: evidence is the owner's from the first byte, and a link in the way is not followed.
describe("EvidenceStore files and folders", () => {
  let base: string;
  beforeEach(() => {
    base = mkdtempSync(join(tmpdir(), "evidence-modes-"));
  });
  afterEach(() => rmSync(base, { recursive: true, force: true }));

  it("folders are 0700 and files 0600 when they are made", async () => {
    const root = join(base, "run-evidence");
    const store = new EvidenceStore(root);
    const text = await store.addText(RUN, "본문", { where: "a.test/", fetchedAt: "2026-12-06T01:02:03.000Z" });
    const png = await store.addPlaceholder(RUN);
    expect([statSync(root).mode & 0o777, statSync(join(root, RUN)).mode & 0o777]).toEqual([0o700, 0o700]);
    for (const name of [`${text.id}.txt`, `${png.id}.png`]) expect(statSync(join(root, RUN, name)).mode & 0o777).toBe(0o600);
  });

  it("a run folder that is a link is not written through", async () => {
    const root = join(base, "run-evidence");
    const elsewhere = join(base, "elsewhere");
    mkdirSync(root);
    mkdirSync(elsewhere);
    symlinkSync(elsewhere, join(root, RUN));
    const store = new EvidenceStore(root);
    await expect(store.addText(RUN, "본문", { where: "a.test/", fetchedAt: "2026-12-06T01:02:03.000Z" })).rejects.toThrow();
    expect(readdirSync(elsewhere)).toEqual([]);
    expect(lstatSync(join(root, RUN)).isSymbolicLink()).toBe(true);
  });
});
