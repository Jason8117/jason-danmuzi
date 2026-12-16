import { z } from "zod";
import { maskPhoneNumbers } from "../domain/intake.js";
import type { RiskLevel, StepArgs, ToolActionId } from "./types.js";

// SPEC-AGENT-001 REQ-002, design.md §2.2 and §2.6 (SPEC-WEB-001 adds web.search, ten actions): the actions a plan may use. There is no action that moves
// money, takes a loan, applies for a card or trades (spec §1.3 device 1): those requests have no path to run.

export interface ToolSpec {
  readonly action: ToolActionId;
  /** The action floor: the final risk never goes below it, whatever the model proposed. */
  readonly minRisk: RiskLevel;
  /** "real" runs in production; "fake" only on the practice server and in tests. */
  readonly adapter: "real" | "fake";
  /** The argument naming who the action reaches; a non-empty value is the R2 recipient floor. */
  readonly recipientArg?: string;
  /** A web action (records and screens group it as web work). */
  readonly web: boolean;
  /**
   * SPEC-WEB-001 design.md §2.1: "allowlist" steps pass the allowlist gate with their `site`; "open" read steps do not
   * (web.search and web.read are held by the source set and the query gate instead).
   */
  readonly sitePolicy?: "allowlist" | "open";
  readonly args: z.ZodType;
}

/** A model string that may not carry anything maskPhoneNumbers would replace (AC-002c). */
const text = (max: number) =>
  z
    .string()
    .min(1)
    .max(max)
    .refine((value) => maskPhoneNumbers(value) === value, "phone number shape");

const site = z.string().min(1).max(253);

/** A placeholder the server gave a sourced URL in model text (SPEC-WEB-001 design.md §2.2). */
const SOURCE_PLACEHOLDER = /^\[(주소|링크)\d+\]$/;
const HOST_NAME = /^[a-z0-9-]+(\.[a-z0-9-]+)+\.?$/i;

/** web.read url: an https URL or a placeholder; no phone-shape check (the URL's digits are data, AC-024c). */
const webUrl = z
  .string()
  .min(1)
  .max(2048)
  .refine((value) => {
    const text = value.trim();
    if (SOURCE_PLACEHOLDER.test(text)) return true;
    try {
      return new URL(text).protocol === "https:";
    } catch {
      return false;
    }
  }, "https URL or source placeholder");

/** web.search site: a host name or a placeholder of a sourced URL. */
const searchSite = z
  .string()
  .min(1)
  .max(253)
  .refine((value) => SOURCE_PLACEHOLDER.test(value.trim()) || HOST_NAME.test(value.trim()), "host or source placeholder");

/** Only web.search and web.read may be optional (AC-004f). */
export const OPTIONAL_ACTIONS: readonly ToolActionId[] = ["web.search", "web.read"];
const amountWon = z.int().min(0).optional();
const commitment = z.boolean().optional();
const channel = z.enum(["sms", "email"]);

// @MX:NOTE: [AUTO] phone.call has no field for a number by design (owner decision D-B). The server picks it from the
// request text, the app's contact lookup or the place search; "found" (from tool output) is always a hand-off.
// @MX:SPEC: SPEC-AGENT-001 REQ-018
const phoneCallArgs = z
  .strictObject({
    target: text(80),
    goal: text(1000),
    conditions: z.array(text(200)).max(5).optional(),
    numberSource: z.enum(["request", "contact", "place", "found"]),
    numberRef: z
      .string()
      .regex(/^request:[1-9]$/)
      .optional(),
    contactQuery: text(40).optional(),
    placeQuery: text(80).optional(),
  })
  .superRefine((args, ctx) => {
    const needed = { request: "numberRef", contact: "contactQuery", place: "placeQuery", found: null }[args.numberSource];
    if (needed && args[needed as "numberRef" | "contactQuery" | "placeQuery"] === undefined) {
      ctx.addIssue({ code: "custom", message: `${args.numberSource} needs ${needed}`, path: [needed] });
    }
  });

