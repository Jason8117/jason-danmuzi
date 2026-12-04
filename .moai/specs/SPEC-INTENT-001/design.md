# SPEC-INTENT-001 설계

판 0.1.2(2026-12-03, 계획 감사 2회차 조건 반영). 열린 결정은 모두 권장값 (A)를 가정한다(spec §5).

## 1. 전체 모양

```
사용자 문장
  │
  ├─ 승인 카드가 자리에 있음 ──→ chatApprovalCommandFor + spokenApproveGate (그대로, OD-1 (A))
  │
  ├─ 정확한 짧은 명령(취소·걸어·끊어)  ──→ 기기에서 바로 (REQ-006)
  │     └ 카운트다운 중 그 밖의 문장 ──→ 카운트다운 먼저 멈춤, 그다음 서버 해석
  │
  └─ POST /v1/intake {text, history, pending, tasks}
        │  (가리기 → 모델 한 번)
        ▼
     intent ─┬ call (≥0.7) ─────→ 지금 전화 흐름(사람·예약 갈래, 카운트다운, 장소 후보, 확인 카드)
             ├ lookup/answer (≥0.6) → "알아보는 중" → POST /v1/lookup → 답 블록
             ├ reminder ─────────→ 반복 알림 양식 카드(CHAT-003)
             ├ card_action ──────→ 자리의 카드 동작(start는 카운트다운을 처음부터 열기까지만, 걸지 않음)
             ├ schedule_change / task_cancel / task_edit → 그 업무 카드 + 단추 안내
             ├ chitchat ─────────→ 말풍선 한 줄
             └ unclear / 낮은 확신도 → 되묻는 줄 + [전화로 알아보기] [검색으로 알아보기]
```

옛 서버(`features`에 `intent` 없음)와 네트워크 오류는 §7의 대체 경로로 간다.

## 2. 서버: `/v1/intake` 더하기

### 2.1 요청(모두 선택)

```json
{
  "text": "마곡역 치과 확인해줘",
  "language": "ko",
  "history": [
    { "role": "user", "text": "내일 오후에 시간 돼?" },
    { "role": "assistant", "text": "무엇을 도와드릴까요?" }
  ],
  "pending": { "card": "confirm", "placeNames": [], "lookupCandidates": [] },
  "tasks": [ { "id": "t_12", "name": "OO치과", "kind": "business", "status": "scheduled", "callAt": "2026-12-04T10:00:00+09:00" } ]
}
```

- `history`: 가장 최근 6개, 항목 `text` 300자. 앱이 대화 기록에서 `UserSaid`·`AssistantSaid` 글만 골라 만든다(`chat_context.dart`). 결과 블록·업무 카드·통화 글·요약(`Summary`)·첨부·답 블록은 넣지 않는다. 보내기 전에 `sanitizeForStorage`(카드 번호 가림)를 지난다.
- `pending.card`: `confirm`·`countdown`·`placeChoice`·`nameForm`·`reminderForm`·`none`. `pending.lookupCandidates`: 직전 답 블록이 마지막 도우미 항목일 때 그 후보 이름(번호 없음, 최대 5개). "첫 번째 치과에 전화해 줘"는 `intent: call` + `candidateIndex: 0`으로 돌아오고, 앱은 그 후보로 [전화로 물어보기]와 같은 확인 카드를 연다(자동 진행 없음).
- `tasks[].kind`: `business`·`person`. 서버가 응답 전에 `lookupQuery`에 `person` 상대 이름이 들었는지 보고, 들었으면 `lookupQuery`를 `null`로 바꾼다(§2.5). 앱은 그때 지금 문장을 `/v1/lookup`의 `query`로 보낸다.
- 서버는 `history[].text`, `pending.placeNames`, `tasks[].name`을 `maskPhoneNumbers`로 가린 뒤 모델 사용자 글에 붙인다. 저장·로그 없음.

### 2.2 응답 더하기

```json
{
  "...지금 필드": "...",
  "intent": "lookup",
  "intentConfidence": 0.82,
  "intentSource": "llm",
  "clarify": null,
  "lookupQuery": "마곡역 근처 치과 가운데 라미네이트 전문 치과",
  "candidateIndex": null,
  "reminder": null,
  "cardAction": null,
  "taskId": null,
  "reply": null
}
```

