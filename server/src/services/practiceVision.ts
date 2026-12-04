import type { Completion } from "../brain/models/types.js";
import type { VisionModel, VisionRequest } from "../brain/models/vision.js";

// SPEC-SRV-002 REQ-023 (plan §D web review on a practice server, D-11): a fixed, clearly labelled fake reading so the
// attachment flow can be seen without any AI key. config.ts refuses ATTACHMENT_PRACTICE_FAKE on a real-call server.

const SUMMARY = "연습 서버의 가짜 읽기 결과예요. 실제 첨부 내용이 아니에요. 예시: 연습치과 전단지, 예약 문의 02-555-0123.";

class PracticeVision implements VisionModel {
  readonly provider = "openai" as const;
  readonly model = "practice-fake";

  async readJson(req: VisionRequest): Promise<Completion<unknown>> {
    return {
      ok: true,
      value: {
        items: req.parts.map((_, index) => ({
          index,
          summary: SUMMARY,
          phones: ["02-555-0123"],
          dates: ["12월 5일"],
          amounts: [],
        })),
        combined: SUMMARY,
        notice: null,
      },
    };
  }
}

/** The practice route: one fake model that never reaches the network. */
export function practiceVisionModels(): VisionModel[] {
  return [new PracticeVision()];
}
