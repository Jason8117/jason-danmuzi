import type { SearchModel, SearchRequest, SearchResult } from "../brain/models/search.js";
import type { Completion, TextModel } from "../brain/models/types.js";
import type { LookupStep } from "../brain/models/lookupService.js";

// SPEC-INTENT-001 plan §D (owner web review on a practice server, D-11): a fixed, clearly labelled fake answer so
// the answer block can be seen without any AI key. config.ts refuses LOOKUP_PRACTICE_FAKE on a real-call server.

const TEXT = "연습 서버의 가짜 답이에요. 실제 검색 결과가 아니에요. 예시 치과 두 곳을 보여 드려요.";

class PracticeSearch implements SearchModel {
  readonly provider = "openai" as const;
  readonly model = "practice-fake";
  async search(_req: SearchRequest): Promise<SearchResult> {
    return {
      ok: true,
      text: TEXT,
      citations: [
        { url: "https://example.com/practice-clinic-a", title: "연습용 예시 출처 A" },
        { url: "https://example.org/practice-clinic-b", title: "연습용 예시 출처 B" },
      ],
      searchCount: 1,
    };
  }
}

class PracticeOrganize implements TextModel {
  readonly provider = "openai" as const;
  readonly model = "practice-fake";
  async completeJson(): Promise<Completion<unknown>> {
    return {
      ok: true,
      value: {
        answer: TEXT,
        candidates: [
          { name: "연습 A치과", address: "서울 강서구 (연습용 주소)", phone: null, sourceIds: ["s1"] },
          { name: "연습 B치과", address: null, phone: null, sourceIds: ["s2"] },
        ],
        notice: "medical",
        nextActions: [
          { kind: "call_ask", candidate: 0 },
          { kind: "open_map", candidate: 0 },
          { kind: "booking_call", candidate: 1 },
        ],
      },
    };
  }
}

/** The one fake lookup step for practice servers; never reaches the network. */
export function practiceLookupSteps(): LookupStep[] {
  return [{ search: new PracticeSearch(), organize: new PracticeOrganize() }];
}