`IntakeSchema`에 선택 필드로 더하고, zod 검사에 실패한 필드만 버린다. `intent` 자체가 틀리면 `unclear`·0으로 바꾼다. 전화 초안 필드(목표·상대·장소 검색어)는 `intent`와 관계없이 지금처럼 채운다. 그래야 [전화로 알아보기] 칩이 해석을 다시 부르지 않고 같은 초안으로 확인 카드를 연다.

### 2.3 지시문(요지, 영어로 씀)

`INTAKE_SYSTEM_PROMPT` 첫 줄을 "You read a user's request to a phone-calling assistant and decide what they want"로 바꾸고, 갈래 정의·예시·규칙을 더한다.

- "알려줘·있는지·어디야·얼마야"처럼 정보를 바라는 문장은 `lookup`, 일반 지식 질문은 `answer`.
- "전화는 아니고"처럼 전화를 부정하면 `call`이 아니다.
- 전화를 바라는 동사(전화해·연락해·예약해 줘·물어봐 줘)가 있을 때만 `call`. 대상만 있고 동작이 애매하면 `unclear`와 `clarify`.
- `pending`이 있으면 그 카드에 대한 말인지 먼저 본다(`card_action`).
- `tasks`에 있는 업무를 가리키면 `schedule_change`·`task_cancel`·`task_edit`와 `taskId`.
- 확신도는 실제 확신에 맞춰, 둘 이상 그럴듯하면 0.6 아래.

### 2.4 규칙 해석기(키 없음, REQ-022)

규칙 해석기는 `CallService.draftIntake`가 가린 글(`maskPhoneNumbers` 결과, `server/src/services/callService.ts:499-503`)을 받는다. 그래서 번호는 자리표시 `PHONE_PLACEHOLDER`(`"[전화번호]"`, `server/src/domain/intake.ts:5`)로 본다.

```ts
const CALL_VERB = /(전화|연락)\s*(해|걸어|해서|좀|부탁)/; // "전화는", "전화가"는 맞지 않음
const call = maskedText.includes(PHONE_PLACEHOLDER) || CALL_VERB.test(maskedText);
return { ...draft, intent: call ? "call" : "unclear", intentConfidence: call ? 0.7 : 0, intentSource };
// intentSource: 경로가 없으면 "heuristic", AiBrain이 모델 실패로 fallback을 부르면 "fallback"(aiBrain.ts:177)
```

- "전화 좀 하지 마"도 `call`이 된다(부정이 뒤에 옴). 앱은 `heuristic`·`fallback`의 `call`에 자동 진행을 쓰지 않고 확인 카드만 열므로 걸리지는 않는다(AC-022 표의 한 행).
- 이것은 AI가 없을 때만 쓰는 결정적 규칙 하나다(OD-8 (A)). 앱의 `RegExp(` 금지 구조 시험(`app/test/architecture_test.dart:581-591`)은 정해진 파일 목록만 보며 서버 파일은 대상이 아니다. 이 SPEC은 새 앱 파일 `intent_router.dart`·`lookup_answer_block.dart`·`clarify_chips.dart`와 `chat_context.dart`를 그 목록에 더한다(plan §B.7).

### 2.5 호출별로 나가는 글(검색 호출은 최소)

| 받는 곳 | 호출 | 나가는 글 | 나가지 않는 글 |
|---|---|---|---|
| 해석 제공자(지금과 같은 회사·경로) | 목적 판단(`intake` 작업, 검색 도구 없음) | 가린 `text`, 가린 `history`(말풍선 글만), `pending`(카드 종류·장소 후보 이름·답 후보 이름), `tasks`(id·상대 이름·종류·상태·시각), 언어·현재 시각 | 결과 블록·통화 글·요약·첨부, 요청자 이름·되걸 번호·연락처, 좌표 |
| 검색 제공자(웹 검색 도구가 붙은 호출) | 검색(`lookup` 작업 1단계) | 지시문, 가린 `query` 한 문장(해석의 `lookupQuery` 또는 지금 문장, 가림은 `/v1/lookup`이 함), `country`·`timezone` | `history`·`pending`·`tasks`, 결과 요약, `tasks`의 사람 이름(`/v1/intake`가 그런 `lookupQuery`를 버림), 번호, 좌표 |
| 검색 제공자 | 정리(`lookup` 작업 2단계, 검색 도구 없음) | 1단계의 답 글과 번호 붙인 인용 목록, 가린 `query` | 위와 같음 |

