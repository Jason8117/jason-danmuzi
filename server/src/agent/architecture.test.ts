import { readFileSync, readdirSync } from "node:fs";
import { sep } from "node:path";
import { describe, expect, it } from "vitest";

// SPEC-AGENT-001 M2: module boundaries of server/src/agent (design.md §1). The run framework never reaches the HTTP
// layer, call providers or services; the phone adapter sees only the CallStarter port, the place search only its port.

const files = readdirSync(new URL("./", import.meta.url), { recursive: true, encoding: "utf8" })
  .filter((file) => file.endsWith(".ts") && !file.endsWith(".test.ts") && !file.includes("__fixtures__"))
  .map((file) => file.split(sep).join("/"));

const source = (file: string) => readFileSync(new URL(`./${file}`, import.meta.url), "utf8");
const imports = (text: string) =>
  [...text.matchAll(/(?:^|\n)\s*(?:import|export)\b[^;]*?\bfrom\s+"([^"]+)"/g)].map((match) => match[1] ?? "");

describe("agent module boundaries (SPEC-AGENT-001)", () => {
  it("covers the M2 files", () => {
    for (const file of ["runService.ts", "runStore.ts", "evidenceStore.ts", "tools/phoneTool.ts", "tools/fakeTools.ts"]) expect(files).toContain(file);
  });

  it("agent/ does not import http, providers, services or store", () => {
    const bad = files.flatMap((file) =>
      imports(source(file))
        .filter((specifier) => /\/(http|providers|services|store)\//.test(specifier))
        .map((specifier) => `${file}: ${specifier}`),
    );
    expect(bad).toEqual([]);
  });

  it("the phone adapter and the service reach calls and places through type-only ports", () => {
    for (const file of ["tools/phoneTool.ts", "runService.ts"]) {
      const lines = source(file)
        .split("\n")
        .filter((line) => /from "\.\.\/(\.\.\/)?(places|domain\/types)/.test(line));
      expect(lines.every((line) => line.startsWith("import type")), file).toBe(true);
    }
    expect(imports(source("tools/phoneTool.ts")).filter((s) => s.includes("callService"))).toEqual([]);
  });

  it("no any for external data", () => {
    const offending = files.flatMap((file) =>
      source(file)
        .split("\n")
        .map((line, index) => `${file}:${index + 1}: ${line.trim()}`)
        .filter((line) => /Record<string, any>|:\s*any\b|as any\b/.test(line)),
    );
    expect(offending).toEqual([]);
  });
});
