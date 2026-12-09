import { defineConfig } from "vitest/config";

// SPEC-WEB-001 REQ-022, design.md §9.1: every test file runs behind the internet guard (loopback only).
export default defineConfig({
  test: {
    setupFiles: ["./src/testSupport/networkGuard.ts"],
  },
});
