// SPEC-PROMPT-001 REQ-009: the Realtime tool definitions, moved here from providers/realtimeBridge.ts with the text
// unchanged, so the call bridge and the eval call simulation (brain/models) share one definition.

/** The six approval kinds the tool declares (SPEC-SRV-001 design.md §4.1). */
export const APPROVAL_TOOL_KINDS = ["payment", "fee", "contract", "booking_confirm", "personal_info", "other"] as const;

export const TOOLS = [
  {
    type: "function",
    name: "request_user_approval",
    description:
      "Ask the requester to approve a commitment (payment, fee, contract, booking) before agreeing to it. Tell the callee you are checking first.",
    parameters: {
      type: "object",
      properties: {
        question: {
          type: "string",
          description:
            "One short yes/no question for the requester, including amounts and conditions. Write any amount in won as digits (30000원 or 30,000원) or as 3만 원.",
        },
        kind: { type: "string", enum: [...APPROVAL_TOOL_KINDS] },
        amountWon: { type: "integer", description: "The one amount in won the question asks about; omit when none or more than one." },
        options: {
          type: "array",
          maxItems: 3,
          items: { type: "string" },
          description: "Up to 3 short conditions the requester might add, in the call language.",
        },
      },
      required: ["question", "kind"],
    },
  },
  {
    type: "function",
    name: "end_call",
    description: "Hang up after saying goodbye, when the goal is done or cannot be done.",
    parameters: {
      type: "object",
      properties: { reason: { type: "string" } },
      required: ["reason"],
    },
  },
];
