import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import { quietLog } from "./agent/__fixtures__/harness.js";
import { loadConfig } from "./config.js";
import { type Container, appDeps, createContainer } from "./container.js";
import { buildApp } from "./http/app.js";
import { InMemoryTaskStore } from "./store/taskStore.js";

// SPEC-MEM-001 M1 design.md §3.1 (REQ-019, AC-019c): the two feature names and CONTEXT_MEMORY=off.

const TOKEN = "mem-wiring-token";
const auth = { authorization: `Bearer ${TOKEN}` };

let dir: string;
const opened: Container[] = [];
afterEach(() => {
  for (const c of opened.splice(0)) c.runs?.stop();
  if (dir) rmSync(dir, { recursive: true, force: true });
});

function container(env: Record<string, string>) {
  dir = mkdtempSync(join(tmpdir(), "mem-wiring-"));
  const config = loadConfig({ DATA_FILE: join(dir, "tasks.json"), API_TOKEN: TOKEN, CALL_PROVIDER: "simulated", ...env });
  const c = createContainer(config, new InMemoryTaskStore(), quietLog as never);
  opened.push(c);
  return { c, config };
}

async function features(env: Record<string, string>) {
  const { c, config } = container(env);
  const app = await buildApp({ ...appDeps(config, c), logger: false });
  try {
    return { enabled: c.contextMemoryEnabled, features: (await app.inject({ method: "GET", url: "/v1/config", headers: auth })).json().features as string[] };
  } finally {
    await app.close();
  }
}

describe("CONTEXT_MEMORY (design.md §3.1)", () => {
  it("parses on / off / unset; another value fails start-up", () => {
    const base = { DATA_FILE: "x.json", API_TOKEN: TOKEN };
    expect(loadConfig(base).CONTEXT_MEMORY).toBe("on");
    expect(loadConfig({ ...base, CONTEXT_MEMORY: "on" }).CONTEXT_MEMORY).toBe("on");
    expect(loadConfig({ ...base, CONTEXT_MEMORY: "off" }).CONTEXT_MEMORY).toBe("off");
    expect(() => loadConfig({ ...base, CONTEXT_MEMORY: "maybe" })).toThrow();
  });

  it("with the AI brain and unset: both names are announced", async () => {
    const s = await features({ OPENAI_API_KEY: "sk-test" });
    expect(s.enabled).toBe(true);
    expect(s.features).toEqual(expect.arrayContaining(["conversation_context", "memory"]));
  });

  it("CONTEXT_MEMORY=off: neither name", async () => {
    const s = await features({ OPENAI_API_KEY: "sk-test", CONTEXT_MEMORY: "off" });
    expect(s.enabled).toBe(false);
    expect(s.features).not.toContain("conversation_context");
    expect(s.features).not.toContain("memory");
  });

  it("the rules brain only (no key): neither name", async () => {
    const s = await features({});
    expect(s.enabled).toBe(false);
    expect(s.features).not.toContain("conversation_context");
    expect(s.features).not.toContain("memory");
  });
});
