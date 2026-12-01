# SPEC-SRV-001 설계

이 문서는 `spec.md` 요구사항의 모양을 정한다. 코드 근거의 줄 번호는 `research.md`에 있다. 아래 예시의 이름·번호는 지어낸 것이다.

## 1. 모델 계층

### 1.1 자리

새 폴더 `server/src/brain/models/`에 둔다. `providers/`·`places/`는 `brain/`을 가져오지 못하므로(구조 시험) 계층은 `brain/` 안에 있고, 장소 관련성은 HTTP 경로의 선택 의존으로 컨테이너가 연결한다(§5).

```
brain/
  types.ts            CallBrain (+ extractEntities?, judgePlace?)
  aiBrain.ts          ModelRouter 위의 CallBrain (새)
  openaiBrain.ts      AiBrain의 얇은 겉면: 모든 작업 openai 한 경로 (지금 생성자·옵션 그대로)
  heuristicBrain.ts   규칙 해석기 (마지막 대체 경로)
  prompts.ts          지시문·프롬프트 (+ Today, Conditions, 새 해석 키)
  models/
    types.ts          ModelTask, ProviderName, TextModel, Completion, FailureReason
    openaiText.ts     chat/completions, json_object
    anthropicText.ts  messages API
    geminiText.ts     generateContent, responseMimeType json
    router.ts         작업별 경로·시도 제한·전체 예산·대신 쓸 제공자·로그
    routes.ts         AI_ROUTE_* 해석, 키 없는 제공자 빼기
    eval.ts           평가 채점(오프라인·실제 공통)
```

### 1.2 인터페이스

```ts
// brain/models/types.ts
export type ModelTask = "intake" | "plan" | "summarize" | "entities" | "relevance"; // = log `op` = AI_ROUTE_<TASK> suffix
export type ProviderName = "openai" | "anthropic" | "gemini";
export type FailureReason = "timeout" | "http_status" | "invalid_json" | "schema_mismatch" | "empty_content" | "network";
export type Completion<T> = { ok: true; value: T } | { ok: false; reason: FailureReason; status?: number };

export interface TextModel {
  readonly provider: ProviderName;
  readonly model: string;
  /** One JSON object answer. Never throws; never puts request or response text in the result. */
  completeJson(req: { system: string; user: string; signal: AbortSignal; maxTokens?: number }): Promise<Completion<unknown>>;
}

export interface RouteStep { model: TextModel; attemptTimeoutMs: number }
export interface TaskRoute { task: ModelTask; steps: RouteStep[]; budgetMs: number }

// brain/models/router.ts
export class ModelRouter {
  constructor(routes: Record<ModelTask, TaskRoute>, log: Logger, clock?: () => number);
  /** Tries each step in order inside the task budget; schema-checks each answer. */
  run<T>(task: ModelTask, prompt: { system: string; user: string }, schema: z.ZodType<T>, ctx?: { taskId?: string }):
    Promise<{ ok: true; value: T; provider: ProviderName; model: string } | { ok: false; reason: FailureReason; status?: number }>;
  has(task: ModelTask): boolean; // any step configured
}
```

- 스키마 검사는 라우터가 한다: 한 제공자의 `schema_mismatch`도 다음 제공자로 넘기는 사유다.
- 작업 이름은 로그 `op`·설정 키 꼬리(`AI_ROUTE_SUMMARIZE` 등)·평가 `--task` 값과 같다. 지금 로그 `op` 값(`intake`·`plan`·`summarize`)을 그대로 이어 써 기존 시험(`openaiBrain.test.ts:106`·`:143`·`:174`·`:189`·`:247`·`:258`·`:344`·`:363`·`:497`)이 바뀌지 않는다.
- 로그: 중간 실패는 `warn({op, provider, model, reason[, status][, taskId]}, "Model call failed, trying next provider")`, 마지막 실패는 지금 문장과 모양(`{op, reason[, status][, taskId]}`, "LLM call failed, using heuristic fallback")을 그대로 쓴다. 성공 기록은 `info({op, provider, model, ms})` 하나(글 없음).
- `AbortSignal.any([AbortSignal.timeout(attempt), budgetSignal])`로 시도와 전체 예산을 함께 건다.

### 1.3 기본 제한 시간

