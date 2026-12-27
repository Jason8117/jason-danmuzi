import { z } from "zod";
import { checkOpenUrl } from "../routines/openUrl.js";
import { RoutineScheduleBody } from "../routines/schedule.js";

const text = (max: number) => z.string().trim().min(1).max(max);

export const CreateTaskBody = z.object({
  targetName: text(80),
  phoneNumber: text(32),
  goal: text(1000),
  context: z.string().trim().max(1000).optional(),
  language: z.enum(["ko", "en"]).default("ko"),
  requesterName: text(40),
  callbackNumber: z.string().trim().max(32).optional(),
  /** Start the call as soon as the plan is ready (SPEC-INTAKE-001 REQ-013). */
  autoStart: z.boolean().optional(),
  /** The user's conditions, apart from the goal (SPEC-SRV-001 REQ-006). Old apps send them inside goal only. */
  conditions: z.array(text(200)).max(5).optional(),
  /** SPEC-SCHED-001 REQ-002: ISO time with offset; checked by CallService after the key lookup. */
  callAt: z.string().trim().max(40).optional(),
  /** SPEC-SCHED-001 REQ-012/015: who the callee is, from the intake. */
  targetKind: z.enum(["business", "person", "unknown"]).optional(),
  /** SPEC-INTG-001 REQ-019: start/end only; the shape and the clock rules are checked by CallService after the key lookup. */
  busyTimes: z
    .array(z.object({ start: z.string().trim().max(40), end: z.string().trim().max(40) }))
    .max(30)
    .optional(),
});

/** POST /v1/tasks/:id/reschedule (SPEC-SCHED-001 REQ-009). */
export const RescheduleBody = z.object({
  callAt: z.string().trim().min(1).max(40),
});

/** One-line request for POST /v1/intake; 1-1000 UTF-16 units after trimming, like CreateTaskBody.goal (REQ-001). */
export const IntakeBody = z
  .object({
    // SPEC-SRV-002 REQ-020: empty only when attachmentNotes carries what was read from an attachment.
    text: z.string().trim().max(1000).default(""),
    language: z.enum(["ko", "en"]).default("ko"),
    attachmentNotes: z.unknown().optional(),
  })
  .refine((body) => body.text !== "" || (typeof body.attachmentNotes === "string" && body.attachmentNotes.trim() !== ""), {
    message: "text is required",
    path: ["text"],
  })
  .transform(({ text, language }) => ({ text, language }));

/** POST /v1/lookup (SPEC-INTENT-001 design.md §3.1): the query only, no context; masked and cut by LookupService. */
export const LookupBody = z.object({
  query: text(1000),
  kind: z.enum(["lookup", "answer"]).default("lookup"),
  // Sync audit 1 S1: the app's person counterparties (names only), masked out of the query before any search.
  // Lenient: a bad list or item is left out, never a 400. Never stored or logged.
  personNames: z
    .unknown()
    .optional()
    .transform((value) =>
      Array.isArray(value)
        ? value
            .filter((name): name is string => typeof name === "string" && name.trim().length >= 2)
            .map((name) => name.trim().slice(0, 80))
            .slice(0, 10)
        : [],
    ),
});

/** POST /v1/places/search (SPEC-PLACE-001 design.md D1). Unknown fields are dropped. */
export const PlaceSearchBody = z.object({
  query: text(100),
  near: z
    .object({
      lat: z.number().min(-90).max(90),
      lng: z.number().min(-180).max(180),
    })
    .optional(),
  /** Ask the server to judge the first callable place (SPEC-SRV-001 REQ-013); never forwarded to the place provider. */
  judgeFirst: z.boolean().optional(),
});

export const ApprovePlanBody = z
  .object({
    plan: z
      .object({
        openingLine: text(500).optional(),
        questionsToAsk: z.array(text(300)).max(8).optional(),
      })
      .optional(),
  })
  .default({});

const MAX_APPROVAL_COMMENT_CHARS = 500;

