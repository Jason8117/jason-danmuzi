import { createHmac } from "node:crypto";
import { describe, expect, it, vi } from "vitest";
import { FakePhoneCodeSender, SOLAPI_TIMEOUT_MS, SolapiCodeSender } from "./phoneCodeSender.js";

// SPEC-AUTH-001 design.md §8: the senders. The vendor is never reached; a pretend fetch answers.

describe("the vendor sender", () => {
  it("signs with the secret, sends the domestic numbers and never the secret itself", async () => {
    const seen: { url: string; init: RequestInit }[] = [];
    const sender = new SolapiCodeSender(
      { apiKey: "key-1", apiSecret: "secret-1", from: "02-1588-0000", baseUrl: "https://vendor.test" },
      async (url, init) => {
        seen.push({ url, init });
        return Response.json({ groupId: "g" });
      },
      () => Date.parse("2026-12-26T00:00:00.000Z"),
    );
    await sender.send("+821012345678", "[콜비] 인증번호 123456");
    expect(seen[0]!.url).toBe("https://vendor.test/messages/v4/send");
    expect(JSON.parse(String(seen[0]!.init.body))).toEqual({ message: { to: "01012345678", from: "0215880000", text: "[콜비] 인증번호 123456" } });
    const header = new Headers(seen[0]!.init.headers).get("authorization")!;
    const parts = Object.fromEntries([...header.matchAll(/(\w+)=([^,\s]+)/g)].map((m) => [m[1], m[2]]));
    expect(header.startsWith("HMAC-SHA256 apiKey=key-1, date=2026-12-26T00:00:00.000Z, salt=")).toBe(true);
    expect(parts.signature).toBe(createHmac("sha256", "secret-1").update(parts.date! + parts.salt!).digest("hex"));
    expect(header).not.toContain("secret-1");
  });

  it("an answer that is not ok rejects with the status only", async () => {
    const sender = new SolapiCodeSender({ apiKey: "k", apiSecret: "s", from: "0215880000" }, async () => new Response("+821012345678 bad", { status: 400 }));
    await expect(sender.send("+821012345678", "x")).rejects.toThrow(/^The text-message vendor answered 400$/);
  });
});

describe("PR④ review S2: a vendor that never answers", () => {
  it("gives up after the time limit, aborts the request and refuses redirects", async () => {
    vi.useFakeTimers();
    try {
      let init: RequestInit | undefined;
      const sender = new SolapiCodeSender({ apiKey: "k", apiSecret: "s", from: "0215880000" }, (_url, given) => {
        init = given;
        return new Promise<Response>(() => {});
      });
      const outcome = sender.send("+821012345678", "x").then(
        () => "sent",
        (error: Error) => error.message,
      );
      await vi.advanceTimersByTimeAsync(SOLAPI_TIMEOUT_MS);
      expect(await outcome).not.toBe("sent");
      expect(init?.signal?.aborted).toBe(true);
      expect(init?.redirect).toBe("error");
    } finally {
      vi.useRealTimers();
    }
  });
});

describe("the practice sender", () => {
  it("sends nothing anywhere and has the fixed code", async () => {
    const sender = new FakePhoneCodeSender();
    await sender.send();
    expect([sender.fixedCode, sender.sent]).toEqual(["000000", 1]);
  });
});