| 작업 | 시도 하나 | 전체 예산 | 모두 실패하면 |
|---|---|---|---|
| intake | 첫 9초, 다음 5초 | 15초(지금 `INTAKE_LLM_TIMEOUT_MS`) | 규칙 해석기 |
| plan | 20초 | 30초 | 규칙 계획(시나리오 틀) |
| summarize | 25초 | 45초 | 규칙 요약(검증되지 않음) |
| entities | 10초 | 15초 | 구간 없음 |
| relevance | 2.5초 | 3초 | `unknown` |

제공자가 하나뿐이면 시도 제한 = 전체 예산(지금 동작: 해석 15초·계획/요약 30초). 설정 키 `AI_TIMEOUT_<TASK>_MS`로 전체 예산만 바꿀 수 있다. `OpenAiBrainOptions.intakeTimeoutMs`는 해석 전체 예산으로 그대로 받는다(기존 시험 `openaiBrain.test.ts:349`).

### 1.4 제공자 요청 꼴(모두 `fetch`)

| 제공자 | 끝점 | 인증 머리 | JSON 강제 |
|---|---|---|---|
| openai | `POST https://api.openai.com/v1/chat/completions` | `Authorization: Bearer` | `response_format: {type: "json_object"}` (지금 그대로) |
| anthropic | `POST https://api.anthropic.com/v1/messages`, `anthropic-version` 머리 | `x-api-key` | system에 "JSON 객체 하나만" + 응답 첫 `text` 블록을 JSON으로 읽음 |
| gemini | `POST https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent` | `x-goog-api-key` | `generationConfig.responseMimeType: "application/json"` |

끝점·머리·버전 문자열은 run M1 시작 때 각 공식 문서로 다시 확인해 상수로 고정한다(`research.md` R11). 키는 머리에만 있고 URL·로그에 들어가지 않는다.

### 1.5 설정 키(이름만)

| 키 | 뜻 | 기본 |
|---|---|---|
| `OPENAI_API_KEY` | 지금 그대로(실시간 통화 필수) | — |
| `ANTHROPIC_API_KEY` | 새, 선택 | — |
| `GEMINI_API_KEY` | 새, 선택 | — |
| `AI_ROUTE_INTAKE`·`_PLAN`·`_SUMMARIZE`·`_ENTITIES`·`_RELEVANCE` | `제공자:모델` 쉼표 목록, 앞이 먼저 | `openai:${OPENAI_MODEL}` |
| `AI_TIMEOUT_<TASK>_MS` | 작업 전체 예산 | §1.3 |
| `OPENAI_MODEL`·`OPENAI_REALTIME_MODEL`·`OPENAI_REALTIME_VOICE` | 지금 그대로 | `gpt-4.1-mini`·`gpt-realtime`·`marin` |

`AI_ROUTE_*` 값의 꼴이 틀리면 시작할 때 이름만 밝히고 멈춘다(값은 되풀이하지 않음, `config.ts:48-53`의 카카오 규칙과 같음). 키 없는 제공자의 단계는 빠지고 시작 로그에 작업별 `provider:model` 목록만 남긴다.

## 2. HTTP 계약 더하기

### 2.1 `GET /v1/config`

```json
{
  "provider": "simulated",
  "brain": "openai",
  "realCalls": false,
  "intakeRoute": ["openai:gpt-4.1-mini"],
  "mode": "practice",
  "features": ["idempotency", "task_conditions", "intake_target", "approval_details", "entities", "failure_code", "place_relevance"]
}
```

`entities`·`place_relevance`는 그 작업에 쓸 경로가 있을 때만 들어간다(키가 없으면 빠짐). 나머지는 늘 있다. `brain`은 뜻을 바꾸지 않는다: 해석 경로에 AI 제공자가 하나라도 있으면 어느 제공자든 `"openai"`(옛 앱이 "AI 계획"으로 읽는 값), 없으면 `"heuristic"`. 실제 제공자·모델은 `intakeRoute`(`"provider:model"` 목록, 차례 그대로, 없으면 `[]`)로만 알린다.

### 2.2 `POST /v1/tasks`

요청 머리 `Idempotency-Key: 3f1c…`(보이는 ASCII 1~128자). 본문 더하기:

```json
{ "targetName": "라 파스타", "phoneNumber": "+8221110000",
  "goal": "금요일 7시 2명 예약\n조건: 8시도 괜찮음 / 창가",
  "conditions": ["8시도 괜찮음", "창가"], "language": "ko", "requesterName": "김민수", "autoStart": true }
```