export const ApprovalDecisionBody = z
  .object({
    decision: z.enum(["approve", "reject"]),
    /** Optional user guidance; empty/whitespace becomes undefined. */
    comment: z.string().optional(),
    /** SPEC-SRV-002 REQ-008: who decided; old apps send none. */
    via: z.enum(["button", "spoken", "ai"]).optional(),
  })
  .superRefine((body, ctx) => {
    if (body.comment === undefined) return;
    const trimmed = body.comment.trim();
    if (!trimmed) return;
    // SPEC-SRV-002 REQ-008 / OD-3 (A): a decision made by AI never carries the user's words to the other party.
    if (body.via === "ai") {
      ctx.addIssue({ code: "custom", path: ["comment"], message: "comment is not allowed with via ai" });
      return;
    }
    if ([...trimmed].length > MAX_APPROVAL_COMMENT_CHARS) {
      ctx.addIssue({
        code: "custom",
        path: ["comment"],
        message: `comment must be at most ${MAX_APPROVAL_COMMENT_CHARS} characters`,
      });
    }
  })
  .transform((body) => {
    const trimmed = body.comment?.trim();
    return {
      decision: body.decision,
      comment: trimmed ? trimmed : undefined,
    };
  });

/** POST /v1/attachments/read (SPEC-SRV-002 REQ-013); the counts, sizes and types are checked by domain/attachments.ts. */
export const AttachmentReadBody = z.object({
  text: z.string().trim().max(1000).optional(),
  items: z
    .array(
      z.object({
        kind: z.enum(["image", "pdf"]),
        mime: z.string().trim().min(1).max(64),
        data: z.string().min(1),
      }),
    )
    .min(1)
    .max(8),
});

/** POST /v1/tasks/:id/guidance (SPEC-SRV-002 REQ-001): 1-300 characters; masking and the empty check are CallService's. */
export const GuidanceBody = z.object({
  text: z.string().trim().min(1).max(300),
});

export const TaskParams = z.object({ id: z.uuid() });
export const ApprovalParams = z.object({ id: z.uuid(), approvalId: z.uuid() });

// SPEC-ROUTINE-001 design.md D1.1. Messages are fixed text: an invalid value is never repeated back.
const RoutineTitle = z
  .string()
  .transform((title) => title.trim())
  .refine((title) => title.length > 0 && [...title].length <= 40, { message: "title must be 1 to 40 characters" });

/** Blank means no address; anything else must pass design.md D7 (checked without echoing the value). */
const RoutineOpenUrl = z.union([z.string(), z.null()]).transform((value, ctx) => {
  if (value === null) return null;
  const check = checkOpenUrl(value);
  if (!check.ok) {
    ctx.addIssue({ code: "custom", message: "openUrl is not allowed" });
    return z.NEVER;
  }
  return check.url;
});

export const RoutineInputBody = z
  .object({ title: RoutineTitle, schedule: RoutineScheduleBody, openUrl: RoutineOpenUrl.optional() })
  .transform((body) => ({ title: body.title, schedule: body.schedule, openUrl: body.openUrl ?? null }));

export const RoutinePatchBody = z
  .object({ title: RoutineTitle.optional(), schedule: RoutineScheduleBody.optional(), openUrl: RoutineOpenUrl.optional() })
  .refine((body) => body.title !== undefined || body.schedule !== undefined || body.openUrl !== undefined, {
    message: "at least one of title, schedule, openUrl is required",
  });

export const RoutineParams = z.object({ id: z.uuid() });

// SPEC-AGENT-001 design.md §4. Ids are looked up as given: an unknown or malformed id (including one with "..") is 404.
const RunId = z.string().min(1).max(64);
export const RunParams = z.object({ id: RunId });
export const RunStepParams = z.object({ id: RunId, stepId: z.string().min(1).max(64) });
export const RunEvidenceParams = z.object({ id: RunId, evidenceId: z.string().min(1).max(200) });

/** POST /v1/runs: 1-500 characters (code points, after trimming) and an optional language. */
export const CreateRunBody = z.object({
  text: z
    .string()
    .trim()
    .refine((text) => text !== "" && [...text].length <= 500, { message: "text must be 1-500 characters" }),
  language: z.enum(["ko", "en"]).optional(),
  // SPEC-MEM-001 design.md §3.4: checked leniently by RunService (bad or over-long values are dropped or cut, never 400).
  said: z.unknown().optional(),
  context: z.unknown().optional(),
  memory: z.unknown().optional(),
});
