import { createCipheriv, createDecipheriv, createHash, createHmac, hkdfSync, randomBytes } from "node:crypto";

// SPEC-AUTH-001 design.md §3.2: what the server keeps of a secret. Tokens are 256 random bits, so a plain SHA-256 is enough.

export const newToken = (): string => randomBytes(32).toString("base64url");
export const hashOf = (value: string): string => createHash("sha256").update(value).digest("hex");

/** AUTH_SECRET as bytes; undefined unless it is base64 of at least 32 bytes. */
export function decodeAuthSecret(value: string): Buffer | undefined {
  if (!/^[A-Za-z0-9+/]+={0,2}$/.test(value)) return undefined;
  const bytes = Buffer.from(value, "base64");
  return bytes.length >= 32 ? bytes : undefined;
}

/** design.md §7.1: names (provider, sub) without saying who; the same person gets the same value again. */
export const subjectKeyOf = (key: Uint8Array, provider: string, subject: string): string =>
  createHmac("sha256", key).update(JSON.stringify([provider, subject])).digest("hex");

/** A separate key per use, so one use never weakens another. */
export function deriveKey(secret: Uint8Array, use: string): Buffer {
  return Buffer.from(hkdfSync("sha256", secret, new Uint8Array(0), `kolbi/${use}`, 32));
}

const VERSION = "v1.";

/** AES-256-GCM bound to `context`, so a value copied to another row does not open there. */
export function seal(key: Uint8Array, plain: string, context: string): string {
  const iv = randomBytes(12);
  const cipher = createCipheriv("aes-256-gcm", key, iv);
  cipher.setAAD(Buffer.from(context));
  const body = Buffer.concat([cipher.update(plain, "utf8"), cipher.final()]);
  return VERSION + Buffer.concat([iv, cipher.getAuthTag(), body]).toString("base64url");
}

/** undefined when AUTH_SECRET changed or the value was altered; the caller treats it as having no value. */
export function unseal(key: Uint8Array, sealed: string, context: string): string | undefined {
  if (!sealed.startsWith(VERSION)) return undefined;
  const bytes = Buffer.from(sealed.slice(VERSION.length), "base64url");
  if (bytes.length < 28) return undefined;
  try {
    const decipher = createDecipheriv("aes-256-gcm", key, bytes.subarray(0, 12), { authTagLength: 16 });
    decipher.setAAD(Buffer.from(context));
    decipher.setAuthTag(bytes.subarray(12, 28));
    return Buffer.concat([decipher.update(bytes.subarray(28)), decipher.final()]).toString("utf8");
  } catch {
    return undefined;
  }
}
