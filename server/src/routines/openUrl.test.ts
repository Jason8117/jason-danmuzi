import { describe, expect, it } from "vitest";
import { checkOpenUrl, DENIED_OPEN_URL_SCHEMES } from "./openUrl.js";

/**
 * design.md D7: the shared table, row for row the same as packages/kolbi_core/test/routines_test.dart.
 * `url: undefined` = rejected; `url: null` = no address (not a rejection).
 */
const OPEN_URL_VECTORS: Array<{ input: string; url: string | null | undefined }> = [
  { input: "https://m.example.com/attend?x=1", url: "https://m.example.com/attend?x=1" },
  { input: " https://example.com ", url: "https://example.com" },
  { input: "kakaotalk://open", url: "kakaotalk://open" },
  { input: "myapp://event/123", url: "myapp://event/123" },
  { input: "http://example.com", url: undefined },
  { input: "javascript:alert(1)", url: undefined },
  { input: "JavaScript:alert(1)", url: undefined },
  { input: "data:text/html,x", url: undefined },
  { input: "file:///etc/passwd", url: undefined },
  { input: "intent://scan/#Intent;scheme=zxing;end", url: undefined },
  { input: "tel:01012345678", url: undefined },
  { input: "https://user:pw@example.com", url: undefined },
  { input: "https://exa mple.com", url: undefined },
  { input: "example.com", url: undefined },
  { input: "https://", url: undefined },
  { input: `https://${"a".repeat(2041)}`, url: undefined },
  { input: "HTTPS://Example.com/a", url: "HTTPS://Example.com/a" },
  { input: "https:example.com", url: undefined },
  { input: "https:///example.com", url: undefined },
  { input: "telprompt:112", url: undefined },
  { input: "TelPrompt:119", url: undefined },
  { input: "telprompt://01012345678", url: undefined },
  { input: "facetime://x", url: undefined },
  { input: "facetime-prompt://01012345678", url: undefined },
  { input: "sip://user@example.com", url: undefined },
  { input: "itms-services://?action=download-manifest", url: undefined },
  { input: "shortcuts://run-shortcut?name=x", url: undefined },
  { input: "kakaotalk:open", url: undefined },
  { input: "https://a.com:99999/", url: undefined },
  { input: "https://a%20b.com", url: undefined },
  { input: "https://a%00.com", url: undefined },
  { input: "https://ex%2Fample.com", url: undefined },
  { input: "", url: null },
  { input: "   ", url: null },
];

const DENIED = [
  "http", "javascript", "vbscript", "data", "blob", "file", "filesystem", "content", "about", "chrome",
  "chrome-extension", "view-source", "ws", "wss", "ftp",
  "intent", "android-app",
  "tel", "telprompt", "sms", "smsto", "mms", "mmsto", "imessage", "mailto", "facetime", "facetime-audio",
  "facetime-group", "facetime-prompt", "facetime-audio-prompt", "sip", "sips", "callto", "wtai",
  "itms", "itmss", "itms-apps", "itms-appss", "itms-services", "market", "shortcuts", "prefs", "app-prefs",
  "app-settings",
];

describe("open url rule (SPEC-ROUTINE-001 design.md D7)", () => {
  // AC-006 / REQ-006
  it("open url vectors shared with the app", () => {
    expect(OPEN_URL_VECTORS).toHaveLength(34); // 33 table rows; the last row has two inputs.
    for (const { input, url } of OPEN_URL_VECTORS) {
      const check = checkOpenUrl(input);
      if (url === undefined) {
        expect(check, input).toEqual({ ok: false });
      } else {
        expect(check, input).toEqual({ ok: true, url });
      }
    }

    expect([...DENIED_OPEN_URL_SCHEMES].sort()).toEqual([...DENIED].sort());
    expect(DENIED_OPEN_URL_SCHEMES.has("https")).toBe(false);
    for (const scheme of DENIED) {
      expect(checkOpenUrl(`${scheme}://x`), scheme).toEqual({ ok: false });
    }
    expect(checkOpenUrl("https://x")).toEqual({ ok: true, url: "https://x" });

    // Never throws, whatever the parser thinks of the input.
    expect(() => checkOpenUrl("myapp://%zz")).not.toThrow();
    for (const odd of ["https://[::1", "a://b", "\u0000https://x", "https://x\\y", "x".repeat(3000)]) {
      expect(() => checkOpenUrl(odd), odd).not.toThrow();
      expect(checkOpenUrl(odd), odd).toEqual({ ok: false });
    }
    expect(checkOpenUrl(42)).toEqual({ ok: false });
  });
});