이름 검사는 `/v1/intake`에서만 한다(`/v1/lookup`은 맥락을 받지 않으므로 검사할 재료가 없음). `tasks`에 없고 지난 말에만 나온 사람 이름은 지시문에만 기대는 남은 위험이다(spec I-4). 목적 판단 호출은 지금 해석보다 지난 말과 업무 목록을 더 내보낸다(원칙이 넓어짐, research R4). 검색 호출은 지금 해석이 보내는 글보다 적게 내보낸다. AC-017은 가짜 검색 모델이 받은 요청 본문 전체를 본다.

## 3. 서버: `POST /v1/lookup`

### 3.1 요청·응답

```json
// 요청(맥락 없음, §2.5)
{ "query": "마곡역 근처 치과 가운데 라미네이트 전문 치과", "kind": "lookup" }

// 응답
{
  "answer": "마곡역 근처에서 라미네이트를 내세우는 치과는 두 곳을 찾았어요. …",
  "candidates": [
    { "name": "OO치과의원", "address": "서울 강서구 …", "phone": "02-…", "sourceIds": ["s1"] }
  ],
  "sources": [ { "id": "s1", "url": "https://…", "title": "…" } ],
  "notice": "medical",
  "nextActions": [ { "kind": "call_ask", "candidate": 0 }, { "kind": "open_map", "candidate": 0 } ],
  "searched": true,
  "limitReached": false
}
```

### 3.2 흐름(`LookupService`)

1. 하루 한도 확인(서울 날짜 키, 메모리 + 기존 서버 저장 방식과 같은 파일 하나). 넘으면 빈 답 + `limitReached`.
2. 가리기: `query`에 `maskPhoneNumbers`, 300자 자르기. 요청자 정보·맥락·좌표는 이 경로가 받지 않는다(요청 꼴에 필드가 없음).
2a. 한도 세기: 제공자를 부르기 직전에 그날 "시작한 알아보기 수"를 하나 늘린다(끊겨도 되돌리지 않음).
2b. 끊김: `reply.raw`(`http.ServerResponse`)의 `close`에서 `reply.raw.writableFinished`가 거짓이면 응답 전에 연결이 끊긴 것으로 보고 `AbortController`를 끊어 검색·정리 호출에 넘긴다. `request.raw`의 `close`는 Node 16부터 요청 본문을 다 읽으면 나오므로 쓰지 않는다(research R2.5). 끊긴 호출은 응답 본문이 없어 사용량을 받지 못하므로 검색 수를 "알 수 없음"으로 두고 3으로 추정해 기록한다. 제공자 쪽에서는 이미 돈 검색이 청구됐을 수 있다.
3. 검색 호출: 작업 `lookup` 경로의 `SearchModel.search({ system, user, maxSearches: 3, location: { country: "KR", timezone: "Asia/Seoul" } })` → `{ text, citations: [{url, title, startIndex?, endIndex?}], searchCount }`.
4. 정리 호출: 작업 `lookup`과 같은 제공자의 `TextModel.completeJson`(검색 없음). 입력은 검색 글과 번호를 붙인 인용 목록(`s1`…)뿐. 출력은 §3.1 꼴, `sourceIds`는 그 번호만.
5. 결정적 검사: `sources`는 3번 인용에서만 만들고 `https:`만, 정리 출력의 `sourceIds`가 가리키지 않는 출처도 남김(링크 목록용). 후보 `phone`은 출처가 있고 `checkTargetNumber` 통과만. 출처가 없으면 표지와 번호 빼기. 글 길이·개수 자르기.
6. 로그: 작업·제공자·지연·검색 횟수·후보 수·출처 수·`notice`·실패 종류만.

### 3.3 왜 두 단계인가(OD-4 (A))

제공자마다 인용은 글 위치에 붙어 나오고(OpenAI `url_citation`의 `start_index`·`end_index`, Anthropic `citations` 블록), Anthropic은 인용과 구조화 출력을 함께 쓰면 400을 낸다. 검색 호출에서 자유 글 + 인용만 받고 JSON은 검색 없는 정리 호출이 만들면, 세 제공자의 차이는 `SearchModel` 안에 갇히고 출처 검사는 §3.2-5 한 곳이다.

