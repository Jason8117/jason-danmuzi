import type { FastifyInstance, FastifyReply } from "fastify";
import { z } from "zod";
import { AuthError } from "../auth/errors.js";
import { NoticeRejected } from "../auth/identity/notices.js";
import type { WithdrawalService } from "../auth/withdrawal.js";

// SPEC-AUTH-001 REQ-018, design.md §3.3 and §7.2: the provider notices, outside /v1 and its login. The answer comes after
// the store: a failure is never a success, so the provider sends the notice again.

const AppleBody = z.object({ payload: z.string().min(1).max(16_000) });
const KAKAO_TYPE = "application/secevent+jwt";

const rejected = (reply: FastifyReply) => reply.status(400).send({ error: "invalid_notice", message: "The notice could not be verified" });

async function handle(reply: FastifyReply, receive: () => Promise<void>, okStatus: number): Promise<FastifyReply> {
  try {
    await receive();
  } catch (error) {
    if (error instanceof NoticeRejected) return rejected(reply);
    // The provider's keys could not be read: not handled, so not a success.
    if (error instanceof AuthError) return reply.status(503).send({ error: error.code, message: error.message });
    throw error;
  }
  return reply.status(okStatus).send(okStatus === 202 ? undefined : {});
}

export function registerNoticeRoutes(app: FastifyInstance, withdrawals: WithdrawalService): void {
  if (withdrawals.accepts("apple")) {
    app.post("/webhooks/apple", async (request, reply) => {
      const body = AppleBody.safeParse(request.body);
      if (!body.success) return rejected(reply);
      return handle(reply, () => withdrawals.receive("apple", body.data.payload), 200);
    });
  }
  if (withdrawals.accepts("kakao")) {
    // Its own scope: the SET body is a bare JWT, read as text here and nowhere else.
    void app.register(async (scope) => {
      scope.addContentTypeParser(KAKAO_TYPE, { parseAs: "string", bodyLimit: 16_000 }, (_request, body, done) => done(null, body));
      scope.post("/webhooks/kakao/account", async (request, reply) => {
        if (typeof request.body !== "string") return rejected(reply);
        const raw = request.body.trim();
        return handle(reply, () => withdrawals.receive("kakao", raw), 202);
      });
    });
  }
}
