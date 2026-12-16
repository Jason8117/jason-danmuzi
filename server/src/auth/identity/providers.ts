import { createLocalJWKSet, exportJWK, generateKeyPair, SignJWT } from "jose";
import { AppleProvider, type AppleSettings } from "./apple.js";
import { IdTokenProvider } from "./idToken.js";
import type { IdentityProvider } from "./identityProvider.js";
import { remoteKeys } from "./jwks.js";
import type { Fetch } from "./limitedFetch.js";

/** A provider is on when its entry is there; config.ts checks that an entry is complete. */
export interface ProviderSettings {
  kakao?: { nativeAppKey: string };
  apple?: AppleSettings;
  google?: { clientIds: readonly string[] };
  /** Practice only; config.ts refuses it with real calls or real login providers. */
  fake?: boolean;
}

/** SPEC-AUTH-001 design.md §3.1: the table of issuers, audiences and keys. */
export async function createProviders(settings: ProviderSettings, fetchImpl: Fetch): Promise<IdentityProvider[]> {
  const providers: IdentityProvider[] = [];
  if (settings.kakao) {
    providers.push(
      new IdTokenProvider({
        name: "kakao",
        issuers: ["https://kauth.kakao.com"],
        audiences: [settings.kakao.nativeAppKey],
        keys: remoteKeys("https://kauth.kakao.com/.well-known/jwks.json", fetchImpl),
        nonce: "required",
      }),
    );
  }
  if (settings.apple) {
    const keys = remoteKeys("https://appleid.apple.com/auth/keys", fetchImpl);
    providers.push(await AppleProvider.create(settings.apple, keys, fetchImpl));
  }
  if (settings.google) {
    providers.push(
      new IdTokenProvider({
        name: "google",
        issuers: ["accounts.google.com", "https://accounts.google.com"],
        audiences: settings.google.clientIds,
        keys: remoteKeys("https://www.googleapis.com/oauth2/v3/certs", fetchImpl),
        nonce: "unsupported",
      }),
    );
  }
  if (settings.fake) providers.push(await createFakeProvider());
  return providers;
}

const FAKE_ISSUER = "https://fake-login.invalid";
const FAKE_AUDIENCE = "kolbi-practice";

/**
 * Design.md §11: the practice login. Its key is made at each start and never leaves the process, so no signing key is in
 * the repository or the app; the challenge answer carries the signed token instead.
 */
export async function createFakeProvider(): Promise<IdentityProvider> {
  const { publicKey, privateKey } = await generateKeyPair("RS256");
  const keys = createLocalJWKSet({ keys: [{ ...(await exportJWK(publicKey)), kid: "practice", alg: "RS256", use: "sig" }] });
  const checked = new IdTokenProvider({ name: "fake", issuers: [FAKE_ISSUER], audiences: [FAKE_AUDIENCE], keys, nonce: "required" });
  return {
    name: checked.name,
    verify: (idToken, nonceHash, nowMs) => checked.verify(idToken, nonceHash, nowMs),
    practiceToken: (user, nonce, nowMs) =>
      new SignJWT({ nonce })
        .setProtectedHeader({ alg: "RS256", kid: "practice" })
        .setIssuer(FAKE_ISSUER)
        .setAudience(FAKE_AUDIENCE)
        .setSubject(`practice-${user}`)
        .setIssuedAt(Math.floor(nowMs / 1000))
        .setExpirationTime(Math.floor(nowMs / 1000) + 600)
        .sign(privateKey),
  };
}
