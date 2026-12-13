// SPEC-WEB-001 REQ-005, design.md §3.2: which resolved addresses the reader may connect to. Pure functions.
// IPv6 is checked positively first (global unicast 2000::/3 only), then the special ranges inside it are removed.

/** IPv4 blocks of design.md §3.2: [network, prefix length]. */
const IPV4_BLOCKED: readonly [string, number][] = [
  ["0.0.0.0", 8],
  ["127.0.0.0", 8],
  ["10.0.0.0", 8],
  ["172.16.0.0", 12],
  ["192.168.0.0", 16],
  ["169.254.0.0", 16],
  ["100.64.0.0", 10],
  ["192.0.0.0", 24],
  ["192.0.2.0", 24],
  ["198.51.100.0", 24],
  ["203.0.113.0", 24],
  ["192.88.99.0", 24],
  ["198.18.0.0", 15],
  ["224.0.0.0", 4],
  ["240.0.0.0", 4],
  ["255.255.255.255", 32],
];

/** Special ranges inside 2000::/3 (design.md §3.2). 2002::/16 (6to4) is handled apart: its IPv4 is checked. */
const IPV6_BLOCKED: readonly [string, number][] = [
  ["2001::", 23], // IETF special assignments, Teredo 2001::/32 and ORCHID 2001:10::/28, 2001:20::/28 included
  ["2001:db8::", 32],
  ["3fff::", 20],
];

/** A dotted-quad IPv4 as an unsigned 32-bit number, or null. Leading zeros are refused (no octal guessing). */
export function parseIPv4(text: string): number | null {
  const parts = text.split(".");
  if (parts.length !== 4) return null;
  let value = 0;
  for (const part of parts) {
    if (!/^(0|[1-9]\d{0,2})$/.test(part)) return null;
    const n = Number(part);
    if (n > 255) return null;
    value = value * 256 + n;
  }
  return value;
}

/** An IPv6 address as 16 bytes, or null. Accepts "::" compression and a dotted IPv4 tail; a zone id is dropped. */
export function parseIPv6(text: string): number[] | null {
  const address = text.split("%")[0] ?? "";
  if (address === "" || address.split("::").length > 2) return null;
  const toGroups = (part: string): number[] | null => {
    if (part === "") return [];
    const groups: number[] = [];
    const pieces = part.split(":");
    for (let i = 0; i < pieces.length; i++) {
      const piece = pieces[i] ?? "";
      if (i === pieces.length - 1 && piece.includes(".")) {
        const v4 = parseIPv4(piece);
        if (v4 === null) return null;
        groups.push(Math.floor(v4 / 65536), v4 % 65536);
      } else if (/^[0-9a-fA-F]{1,4}$/.test(piece)) {
        groups.push(parseInt(piece, 16));
      } else {
        return null;
      }
    }
    return groups;
  };
  const [head = "", tail] = address.split("::");
  const left = toGroups(head);
  const right = tail === undefined ? [] : toGroups(tail);
  if (left === null || right === null) return null;
  let groups: number[];
  if (tail === undefined) {
    if (left.length !== 8) return null;
    groups = left;
  } else {
    const missing = 8 - left.length - right.length;
    if (missing < 1) return null;
    groups = [...left, ...new Array<number>(missing).fill(0), ...right];
  }
  return groups.flatMap((group) => [group >> 8, group & 0xff]);
}

function inIPv4Block(value: number, network: string, prefix: number): boolean {
  const base = parseIPv4(network) ?? 0;
  const size = 2 ** (32 - prefix);
  return Math.floor(value / size) === Math.floor(base / size);
}

function inIPv6Block(bytes: number[], network: string, prefix: number): boolean {
  const base = parseIPv6(network) ?? [];
  for (let bit = 0; bit < prefix; bit++) {
    const mask = 0x80 >> bit % 8;
    if (((bytes[bit >> 3] ?? 0) & mask) !== ((base[bit >> 3] ?? 0) & mask)) return false;
  }
  return true;
}

function publicIPv4(value: number): boolean {
  return !IPV4_BLOCKED.some(([network, prefix]) => inIPv4Block(value, network, prefix));
}

function publicIPv6(bytes: number[]): boolean {
  if (!inIPv6Block(bytes, "2000::", 3)) return false;
  if (IPV6_BLOCKED.some(([network, prefix]) => inIPv6Block(bytes, network, prefix))) return false;
  if (inIPv6Block(bytes, "2002::", 16)) {
    const v4 = (((bytes[2] ?? 0) << 24) >>> 0) + ((bytes[3] ?? 0) << 16) + ((bytes[4] ?? 0) << 8) + (bytes[5] ?? 0);
    return publicIPv4(v4);
  }
  return true;
}

// @MX:ANCHOR: [AUTO] The address gate: a name lookup result is connectable only when this says it is public.
// @MX:REASON: Private, loopback, metadata (169.254.169.254) and NAT64/mapped IPv6 forms are the SSRF targets.
// @MX:SPEC: SPEC-WEB-001 REQ-005
/** True only for a public IPv4 or a public global-unicast IPv6 address. Anything unparsable is not public. */
export function isPublicAddress(address: string, family?: 4 | 6): boolean {
  if (family !== 6) {
    const v4 = parseIPv4(address);
    if (v4 !== null) return publicIPv4(v4);
    if (family === 4) return false;
  }
  if (!address.includes(":")) return false;
  const bytes = parseIPv6(address);
  return bytes !== null && publicIPv6(bytes);
}

export interface ResolvedAddress {
  address: string;
  family: number;
}

/** Every resolved address must be public, and there must be at least one (design.md §3.1 step 4). */
export function checkResolvedAddresses(addresses: readonly ResolvedAddress[]): boolean {
  return addresses.length > 0 && addresses.every((entry) => (entry.family === 4 || entry.family === 6) && isPublicAddress(entry.address, entry.family));
}
