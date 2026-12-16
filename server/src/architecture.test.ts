import { existsSync, readdirSync, readFileSync } from "node:fs";
import { posix, sep } from "node:path";
import { describe, expect, it } from "vitest";

/** Reads a source file relative to src/, so the rules check the code as written. */
const source = (path: string) => readFileSync(new URL(`./${path}`, import.meta.url), "utf8");

/** Lines of `text` that contain any of `needles`, as "line: text" for readable failures. */
function linesContaining(text: string, needles: string[]): string[] {
  return text
    .split("\n")
    .map((line, index) => `${index + 1}: ${line.trim()}`)
    .filter((line) => needles.some((needle) => line.includes(needle)));
}

describe("module boundaries (SPEC-ARCH-001)", () => {
  // AC-001 / REQ-001
  it("http layer does not know concrete providers", () => {
    const app = source("http/app.ts");
    expect(
      linesContaining(app, ["providers/kat", "KatCallProvider", "simulatedProvider", "realtimeBridge", '"/kat/"', '=== "kat"']),
    ).toEqual([]);
  });

  // AC-006 / REQ-007, REQ-008 (bridge part; the full providers/** rule lands with the scenario move in M5)
  // AC-012 / REQ-013
  it("no any for external data", () => {
    const anyPattern = /Record<string, any>|:\s*any\b|as any\b/;
    for (const file of ["providers/kat/katProvider.ts", "providers/realtimeBridge.ts"]) {
      const offending = source(file)
        .split("\n")
        .map((line, index) => `${file}:${index + 1}: ${line.trim()}`)
        .filter((line) => anyPattern.test(line));
      expect(offending).toEqual([]);
    }
  });

  it("the realtime bridge does not import brain", () => {
    expect(linesContaining(source("providers/realtimeBridge.ts"), ['from "../brain/', 'from "../../brain/'])).toEqual([]);
  });

  // AC-006 / REQ-007
  it("providers do not import brain", () => {
    const files = readdirSync(new URL("./providers/", import.meta.url), { recursive: true, encoding: "utf8" })
      .filter((file) => file.endsWith(".ts") && !file.endsWith(".test.ts"))
      .map((file) => `providers/${file.split(sep).join("/")}`);
    expect(files).toContain("providers/kat/katProvider.ts");

    const offending = files.flatMap((file) =>
      linesContaining(source(file), ['from "../brain/', 'from "../../brain/']).map((line) => `${file}:${line}`),
    );
    expect(offending).toEqual([]);
    // No re-export left behind for providers to reach through.
    expect(existsSync(new URL("./brain/scenario.ts", import.meta.url))).toBe(false);
  });
});

/** Non-test source files under places/, as paths relative to src/. */
function placesFiles(): string[] {
  return readdirSync(new URL("./places/", import.meta.url), { recursive: true, encoding: "utf8" })
    .filter((file) => file.endsWith(".ts") && !file.endsWith(".test.ts"))
    .map((file) => `places/${file.split(sep).join("/")}`);
}

/** Module specifiers a file imports or re-exports. */
function importedModules(text: string): string[] {
  return [...text.matchAll(/(?:^|\n)\s*(?:import|export)\b[^;]*?\bfrom\s+"([^"]+)"|(?:^|\n)\s*import\s+"([^"]+)"/g)].map(
    (match) => match[1] ?? match[2] ?? "",
  );
}