## 4. 모델 계층

- `MODEL_TASKS`에 `lookup`. `AI_ROUTE_LOOKUP` 꼴은 다른 작업과 같음(`provider:model` 쉼표 목록).
- 경로의 각 항목은 `{ search: SearchModel, organize: TextModel }` 짝을 만든다. 지금 `ModelRouter.run`(`router.ts:29-53`)은 단계마다 `TextModel.completeJson` 하나만 부르므로, 검색용으로 같은 넘기기·예산 규칙을 쓰는 `runSearch`를 더한다.
- 예산: 알아보기 전체 40초(앱 제한 시간 50초보다 10초 짧음). 검색 시도 25초, 정리는 남은 시간(최소 5초, 모자라면 실패 `timeout`).
- 넘기기: 검색이 실패하면 다음 항목의 검색으로 간다. 검색이 성공한 뒤 정리가 실패하면 **검색을 다시 하지 않고** 같은 검색 결과로 다음 항목의 정리 모델만 부른다(검색 비용이 두 번 들지 않음). 정리가 모두 실패하면 `answer`는 검색 글 앞 400자, `candidates`는 빈 목록, 출처는 인용 그대로로 돌려준다.
- 검색 수: 실패·넘기기와 관계없이 제공자가 보고한 검색 수를 모두 더해 기록한다. 끊긴 호출(앱 제한 시간·그만 찾기·예산 초과로 우리가 끊은 것)은 응답 본문이 오지 않아 보고를 받지 못하므로 호출마다 3으로 추정해 따로 적는다. 청구는 제공자 쪽에서 실제로 돈 검색 수를 따르므로, 로그의 수는 청구와 정확히 같지 않을 수 있다(spec I-12).
- OD-10 (A): `gemini:` 항목은 경고 후 뺌. `features`의 `lookup`은 남은 경로가 있을 때만.

## 5. 앱

### 5.1 갈래 결정(`intent_router.dart`)

순수 함수 `IntentRoute routeFor(IntakeResult r, {required bool lookupEnabled})`가 표를 그대로 옮긴다. 화면은 결과에 맞는 지금 함수(전화 흐름, 알림 양식 열기, 업무로 가기)를 부를 뿐이다. 기준값 0.7·0.6은 상수 하나에 둔다(OD-7).

### 5.2 화면(글 그림)

```
┌ 사용자 ─────────────────────────────────────────┐
│ 전화는 아니고 마곡역 치과에서 라미네이트 전문 치과가 있는지 알려줘 │
└─────────────────────────────────────────────────┘
 콜비  찾는 중이에요…  [그만 찾기]      (10초가 넘으면 "조금 더 걸리고 있어요")

┌ 답 블록(결과 블록과 같은 선 카드) ─────────────────┐
│ 마곡역 근처에서 라미네이트를 내세우는 치과는 두 곳… │
│                                                   │
│ ● OO치과의원  서울 강서구 …   [02-…]               │
│ ● △△치과      서울 강서구 …                        │
│                                                   │
│ 출처  clinic-a.example · blog.example · map.example │  ← 접지 않음, 누르면 열림
│ [출처 2곳 더]                                       │
│ ⓘ 진단이나 처방이 아니에요. 정확한 판단은 …       │
│                                                   │
│ [OO치과의원 전화로 물어보기] [지도] [예약 전화]     │
└───────────────────────────────────────────────────┘
```

되묻기:

```
 콜비  전화로 알아볼까요, 검색으로 알아볼까요?
       [전화로 알아보기] [검색으로 알아보기]
```

AI 키 없는 서버:

```
 콜비  이 서버에는 AI가 연결되지 않아 알아보기나 질문에 답할 수 없어요.
       전화를 맡기려면 '○○에 전화해 줘'처럼 말씀해 주세요.
       [전화로 맡기기]
```

### 5.3 저장(`LookupAnswer`)

