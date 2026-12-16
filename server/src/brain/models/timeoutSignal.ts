// @MX:WARN: [AUTO] Do not replace this with AbortSignal.timeout().
// @MX:REASON: Node 23 garbage-collects a timeout signal that only AbortSignal.any() refers to, so the limit never fires.
/** Aborts with a TimeoutError after `ms`; the running timer keeps the signal alive but never holds the process open. */
export function timeoutSignal(ms: number): AbortSignal {
  const controller = new AbortController();
  setTimeout(() => controller.abort(new DOMException("The operation timed out", "TimeoutError")), ms).unref();
  return controller.signal;
}