describe("place search boundaries (SPEC-PLACE-001)", () => {
  // AC-008 / REQ-008, REQ-004 (design.md D2 rules 1 and 2)
  it("places module stays stateless and out of store, brain and services", () => {
    const files = placesFiles();
    expect(files).toContain("places/kakaoLocalPlaceSearch.ts");
    expect(files).toContain("places/placeSearch.ts");

    const allowed = (specifier: string) =>
      specifier.startsWith("./") || specifier.startsWith("../domain/") || specifier === "../logger.js" || specifier === "zod";
    const badImports = files.flatMap((file) =>
      importedModules(source(file))
        .filter((specifier) => !allowed(specifier))
        .map((specifier) => `${file}: ${specifier}`),
    );
    expect(badImports).toEqual([]);

    const forbidden = files.flatMap((file) =>
      linesContaining(source(file), [
        'from "../store/',
        'from "../brain/',
        'from "../services/',
        '"node:fs',
        '"fs"',
        "new Map(",
        "new Set(",
        "WeakMap",
        "localStorage",
      ]).map((line) => `${file}:${line}`),
    );
    expect(forbidden).toEqual([]);

    // No module-level mutable state (a cache would need one).
    const moduleLets = files.flatMap((file) =>
      source(file)
        .split("\n")
        .map((line, index) => `${file}:${index + 1}: ${line}`)
        .filter((line) => /^[^:]+:\d+: (export )?(let|var) /.test(line)),
    );
    expect(moduleLets).toEqual([]);
  });

  // AC-008 / REQ-008 (design.md D2 rule 3)
  it("http layer does not know concrete place providers", () => {
    expect(
      linesContaining(source("http/app.ts"), ["kakaoLocal", "KakaoLocalPlaceSearch", "simulatedPlaceSearch", "SimulatedPlaceSearch", "dapi.kakao.com"]),
    ).toEqual([]);
  });

  // AC-008 / REQ-008 (design.md D2 rule 4)
  it("no any for place provider data", () => {
    const anyPattern = /Record<string, any>|:\s*any\b|as any\b/;
    const offending = placesFiles().flatMap((file) =>
      source(file)
        .split("\n")
        .map((line, index) => `${file}:${index + 1}: ${line.trim()}`)
        .filter((line) => anyPattern.test(line)),
    );
    expect(offending).toEqual([]);
  });
});

/** Non-test source files under routines/, as paths relative to src/. */
function routinesFiles(): string[] {
  if (!existsSync(new URL("./routines/", import.meta.url))) return [];
  return readdirSync(new URL("./routines/", import.meta.url), { recursive: true, encoding: "utf8" })
    .filter((file) => file.endsWith(".ts") && !file.endsWith(".test.ts"))
    .map((file) => `routines/${file.split(sep).join("/")}`);
}

describe("routine boundaries (SPEC-ROUTINE-001)", () => {
  // AC-008 / REQ-008 (design.md D2 rule 1)
  it("routines module stays out of providers, brain, services and places", () => {
    const files = routinesFiles();
    expect(files).toContain("routines/routineService.ts");
    expect(files).toContain("routines/routineStore.ts");

    const allowed = (file: string, specifier: string) =>
      specifier.startsWith("./") ||
      specifier === "../events/eventBus.js" ||
      specifier === "../logger.js" ||
      specifier === "node:crypto" ||
      specifier === "zod" ||
      (file === "routines/routineStore.ts" && (specifier === "node:fs/promises" || specifier === "node:path"));
    const badImports = files.flatMap((file) =>
      importedModules(source(file))
        .filter((specifier) => !allowed(file, specifier))
        .map((specifier) => `${file}: ${specifier}`),
    );
    expect(badImports).toEqual([]);
  });

  // AC-008 / REQ-008 (design.md D2 rule 2)
  it("http layer does not know the concrete routine store", () => {
    const app = source("http/app.ts");
    expect(linesContaining(app, ["JsonFileRoutineStore", "InMemoryRoutineStore", "routines/routineStore"])).toEqual([]);
    const routineImports = importedModules(app).filter((specifier) => specifier.includes("routines/"));
    expect(routineImports.every((s) => s === "../routines/routineService.js" || s === "../routines/types.js")).toBe(true);
  });

  // AC-008 / REQ-008 (design.md D2 rule 3)
  it("no any for routine data", () => {
    const anyPattern = /Record<string, any>|:\s*any\b|as any\b|<any>/;
    const files = routinesFiles();
    expect(files.length).toBeGreaterThan(0);
    const offending = files.flatMap((file) =>
      source(file)
        .split("\n")
        .map((line, index) => `${file}:${index + 1}: ${line.trim()}`)
        .filter((line) => anyPattern.test(line)),
    );
    expect(offending).toEqual([]);
  });
});

