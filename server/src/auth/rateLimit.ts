/** SPEC-AUTH-001 REQ-025: at most `max` attempts per key in a window that starts with the first one. In memory. */
export class RateLimit {
  private readonly windows = new Map<string, { start: number; count: number }>();
  private sweptAt = 0;

  constructor(
    private readonly max: number,
    private readonly windowMs: number,
    private readonly clock: () => number,
  ) {}

  /** Counts one attempt; returns the seconds to wait when it is over the limit, else 0. */
  take(key: string): number {
    const now = this.clock();
    this.sweep(now);
    let window = this.windows.get(key);
    if (!window || this.over(window, now)) this.windows.set(key, (window = { start: now, count: 0 }));
    if (window.count >= this.max) return Math.max(1, Math.ceil((window.start + this.windowMs - now) / 1000));
    window.count += 1;
    return 0;
  }

  get size(): number {
    return this.windows.size;
  }

  /** A start in the future means the clock was set back; that window must not last until the old time returns. */
  private over(window: { start: number }, now: number): boolean {
    return now >= window.start + this.windowMs || now < window.start;
  }

  private sweep(now: number): void {
    if (!this.over({ start: this.sweptAt }, now)) return;
    this.sweptAt = now;
    for (const [key, window] of this.windows) if (this.over(window, now)) this.windows.delete(key);
  }
}

/** One home line gets a whole IPv6 /64, so its addresses share a limit; IPv4 in IPv6 form is the IPv4 address. */
export function ipKey(ip: string): string {
  const mapped = /^::ffff:(\d+\.\d+\.\d+\.\d+)$/i.exec(ip);
  if (mapped) return mapped[1]!;
  if (!ip.includes(":")) return ip;
  const [head = "", tail] = ip.toLowerCase().split("%")[0]!.split("::");
  const left = head ? head.split(":") : [];
  const right = tail ? tail.split(":") : [];
  const groups = tail === undefined ? left : [...left, ...Array<string>(Math.max(0, 8 - left.length - right.length)).fill("0"), ...right];
  return `${groups.slice(0, 4).map((group) => group.replace(/^0+(?=.)/, "")).join(":")}::/64`;
}