서버 처리 차례(REQ-004와 같음): (1) 종료 중 503 (2) 키 꼴 400 `invalid_idempotency_key` (3) 본문 검사 400 (4) 같은 키 기록이 24시간 안에 있으면: 지문 같음 → 200 + `Idempotent-Replayed: true` + 그 업무 스냅숏 / 다름 → 422 `idempotency_key_reused` (5) 지금의 번호 검사·만들기 → 201. 같은 키 판정이 번호 검사보다 앞이므로 같은 키에 번호만 다른 본문은 400이 아니라 422다. 업무에는 `idempotencyKey`·`requestFingerprint`·`createdAt`(기존)으로 남는다. 응답·스트림의 업무에서 이 두 필드는 빼고 보낸다(내부용).

지문: zod를 거친 본문(다듬기·기본값을 채운 뒤, 꼬리 떼기 전)을 키 순서 정렬 JSON으로 만든 SHA-256(`node:crypto.createHash`, 동기). 그래서 `language`를 뺀 본문과 `"ko"`를 넣은 본문은 지문이 같다. `conditions` 꼬리 떼기(`goal`이 정확히 `\n조건: ${conditions.join(" / ")}`로 끝날 때)는 지문 계산 뒤에 한다.

동시성과 재시작(M4): (4)의 키 찾기와 (5)의 `CallService.create`(지금도 동기, `callService.ts:240-264`)는 `await` 없이 이어 부른다. 그 사이에 `await`(예 `crypto.subtle.digest`)를 끼우면 같은 키로 동시에 온 두 요청이 업무 둘을 만든다. 저장은 300ms 모아 쓰기(`taskStore.ts:91`)라, 자동 시작 업무는 발신 전에 `await store.flush()`로 디스크에 쓴 뒤에만 `approvePlan`으로 간다(§7). 쓰기 전에 서버가 죽으면 업무·키가 함께 사라지지만 전화도 걸리지 않았으므로, 앱의 재전송은 새 업무로 한 번만 건다. 직접 확인 업무는 사용자가 다시 확인해야 걸리므로 모아 쓰기 창에 죽어도 전화가 두 번 걸리지 않는다. KAT 시작 요청의 `Idempotency-Key`는 지금처럼 `task.id`다(`katProvider.ts:136-139`).

### 2.3 `POST /v1/intake` 응답 더하기

```json
{
  "draft": { "targetName": "엄마", "phoneNumber": null, "goal": "모닝콜", "conditions": [], "context": null, "language": "ko" },
  "missing": ["phoneNumber"], "phoneSource": null, "numberIssue": null, "source": "llm",
  "placeQuery": null,
  "targetKind": "person", "placeQuerySource": null, "nearby": false,
  "callAt": "2026-12-02T10:00:00+09:00", "callAtRequested": true,
  "entities": [ { "kind": "time", "start": 0, "end": 9, "value": "2026-12-02T10:00:00+09:00" } ]
}
```

요청 글 "내일 오전 10시에 엄마한테 전화해 줘" 기준(위치는 UTF-16 단위). 모델 스키마에 더하는 키: `targetKind`(enum, 틀리면 `unknown`), `nearby`(불, 틀리면 false), `callAt`(문자열 또는 null), `mentions`(`[{kind:"time"|"amount", text, value}]` 최대 8, 틀리면 빈 목록). 모두 `.catch(undefined)`로 관대하게 받아 하나가 틀려도 해석 전체가 규칙으로 가지 않는다(지금 `placeQuery` 방식, `openaiBrain.ts:91-92`).

층 나누기(M1): 해석기(`AiBrain.draftIntake`)는 올바른 값을 받은 새 필드만 돌려주고 없거나 틀린 필드는 키째 뺀다. 그래서 새 키를 주지 않는 모델 응답의 결과는 지금과 같고 `openaiBrain.test.ts:311`·`:522`, `heuristicBrain.test.ts:120`(`HeuristicBrain`은 바꾸지 않음)이 그대로다. 기본값(`targetKind: "unknown"`, `nearby: false`, `callAt: null`, `callAtRequested: false`, `entities: []`)과 `callAt` 검사, `placeQuerySource`는 서비스(`CallService.draftIntake`)가 채운다. 응답에는 이 여섯 키가 늘 있다.

