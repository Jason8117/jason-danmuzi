# SPEC-INTENT-001 설계

판 0.1.0(2026-12-03). 열린 결정은 모두 권장값 (A)를 가정한다(spec §5).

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
             ├ card_action ──────→ 자리의 카드 동작(start는 카운트다운만)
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
  "pending": { "card": "confirm", "placeNames": [] },
  "tasks": [ { "id": "t_12", "name": "OO치과", "status": "scheduled", "callAt": "2026-12-04T10:00:00+09:00" } ]
}
```

- `history`: 최대 6개(앞에서 자름이 아니라 가장 최근 6개), 항목 `text` 300자. 앱이 대화 기록에서 사용자·도우미 말만 골라 만든다(`chat_context.dart`). 카드 동작·결과 블록은 한 줄 요약 글로만 넣는다.
- `pending.card`: `confirm`·`countdown`·`placeChoice`·`nameForm`·`reminderForm`·`none`.
- 서버는 `history[].text`, `pending.placeNames`, `tasks[].name`을 `maskPhoneNumbers`로 가린 뒤 모델 사용자 글에 붙인다. 저장·로그 없음.

### 2.2 응답 더하기

```json
{
  "...지금 필드": "...",
  "intent": "lookup",
  "intentConfidence": 0.82,
  "intentSource": "llm",
  "clarify": null,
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

```ts
const CALL_VERB = /(전화|연락)\s*(해|걸어|해서|좀|부탁)/; // "전화는", "전화가"는 맞지 않음
intent = findPhoneNumberInText(text).found || CALL_VERB.test(text) ? "call" : "unclear";
```

이것은 AI가 없을 때만 쓰는 결정적 규칙 하나다(OD-8 (A)). 앱의 AI 우선 구조 시험(CHAT-003 AC-023, `RegExp(` 금지)은 `kolbi_core`·앱만 보므로 서버 규칙 해석기에는 걸리지 않는다.

## 3. 서버: `POST /v1/lookup`

### 3.1 요청·응답

```json
// 요청
{ "text": "전화는 아니고 마곡역 치과에서 라미네이트 전문 치과가 있는지 알려줘", "history": [], "kind": "lookup" }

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
2. 가리기: `text`·`history`에 `maskPhoneNumbers`. 요청자 정보·좌표는 처음부터 받지 않는다.
3. 검색 호출: 작업 `lookup` 경로의 `SearchModel.search({ system, user, maxSearches: 3, location: { country: "KR", timezone: "Asia/Seoul" } })` → `{ text, citations: [{url, title, startIndex?, endIndex?}], searchCount }`.
4. 정리 호출: 작업 `lookup`과 같은 제공자의 `TextModel.completeJson`(검색 없음). 입력은 검색 글과 번호를 붙인 인용 목록(`s1`…)뿐. 출력은 §3.1 꼴, `sourceIds`는 그 번호만.
5. 결정적 검사: `sources`는 3번 인용에서만 만들고 `https:`만, 정리 출력의 `sourceIds`가 가리키지 않는 출처도 남김(링크 목록용). 후보 `phone`은 출처가 있고 `checkTargetNumber` 통과만. 출처가 없으면 표지와 번호 빼기. 글 길이·개수 자르기.
6. 로그: 작업·제공자·지연·검색 횟수·후보 수·출처 수·`notice`·실패 종류만.

### 3.3 왜 두 단계인가(OD-4 (A))

제공자마다 인용은 글 위치에 붙어 나오고(OpenAI `url_citation`의 `start_index`·`end_index`, Anthropic `citations` 블록), Anthropic은 인용과 구조화 출력을 함께 쓰면 400을 낸다. 검색 호출에서 자유 글 + 인용만 받고 JSON은 검색 없는 정리 호출이 만들면, 세 제공자의 차이는 `SearchModel` 안에 갇히고 출처 검사는 §3.2-5 한 곳이다.

## 4. 모델 계층

- `MODEL_TASKS`에 `lookup`. `AI_ROUTE_LOOKUP` 꼴은 다른 작업과 같음(`provider:model` 쉼표 목록).
- 경로의 각 항목은 `{ search: SearchModel, organize: TextModel }` 짝을 만든다. 넘기기·시간 제한·실패 종류는 `ModelRouter` 그대로(검색 시도 제한 시간은 OD 없이 20초, 작업 전체 예산 40초를 기본으로 두고 평가로 맞춤).
- OD-10 (A): `gemini:` 항목은 경고 후 뺌. `features`의 `lookup`은 남은 경로가 있을 때만.

## 5. 앱

### 5.1 갈래 결정(`intent_router.dart`)

순수 함수 `IntentRoute routeFor(IntakeResult r, {required bool lookupEnabled})`가 표를 그대로 옮긴다. 화면은 결과에 맞는 지금 함수(전화 흐름, 알림 양식 열기, 업무로 가기)를 부를 뿐이다. 기준값 0.7·0.6은 상수 하나에 둔다(OD-7).

### 5.2 화면(글 그림)

```
┌ 사용자 ─────────────────────────────────────────┐
│ 전화는 아니고 마곡역 치과에서 라미네이트 전문 치과가 있는지 알려줘 │
└─────────────────────────────────────────────────┘
 콜비  알아보는 중이에요…

┌ 답 블록(결과 블록과 같은 선 카드) ─────────────────┐
│ 마곡역 근처에서 라미네이트를 내세우는 치과는 두 곳… │
│                                                   │
│ ● OO치과의원  서울 강서구 …   [02-…]               │
│ ● △△치과      서울 강서구 …                        │
│                                                   │
│ 출처 3곳 ▾                                        │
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

`kind: "lookupAnswer"`, 필드 `answer`·`candidates`(이름·주소·번호)·`sources`(URL·제목)·`notice`·`noSource`·`nextActions`. 저장 전에 `sanitizeForStorage`. 모르는 필드는 버리고 꼴이 틀리면 행을 건너뜀(CHAT-004). 되묻기 칩·처리 줄은 저장하지 않는다.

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
| 옛 서버(`intent` 없음) | 지금 흐름 그대로: `chatCommandFor`의 남은 정확한 명령 → `reminderDraftFor` → 해석 → 전화 흐름 |
| 네트워크 오류 | 정확한 명령, `reminderDraftFor`만 기기에서. 나머지는 오류 문장 + 입력칸 되돌림 |
| AI 키 없는 새 서버 | REQ-022 안내 + [전화로 맡기기], 알림 문장은 `reminderDraftFor` |
| `lookup` 실패·한도·기능 없음 | REQ-016 문장 + [전화로 알아보기] |

## 8. SRV-002로 넘기는 연결 지점

- 통화 중 문장: 지금 이 SPEC은 통화 중(승인 카드 자리)의 문장을 서버로 보내지 않는다. SRV-002가 같은 `/v1/intake` 맥락 필드를 써서 "지시·승인 답" 분류를 더한다(OD-1 (A)).
- 첨부: `history`에 첨부는 넣지 않는다. 첨부 읽기 결과가 생기면 SRV-002가 `history`의 한 줄 요약으로 더한다.
