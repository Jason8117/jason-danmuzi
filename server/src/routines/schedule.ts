import { z } from "zod";

// SPEC-ROUTINE-001 design.md D1.1, moved here by SPEC-CHAT-003 (plan §B.3) so the summary's next actions
// (domain/nextActions.ts) check reminder schedules the same way without depending on the http layer.
// Messages are fixed text: an invalid value is never repeated back.
export const RoutineScheduleBody = z
  .object({
    freq: z.enum(["daily", "weekly", "monthly"]),
    time: z.string().regex(/^([01]\d|2[0-3]):[0-5]\d$/, { message: "time must be HH:mm" }),
    weekdays: z.array(z.number().int().min(1).max(7)).optional(),
    dayOfMonth: z.number().int().min(1).max(31).optional(),
    tz: z.literal("Asia/Seoul").default("Asia/Seoul"),
  })
  .superRefine((schedule, ctx) => {
    if (schedule.freq === "weekly" && (schedule.weekdays ?? []).length === 0) {
      ctx.addIssue({ code: "custom", path: ["weekdays"], message: "weekly needs at least one weekday" });
    }
    if (schedule.freq === "monthly" && schedule.dayOfMonth === undefined) {
      ctx.addIssue({ code: "custom", path: ["dayOfMonth"], message: "monthly needs dayOfMonth" });
    }
  })
  .transform(({ freq, time, weekdays, dayOfMonth, tz }) => ({
    freq,
    time,
    tz,
    // Fields of another frequency are dropped; weekdays are stored sorted and unique.
    ...(freq === "weekly" ? { weekdays: [...new Set(weekdays)].sort((a, b) => a - b) } : {}),
    ...(freq === "monthly" ? { dayOfMonth } : {}),
  }));
