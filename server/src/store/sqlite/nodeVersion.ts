import type { Logger } from "../../logger.js";

/**
 * SPEC-AUTH-001 design.md §6: node:sqlite is a release candidate from Node 24.15, which real calls need. Practice
 * servers may start from 22.13, where it first loads without a flag (23.4 on the 23 line). Static mode never asks.
 */
export function checkNodeVersion(version: string, { realCalls, logger }: { realCalls: boolean; logger: Logger }): void {
  const [major = 0, minor = 0] = version.split(".").map(Number);
  if (major > 24 || (major === 24 && minor >= 15)) return;
  if (realCalls) throw new Error(`AUTH_MODE=accounts with real calls needs Node 24.15 or later (this is ${version})`);
  if (major < 22 || (major === 22 && minor < 13) || (major === 23 && minor < 4)) {
    throw new Error(`AUTH_MODE=accounts needs Node 22.13 or later, 24.15 for real calls (this is ${version})`);
  }
  logger.warn({ node: version }, "Node is older than 24.15: the accounts database runs on an experimental node:sqlite (practice only)");
}