`callAtRequested`: 모델 응답의 `callAt`이 비지 않은 문자열이면 참이다(서버가 그 값을 읽지 못했거나 지난 시각·범위 밖이라 `callAt`을 null로 바꿨어도 참). 그래서 "오늘 오전 9시에 엄마한테 전화해 줘"를 오후 2시에 보내도 앱은 자동으로 걸지 않는다. 모델이 `callAt`을 아예 주지 않으면 거짓이다(평가 세트가 이 놓침을 잰다).

### 2.4 `POST /v1/places/search`

요청 `{ "query": "강남역 파스타집", "near": {…}?, "judgeFirst": true }` → 응답에 `"firstRelevance": "relevant" | "not_relevant" | "unknown"`을 더한다(`judgeFirst`가 없으면 필드 없음). 관련성 작업 입력은 `{query, usedNear: bool, first: {name, category, address}}`뿐, 출력 `{relevant: bool, located: bool}` → 둘 다 참이면 `relevant`.

### 2.5 업무 스냅숏 더하기

```json
{
  "conditions": ["8시도 괜찮음", "창가"],
  "failureCode": "busy",
  "approvals": [ { "id": "…", "question": "예약금 1만 원을 결제할까요?", "status": "pending",
                   "kind": "payment", "amountWon": 10000, "options": ["1만 원까지만", "카드로만"], "…": "…" } ],
  "outcome": { "result": "success", "summary": "금요일 7시 2명 예약을 확정했어요. 예약금 1만 원.",
               "entities": [ { "kind": "time", "start": 0, "end": 6, "value": "2026-12-04T19:00:00+09:00" },
                             { "kind": "amount", "start": 25, "end": 29, "value": "10000" } ], "…": "…" },
  "transcript": [ { "id": "…", "speaker": "callee", "text": "네, 02-111-0000으로 연락 주세요.", "at": "…",
                    "entities": [ { "kind": "phone", "start": 3, "end": 14, "value": "+8221110000" } ] } ]
}
```

모든 새 필드는 선택이며 앱은 모르는 값·빠진 값을 예전처럼 읽는다(에픽 D-1). `failureCode`는 `failed` 업무에만 있다(대화가 있어 `completed`로 끝나면 지움). `outcome.entities`는 구간이 있을 때만 있다.

### 2.6 앱의 해석 분기 차례(REQ-011·012, `intake_target`을 알리는 서버)

| 차례 | 조건 | 화면 |
|---|---|---|
| 1 | 막힌 번호 | 지금 그대로 |
| 2 | `callAt` 있음 또는 `callAtRequested` 참(이하 "걸 시각 신호") | 자동 시작 없음. 안내 줄 "정한 시각에 거는 전화는 아직 못 해요. 지금 걸려면 확인하고 시작해 주세요" 뒤에: 번호 있음 → 확인 카드 / 사람·번호 없음 → 번호 칸이 비고 포커스가 간 확인 카드와 번호 묻는 줄 / 그 밖·번호 없음 → 장소 찾기(`scheduled: true`, 자동 고르기 없음, 직접 고르면 확인 카드) |
| 3 | 사람·번호 없음 | 번호 묻는 줄 + 번호 칸이 빈 확인 카드(카운트다운 없음) |
| 4 | 그 밖 | 지금 그대로(자동이면 `autoDialReady` → 카운트다운, 번호 없으면 장소 찾기, 아니면 확인 카드) |

`PlaceSearchStart`는 `targetKind`와 `scheduled`(걸 시각 신호)를 싣는다. 장소 후보 카드는 `scheduled`면 `PlacesPrompt(autoPick: false)`로 열리고, `_choose`(`place_candidates_card.dart:128-149`)는 자동 진행 설정이어도 `CountdownPrompt` 대신 `ConfirmPrompt`를 연다. `placeSearchStartFor`는 응답에 `placeQuerySource` 키가 있으면(새 서버) 서버 검색어 → 이름까지만 쓰고 문장 규칙(`_keywordFromSentence`)을 건너뛴다. 둘 다 없으면 null이라 확인 카드가 열린다.

## 3. 기능 알림과 섞인 판(앱·서버)

| 앱 \ 서버 | 옛 서버(`features` 없음) | 새 서버 |
|---|---|---|
| 옛 앱 | 지금 그대로 | 키 없음 → 중복 방지 없음(지금과 같음). `goal` 속 조건 그대로 동작. 새 필드 무시. 말 승인 좁히기 없음(옛 규칙) |
| 새 앱 | 키를 보내지 않고 다시 보내지 않음, `conditions`는 서버가 버리고 `goal` 속 조건으로 동작, 사람·걸 시각 분기 없음, `judgeFirst` 안 보냄 → 자동 고르기 없음(목록), 금액 칩 없음, 칩 없음, 실패 이유 없음 | 모두 켜짐 |

