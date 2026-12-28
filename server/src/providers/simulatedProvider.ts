import { setTimeout as sleep } from "node:timers/promises";
import { scenarioTemplate } from "../domain/scenario.js";
import type { FailureCode, ProviderId } from "../domain/types.js";
import type { CallSession, CallProvider } from "./types.js";

export const SIMULATED_PROVIDER_ID = "simulated" satisfies ProviderId;

const LINES = {
  ko: {
    greeting: (name: string) => `네, ${name}입니다. 무엇을 도와드릴까요?`,
    okay: "네, 말씀하세요.",
    hold: "잠시만요, 요청하신 분께 확인하고 바로 말씀드릴게요.",
    approved: "확인했습니다. 그 조건으로 진행해 주세요.",
    rejected: "요청하신 분이 그 조건은 원하지 않으셔서, 이번에는 진행하지 않겠습니다.",
    acknowledge: "네, 알겠습니다.",
    closing: "말씀해 주신 내용 잘 전달하겠습니다. 감사합니다, 좋은 하루 보내세요.",
    bye: "네, 감사합니다.",
    noted: "알겠습니다. 말씀하신 내용을 전할게요.",
  },
  en: {
    greeting: (name: string) => `Hello, ${name}. How can I help?`,
    okay: "Sure, go ahead.",
    hold: "One moment, let me check with the person I'm calling for.",
    approved: "Thanks for waiting. Please go ahead with that.",
    rejected: "They'd rather not accept that, so we'll leave it for now.",
    acknowledge: "Okay, understood.",
    closing: "I'll pass that along. Thank you, have a great day.",
    bye: "Thank you, bye.",
    noted: "Okay, I'll pass that along.",
  },
} as const;

/**
 * OD-7 (A): practice numbers whose last four digits end the call after ringing, without connecting, so the app's
 * reason line can be seen on the practice server. Simulated place numbers end in 1000-9999 and never collide.
 * The sentences are the KAT ones (katProvider.ts FAILURE_MESSAGES).
 */
const FAILING_NUMBERS: Record<string, { failureCode: FailureCode; error: string }> = {
  "0486": { failureCode: "busy", error: "상대방이 통화 중입니다." },
  "0487": { failureCode: "no_answer", error: "상대방이 전화를 받지 않았습니다." },
  "0488": { failureCode: "rejected", error: "상대방이 전화를 거절했습니다." },
};

/**
 * Plays a scripted but realistic call so the full flow (ringing, live
 * transcript, mid-call approval, summary) works without telephony credentials.
 */
export class SimulatedCallProvider implements CallProvider {
  readonly name: ProviderId = SIMULATED_PROVIDER_ID;

  constructor(private readonly speed = 1) {}

  async start(session: CallSession): Promise<void> {
    void this.run(session).catch((error: unknown) => {
      if (!session.signal.aborted) session.end({ error: (error as Error).message });
    });
  }

  async hangup(): Promise<void> {
    // The session's AbortSignal stops the script; nothing else to release.
  }

  private async run(session: CallSession): Promise<void> {
    const { signal } = session;
    const task = session.task();
    const lines = LINES[task.language];
    const template = scenarioTemplate(task.language, task.goal);
    const plan = task.plan;
    const pause = (ms: number) => sleep(ms / this.speed, undefined, { signal });

    await pause(1200);
    session.markRinging();
    await pause(2500);
    const failing = FAILING_NUMBERS[task.phoneNumber.replace(/\D/g, "").slice(-4)];
    if (failing) {
      session.end(failing);
      return;
    }
    session.markConnected();

    // SPEC-SRV-002 REQ-002: practice calls take notes and answer with one agent line, after the service's note line.
    session.onGuidance(() => {
      void pause(300)
        .then(() => session.appendTranscript("agent", lines.noted))
        .catch(() => {});
      return "sent";
    });

    await pause(800);
    session.appendTranscript("callee", lines.greeting(task.targetName));
    await pause(1500);
    session.appendTranscript("agent", plan?.openingLine ?? "");
    await pause(1500);
    session.appendTranscript("callee", lines.okay);

    // The AI plan may replace the rule plan after the call started (callService refinePlan), so each question is read
    // from the latest plan; the index keeps the place, so a question already asked is never asked again.
    const currentQuestions = () => {
      const latest = session.task().plan;
      return latest?.questionsToAsk.length ? latest.questionsToAsk : template.questions;
    };
    for (let index = 0; index < currentQuestions().length; index++) {
      const question = currentQuestions()[index]!;
      await pause(1600);
      session.appendTranscript("agent", question);
      await pause(1800);
      session.appendTranscript("callee", template.calleeAnswers[index] ?? lines.acknowledge);

      if (index === 1 && template.approvalAsk) {
        await pause(1000);
        session.appendTranscript("agent", lines.hold);
        const details = {
          ...(template.approvalKind && { kind: template.approvalKind }),
          ...(template.approvalAmountWon !== undefined && { amountWon: template.approvalAmountWon }),
        };
        const decision = await session.requestApproval(template.approvalAsk, details);
        if (signal.aborted) return;
        session.appendTranscript("agent", decision.approved ? lines.approved : lines.rejected);
        await pause(1200);
        session.appendTranscript("callee", lines.acknowledge);
        if (!decision.approved) break;
      }
    }

    await pause(1500);
    session.appendTranscript("agent", lines.closing);
    await pause(1000);
    session.appendTranscript("callee", lines.bye);
    await pause(600);
    session.end();
  }
}
