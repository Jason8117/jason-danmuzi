import type { FastifyInstance, FastifyRequest, onRequestHookHandler } from "fastify";
import { z } from "zod";
import type { AccountsAuth } from "../accountsAuth.js";
import { tooManyRequests } from "../auth/errors.js";
import type { WithdrawalService } from "../auth/withdrawal.js";

declare module "fastify" {
  interface FastifyContextConfig {
    /** SPEC-AUTH-001 REQ-001: runs without authentication. Only the four routes of design.md §3.3 may say so. */
    public?: boolean;
    /** SPEC-AUTH-001 REQ-004: usable before the user agreed to the terms. */
    beforeConsent?: boolean;
  }
}

const Provider = z.string().min(1).max(20);
const Token = z.string().min(1).max(200);
const ChallengeBody = z.object({ provider: Provider, practiceUser: z.string().regex(/^[A-Za-z0-9-]{1,40}$/).optional() });
const LoginBody = z.object({
  provider: Provider,
  challengeId: Token,
  idToken: z.string().min(1).max(16_000),
  authorizationCode: z.string().min(1).max(2_000).optional(),
  // Only tidies up the old login of this phone, so a broken value must not stop the new one (design.md §3.1).
  previousRefreshToken: Token.optional().catch(undefined),
});
const RefreshBody = z.object({ refreshToken: Token });
const Version = z.string().min(1).max(40);
/** OD-13 (A): without the user's own "I am 14 or older" nothing is stored. */
const ConsentBody = z.object({ termsVersion: Version, privacyVersion: Version, over14: z.literal(true) });
/** design.md §3.3: the app asks once more; `hangUp` says whether a live call may be hung up. */
const WithdrawBody = z.object({ confirm: z.literal(true), hangUp: z.boolean() });
/** design.md §8: the number as typed (checked by the service), and the 6 digits. */
const PhoneStartBody = z.object({ phoneNumber: z.string().min(1).max(30) });
const PhoneVerifyBody = z.object({ code: z.string().regex(/^\d{6}$/) });

/** The static mode has this one route; a development app asks it which way to log in. */
export function registerStaticAuthConfig(app: FastifyInstance): void {
  app.get("/v1/auth/config", { config: { public: true } }, async () => ({ mode: "static" }));
}

/** SPEC-AUTH-001 design.md §3.3. The phone routes exist only on a server that can send codes; elsewhere they answer 404. */
export function registerAuthRoutes(
  app: FastifyInstance,
  { accounts, sessions, attempt, phones }: AccountsAuth,
  userOf: (request: FastifyRequest) => string,
  withdrawals?: WithdrawalService,
): void {
  // Before the body is read: an attempt counts whatever it sends.
  const limited = (kind: "challenge" | "login" | "refresh") => {
    const onRequest: onRequestHookHandler = async (request, reply) => {
      // Answers carry tokens; no cache on the way may keep one.
      reply.header("cache-control", "no-store");
      const wait = attempt(kind, request.ip);
      if (wait) throw tooManyRequests(wait);
    };
    return { config: { public: true }, onRequest };
  };

  app.get("/v1/auth/config", { config: { public: true } }, async () => ({ mode: "accounts", providers: accounts.providerNames }));

  app.post("/v1/auth/challenge", limited("challenge"), async (request) => {
    const { provider, practiceUser } = ChallengeBody.parse(request.body);
    return accounts.challenge(provider, practiceUser);
  });

  app.post("/v1/auth/login", limited("login"), async (request) => accounts.login(LoginBody.parse(request.body)));

  app.post("/v1/auth/refresh", limited("refresh"), async (request) => sessions.refresh(RefreshBody.parse(request.body).refreshToken));

  app.post("/v1/auth/logout", { config: { beforeConsent: true } }, async (request, reply) => {
    const session = request.principal?.session;
    if (!session) throw new Error("No login behind an authenticated request");
    await sessions.end(session.id);
    return reply.status(204).send();
  });

  app.get("/v1/account", { config: { beforeConsent: true } }, async (request) => accounts.view(userOf(request)));

  app.post("/v1/account/consents", { config: { beforeConsent: true } }, async (request) => {
    const { termsVersion, privacyVersion } = ConsentBody.parse(request.body);
    return accounts.consent(userOf(request), { termsVersion, privacyVersion });
  });

  if (phones) {
    // REQ-025: per address before the body is read; the service adds the number, account and day limits.
    const phoneLimited: onRequestHookHandler = async (request, reply) => {
      reply.header("cache-control", "no-store");
      const wait = attempt("phone", request.ip);
      if (wait) throw tooManyRequests(wait);
    };
    app.post("/v1/account/phone/start", { onRequest: phoneLimited }, async (request) =>
      phones.start(userOf(request), PhoneStartBody.parse(request.body).phoneNumber, request.ip),
    );
    app.post("/v1/account/phone/verify", { onRequest: phoneLimited }, async (request) => {
      phones.verify(userOf(request), PhoneVerifyBody.parse(request.body).code);
      return accounts.view(userOf(request));
    });
  }

  // Before consent too: leaving the consent screen removes the account just made (AC-021 f).
  if (withdrawals) {
    app.post("/v1/account/withdraw", { config: { beforeConsent: true } }, async (request) => {
      const { hangUp } = WithdrawBody.parse(request.body);
      return withdrawals.withdraw(userOf(request), { hangUp });
    });
  }
}
