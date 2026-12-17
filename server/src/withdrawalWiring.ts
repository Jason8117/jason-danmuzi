import type { AccountsAuth } from "./accountsAuth.js";
import type { RunService } from "./agent/runService.js";
import type { AccountStore } from "./auth/accountStore.js";
import { type Fetch, fetchStatus } from "./auth/identity/limitedFetch.js";
import { createNoticeVerifiers } from "./auth/identity/notices.js";
import { deriveKey } from "./auth/secrets.js";
import { type Revoker, type UserWork, WithdrawalService, type WithdrawalHooks, type WithdrawalOptions } from "./auth/withdrawal.js";
import type { AppConfig } from "./config.js";
import type { CallProvider } from "./providers/types.js";
import type { RoutineService } from "./routines/routineService.js";
import type { CallService } from "./services/callService.js";

export type { WithdrawalHooks };

const KAKAO_UNLINK_URL = "https://kapi.kakao.com/v1/user/unlink";
const UNLINK_TIMEOUT_MS = 10_000;

/** The part of the accounts storage a withdrawal uses; store/sqlite stays loaded by index.ts alone (design.md §6). */
export interface WithdrawalStorage {
  accounts: AccountStore;
  eraseUser(userId: string, withdrawalId: string, subjectKey: string): { taskIds: string[]; runIds: string[]; rewritten: boolean };
  rewrite(): boolean;
}

export interface WithdrawalWiringOptions {
  fetch?: Fetch;
  clock?: () => number;
  logger: WithdrawalOptions["logger"];
  hooks?: WithdrawalHooks;
  settleMs?: number;
}

/** SPEC-AUTH-001 design.md §7.1: joins the services a withdrawal stops, waits for and erases. */
export function createWithdrawals(
  config: Pick<AppConfig, "accounts">,
  storage: WithdrawalStorage,
  auth: AccountsAuth,
  parts: { calls: CallService; runs?: RunService | undefined; routines: RoutineService; provider: CallProvider },
  { fetch = auth.fetch, clock = auth.clock, logger, hooks, settleMs }: WithdrawalWiringOptions,
): WithdrawalService {
  const settings = config.accounts;
  if (!settings) throw new Error("AUTH_MODE is not accounts");
  const { calls, runs, routines, provider } = parts;

  const work: UserWork = {
    hasLiveCall: (userId) => calls.hasLiveCall(userId),
    // Calls first: a run's call step ends with its call.
    stop: async (userId) => {
      const failed = await calls.stopUser(userId);
      await runs?.stopUser(userId);
      return failed;
    },
    settle: async (userId) => {
      await Promise.all([calls.settleUser(userId), runs?.settleUser(userId)]);
    },
    forget: async (userId, { taskIds, runIds }) => {
      calls.forgetTasks(taskIds);
      // Routines first: until the service forgets them, another user's routine change carries them along (review N-4).
      await routines.forgetUser(userId);
      await runs?.forgetUser(userId, runIds);
    },
    hangUpAgain: async (providerCallId) => {
      if (provider.tryTerminate) return provider.tryTerminate(providerCallId);
      if (!provider.terminateByProviderCallId) return true;
      return provider.terminateByProviderCallId(providerCallId).then(
        () => true,
        () => false,
      );
    },
  };

  const apple = auth.accounts.provider("apple");
  const revokers: { apple?: Revoker; kakao?: Revoker } = {};
  if (apple?.revoke) revokers.apple = (token) => apple.revoke!(token, clock());
  const kakao = settings.kakaoServer;
  if (kakao) {
    // Kakao's unlink by the admin key: the member number is enough, no token of the user is kept (plan §F.3).
    revokers.kakao = async (sub) =>
      (await fetchStatus(
        fetch,
        KAKAO_UNLINK_URL,
        {
          method: "POST",
          headers: { authorization: `KakaoAK ${kakao.adminKey}`, "content-type": "application/x-www-form-urlencoded;charset=utf-8" },
          body: new URLSearchParams({ target_id_type: "user_id", target_id: sub }).toString(),
        },
        UNLINK_TIMEOUT_MS,
      )) === 200;
  }

  return new WithdrawalService({
    store: storage.accounts,
    streams: auth.streams,
    state: auth.state,
    work,
    eraser: { erase: (userId, id, key) => storage.eraseUser(userId, id, key), rewrite: () => storage.rewrite() },
    revokers,
    providerTokenKey: deriveKey(settings.secret, "provider-token"),
    subjectKey: deriveKey(settings.secret, "subject"),
    clock,
    logger,
    // design.md §7.2: Apple's notices name the bundle id, Kakao's SET the REST API key and the app id.
    verifiers: createNoticeVerifiers(
      {
        ...(settings.providers.apple && { apple: { clientId: settings.providers.apple.clientId } }),
        ...(kakao && { kakao: { restApiKey: kakao.restApiKey, appId: kakao.appId } }),
      },
      fetch,
    ),
    ...(settleMs !== undefined && { settleMs }),
    ...(hooks && { hooks }),
  });
}