export const REGISTRY: Readonly<Record<ToolActionId, ToolSpec>> = {
  "phone.call": { action: "phone.call", minRisk: "R2", adapter: "real", recipientArg: "target", web: false, args: phoneCallArgs },
  "web.search": {
    action: "web.search",
    minRisk: "R0",
    adapter: "real",
    web: true,
    sitePolicy: "open",
    args: z.strictObject({ query: text(200), site: searchSite.optional() }),
  },
  "web.read": {
    action: "web.read",
    minRisk: "R0",
    adapter: "real",
    web: true,
    sitePolicy: "open",
    args: z.strictObject({ url: webUrl }),
  },
  "web.submit": {
    action: "web.submit",
    minRisk: "R2",
    adapter: "fake",
    web: true,
    sitePolicy: "allowlist",
    args: z.strictObject({ site, form: z.string().min(1).max(80), content: z.string().max(1000), amountWon, commitment }),
  },
  "web.commit": {
    action: "web.commit",
    minRisk: "R3",
    adapter: "fake",
    web: true,
    sitePolicy: "allowlist",
    args: z.strictObject({ site, item: z.string().min(1).max(200), amountWon, commitment }),
  },
  "web.pay": {
    action: "web.pay",
    minRisk: "R3",
    adapter: "fake",
    web: true,
    sitePolicy: "allowlist",
    args: z.strictObject({ site, item: z.string().min(1).max(200), amountWon, commitment }),
  },
  "message.draft": {
    action: "message.draft",
    minRisk: "R1",
    adapter: "fake",
    web: false,
    args: z.strictObject({
      channel,
      recipient: z.string().min(1).max(80).optional(),
      subject: z.string().max(120).optional(),
      content: z.string().min(1).max(1000),
    }),
  },
  "message.send": {
    action: "message.send",
    minRisk: "R2",
    adapter: "fake",
    recipientArg: "recipient",
    web: false,
    args: z.strictObject({
      channel,
      recipient: z.string().min(1).max(80),
      subject: z.string().max(120).optional(),
      content: z.string().min(1).max(1000),
    }),
  },
  "calendar.read": {
    action: "calendar.read",
    minRisk: "R1",
    adapter: "fake",
    web: false,
    args: z.strictObject({ range: z.string().min(1).max(80) }),
  },
  "doc.create": {
    action: "doc.create",
    minRisk: "R1",
    adapter: "fake",
    web: false,
    args: z.strictObject({ title: z.string().min(1).max(120), content: z.string().max(4000) }),
  },
};

export const TOOL_ACTIONS = Object.keys(REGISTRY) as readonly ToolActionId[];

export function isToolAction(value: unknown): value is ToolActionId {
  return typeof value === "string" && Object.hasOwn(REGISTRY, value);
}

/** Actions a plan may use: a real-call server offers only actions with a real adapter (REQ-002). */
export function availableActions(realCalls: boolean): ToolActionId[] {
  return TOOL_ACTIONS.filter((action) => !realCalls || REGISTRY[action].adapter === "real");
}

const MONEY_ACTIONS: readonly ToolActionId[] = ["web.submit", "web.commit", "web.pay"];

// @MX:NOTE: [AUTO] The planner describes a price it has yet to read in words ("읽은 가격"). That is an unknown amount, not
// a broken plan: the field is dropped and commitment is set, so the step keeps its R3 confirmation (argFloor).
// @MX:SPEC: SPEC-AGENT-001 REQ-005
function withUnknownAmount(action: ToolActionId, raw: unknown): unknown {
  if (!MONEY_ACTIONS.includes(action) || typeof raw !== "object" || raw === null || Array.isArray(raw)) return raw;
  const { amountWon: given, ...rest } = raw as Record<string, unknown>;
  return typeof given === "string" ? { ...rest, commitment: true } : raw;
}

export function parseStepArgs(action: ToolActionId, raw: unknown): { ok: true; args: StepArgs } | { ok: false } {
  const parsed = REGISTRY[action].args.safeParse(withUnknownAmount(action, raw));
  return parsed.success ? { ok: true, args: parsed.data as StepArgs } : { ok: false };
}
