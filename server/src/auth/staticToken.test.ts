import { describe, expect, it } from "vitest";
import { OWNER_USER_ID } from "./principal.js";
import { StaticTokenAuthenticator } from "./staticToken.js";

// SPEC-AUTH-001 REQ-002 (AC-002 a): the static mode has one user, whoever holds the shared token.

const owner = { tenantId: "first-party", appId: "kolbi-app", userId: "owner", scopes: [], via: "static-token" };
const ask = (token: string | undefined, headers: Record<string, string | string[] | undefined>, url = "/v1/tasks") =>
  new StaticTokenAuthenticator(token).authenticate({ headers, url });

describe("static token authenticator", () => {
  it("the right bearer token is the owner", async () => {
    expect(OWNER_USER_ID).toBe("owner");
    expect(await ask("secret", { authorization: "Bearer secret" })).toEqual(owner);
  });

  it("no token, a wrong one, a longer one and another scheme are nobody", async () => {
    for (const authorization of [undefined, "Bearer wrong!", "Bearer secret2", "Bearer ", "Basic secret", "secret"]) {
      expect(await ask("secret", { authorization }), String(authorization)).toBeNull();
    }
  });

  it("reads ?token= only when there is no bearer header, and only a single value", async () => {
    expect(await ask("se cret+", {}, "/v1/stream?token=se%20cret%2B")).toEqual(owner);
    expect(await ask("secret", {}, "/v1/stream?a=1&token=secret")).toEqual(owner);
    expect(await ask("secret", { authorization: "Bearer wrong" }, "/v1/stream?token=secret")).toBeNull();
    expect(await ask("secret", {}, "/v1/stream?token=secret&token=other")).toBeNull();
    expect(await ask("secret", {}, "/v1/stream?token=")).toBeNull();
    expect(await ask("secret", {}, "/v1/stream")).toBeNull();
  });

  it("without API_TOKEN the server stays open: everyone is the owner", async () => {
    for (const token of [undefined, ""]) expect(await ask(token, {})).toEqual(owner);
  });
});
