export type Fetch = (url: string, init: RequestInit) => Promise<Response>;

// @MX:NOTE: [AUTO] A plain timer, not AbortSignal.timeout(): see brain/models/timeoutSignal.ts (auth may not import brain).
/** The whole answer within `ms`, also when the server stops in the middle of the body or ignores the abort. */
export async function fetchJson(fetchImpl: Fetch, url: string, init: RequestInit, ms: number): Promise<unknown> {
  const controller = new AbortController();
  let timer: NodeJS.Timeout | undefined;
  const late = new Promise<never>((_resolve, reject) => {
    timer = setTimeout(() => {
      reject(new Error("The login provider did not answer in time"));
      controller.abort();
    }, ms);
  });
  const answer = (async (): Promise<unknown> => {
    const response = await fetchImpl(url, { ...init, redirect: "error", signal: controller.signal });
    if (response.status !== 200) throw new Error(`The login provider answered ${response.status}`);
    return response.json();
  })();
  try {
    return await Promise.race([answer, late]);
  } finally {
    clearTimeout(timer);
  }
}
