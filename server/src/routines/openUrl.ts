// SPEC-ROUTINE-001 design.md D7 (OD-5). The same rule and example table as packages/kolbi_core
// lib/src/routines/open_url.dart; change both together. Text checks run before any parsing so the two
// parsers (WHATWG URL here, Dart Uri there) cannot disagree on the table.

/** `url: null` = no address (blank input), which is not a rejection. */
export type OpenUrlCheck = { ok: true; url: string | null } | { ok: false };

/** Lower-case schemes never opened, even as `scheme://` (rule 5). `https` is not here: rule 3 alone admits it. */
export const DENIED_OPEN_URL_SCHEMES: ReadonlySet<string> = new Set([
  // Web, script and local resources.
  "http", "javascript", "vbscript", "data", "blob", "file", "filesystem", "content", "about", "chrome",
  "chrome-extension", "view-source", "ws", "wss", "ftp",
  // Android intents.
  "intent", "android-app",
  // Phone, messages, mail and video calls.
  "tel", "telprompt", "sms", "smsto", "mms", "mmsto", "imessage", "mailto", "facetime", "facetime-audio",
  "facetime-group", "facetime-prompt", "facetime-audio-prompt", "sip", "sips", "callto", "wtai",
  // App install, settings and shortcuts.
  "itms", "itmss", "itms-apps", "itms-appss", "itms-services", "market", "shortcuts", "prefs", "app-prefs",
  "app-settings",
]);

const REJECTED: OpenUrlCheck = { ok: false };
const FORBIDDEN_CHARS = /[\u0000-\u001F\u007F\s\\]/;
const APP_PREFIX = /^([^:/?#]+):\/\//;
const SCHEME = /^[a-z][a-z0-9+.-]{1,31}$/;

const PORT = /:(\d+)$/;

function portInRange(authority: string): boolean {
  const digits = PORT.exec(authority)?.[1];
  if (digits === undefined) return true;
  const trimmed = digits.replace(/^0+(?=\d)/, "");
  return trimmed.length <= 5 && Number(trimmed) <= 65535;
}

/** Parsing failures are rejections: the exception (which carries the input) never leaves this function. */
function parses(value: string): URL | undefined {
  try {
    return new URL(value);
  } catch {
    return undefined;
  }
}

// @MX:ANCHOR: [AUTO] The only gate an open url passes before it is stored (REQ-006); input and patch schemas use it.
// @MX:REASON: The app opens whatever passed here from a lock-screen tap; the deny list keeps phone/SMS/install schemes out.
/** Whether `value` may be stored as a routine's open url. Never throws and never logs. */
export function checkOpenUrl(value: unknown): OpenUrlCheck {
  if (typeof value !== "string") return REJECTED;
  const trimmed = value.trim();
  if (trimmed === "") return { ok: true, url: null };
  if (trimmed.length > 2048 || FORBIDDEN_CHARS.test(trimmed)) return REJECTED;

  if (trimmed.toLowerCase().startsWith("https://")) {
    const rest = trimmed.slice("https://".length);
    const end = rest.search(/[/?#]/);
    const authority = end === -1 ? rest : rest.slice(0, end);
    if (authority === "" || authority.includes("@")) return REJECTED;
    // A "%" in the host or a port above 65535: the text decides, so Dart Uri (which accepts them) agrees with
    // WHATWG URL here (sync audit 1 S3).
    if (authority.includes("%") || !portInRange(authority)) return REJECTED;
    const url = parses(trimmed);
    if (!url || url.hostname === "") return REJECTED;
    return { ok: true, url: trimmed };
  }

  const prefix = APP_PREFIX.exec(trimmed);
  if (!prefix) return REJECTED;
  const scheme = prefix[1]!.toLowerCase();
  if (!SCHEME.test(scheme) || scheme === "https" || DENIED_OPEN_URL_SCHEMES.has(scheme)) return REJECTED;
  if (!parses(trimmed)) return REJECTED;
  return { ok: true, url: trimmed };
}
