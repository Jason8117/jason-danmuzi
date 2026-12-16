import { createServer, type Server } from "node:http";
import type { AddressInfo } from "node:net";
import { setFlagsFromString } from "node:v8";
import { runInNewContext } from "node:vm";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { z } from "zod";
import { LookupService } from "./lookupService.js";
import { postForJson } from "./openaiText.js";
import { ModelRouter } from "./router.js";
import type { SearchModel } from "./search.js";
import { timeoutSignal } from "./timeoutSignal.js";
import type { TextModel } from "./types.js";

// On Node 23 a garbage collection drops AbortSignal.timeout() signals that only AbortSignal.any() refers to. The
// attempt limit then never fires: a provider that hangs uses up the whole budget and the next one is never asked.
// These tests send real requests to a loopback server that never answers while garbage is collected.
setFlagsFromString("--expose-gc");
const collectGarbage = runInNewContext("gc") as () => void;

const log = { info: () => {}, warn: () => {} };
let server: Server;
let url: string;
let collector: NodeJS.Timeout;

beforeAll(async () => {
  server = createServer(() => {});
  await new Promise<void>((resolve) => server.listen(0, "127.0.0.1", resolve));
  url = `http://127.0.0.1:${(server.address() as AddressInfo).port}/`;
  collector = setInterval(() => collectGarbage(), 20);
});

afterAll(async () => {
  clearInterval(collector);
  server.closeAllConnections();
  await new Promise((resolve) => server.close(resolve));
});

const hang = (signal: AbortSignal) => postForJson(url, {}, {}, signal, () => undefined);

/** A model or search that never answers and records that it was asked. */
function hanging(name: string, asked: string[]) {
  const ask = (req: { signal: AbortSignal }) => {
    asked.push(name);
    return hang(req.signal);
  };
  return { provider: "openai", model: name, completeJson: ask, search: ask } as unknown as TextModel & SearchModel;
}

describe("model time limits survive garbage collection", () => {
  it("aborts with a TimeoutError", async () => {
    const signal = timeoutSignal(10);
    await new Promise((resolve) => signal.addEventListener("abort", resolve));
    expect((signal.reason as DOMException).name).toBe("TimeoutError");
  });

  it("router: the next provider is asked when the first one never answers", async () => {
    const asked: string[] = [];
    const steps = ["a", "b"].map((name) => ({ model: hanging(name, asked), attemptTimeoutMs: 200 }));
    const router = new ModelRouter({ intake: { task: "intake", steps, budgetMs: 1500 } }, log);

    expect(await router.run("intake", { system: "s", user: "u" }, z.object({}))).toEqual({ ok: false, reason: "timeout" });
    expect(asked).toEqual(["a", "b"]);
  });

  it("lookup: the next search is asked when the first one never answers", async () => {
    const asked: string[] = [];
    const steps = ["a", "b"].map((name) => ({ search: hanging(name, asked), organize: hanging(`${name}-organize`, asked) }));
    const lookup = new LookupService(steps, { dailyLimit: 5, log, budgetMs: 1500, searchAttemptMs: 200 });

    await expect(lookup.lookup({ query: "q", kind: "lookup" })).rejects.toMatchObject({ reason: "timeout" });
    expect(asked).toEqual(["a", "b"]);
  });
});