describe("model layer boundaries (SPEC-SRV-001)", () => {
  // plan.md §B.2: the model layer only talks to providers' HTTP APIs; it never reaches services, store or call providers.
  it("brain/models/ does not import services, store or providers", () => {
    const files = readdirSync(new URL("./brain/models/", import.meta.url), { recursive: true, encoding: "utf8" })
      .filter((file) => file.endsWith(".ts") && !file.endsWith(".test.ts"))
      .map((file) => `brain/models/${file.split(sep).join("/")}`);
    expect(files).toContain("brain/models/router.ts");
    const bad = files.flatMap((file) =>
      importedModules(source(file))
        .filter((specifier) => /\/(services|store|providers)\//.test(specifier))
        .map((specifier) => `${file}: ${specifier}`),
    );
    expect(bad).toEqual([]);
  });
});

/** From `declaration` to the first closing brace at two-space indentation (the end of a class method). */
function methodBody(text: string, declaration: string): string {
  const start = text.indexOf(declaration);
  if (start === -1) return "";
  const end = text.indexOf("\n  }\n", start);
  return end === -1 ? "" : text.slice(start, end);
}

describe("call guidance stays a note (SPEC-SRV-002 AC-003)", () => {
  const forbidden = ["respondToApproval", "hangup", ".create(", "createOnce", "resolveApproval", "endSession", ".cancel("];

  it("CallService.addGuidance never approves, creates or hangs up", () => {
    const body = methodBody(source("services/callService.ts"), "  addGuidance(");
    expect(body.length).toBeGreaterThan(100);
    expect(linesContaining(body, forbidden)).toEqual([]);
  });

  it("the guidance route handler only delegates to addGuidance", () => {
    const app = source("http/app.ts");
    const start = app.indexOf('app.post("/v1/tasks/:id/guidance"');
    expect(start).toBeGreaterThan(-1);
    const handler = app.slice(start, app.indexOf("\n  });\n", start));
    expect(handler).toContain("calls.addGuidance(");
    expect(linesContaining(handler, forbidden)).toEqual([]);
  });
});

/** Non-test source files under src/, as paths relative to src/. */
function allFiles(): string[] {
  return readdirSync(new URL("./", import.meta.url), { recursive: true, encoding: "utf8" })
    .map((file) => file.split(sep).join("/"))
    .filter((file) => file.endsWith(".ts") && !file.endsWith(".test.ts") && !file.includes("__fixtures__/"));
}

/** The class method each call of `needle` sits in, as "file method", without repeats. */
function methodsCalling(needle: string): string[] {
  const found = new Set<string>();
  for (const file of allFiles()) {
    let method = "(top level)";
    for (const line of source(file).split("\n")) {
      method = /^  (?:private |static )?(?:async )?(\w+)\(.*(?:\{|\()$/.exec(line)?.[1] ?? method;
      if (line.includes(needle)) found.add(`${file} ${method}`);
    }
  }
  return [...found].sort();
}

describe("records of one user (SPEC-AUTH-001)", () => {
  // AC-008 e (design.md §4.3): work that no request asked for, and server-wide counts. Nothing here may answer a user
  // with another user's record; a new caller belongs in the design table first.
  it("only background work and server-wide counts call listAll()", () => {
    expect(methodsCalling(".listAll()")).toEqual([
      "agent/runService.ts countAll",
      "agent/runService.ts recover",
      "agent/runService.ts sweep",
      "services/callService.ts assertWithinLimits",
      "services/callService.ts callsInLastDay",
      "services/callService.ts countScheduled",
      "services/callService.ts fireScheduled",
      "services/callService.ts recoverInterruptedTasks",
      "services/callService.ts scheduledIds",
      "services/callService.ts terminateActiveCalls",
    ]);
  });

  it("nothing but the stores uses the unscoped list()", () => {
    expect(methodsCalling("store.list()")).toEqual([]);
  });

  // design.md §2: who a request acts for never depends on records, services or HTTP.
  it("auth imports only domain types and node:crypto, and auth/identity also jose", () => {
    const files = allFiles().filter((file) => file.startsWith("auth/"));
    expect(files).toContain("auth/staticToken.ts");
    const allowed = (file: string, specifier: string) =>
      specifier.startsWith(".")
        ? /^(?:auth|domain)\//.test(posix.join(posix.dirname(file), specifier))
        : specifier === "node:crypto" || (specifier === "jose" && file.startsWith("auth/identity/"));
    const bad = files.flatMap((file) =>
      importedModules(source(file))
        .filter((specifier) => !allowed(file, specifier))
        .map((specifier) => `${file}: ${specifier}`),
    );
    expect(bad).toEqual([]);
  });

  // SPEC-AUTH-001 design.md §10: the token library stays where identity tokens are checked.
  it("jose is imported in auth/identity only", () => {
    const users = allFiles().filter((file) => !file.startsWith("auth/identity/") && /["']jose["']/.test(source(file)));
    expect(users).toEqual([]);
  });
});

describe("accounts storage stays out of the static server (SPEC-AUTH-001 plan §F.2, design.md §6)", () => {
  const files = readdirSync(new URL("./", import.meta.url), { recursive: true, encoding: "utf8" })
    .map((file) => file.split(sep).join("/"))
    .filter((file) => file.endsWith(".ts") && !file.endsWith(".test.ts"));

  it("node:sqlite is loaded in one place, when a database is opened", () => {
    const users = files.flatMap((file) => linesContaining(source(file), ['"node:sqlite"']).map((line) => `${file}: ${line.replace(/^\d+: /, "")}`));
    expect(users).toEqual([
      'store/sqlite/database.ts: import type { DatabaseSync } from "node:sqlite";',
      'store/sqlite/database.ts: const { DatabaseSync } = await import("node:sqlite");',
    ]);
  });

  it("outside store/sqlite only index.ts loads it, and only in accounts mode", () => {
    const users = files.filter((file) => !file.startsWith("store/sqlite/")).flatMap((file) =>
      source(file)
        .split("\n")
        .filter((line) => /(?:from|import\()\s*"[^"]*\/sqlite\//.test(line))
        .map((line) => `${file}: ${line.trim()}`),
    );
    expect(users).toEqual(['index.ts: ? await (await import("./store/sqlite/storage.js")).openAccountsStorage(config, { logger })']);
    expect(source("index.ts")).toMatch(/config\.AUTH_MODE === "accounts"\s*\? await \(await import\("\.\/store\/sqlite\/storage\.js"\)\)/);
  });

  // plan §F.3: the JSON files stay closed in accounts mode, and the last write of the usage counts is not left out.
  it("index.ts uses the accounts storage for every record and at shutdown", () => {
    const index = source("index.ts");
    for (const [field, opener] of [["tasks", "JsonFileTaskStore"], ["routines", "JsonFileRoutineStore"], ["runs", "JsonFileRunStore"]]) {
      expect(index.replace(/\s+/g, " ")).toMatch(new RegExp(`accounts\\?\\.${field} \\?\\? \\(?await ${opener}\\.open`));
    }
    expect(index).toContain("store: accounts ?? store,");
    expect(index).toContain("for (const warning of startWarnings(config)) logger.warn({}, warning);");
  });

  it("index.ts gives buildApp everything the container wired, the quota included", () => {
    expect(source("index.ts")).toContain("buildApp(appDeps(config, container))");
  });
});