앱 쪽 판단 함수(`kolbi_core`): `ServerInfo.has(String feature)`. 켜는 곳은 셋뿐: 다시 보내기(`idempotency`), 해석 분기(`intake_target`), 관련성 요청(`place_relevance`). 나머지 읽기(금액·조건 말·개체·실패 코드)는 필드가 있으면 쓰고 없으면 지금처럼 숨기므로 기능 알림 없이도 안전하다.

## 4. 승인 도구 인자

### 4.1 도구 정의(`realtimeBridge.ts` TOOLS)

```json
{ "name": "request_user_approval",
  "parameters": { "type": "object", "required": ["question", "kind"], "properties": {
    "question": { "type": "string", "description": "One short yes/no question for the requester. Write any amount in won as digits (30000원 or 30,000원) or as 3만 원." },
    "kind": { "type": "string", "enum": ["payment", "fee", "contract", "booking_confirm", "personal_info", "other"] },
    "amountWon": { "type": "integer", "description": "The one amount in won the question asks about; omit when none or more than one." },
    "options": { "type": "array", "maxItems": 3, "items": { "type": "string" }, "description": "Up to 3 short conditions the requester might add, in the call language." } } } }
```

`required`에 `kind`를 넣어도 서버 해석은 관대하다: `kind`가 없거나 여섯 값 밖이면 그 필드만 없다(`other`로 바꾸지 않음). 세부가 하나도 남지 않으면 지금과 같은 인자 하나 호출이다.

### 4.2 흐름

```
실시간 모델 ──function_call_arguments.done──▶ realtimeBridge.handleTool
   │  ApprovalToolArgs: 필드마다 따로 읽음(realtimeEvents.ts)
   │    question: z.string() 실패 → 기본 질문 "진행해도 될까요?"(지금 동작)
   │    kind: z.enum(6).catch(undefined) / amountWon: z.number().int().catch(undefined)
   │    options: z.array(z.string()).catch(undefined)
   │    → 한 필드가 틀려도 question과 다른 필드는 그대로(객체 전체 safeParse를 쓰지 않음)
   ▼
session.requestApproval(question)                 ← 세부가 하나도 없을 때(지금과 같은 호출)
session.requestApproval(question, {kind, amountWon, options}) ← 세부가 있을 때
   ▼
CallService.requestApproval ── domain/approvalDetails.ts.checkApprovalDetails(question, raw)
   │   kind: enum 아니면 버림
   │   amountWon: 정수, 1..99,999,999, amountAppearsIn(question, n) 아니면 버림(문자열 "10000"·10000.5·-1도 버림)
   │   options: 문자열 배열만, sanitizeApprovalComment → trim → 1..30자 → 최대 3
   ▼
ApprovalRequest{…, kind?, amountWon?, options?} 저장·발행 → 앱 스냅숏
   ▼
앱 ChatApprovalCard: amountWon → 금액 칩, options → 조건 칩, kind → 말 승인 관문
   ▼
사용자 결정 → 지금 경로 그대로(POST …/approvals/:id, 도구 응답, 지시)
```

### 4.3 금액이 질문에 있는지

`amountAppearsIn(question, n)`: 질문에서 공백을 뺀 글이 다음 가운데 하나를 품으면 참 — `String(n)`, 세 자리 쉼표 꼴, 만·천 꼴(`n % 10000 == 0` → `${n/10000}만`, `n % 1000 == 0 && n >= 10000` → `${만}만${천}천`, `n < 10000 && n % 1000 == 0` → `${n/1000}천`). 만들어 본 꼴을 찾는 것이며 질문을 해석하지 않는다(질문 해석은 모델의 일). 경계 규칙: 찾은 자리의 바로 앞 글자가 숫자·쉼표·`만`이거나 바로 뒤 글자가 숫자·쉼표이면 그 자리는 인정하지 않는다(공백을 뺀 글 기준). 그래서 `130000`은 `30000`을, `1만5천`은 `5000`(`5천` 앞이 `만`)을, `15,000`은 `5000`(`5,000` 앞이 `1`)을 품지 않는다.

### 4.4 말 승인 관문