`kind: "lookupAnswer"`, 필드 `answer`·`candidates`(이름·주소·번호)·`sources`(URL·제목)·`notice`·`noSource`·`nextActions`. 저장 전에 `sanitizeForStorage`, 출처 URL에서 `utm_`로 시작하는 질의 값만 지운다(다른 질의 값은 주소를 깨뜨릴 수 있어 둠). 모르는 필드는 버리고 꼴이 틀리면 행을 건너뜀(CHAT-004). 되묻기 칩·처리 줄은 저장하지 않는다.

## 6. 제공자별 검색 호출 꼴(조사 기준, research R2)

| 제공자 | 호출 | 도구 | 위치 | 인용 | 검색 수 |
|---|---|---|---|---|---|
| OpenAI | `POST /v1/responses` | `{ "type": "web_search", "user_location": { "type": "approximate", "country": "KR", "timezone": "Asia/Seoul" } }` | `user_location` | `message.content[].annotations[]`의 `url_citation`(`url`·`title`·`start_index`·`end_index`) | `web_search_call` 항목 수 |
| Anthropic | `POST /v1/messages` | `{ "type": "web_search_20250305", "name": "web_search", "max_uses": 3, "user_location": {…} }` | `user_location` | 글 블록 `citations[]`의 `web_search_result_location`(`url`·`title`·`cited_text`) | `usage.server_tool_use.web_search_requests` |
| Gemini | (OD-10 (A)로 이번에 만들지 않음) | `google_search` | — | `url_citation` 주석(Interactions API) | — |

`pause_turn`(Anthropic 긴 검색 멈춤)은 한 번까지 이어 보내고, 그다음은 실패 종류 `incomplete`로 다음 제공자.

## 7. 대체 경로

| 상황 | 앱 동작 |
|---|---|
| 옛 서버(`intent` 없음) | 남은 정확한 명령 → `reminderDraftFor` → 해석 → 전화 흐름(확인 카드). 지운 낱말 명령은 없음(§7.1) |
| 네트워크 오류 | 정확한 명령, `reminderDraftFor`만 기기에서. 나머지는 오류 문장 + 입력칸 되돌림 |
| AI 키 없는 새 서버 | REQ-022 안내 + [전화로 맡기기], 알림 문장은 `reminderDraftFor` |
| `lookup` 실패·한도·기능 없음·그만 찾기 | REQ-016 문장 + [전화로 알아보기] |
| 키 있는 서버의 AI 실패(`fallback`) | "지금 AI가 답하지 않아요…" + [다시 시도]·[전화로 맡기기], `call`이면 확인 카드만 |

### 7.1 옛 서버에서 줄어드는 것(정직하게)

| 문장 예 | 지금(0.1.0 전) | 이 SPEC 뒤 옛 서버 | 할 수 있는 길 |
|---|---|---|---|
| "취소", "걸어", "지금 걸어", "끊어" | 기기 명령 | 그대로 기기 명령 | — |
| "응 걸어", "이대로 해", "전화해"(카운트다운·확인 카드에서) | 걸기 명령 | 새 부탁으로 해석 → 확인 카드(카운트다운 중이면 먼저 멈춤) | 카드의 걸기 단추 |
| "두 번째 거", "OO로 걸어" | 장소 고르기 | 새 부탁으로 해석 → 확인 카드, 장소 후보 카드는 고르지 않음 | 후보 카드를 누름 |
| "수정", "저장", "확인했어요", "좋아" | 고치기·저장·맞장구 | 새 부탁으로 해석 | 카드 단추 |
| "승인해"(승인 카드 없음) | "지금 기다리는 승인 요청이 없어요" 안내(`chat_commands.dart:181-183`) | 그대로 기기 안내(OD-1 (A), SRV-002가 맡음) | — |

모두 확인 단계를 거치므로 통화가 잘못 걸리지는 않는다. 옛 서버는 소유자 개발 서버가 이 SPEC 병합으로 새 서버가 되므로 짧은 기간의 문제다.

## 8. SRV-002로 넘기는 연결 지점

- 통화 중 문장: 지금 이 SPEC은 통화 중(승인 카드 자리)의 문장을 서버로 보내지 않는다. SRV-002가 같은 `/v1/intake` 맥락 필드를 써서 "지시·승인 답" 분류를 더한다(OD-1 (A)).
- 첨부: `history`에 첨부는 넣지 않는다. 첨부 읽기 결과가 생기면 SRV-002가 `history`의 한 줄 요약으로 더한다.
