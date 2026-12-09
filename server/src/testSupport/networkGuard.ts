import net from "node:net";
import { afterEach } from "vitest";

// SPEC-WEB-001 REQ-022, design.md §9.1 (audit m-10): tests never reach the internet. Socket connections go only to
// loopback or a local socket path, and the real global fetch only to loopback. A fetch swapped in with
// vi.stubGlobal("fetch") replaces the guarded one, so stubbed tests are unaffected. A blocked attempt throws where it
// happens and also fails the test afterwards, in case the code under test swallowed the error.

const LOOPBACK_NAMES = new Set(["localhost", "127.0.0.1", "::1", "[::1]", "::ffff:127.0.0.1"]);

/** True for loopback host text (any 127.0.0.0/8 address, ::1, localhost). */
export function isLoopbackHost(host: string): boolean {
  const name = host.toLowerCase().replace(/\.$/, "");
  return LOOPBACK_NAMES.has(name) || /^127\.\d{1,3}\.\d{1,3}\.\d{1,3}$/.test(name) || name.endsWith(".localhost");
}

const violations: string[] = [];

/** Blocked attempts since the last call; a guard test takes them so they do not fail it afterwards. */
export function takeViolations(): string[] {
  return violations.splice(0, violations.length);
}

function block(what: string): never {
  violations.push(what);
  throw new Error(`networkGuard: tests may not reach ${what} (loopback only, SPEC-WEB-001 REQ-022)`);
}

type ConnectArgs = Parameters<net.Socket["connect"]>;

/** The host a Socket#connect call targets; undefined for a local socket path. */
function targetOf(args: unknown[]): string | undefined {
  let first = args[0];
  // net.connect hands Socket#connect its already-normalized [options, callback] array.
  if (Array.isArray(first)) first = first[0];
  if (typeof first === "object" && first !== null) {
    const options = first as { host?: unknown; path?: unknown };
    if (typeof options.path === "string") return undefined;
    return typeof options.host === "string" ? options.host : "localhost";
  }
  if (typeof first === "string" && !/^\d+$/.test(first)) return undefined;
  return typeof args[1] === "string" ? args[1] : "localhost";
}

const GUARDED = Symbol.for("kolbi.networkGuard");
const proto = net.Socket.prototype as net.Socket & { [GUARDED]?: true };
if (!proto[GUARDED]) {
  const connect = proto.connect;
  proto.connect = function guardedConnect(this: net.Socket, ...args: ConnectArgs) {
    const host = targetOf(args);
    if (host !== undefined && !isLoopbackHost(host)) block(`socket ${host}`);
    return connect.apply(this, args);
  } as net.Socket["connect"];
  proto[GUARDED] = true;

  const realFetch = globalThis.fetch;
  globalThis.fetch = function guardedFetch(input: Parameters<typeof fetch>[0], init?: Parameters<typeof fetch>[1]) {
    const href = typeof input === "string" ? input : input instanceof URL ? input.href : input.url;
    try {
      const host = URL.canParse(href) ? new URL(href).hostname : "";
      if (!isLoopbackHost(host)) block(`fetch ${host || "(unparsed url)"}`);
    } catch (error) {
      return Promise.reject(error);
    }
    return realFetch(input, init);
  } as typeof fetch;
}

afterEach(() => {
  const seen = takeViolations();
  if (seen.length > 0) throw new Error(`networkGuard: blocked network access during the test: ${seen.join(", ")}`);
});