```dart
enum SpokenApproveGate { allowed, tooMany, changed, tooSoon, busy, needsButton /* 새 */ }
SpokenApproveGate spokenApproveGate({required int queueLength, required bool settled,
    required bool sameAsSeen, required bool busy, ApprovalKind? kind /* 새, 기본 null */});
// ApprovalKind { payment, fee, contract, bookingConfirm, personalInfo, other, unrecognized }
// fromJson: 여섯 값 밖의 문자열 → unrecognized(뒤에 서버가 더한 종류), 키 없음·null → null
```

`needsButton`은 대기열 검사 다음, 나머지 앞에서 판단한다(돈 종류와 `unrecognized`는 언제나 버튼, 모르는 값은 돈 쪽으로 닫힘). `kind` 기본값이 null이라 기존 표 시험(`chat_approval_rules_test.dart:276-315`)은 그대로다. 돈 종류 목록은 상수 하나 `{payment, fee, contract}`다(OD-1 (B) 결정, 2026-12-01). 막을 때 비서 줄은 "돈이 걸린 승인은 [승인] 버튼으로 확정해 주세요"다.

## 5. 장소 관련성 연결

```
app.ts  /v1/places/search
   deps.places.search(body)                     (places/: 지금 그대로, 상태·저장 없음)
   if body.judgeFirst && deps.placeJudge:        (AppDeps 새 선택 필드)
       first = result.places.find(callable)
       firstRelevance = await deps.placeJudge(query, usedNear, first)   (brain/aiBrain.judgePlace)
```

`placeJudge`는 컨테이너가 `AiBrain`에서 묶어 넘긴다. 앱은 자동 진행의 첫 자동 검색이고 `server.realCalls == true && server.has('place_relevance')`일 때만 `judgeFirst: true`를 보낸다(연습 서버에서는 `autoPickFor`가 0번에서 null이므로 판단 비용을 쓰지 않음). `places/`는 바뀌지 않아 구조 시험(`architecture.test.ts:74-108`)이 그대로다. 앱 `autoPickFor`의 새 꼴:

```dart
Place? autoPickFor(PlaceSearchStart s, PlaceSearchResult r, ServerInfo? server, {required bool usedPosition}) {
  if (server?.realCalls != true) return null;                        // 0
  if (s.draft.source != IntakeSource.llm) return null;               // 1
  if (s.keywordFrom == PlaceKeywordFrom.sentence) return null;       // 2
  if (s.targetKind == TargetKind.person) return null;                // 사람 상대
  if (s.scheduled) return null;                                      // 걸 시각 신호(REQ-012)
  if (s.nearby && !usedPosition) return null;                        // 위치 없이 "근처"
  if (r.source != PlaceSearchSource.kakao) return null;              // 5
  final first = r.places.where((p) => p.callable).firstOrNull;       // 6
  if (first == null) return null;
  return r.firstRelevance == PlaceRelevance.relevant ? first : null; // 서버 AI
}
```

## 6. 개체 구간

### 6.1 서버가 위치를 정하는 법(`domain/entities.ts`)

```ts
export interface EntitySpan { kind: "phone" | "time" | "amount"; start: number; end: number; value: string }
export function phoneSpans(text: string): EntitySpan[];               // DOMESTIC 규칙의 위치, checkTargetNumber ok만, value=E.164
export function locateMentions(text: string, mentions: Mention[], taken: EntitySpan[]): EntitySpan[];
// mention.text를 text에서 indexOf로 차례로 찾음(겹치는 곳·이미 쓴 곳 건너뜀), 없으면 버림
```

값 정리: 시각은 오프셋 있는 ISO만, 금액은 정수 문자열(1..1억 미만)만, 아니면 그 구간을 버린다. 모델은 위치를 세지 않는다(세는 일을 틀리기 쉬움).

### 6.2 어디서 만드나

| 글 | 언제 | 추가 호출 | 실패하면 |
|---|---|---|---|
| 해석 원문 | 해석 호출 안(`mentions`) + 번호 규칙 | 없음 | 번호 구간만 |
| `outcome.summary` | 요약 호출 안(`summaryMentions`) | 없음 | 구간 없음(`entities` 키를 붙이지 않음) |
| 통화 글 줄 | 요약 뒤 `entities` 작업 한 번(OD-3 (B)) | 통화당 1 | 구간 없음 |

