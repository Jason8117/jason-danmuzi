import { describe, expect, it } from "vitest";
import { sanitizeNextActions } from "./nextActions.js";

// SPEC-CHAT-003 AC-019 (REQ-019): only the form is checked; a bad item costs that item, never the summary.
const ok = { result: "success" as const, hasAppointment: true, followUpCount: 2 };

describe("sanitizeNextActions (SPEC-CHAT-003 AC-019)", () => {
  it("keeps the first three", () => {
    const raw = [
      { kind: "add_calendar", label: "캘린더에 넣기" },
      { kind: "share_result", label: "결과 공유" },
      { kind: "call_again", label: "다시 걸기" },
      { kind: "open_map", label: "지도" },
    ];
    expect(sanitizeNextActions(raw, ok)?.map((a) => a.kind)).toEqual(["add_calendar", "share_result", "call_again"]);
  });

  it("drops only an unknown kind", () => {
    const raw = [
      { kind: "send_sms", label: "문자" },
      { kind: "share_result", label: "결과 공유" },
    ];
    expect(sanitizeNextActions(raw, ok)).toEqual([{ kind: "share_result", label: "결과 공유" }]);
  });

  it("drops a label longer than 24 characters or empty", () => {
    expect(sanitizeNextActions([{ kind: "share_result", label: "가".repeat(25) }], ok)).toBeUndefined();
    expect(sanitizeNextActions([{ kind: "share_result", label: " " }], ok)).toBeUndefined();
    expect(sanitizeNextActions([{ kind: "share_result", label: "가".repeat(24) }], ok)).toHaveLength(1);
  });

  it("masks phone numbers in the label and the reminder title", () => {
    const raw = [
      { kind: "call_again", label: "010-1234-5678로 다시" },
      {
        kind: "set_reminder",
        label: "매주 알림",
        reminder: { title: "010-1234-5678 확인", schedule: { freq: "weekly", weekdays: [1], time: "09:00" } },
      },
    ];
    const out = sanitizeNextActions(raw, ok)!;
    expect(out[0]!.label).toBe("[전화번호]로 다시");
    expect(out[1]!.reminder!.title).toBe("[전화번호] 확인");
  });

  it("drops set_reminder without a reminder title", () => {
    expect(sanitizeNextActions([{ kind: "set_reminder", label: "알림" }], ok)).toBeUndefined();
    expect(sanitizeNextActions([{ kind: "set_reminder", label: "알림", reminder: { title: "가".repeat(41) } }], ok)).toBeUndefined();
  });

  // Owner web review 2026-12-03: set_reminder is a REPEATING routine (daily/weekly/monthly only), so an item
  // without a schedule that passes the routine check is dropped instead of opening a default daily form.
  it("drops set_reminder without a schedule or with one that fails the routine check", () => {
    expect(
      sanitizeNextActions([{ kind: "set_reminder", label: "하루 전 알림", reminder: { title: "확인" } }], ok),
    ).toBeUndefined();
    expect(
      sanitizeNextActions(
        [{ kind: "set_reminder", label: "알림", reminder: { title: "확인", schedule: { freq: "weekly", time: "09:00" } } }],
        ok,
      ),
    ).toBeUndefined();
    expect(
      sanitizeNextActions(
        [{ kind: "set_reminder", label: "한 번", reminder: { title: "확인", schedule: { freq: "once", time: "09:00" } } }],
        ok,
      ),
    ).toBeUndefined();
  });

  it("keeps a valid schedule in the routine form", () => {
    const out = sanitizeNextActions(
      [
        {
          kind: "set_reminder",
          label: "매달 갱신 알림",
          reminder: { title: "보험 갱신 확인", schedule: { freq: "monthly", dayOfMonth: 25, time: "09:00" } },
        },
      ],
      ok,
    );
    expect(out![0]!.reminder!.schedule).toEqual({ freq: "monthly", time: "09:00", tz: "Asia/Seoul", dayOfMonth: 25 });
  });

  it("drops reminder on other kinds", () => {
    expect(sanitizeNextActions([{ kind: "share_result", label: "공유", reminder: { title: "x" } }], ok)).toEqual([
      { kind: "share_result", label: "공유" },
    ]);
  });

  it("drops add_calendar without an appointment", () => {
    expect(sanitizeNextActions([{ kind: "add_calendar", label: "캘린더" }], { ...ok, hasAppointment: false })).toBeUndefined();
  });

  it("drops add_calendar and share_result on a failed result", () => {
    const raw = [
      { kind: "add_calendar", label: "캘린더" },
      { kind: "share_result", label: "공유" },
      { kind: "call_again_changed", label: "조건 바꿔 다시" },
    ];
    expect(sanitizeNextActions(raw, { ...ok, result: "failed" })?.map((a) => a.kind)).toEqual(["call_again_changed"]);
  });

  it("drops only followUp when it is out of range", () => {
    expect(sanitizeNextActions([{ kind: "call_again_changed", label: "다시", followUp: 2 }], ok)).toEqual([
      { kind: "call_again_changed", label: "다시" },
    ]);
    expect(sanitizeNextActions([{ kind: "call_again_changed", label: "다시", followUp: 1 }], ok)).toEqual([
      { kind: "call_again_changed", label: "다시", followUp: 1 },
    ]);
    expect(sanitizeNextActions([{ kind: "call_again_changed", label: "다시", followUp: -1 }], ok)?.[0]).not.toHaveProperty("followUp");
  });

  it("returns nothing for a value that is not an array", () => {
    for (const raw of [undefined, null, "x", { kind: "share_result" }, []]) {
      expect(sanitizeNextActions(raw, ok)).toBeUndefined();
    }
  });
});
