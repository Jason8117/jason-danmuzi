import { describe, expect, it } from "vitest";
import {
  type AllowlistEntry,
  AllowlistError,
  PRACTICE_ALLOWLIST,
  SERVER_ALLOWLIST,
  allowlistErrors,
  assertAllowlist,
  checkSite,
  normalizeSite,
} from "./allowlist.js";

// SPEC-AGENT-001 M1: allowlist frame (AC-011a~d, REQ-011, design §2.7).

describe("normalizeSite", () => {
  it("lower-cases, trims and drops trailing dots; rejects anything that is not a bare host", () => {
    expect(normalizeSite(" SHOP.example.test. ")).toBe("shop.example.test");
    expect(normalizeSite("shop.example.test..")).toBe("shop.example.test");
    for (const bad of ["", ".", "https://shop.example.test", "shop.example.test/a", "shop.example.test:443", "a b.test", "user@shop.test", "..x.test"]) {
      expect(normalizeSite(bad)).toBeNull();
    }
  });
});

describe("checkSite with the practice list (AC-011a, AC-011b)", () => {
  it.each([
    ["SHOP.example.test.", "web.read", { ok: true, commerce: true }],
    ["a.mall.example.test", "web.read", { ok: true, commerce: true }],
    ["shop.example.test.evil.com", "web.read", { ok: false, code: "site_not_allowed" }],
    ["evil.example.com", "web.read", { ok: false, code: "site_not_allowed" }],
    ["sub.shop.example.test", "web.read", { ok: false, code: "site_not_allowed" }],
    ["https://shop.example.test", "web.read", { ok: false, code: "site_not_allowed" }],
    ["shop.example.test", "web.submit", { ok: false, code: "site_action_not_allowed" }],
    ["form.example.test", "web.commit", { ok: false, code: "site_action_not_allowed" }],
    ["shop.example.test", "web.commit", { ok: true, commerce: true }],
    ["shop.example.test", "web.pay", { ok: true, commerce: true }],
    ["form.example.test", "web.submit", { ok: true, commerce: false }],
    ["inject.example.test", "web.read", { ok: true, commerce: false }],
  ] as const)("%s %s", (site, action, expected) => {
    expect(checkSite(PRACTICE_ALLOWLIST, site, action)).toMatchObject(expected);
  });

  it("the server list is empty, so every site is refused (OD-6)", () => {
    expect(SERVER_ALLOWLIST).toEqual([]);
    expect(checkSite(SERVER_ALLOWLIST, "shop.example.test", "web.read")).toEqual({ ok: false, code: "site_not_allowed" });
  });

  it("both shipped lists pass the start-up check", () => {
    expect(allowlistErrors(PRACTICE_ALLOWLIST)).toEqual([]);
    expect(allowlistErrors(SERVER_ALLOWLIST)).toEqual([]);
  });
});

describe("overlapping entries (AC-011d)", () => {
  const list: AllowlistEntry[] = [
    { domain: "a.example.test", subdomains: true, actions: ["web.read"], commerce: false },
    { domain: "b.a.example.test", subdomains: false, actions: ["web.read", "web.submit"], commerce: false },
    { domain: "mall.example.test", subdomains: true, actions: ["web.read"], commerce: true },
    { domain: "x.mall.example.test", subdomains: false, actions: ["web.read", "web.commit"], commerce: true },
  ];

  it("the most specific entry decides the actions", () => {
    expect(allowlistErrors(list)).toEqual([]);
    expect(checkSite(list, "b.a.example.test", "web.submit")).toMatchObject({ ok: true, commerce: false });
    expect(checkSite(list, "c.a.example.test", "web.submit")).toEqual({ ok: false, code: "site_action_not_allowed" });
    expect(checkSite(list, "a.example.test", "web.read")).toMatchObject({ ok: true });
    expect(checkSite(list, "x.mall.example.test", "web.commit")).toMatchObject({ ok: true, commerce: true });
    expect(checkSite(list, "y.mall.example.test", "web.commit")).toEqual({ ok: false, code: "site_action_not_allowed" });
  });

  it("commerce carries down from any covering entry", () => {
    expect(checkSite(list, "deep.shop.mall.example.test", "web.read")).toMatchObject({ ok: true, commerce: true });
    // A list the start-up check would refuse; checkSite still reads the covered entry as commerce.
    const carried: AllowlistEntry[] = [
      { domain: "store.example.test", subdomains: true, actions: ["web.read"], commerce: true },
      { domain: "m.store.example.test", subdomains: false, actions: ["web.read"], commerce: false },
    ];
    expect(allowlistErrors(carried)).toHaveLength(1);
    expect(checkSite(carried, "m.store.example.test", "web.read")).toMatchObject({ ok: true, commerce: true });
  });
});

describe("start-up checks (AC-011c)", () => {
  it("rejects web.submit on a commerce entry", () => {
    const list: AllowlistEntry[] = [{ domain: "shop.example.test", subdomains: false, actions: ["web.read", "web.submit"], commerce: true }];
    expect(allowlistErrors(list)).toHaveLength(1);
    expect(() => assertAllowlist(list)).toThrow(AllowlistError);
  });

  it("rejects a non-commerce entry under a commerce entry that covers subdomains", () => {
    const list: AllowlistEntry[] = [
      { domain: "shop.example.test", subdomains: true, actions: ["web.read", "web.commit"], commerce: true },
      { domain: "pay.shop.example.test", subdomains: false, actions: ["web.submit"], commerce: false },
    ];
    expect(allowlistErrors(list)).toHaveLength(1);
    expect(() => assertAllowlist(list)).toThrow(AllowlistError);
  });

  it("allows a non-commerce subdomain when the commerce entry does not cover subdomains", () => {
    const list: AllowlistEntry[] = [
      { domain: "shop.example.test", subdomains: false, actions: ["web.read"], commerce: true },
      { domain: "help.shop.example.test", subdomains: false, actions: ["web.read", "web.submit"], commerce: false },
    ];
    expect(allowlistErrors(list)).toEqual([]);
  });

  it("rejects malformed entries: bad domain, duplicates, non-web actions, empty actions", () => {
    expect(allowlistErrors([{ domain: "https://x.test", subdomains: false, actions: ["web.read"], commerce: false }])).toHaveLength(1);
    expect(
      allowlistErrors([
        { domain: "x.test", subdomains: false, actions: ["web.read"], commerce: false },
        { domain: "X.test.", subdomains: true, actions: ["web.read"], commerce: false },
      ]),
    ).toHaveLength(1);
    expect(allowlistErrors([{ domain: "x.test", subdomains: false, actions: ["phone.call"], commerce: false }])).toHaveLength(1);
    expect(allowlistErrors([{ domain: "x.test", subdomains: false, actions: [], commerce: false }])).toHaveLength(1);
    expect(() => assertAllowlist([])).not.toThrow();
  });
});