통화 글 개체 작업이 끝나면 저장 전에 `store.get(id)`로 업무가 아직 있는지 보고, 그사이 지워졌으면 버린다(되살리지 않음). 통화 글 개체 작업 입력: `{language, timezone, referenceTime, lines: [{i, text}]}`(시스템 줄 제외, 최대 80줄, 줄마다 300자까지), 출력 `{items: [{i, kind, text, value}]}`. 전화번호는 줄 글에서 규칙으로 찾는다(모델이 번호를 만들지 않음).

### 6.3 앱 원천

```dart
// app/lib/shell/chat_cards.dart
final chatEntitySourceProvider = Provider<List<ChatEntity> Function(String text)>((ref) {
  final tasks = ref.watch(chatTaskListProvider);
  final intake = ref.watch(chatIntakeEntitiesProvider); // 해석 원문 → 구간(메모리, 저장 안 함)
  return (text) => entitiesForText(text, tasks: tasks.values, intake: intake); // kolbi_core 순수 함수
});
```

`entitiesForText`는 글이 정확히 같은 원천의 구간만 돌려준다. 해석 구간 표는 화면 메모리에만 두고 대화 기록 저장소에 쓰지 않는다(SPEC-CHAT-005 REQ-020).

## 7. 빠른 계획(OD-4 (A))

```
create(autoStart)
  ├─ 저장(planning)
  ├─ plan = HeuristicBrain.createPlan(input)  (동기 수준, 수 ms)
  ├─ awaiting_approval, persist
  ├─ await store.flush()          (실패 → autoStartBlocked {code: "store_unavailable"}, 걸지 않음)
  ├─ autoStart() → approvePlan(같은 검사) → dialing
  └─ void refinePlan(id): AiBrain.createPlan(input)
        └─ store.get(id)이 있고, 아직 미디어 지시문을 만들지 않았고,
           상태가 dialing|ringing 이거나 (awaiting_approval && autoStartBlocked) 이면
             plan.steps/questionsToAsk/approvalPoints/fallback 교체, persist
```

막힌 자동 시작(`awaiting_approval` + `autoStartBlocked`)에도 교체를 허용해, 사용자가 나중에 직접 시작하면 지금처럼 AI 계획으로 건다. "울리는 동안 끝난 AI 계획이 통화에 쓰인다"는 KAT가 상대가 받을 때 미디어 소켓을 연다는 가정(`katProvider.ts:384-395`, 미디어 시작 = `markConnected`)에 기댄다. 울리기 전에 연다면 AI 계획은 거의 쓰이지 않고 규칙 계획으로 통화한다(안전하지만 품질이 낮음). 이 가정은 확인하지 못했다(`research.md` R11, `plan.md` R2의 병합 뒤 실제 통화 확인 항목). "아직 지시문을 만들지 않음"은 세션에 `instructionsBuiltAt`을 두어 판단한다(`agentInstructions()`가 처음 불릴 때 표시). 지시문을 만든 뒤 도착한 계획은 업무 기록에만 남기지 않고 버린다(통화와 기록이 어긋나지 않게). 시뮬레이터는 시작할 때 계획 질문을 읽으므로(`simulatedProvider.ts:55`, `:70`) 연습 서버에서는 대부분 규칙 계획으로 진행된다 — 이것은 의도된 차이이며 시험은 가짜 제공자로 한다.

## 8. 실패 코드

### 8.1 값

| 코드 | 어디서 | 앱 이유 줄 |
|---|---|---|
| `busy` | KAT `busy`, 시뮬레이터 연습 번호 | 상대가 통화 중이었어요 |
| `no_answer` | KAT `no-answer`, 시뮬레이터 | 상대가 전화를 받지 않았어요 |
| `rejected` | KAT `rejected`, 시뮬레이터 | 상대가 전화를 거절했어요 |
| `dial_failed` | KAT `failed`·`canceled`·알 수 없는 끝, `provider.start` 실패(`callService.ts:342-346`), KAT 응답 없음, 받지 않은 채 끝난 통화(`summarize`의 연결 안 됨 분기, `callService.ts:604-605`) | 전화를 걸지 못했어요 |
| `media_failed` | 받은 뒤 미디어 없음, 미디어 인증 실패 | 통화 음성이 연결되지 않았어요 |
| `ai_failed` | 실시간 AI 연결·과금 오류(`realtimeBridge.ts:105-111`) | 음성 AI 문제로 통화를 마쳤어요 |
| `no_conversation` | 받았지만 대화 없음(`callService.ts:602-606`) | 상대가 받았지만 대화가 이어지지 않았어요 |
| `interrupted` | 재시작·종료(`callService.ts:164-170`, `:221-227`) | 서버가 다시 시작되어 통화가 멈췄어요 |
| (모름) | — | 전화를 마치지 못했어요 |

