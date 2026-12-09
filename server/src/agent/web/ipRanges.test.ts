import { describe, expect, it } from "vitest";
import { checkResolvedAddresses, isPublicAddress, parseIPv4, parseIPv6 } from "./ipRanges.js";

// SPEC-WEB-001 REQ-005, design.md §3.2, AC-005b (30+ representative addresses, every range of the tables).

const BLOCKED: string[] = [
  // IPv4 table
  "0.0.0.0",
  "0.1.2.3",
  "127.0.0.1",
  "127.255.255.254",
  "10.0.0.5",
  "172.16.0.1",
  "172.31.255.255",
  "192.168.1.1",
  "169.254.169.254",
  "100.64.0.1",
  "100.127.255.255",
  "192.0.0.8",
  "192.0.2.1",
  "198.51.100.7",
  "203.0.113.9",
  "192.88.99.1",
  "198.18.0.1",
  "198.19.255.255",
  "224.0.0.1",
  "239.255.255.250",
  "240.0.0.1",
  "255.255.255.255",
  // IPv6 outside 2000::/3
  "::",
  "::1",
  "::ffff:127.0.0.1",
  "::ffff:8.8.8.8",
  "::127.0.0.1",
  "64:ff9b::a00:1",
  "64:ff9b:1::1",
  "100::1",
  "5f00::1",
  "fc00::1",
  "fd12:3456::1",
  "fe80::1",
  "fe80::1%en0",
  "fec0::1",
  "ff02::1",
  // special ranges inside 2000::/3
  "2001::1",
  "2001:0:4136:e378::1",
  "2001:10::1",
  "2001:20::1",
  "2001:1ff::1",
  "2001:db8::1",
  "3fff::1",
  "3fff:fff::1",
  // 6to4 carrying a private IPv4
  "2002:a00:1::",
  "2002:7f00:1::1",
  "2002:c0a8:101::1",
];

const ALLOWED: string[] = [
  "8.8.8.8",
  "1.1.1.1",
  "93.184.216.34",
  "172.15.255.255",
  "172.32.0.1",
  "100.63.255.255",
  "100.128.0.1",
  "198.17.255.255",
  "198.20.0.1",
  "223.255.255.255",
  "2606:4700::1111",
  "2404:6800:4004:80c::200e",
  "2001:200::1",
  "2002:808:808::1",
  "2a00:1450::1",
  "3ffe::1",
];

describe("isPublicAddress (AC-005b)", () => {
  it("covers at least 30 blocked rows", () => expect(BLOCKED.length).toBeGreaterThanOrEqual(30));

  it.each(BLOCKED)("blocks %s", (address) => expect(isPublicAddress(address)).toBe(false));
  it.each(ALLOWED)("allows %s", (address) => expect(isPublicAddress(address)).toBe(true));

  it("rejects text that is not an IP address", () => {
    for (const bad of ["", "example.com", "1.2.3", "1.2.3.256", "01.2.3.4", "1::2::3", "12345::", "::g", "1:2:3:4:5:6:7:8:9"]) {
      expect(isPublicAddress(bad), bad).toBe(false);
    }
  });
});

describe("parsers", () => {
  it("parses IPv4 dotted quads only", () => {
    expect(parseIPv4("10.0.0.1")).toBe(0x0a000001);
    expect(parseIPv4("255.255.255.255")).toBe(0xffffffff);
    expect(parseIPv4("1.2.3")).toBeNull();
    expect(parseIPv4("1.2.3.4.5")).toBeNull();
  });

  it("parses IPv6 with compression and an IPv4 tail", () => {
    expect(parseIPv6("::ffff:1.2.3.4")?.slice(10)).toEqual([0xff, 0xff, 1, 2, 3, 4]);
    expect(parseIPv6("2001:db8::")?.slice(0, 4)).toEqual([0x20, 0x01, 0x0d, 0xb8]);
    expect(parseIPv6("1:2:3:4:5:6:7:8")?.length).toBe(16);
    expect(parseIPv6("1:2:3:4:5:6:7")).toBeNull();
    expect(parseIPv6("::1.2.3")).toBeNull();
  });
});

describe("checkResolvedAddresses (every result must be public)", () => {
  it("passes when all are public", () => {
    expect(checkResolvedAddresses([{ address: "8.8.8.8", family: 4 }, { address: "2606:4700::1111", family: 6 }])).toBe(true);
  });
  it("fails when one is private, even with a public one", () => {
    expect(checkResolvedAddresses([{ address: "8.8.8.8", family: 4 }, { address: "10.0.0.1", family: 4 }])).toBe(false);
  });
  it("fails on an empty result", () => expect(checkResolvedAddresses([])).toBe(false));
  it("fails when the family does not match the text", () => {
    expect(checkResolvedAddresses([{ address: "8.8.8.8", family: 6 }])).toBe(false);
  });
});
