export type Fetch = (url: string, init: RequestInit) => Promise<Response>;

// @MX:NOTE: [AUTO] A plain timer, not AbortSignal.timeout(): see brain/models/timeoutSignal.ts (auth may not import brain).
/** Far more than any provider's keys or token answer. */
const MAX_BYTES = 1024 * 1024;

/** Counts what arrives: content-length is only what the sender says, and after decompression it is another number. */
async function readText(response: Response): Promise<string> {
  const chunks: Uint8Array[] = [];
  let size = 0;
  for await (const chunk of (response.body ?? []) as AsyncIterable<Uint8Array>) {
    size += chunk.byteLength;
    // Leaving the loop also cancels the rest of the body.
    if (size > MAX_BYTES) throw new Error("The login provider's answer is too large");
    chunks.push(chunk);
  }
  return Buffer.concat(chunks).toString("utf8");
}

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
    return JSON.parse(await readText(response)) as unknown;
  })();
  try {
    return await Promise.race([answer, late]);
  } finally {
    clearTimeout(timer);
  }
}

/** The status of the answer within `ms`; the body is read (at most 1 MB) and dropped. Rejects on a timeout. */
export async function fetchStatus(fetchImpl: Fetch, url: string, init: RequestInit, ms: number): Promise<number> {
  const controller = new AbortController();
  let timer: NodeJS.Timeout | undefined;
  const late = new Promise<never>((_resolve, reject) => {
    timer = setTimeout(() => {
      reject(new Error("The provider did not answer in time"));
      controller.abort();
    }, ms);
  });
  const answer = (async (): Promise<number> => {
    const response = await fetchImpl(url, { ...init, redirect: "error", signal: controller.signal });
    await readText(response);
    return response.status;
  })();
  try {
    return await Promise.race([answer, late]);
  } finally {
    clearTimeout(timer);
  }
}