`EndOptions`에 `failureCode?`를 더하고, 서비스가 업무에 쓴다. 먼저 정해진 코드가 있으면 뒤의 판단(`summarize`의 `no_conversation`·`dial_failed`)이 덮지 않는다. `summarize`가 업무를 `completed`로 끝내면(대화가 있었음, `callService.ts:616`) `failureCode`를 지운다: 이유 줄은 실패한 업무에만 보인다. 예: 대화 뒤 실시간 과금 오류는 `completed` + 코드 없음.

### 8.2 KAT 순서

```
completed|failed 알림:
  status ∈ {busy, no-answer, rejected}         → 해당 코드 + KAT 표 문장(katProvider.ts:70-76)
  session.task().connectedAt && !mediaBridged  → media_failed + 지금 미디어 문장(터널 점검 단서 보존)
  status ∈ {canceled, failed}                  → dial_failed + KAT 표 문장
  status == completed                          → 정상 끝(받지 않았으면 summarize가 dial_failed + "통화가 연결되지 않았습니다.")
  그 밖                                         → dial_failed + "전화가 비정상 종료되었습니다."
```

### 8.3 시뮬레이터 실패 번호(OD-7 (A))

연습 번호 끝 네 자리 `0486` → `busy`, `0487` → `no_answer`, `0488` → `rejected`(울림 뒤, 연결 없이 끝). 시뮬레이터 장소 번호의 끝 네 자리는 `1000 + hash % 9000`(1000~9999, `simulatedPlaceSearch.ts:24-25`)이라 겹치지 않고, 서버·앱 시험에도 이 끝자리 번호는 없다(감사 1회차 N3에서 확인).

시뮬레이터 승인 세부(S6): `ScenarioTemplate`에 `approvalKind`·`approvalAmountWon`을 더하고 `session.requestApproval(ask, {kind, amountWon})`로 부른다. 예약 "1인당 예약금 1만 원을 결제할까요?"(`payment`, 10000), 요금제 "월 5,500원 할인에 12개월 약정이 붙습니다. 진행할까요?"(`contract`, 5500), 취소 "취소 수수료 10%가 차감됩니다. 그래도 취소할까요?"(`fee`, 금액 없음), 영어 시나리오도 같은 종류. 세부는 서비스 검사(§4.2)를 똑같이 지나므로 연습 서버에서 금액 칩·말 승인 관문을 볼 수 있다.

## 9. 평가 세트

```
server/eval/
  fixtures/intake.jsonl       {id, input:{text, now}, expect:{targetKind, placeQuery|null, nearby, callAt|null, mentions:[…]}}
  fixtures/entities.jsonl     {id, input:{lines}, expect:{items}}
  fixtures/relevance.jsonl    {id, input:{query, usedNear, first}, expect:{relevant, located}}
  fixtures/approval.jsonl     {id, input:{question}, expect:{kind, amountWon|null}}   (실시간 모델 대신 글 모델로 분류 품질만 봄)
  fixtures/summarize.jsonl    {id, input:{goal, transcript}, expect:{result, mentions}}
  recorded/<provider>-<model>/<task>.jsonl   {id, raw}  (응답 원문, 개인 정보 없는 예시만)
server/src/brain/models/evalCli.ts   --offline | --live --task --route ; 결과는 표로 stdout, 파일은 recorded/만
                                    (src 안이라 npm run typecheck가 봄, package.json "eval": "tsx src/brain/models/evalCli.ts")
```

채점 규칙(`brain/models/eval.ts`, 순수): 열거·불은 같으면 맞음, `placeQuery`는 공백 정리 후 같음, 시각은 같은 순간, 금액은 같은 정수, `mentions`·`items`는 (kind, value) 집합의 정밀도·재현율. 예시 처음 묶음: 장소 검색어 표(`placeQuery.test.ts`), 승인 금액 26행 표(`chat_approval_rules_test.dart:317-370`, "the table has 26 rows" `:356`), 자동 고르기 표(`packages/kolbi_core/test/autopilot_test.dart:208-463`), 사람·걸 시각 예시 10행 이상(SCHED-001 문제 문장 포함).
