import { randomBytes } from "node:crypto";
import { describe, expect, it } from "vitest";
import { ipKey, RateLimit } from "./rateLimit.js";
import { decodeAuthSecret, deriveKey, seal, unseal } from "./secrets.js";

// SPEC-AUTH-001 design.md §3.2 (AUTH_SECRET, attempt limits).

describe("AUTH_SECRET", () => {
  it("is base64 of at least 32 bytes", () => {
    expect(decodeAuthSecret(Buffer.alloc(32, 7).toString("base64"))).toHaveLength(32);
    for (const value of [Buffer.alloc(31, 7).toString("base64"), "x".repeat(20), `${"a".repeat(60)} !`, ""]) expect(decodeAuthSecret(value)).toBeUndefined();
  });

  it("gives another key for another use and another secret", () => {
    const secret = randomBytes(32);
    const keys = [deriveKey(secret, "a"), deriveKey(secret, "b"), deriveKey(randomBytes(32), "a")].map((key) => key.toString("hex"));
    expect(new Set(keys).size).toBe(3);
    expect(deriveKey(secret, "a").toString("hex")).toBe(keys[0]);
  });

  it("encrypted values open only with their key, in their place, unaltered", () => {
    const key = randomBytes(32);
    const sealed = seal(key, "토큰", "row-1");
    expect(seal(key, "토큰", "row-1")).not.toBe(sealed);
    expect(unseal(key, sealed, "row-1")).toBe("토큰");
    const altered = Buffer.from(sealed.slice(3), "base64url");
    altered[altered.length - 1]! ^= 1;
    for (const bad of [unseal(randomBytes(32), sealed, "row-1"), unseal(key, sealed, "row-2"), unseal(key, `v1.${altered.toString("base64url")}`, "row-1"), unseal(key, "v1.AAAA", "row-1"), unseal(key, "v2.x", "row-1")]) {
      expect(bad).toBeUndefined();
    }
  });
});

describe("attempt limits", () => {
  it("count per key and say how long to wait", () => {
    let now = 1_000_000;
    const limit = new RateLimit(2, 60_000, () => now);
    expect([limit.take("a"), limit.take("a")]).toEqual([0, 0]);
    now += 15_500;
    expect(limit.take("a")).toBe(45);
    expect(limit.take("b")).toBe(0);
    now += 44_500;
    expect(limit.take("a")).toBe(0);
  });

  it("forget keys whose minute is over, and do not block until an old wrong time returns", () => {
    let now = 1_000_000_000;
    const limit = new RateLimit(1, 60_000, () => now);
    for (let n = 0; n < 1000; n += 1) limit.take(`ip-${n}`);
    expect(limit.size).toBe(1000);
    now += 60_000;
    limit.take("next");
    expect(limit.size).toBe(1);
    now -= 500_000_000;
    expect(limit.take("next")).toBe(0);
  });

  it("an IPv6 network of one customer is one key; IPv4 stays itself", () => {
    expect(ipKey("203.0.113.9")).toBe("203.0.113.9");
    expect(ipKey("::ffff:203.0.113.9")).toBe("203.0.113.9");
    expect(ipKey("2001:db8:1:2:a:b:c:d")).toBe("2001:db8:1:2::/64");
    expect(ipKey("2001:0DB8:1:2::1")).toBe("2001:db8:1:2::/64");
    expect(ipKey("2001:db8::1")).toBe("2001:db8:0:0::/64");
    expect(ipKey("::1")).toBe("0:0:0:0::/64");
    expect(ipKey("2001:db8:1:3::1")).not.toBe(ipKey("2001:db8:1:2::1"));
  });
});
