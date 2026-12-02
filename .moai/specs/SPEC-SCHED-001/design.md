# SPEC-SCHED-001 설계

권장값(OD-1 (A) 서버 실행, OD-2 (A) 10분, OD-3 (A), OD-4 (A), OD-5 (A), OD-6 (A), OD-7 (A), OD-8 (A), OD-9 (A), OD-10 (A))을 기준으로 적는다. 결정이 바뀌면 이 문서의 해당 절을 고친다. spec 0.1.1(plan-audit 1회차 반영)에 맞춘 판이다.

## 1. 상태 기계

```
                POST /v1/tasks {callAt}
                        │
                        ▼
                  ┌───────────┐  cancel            ┌──────────┐
                  │ scheduled │ ─────────────────▶ │ canceled │
                  └───────────┘                    └──────────┘
                    │   │  reschedule (자기 자신으로, callAt만 바뀜)
                    │   │
                    │   │ now - callAt > 10분 ─────────▶ failed (failureCode: missed)
                    │   │ 자리 없음(통화 중 + 발신 전 자동 시작) ─▶ 그대로 scheduled, 다음 확인
                    │
   callAt ≤ now ≤ callAt + 10분, 자리 있음 (한 동기 구간: 다시 읽기 → 확인 → 전이)
                    ▼
              ┌──────────┐ autoStart: true (빠른 계획, SRV-001 REQ-008)
              │ planning │
              └──────────┘
                    │  approvePlan 실패(429 경쟁·daily_limit·번호·저장·예외)
                    │  ───────────────▶ failed (failureCode: schedule_blocked, error: 이유 문장)  ← REQ-025
                    ▼
     awaiting_approval(잠깐) → dialing → ringing → in_progress → summarizing → completed
                    (지금 경로 그대로, 통화 실패면 failed + 지금 failureCode)
```

- `TRANSITIONS`에 `scheduled: ["planning", "canceled", "failed"]`를 더하고, `planning`·`awaiting_approval` 행에 `scheduled`(종료 중 503·재시작 때 발신 전 예약 업무를 되돌림)를 더한다. 이 두 되돌림과 `awaiting_approval → failed`는 예약 분기(`callAt` 있음)만 쓴다(AC-025 (f)). 다른 행은 그대로. `planning → failed`·`awaiting_approval → failed`가 필요한지는 지금 표를 따른다: `planning`에는 `failed`가 있고, `awaiting_approval`에는 없다(`stateMachine.ts:5`). 예약에서 온 업무가 `awaiting_approval`에서 시작 실패를 받으면 `failed`로 가야 하므로 `awaiting_approval` 행에 `failed`를 더한다(이 업무만 그 전이를 쓰는지는 서비스가 정함, 다른 업무는 지금처럼 `awaiting_approval`에 남음).
- `scheduled`는 `ACTIVE_CALL_STATUSES`·`TERMINAL_STATUSES`에 넣지 않는다. 그래서 `cancel`은 `finishWithoutCall(task, "canceled")` 분기로 가고(`callService.ts:421-435`), `delete`는 지금 규칙대로 409다(`callService.ts:453-461`).
- 재시작 복구 `recoverInterruptedTasks`(`callService.ts:132`)의 첫 줄 거름에 `task.status === "scheduled"`를 더해 건너뛴다. 예약에서 온 업무 중 `planning`·`awaiting_approval`이고 `startedAt`이 없는 것은 `interrupted` 대신 `scheduled`로 되돌리고 `autoStartBlocked`를 지운다(늦은 창이 다음 확인에서 정함).

## 2. 데이터

### 2.1 업무(`server/src/domain/types.ts` `CallTask`)

```ts
export type TaskStatus = /* 지금 값 */ | "scheduled";

export interface CallTaskInput {
  /* 지금 필드 */
  /** SPEC-SCHED-001 REQ-012/015: who the callee is; absent on tasks created before this SPEC. */
  targetKind?: TargetKind;
}

export interface CallTask extends CallTaskInput {
  /* 지금 필드 */
  /** SPEC-SCHED-001 REQ-001: when the user asked the call to be placed (ISO with offset, as sent). Kept after firing. */
  callAt?: string;
}

export type FailureCode = /* 지금 값 */ | "missed" | "schedule_blocked";
```

"예약에서 온 업무"는 `callAt`이 있는 업무다. 새 표시 필드는 두지 않는다. 저장 파일(`DATA_FILE`, 지금의 `tasks.json`)에 그대로 들어간다. 새 파일·새 저장소는 없다. 예시(저장 파일 안 한 업무):

```json
{
  "id": "6c1f…",
  "version": 0,
  "status": "scheduled",
  "targetName": "단무지",
  "targetKind": "person",
  "phoneNumber": "+821012345678",
  "goal": "모닝콜: 일어나라고 깨워 주기",
  "language": "ko",
  "requesterName": "제이슨",
  "callAt": "2026-12-03T10:00:00+09:00",
  "autoStart": true,
  "transcript": [],
  "approvals": [],
  "provider": "simulated",
  "createdAt": "2026-12-02T05:12:00.000Z",
  "updatedAt": "2026-12-02T05:12:00.000Z",
  "idempotencyKey": "…",
  "requestFingerprint": "…"
}
```

### 2.2 시각 규칙(`server/src/domain/schedule.ts`, 새 파일)

```ts
export const SCHEDULE_MIN_LEAD_MS = 60_000;            // 1분
export const SCHEDULE_HORIZON_MS = 30 * 24 * 3600_000; // 30일 (OD-4)
export const SCHEDULE_LATE_WINDOW_MS = 10 * 60_000;    // 10분 (OD-2)
export const MAX_PENDING_SCHEDULED = 20;               // (OD-4)
export const SCHEDULER_TICK_MS = 15_000;

/** REQ-002: 꼴(ZONED) → 달력 왕복 검사 → now+1분 ≤ t ≤ now+30일. 맞으면 원문 그대로, 아니면 null. */
export function validCallAt(raw: string, now: Date): string | null;

/** REQ-005·006: 확인 시점의 판단. */
export type DueDecision = "wait" | "fire" | "missed";
export function dueDecision(callAt: string, now: Date): DueDecision;
```

- `validCallAt`은 SRV-001의 꼴 정규식 `ZONED`(`seoulTime.ts:30`, 지금은 내보내지 않음)를 내보내 함께 쓴다(복사하지 않음).
- 달력 왕복 검사: `Date.parse`는 없는 날짜를 넘긴다(감사에서 `2026-02-30T10:00:00+09:00`가 3월 2일 값으로 읽힘을 확인). 그래서 원문의 오프셋으로 다시 만든 `YYYY-MM-DDTHH:mm`이 원문의 그 부분과 같을 때만 받는다. `T24:00`, `02-30`, `13`월은 거절이다.
- `dueDecision`: `t > now` → `wait`, `now - t ≤ 10분` → `fire`, 그 밖 → `missed`. 경계는 "같거나 작으면 fire".

## 3. HTTP 계약

### 3.1 `POST /v1/tasks` 더하기

`CreateTaskBody`(`server/src/http/schemas.ts:6-18`)에 선택 필드 둘:

```ts
callAt: z.string().trim().max(40).optional(),            // 검사는 서비스(REQ-002)
targetKind: z.enum(["business", "person", "unknown"]).optional(),
```

검사 차례는 지금 코드(`app.ts:220-241`, `callService.ts:262-296`)를 그대로 따른다.

```
503 종료 중 → 400 키 꼴 → 400 본문(zod)
  → [createOnce] 같은 키 찾기: 있으면 지문 같음 200 재생 / 다름 422          ← 시계와 무관
  → [create] 400 번호(invalid_phone·blocked_number)
           → 400 invalid_call_at (callAt이 있을 때, 주입 시계)
           → 429 too_many_scheduled (callAt이 있을 때)
           → 업무 만듦(scheduled) → 201
```

- 시각·한도 검사는 같은 키 찾기 **뒤**라 응답이 끊겨 다시 보낸 같은 요청은 그 사이 `callAt`이 1분 안으로 들어왔어도 200 재생이다(감사 M1).
- 찾기부터 만들기까지는 지금처럼 `await` 없는 한 동기 구간이다(`createOnce`의 `@MX:WARN`). 시각·한도 검사도 동기다.
- 예약 업무를 만든 뒤 경로는 `await store.flush()`를 하고 201을 보낸다(만들기 자체는 동기 구간 안, 기다림은 그 뒤). 쓰기 실패는 로그만 남기고 응답은 보낸다(저장소가 뒤에서 다시 씀).
- `callAt`이 있으면 `autoStart`는 무시하고 업무에 `autoStart: true`를 넣는다.

응답 201:

```json
{ "id": "…", "status": "scheduled", "callAt": "2026-12-03T10:00:00+09:00", "targetKind": "person", "...": "지금 필드" }
```

오류:

| 상태 | `error` | `message` |
|---|---|---|
| 400 | `invalid_call_at` | 예약 시각은 지금부터 30일 안에서 골라 주세요 |
| 429 | `too_many_scheduled` | 예약은 20개까지 할 수 있어요 |

### 3.2 `POST /v1/tasks/:id/reschedule` (새 경로)

요청 `{ "callAt": "2026-12-03T11:00:00+09:00" }`(`RescheduleBody`). 응답 200 업무 스냅숏(응답 전 `flush()`). 오류: 503 종료 중, 404 `not_found`, 409 `invalid_state`(`scheduled`가 아님, 실행기가 이미 건 경우 포함), 400 `invalid_call_at`. 기존 경로 꼴(`/v1/tasks/:id/cancel`, `/v1/routines/:id/pause`)을 따라 `POST`로 둔다. `PATCH`는 이 서버에 없는 꼴이라 쓰지 않는다. 같은 값으로 두 번 보내도 결과가 같으므로 `Idempotency-Key`는 받지 않는다. 읽기·검사·바꾸기는 한 동기 구간이다.

### 3.3 그대로 쓰는 경로

- `POST /v1/tasks/:id/cancel`: `scheduled`면 제공자 없이 `canceled`, 응답 전 `flush()`. 실행기가 먼저 걸었으면 지금 규칙(`planning`·`awaiting_approval`은 `canceled`, 통화 중이면 끊음).
- `GET /v1/tasks`, `GET /v1/tasks/:id`, `/v1/stream`: 그대로(`scheduled` 포함, OD-9 (A)).
- `GET /v1/config`: `SCHEDULER_ENABLED`가 참일 때만 `features`에 `"scheduled_calls"`를 더함(`server/src/http/app.ts:205-213`). 꺼져 있으면 알리지 않으므로 앱은 예약 모드를 열지 않고, 이미 있는 예약은 서버가 받고 취소·바꾸기도 되지만 실행되지 않는다. 앱은 그 예약 카드에 "이 서버는 지금 예약 전화를 걸지 않아요"를 보인다.

### 3.4 `POST /v1/intake` 더하기

응답에 `contactQueries: string[]`(0~4, 각 1~20자). 해석 프롬프트(`INTAKE_SYSTEM_PROMPT`, `server/src/brain/prompts.ts:68`)에 한 줄:

```
contactQueries (0-4 strings): only when targetKind is "person", names to search in the user's phone contacts for this person — the name as written first, then other names people commonly save for the same relation (e.g. "엄마" → "엄마", "어머니"); never phone numbers; [] otherwise.
```

값 규칙은 spec REQ-011 한 문장 그대로다(서비스 `draftIntake`가 정함):

```
kind = 최종 targetKind
if kind != "person": contactQueries = []
else:
  kept = 모델 값 중 (문자열, 1~20자, 숫자 3개 미만, "[전화번호]" 없음), 앞에서 4개
  contactQueries = kept if kept 비지 않음
                   else ([targetName] if targetName else [])
```

- `AiBrain`은 배열이 아니면 필드를 내지 않는다(그러면 "모델 값 없음"). 규칙 해석기 경로는 `targetKind: "unknown"`이므로 늘 `[]`다(SRV-001 REQ-009).
- 앱 쪽: 응답에 `contactQueries` 키가 없으면(옛 서버) `targetName`이 있을 때 `[targetName]`(spec REQ-020).
- 평가 세트 `server/eval/fixtures/intake.jsonl`에 사람 상대 행(호칭 둘, 이름 하나, 업체 하나)을 더하고 `eval.ts`는 `contactQueries` 첫 값이 원문 이름과 같은지만 채점한다(나머지는 참고).

## 4. 예약 실행기(`server/src/services/scheduler.ts`, 새 파일)

```ts
export interface SchedulerDeps {
  calls: CallService;          // scheduledIds(), fireScheduled(id), markMissed(id)
  clock: () => Date;
  logger: Logger;
  tickMs?: number;             // 기본 15_000
  setInterval?: typeof setInterval; // 시험에서 바꿔치기
}

export class ScheduleRunner {
  start(): void;   // 즉시 한 번 tick() 후 setInterval(...).unref()
  stop(): void;    // clearInterval; 종료 단계 0에서 부름
  async tick(): Promise<void>; // 한 번에 하나만(single-flight)
}
```

- 긴 `setTimeout` 하나로 다음 예약까지 기다리지 않는다. Node 타이머는 약 24.8일(2^31-1 ms)을 넘으면 바로 터지고, 30일 범위를 덮지 못한다. 15초 간격 확인은 정밀도 ±15초로 충분하다.
- **한 번에 하나만**: `tick()`은 `running` 표시를 보고, 이미 돌고 있으면 바로 돌아간다(건너뜀 로그 없음). 끝나면 `finally`에서 표시를 푼다.
- `tick()`은 `calls.scheduledIds()`(지금 `scheduled`인 id를 `callAt` 차례로)를 받아, 각 id마다 아래를 한다. 업무별 처리는 **동기**이고, 한 업무 처리 안에 `await`이 없다.
  - `CallService.fireScheduled(id, now)` — 한 동기 구간:
    1. `this.store.get(id)`로 다시 읽음. 없거나 `status !== "scheduled"`면 아무것도 안 함(그 사이 취소·바꾸기·다른 확인이 처리함).
    2. `dueDecision(callAt, now)`: `wait`면 끝, `missed`면 3번 대신 `markMissedSync`.
    3. 자리 확인: 통화 중 업무 수(`dialing`·`ringing`·`in_progress`) + `starting` 집합 크기 ≥ `maxConcurrentCalls`이면 끝(업무는 `scheduled`, 로그 `deferred_concurrency`). `starting`은 `CallService`의 메모리 `Set<string>`이다. 실행기가 `planning`으로 바꿀 때 넣고, 업무가 `dialing`에 이르거나(`approvePlan`의 전이 직후), 끝나거나, `schedule_blocked`·`scheduled` 되돌림이 될 때 뺀다. 저장 파일에 남지 않으므로 재시작 전 업무, 오래 남은 `awaiting_approval`·`autoStartBlocked` 업무(`callService.ts:509-517`·`:546-563`, 재시작 복구 `:135`가 남기는 것)는 자리로 세지 않는다.
    4. 하루 한도 확인을 주입 시계로 함: 지난 24시간(`this.clock()` 기준) `startedAt` 수 ≥ `maxCallsPerDay`이면 `failed`·`schedule_blocked`·하루 한도 문장으로 끝(REQ-025).
    5. `planning`·`autoStart: true`로 전이·저장(`persist`), 그 뒤 `void this.plan(id, input)`(→ `planForAutoStart` → `autoStart` → `approvePlan`).
  - `markMissedSync(id)`: 다시 읽어 `scheduled`일 때만 `failed`·`missed`·`error`·`endedAt`.
- 종료 중: `approvePlan`이 503 `shutting_down`을 내면 예약 업무는 `scheduled`로 되돌리고(`starting`에서 뺌) 저장한다. 다음 프로세스의 확인이 늦은 창 안이면 건다.
- 자리 확인을 지난 뒤의 실패(REQ-025): `autoStart`의 `catch`(`callService.ts:546-563`)에서 업무에 `callAt`이 있으면 `autoStartBlocked` 대신 `failed`·`schedule_blocked`로 끝낸다. 이유 문장은 `ServiceError.code`로 고른다: `too_many_active_calls` → "다른 통화가 이어지고 있어 정한 시각에 걸지 못했어요", `daily_limit` → "오늘 걸 수 있는 통화 수를 넘어 걸지 못했어요", `invalid_phone`·`blocked_number` → "걸 수 없는 번호라 걸지 못했어요", 그 밖·`store_unavailable` → "정한 시각에 걸지 못했어요". `planForAutoStart`의 저장 실패 분기(`callService.ts:508-515`)도 같은 처리다.
- `assertWithinLimits`(`callService.ts:589-599`)의 하루 한도는 지금 `Date.now()`(`:594`)를 쓴다. 이를 `this.clock()`으로 바꾼다. 실제 운영에서 두 값은 같으므로 동작은 바뀌지 않고, 시험의 가짜 시계와 맞는다.
- `tick()` 안의 예외는 업무마다 잡아 `{taskId, event: "tick_failed"}`로 남기고 나머지 업무와 다음 확인을 막지 않는다.
- 로그: `{taskId, event: "fire" | "missed" | "deferred_concurrency" | "blocked", lateMs, code?}`. 이름·목적·번호 없음.
- 연결: `index.ts`에서 `recoverInterruptedTasks()` 다음, `listen()` 다음에 `config.SCHEDULER_ENABLED`이면 `runner.start()`. 시작 로그(`"CallMate server ready"`의 필드)에 `scheduler: "on" | "off"`, `scheduledTasks: <수>`. `shutdown.ts`의 단계 0(`beginShutdown`)에서 `runner.stop()`. 시험은 `ScheduleRunner`를 가짜 시계와 직접 `tick()`으로 부른다.
- 설정 키: `SCHEDULER_ENABLED`(`z.enum(["true","false"])` 꼴로 받아 불로, 기본 `true`). 값이 틀리면 시작을 멈추고 오류 글에 키 이름만 쓴다(SRV-001 설정 관례).
- 프로세스 하나 전제: 저장소는 파일 잠금이 없다. 같은 `DATA_FILE`을 연 두 서버는 같은 예약을 둘 다 건다. 막는 장치는 두지 않고(spec §4) 확인용 서버마다 자기 `DATA_FILE`을 쓴다.

## 5. 사람 상대 통화 지시문

`buildAgentInstructions`에서 `task.targetKind === "person"`이면 `# Plan` 앞에 칸 하나를 넣는다(OD-8 (A)):

```
# Who this is
You are calling a person the requester knows (family, a friend or a colleague), not a business.
Deliver the requester's message in Goal warmly and briefly. If Goal is a wake-up or reminder call,
greet them, say why you are calling, and make sure they heard the message.
Do not book, buy, pay, sign up or collect any information beyond what Goal asks. End the call politely
once the message is delivered or they ask you to stop.
```

`openingLine`은 `targetKind`를 받아 사람이면 "안녕하세요, {요청자}님 부탁으로 전화드린 AI 비서예요."(영어 "Hi, this is an AI assistant calling for {requester}.")를 쓴다. 계획 프롬프트(`PLAN_SYSTEM_PROMPT`)의 입력에 `targetKind`를 실어 단계가 예약·문의 꼴이 되지 않게 한다. 규칙 계획(`HeuristicBrain.createPlan`)은 사람이면 단계 셋("인사하고 AI 비서임을 밝힘", "전할 말을 전함", "들었는지 확인하고 끝냄")을 쓴다. Hard rules 1~7은 그대로다. 앱은 지금 바로 거는 요청에도 `targetKind`를 싣는다(spec REQ-015 (1)).

## 6. 앱 흐름

### 6.1 해석 분기 차례(`assistant_screen.dart` `_targetBranch`)

```
막힌 번호 → 지금 흐름
걸 시각 신호(callAt 또는 callAtRequested)?
  ├─ 서버 scheduled_calls 없음 → SRV-001 REQ-012 그대로
  └─ 있음 → (번호 정하기) → 예약 모드 확인 카드
사람 상대 · 번호 없음 · intake_target?
  ├─ iOS/Android → 연락처 찾기(6.3) → 번호 정해짐 → (걸 시각이면 예약 모드) 확인 카드
  └─ 웹 / 거부 / 없음 → SRV-001 번호 묻기
그 밖 → 지금 흐름(자동 진행·장소 찾기)
```

"번호 정하기"는 번호가 있으면 건너뛰고, 사람이면 6.3, 그 밖이면 장소 찾기(자동 고르기 없음, `PlaceSearchStart.scheduled`)다. 장소를 고르면 `_choose`가 지금처럼 확인 카드를 여는데, `scheduled`면 그 카드가 예약 모드다.

### 6.2 예약 모드 확인 카드(`confirm_card.dart`)

```
┌──────────────────────────────────────────┐
│ 단무지                                    │
│ 010-••••-5678                             │
│ 모닝콜: 일어나라고 깨워 주기              │
│ ─────────────────────────────────────── │
│ 걸 시각   내일(12월 3일 목) 오전 10:00  ✎ │  key plan-call-at (긴 표시)
│ ⓘ 이른 시각이에요. 상대가 불편할 수 있어요 │  key chat-quiet-hours (22~07시만)
│ ⓘ 30일 안의 시각을 골라 주세요            │  key chat-call-at-range (범위 밖만)
│                                          │
│ [ 예약하기 ]   [ 지금 걸기 ]   [취소]     │  chat-confirm-schedule / chat-confirm-start
└──────────────────────────────────────────┘
비서: 내일 오전 10:00에 걸게요. 확인하고 예약해 주세요   (짧은 표시)
```

- `ConfirmPrompt`에 `callAt`(`DateTime?`)과 `scheduleMode`(bool)를 더한다. 대기 카드는 저장 대상이 아니므로 대화 기록 꼴(CHAT-004)은 바뀌지 않는다.
- [예약하기] 켜짐 조건: 시각이 있고, 지금(앱 시계)+1분 ≤ 시각 ≤ 지금+30일. 1분 안이면 안내 줄 "1분 뒤부터 예약할 수 있어요", 30일 밖이면 "30일 안의 시각을 골라 주세요"(같은 키 `chat-call-at-range`). 시각이 없으면("언제 걸지 골라 주세요") 줄 없이 꺼짐.
- 요청: [예약하기]는 `callAt`·`targetKind`를 싣고 `autoStart`를 싣지 않는다. [지금 걸기]·[이대로 시작]·카운트다운은 `callAt` 없이 지금처럼 `autoStart: true`이고 `targetKind`를 싣는다. `callAt`은 서버 정보가 `scheduled_calls`를 알릴 때만 실린다(이 카드는 그때만 예약 모드이므로 같은 조건).
- 예약 응답의 `status`가 `scheduled`가 아니면(옛 서버가 `callAt`을 버림) 앱은 그 업무에 취소를 한 번 보내고 "이 서버가 예약을 받지 못해 취소했어요"를 말한다. `autoStart`가 없으므로 그 업무는 계획 대기에서 멈춰 있고 걸리지 않는다.
- 시각 고르기는 6.4의 시트를 같이 쓴다.

### 6.3 연락처 찾기

```
사람·번호 없음
  └─ 포트 ContactsPort(app/lib/features/assistant/contacts/)
       permission() → granted / denied / permanentlyDenied / notAsked / unsupported
       ├─ unsupported(웹·플러그인 없음) → 번호 묻기
       ├─ notAsked → 허락 시트 → [허락하기] → request()
       │                       └ [번호 직접 입력] → 번호 묻기(이번 실행 동안 시트 다시 안 띄움)
       ├─ denied → 번호 묻기
       ├─ permanentlyDenied → 번호 묻기 + [설정 열기]
       └─ granted → search() → List<DeviceContact>(메모리만)
                     queries = contactQueries ?? (targetName ? [targetName] : [])   // 키가 없을 때만 앱 기본값
                     matchContacts(queries, contacts) → 0 / 1 / n
```

- `ContactsPort`(인터페이스)와 `PlatformContacts`(어댑터, `flutter_contacts`를 가져오는 유일한 파일, 권한 상태·설정 열기는 `permission_handler`). 시험은 `FakeContacts`.
- `DeviceContact { displayName, phones: List<String> }`. 번호가 여럿이면 휴대 번호(010)를 먼저, 그다음 저장 차례. 고르기 카드에는 연락처마다 첫 번호 하나만 가운데 가림으로 보인다("010-••••-5678").
- 고르기 카드(`ContactPickPrompt`, 대기 카드라 저장하지 않음):

```
비서: 연락처에서 엄마로 찾은 분이 여럿이에요. 누구에게 걸까요?
┌──────────────────────────────┐
│ ○ 엄마          010-••••-1234 │
│ ○ 어머니(시댁)   010-••••-9876 │
│ [번호 직접 입력]              │
└──────────────────────────────┘
```

- 고르면 그 번호를 채운 확인 카드(걸 시각이면 예약 모드)를 연다. 확인 카드의 이름 칸은 해석의 `targetName`을 그대로 둔다(연락처 이름을 업무에 싣지 않음).
- iOS 권한: `permission_handler`가 iOS에서 권한마다 빌드 설정(전처리 정의)을 요구하는지, 이 프로젝트(`app/ios`에 `Podfile`이 없음)에서 어떻게 켜는지는 확인하지 않았다. plan §A.3의 M5 첫 확인이다.

### 6.4 대화 업무 카드의 예약 상태(`task_status_card.dart`)

```
┌──────────────────────────────────────────┐
│ ◷ 예약됨 · 단무지                         │
│ 내일 오전 10:00에 걸 예정                 │  짧은 표시
│ 앱을 닫아도 정한 시각에 걸려요            │
│ ⓘ 이른 시각이에요 …(22~07시만)           │
│ [시간 바꾸기]  [취소]                     │
└──────────────────────────────────────────┘
```

시간 바꾸기 시트:

```
┌ 언제 걸까요? ────────────────────────────┐
│ (+10분) (+1시간) (내일 같은 시각)          │  칩: 범위 밖이면 꺼짐
│ 날짜  12월 3일(목) ▾   시각  오전 10:00 ▾ │  showDatePicker / showTimePicker
│ 내일(12월 3일 목) 오전 10:00              │  긴 표시
│ ⓘ 이른 시각이에요 … (해당할 때)            │
│ ⓘ 30일 안의 시각을 골라 주세요(범위 밖)    │
│                         [바꾸기]          │
└──────────────────────────────────────────┘
```

- 날짜·시각 고르기는 서울 시각으로 보이고 서울 시각으로 만든다(기기 시간대가 달라도 같은 값). 칩의 기준은 지금 예약 시각이다.
- 실패 문구: 취소·바꾸기가 409 `invalid_state`면 "이미 전화를 걸기 시작했어요" + 업무 다시 읽기, 네트워크 오류면 "연결이 안 돼 바꾸지 못했어요. 다시 해 주세요"(취소는 "연결이 안 돼 취소하지 못했어요. 다시 해 주세요"), 카드 그대로.
- 결과: `scheduled` → `planning` 이후는 지금 카드 생애. `failed`+`missed`는 결과 표지 아래 이유 줄 "정한 시각에 걸지 못했어요", `failed`+`schedule_blocked`는 업무의 `error` 문장(SRV-001 `failureReasonText`에 두 값 더함).

### 6.5 업무 탭과 새 상태가 닿는 다른 화면

- `TaskGroups`(`packages/kolbi_core/lib/src/tasks/task_groups.dart:8`)에 `scheduled` 목록(`callAt` 차례)을 더하고, `ongoing`·`completedToday`에서 `scheduled`를 뺀다. `TaskStatus.isOngoing`(`call_models.dart:54`)은 `this != scheduled`를 더해 "걸기 시작한 뒤"로 뜻을 좁힌다. 화면 차례: 승인 요청 → **예정** → 진행 중 → 반복. 행: "단무지 · 내일 오전 10:00", 누르면 비서 대화의 그 업무 카드로 가고 없으면 업무 상세로 간다.
- 업무 상세(`app/lib/features/calls/presentation/call_detail_screen.dart`): `:193`·`:281`의 상태 `switch`에 `scheduled`를 더해 "예약됨 · {짧은 표시}에 걸 예정"과 [예약 취소]를 보인다. `:154`의 지우기 조건(`isTerminal || awaitingApproval`)은 그대로라 예약은 지우기 없이 취소만 있다.
- 상태 칩(`packages/kolbi_ui/lib/src/widgets/status_chip.dart:32-40`): `scheduled` → `StatusCategory.waiting`(무채색, 에픽 D-13 "대기"), 글 "예약됨".
- 대화 업무 단계(`packages/kolbi_core/lib/src/chat/chat_layout.dart:213` `_phaseOf`): 새 단계 `ChatTaskPhase.scheduled`를 더하고 업무 카드가 6.4를 그린다.
- 업무 단계 표(`packages/kolbi_core/lib/src/tasks/task_steps.dart:68`): `scheduled` → 모든 단계 기다림(`[w, w, w, w, w, w]`).
- 기록 칩(`app/lib/features/history/history_screen.dart:14` `historyChipOf`): `switch`를 빠짐없이 하려고 `scheduled` → (`waiting`, "예약됨")을 더한다. 기록 목록은 끝난 업무만이라 화면에 나오지는 않는다.
- 대화 승인 목록(`packages/kolbi_core/lib/src/chat/chat_approval.dart:40`): `!isTerminal`로 거르지만 예약 업무는 승인이 없으므로 바뀌는 동작 없음. 시험 한 행으로 확인만 한다.
- 홈(`app/lib/features/calls/presentation/home_screen.dart`): 감사가 짚은 `:112`는 실시간 연결 상태(`LiveStatus`)의 `switch`라 업무 상태와 무관하다(이 계획에서 읽어 확인). 파일 안에 `TaskStatus`를 쓰는 곳이 없다(grep). run M6에서 컴파일로 다시 확인만 한다.

## 7. 기기 알림(REQ-019)

- kolbi_core `alarm_plan.dart`:
  - `AlarmRequest`(`:69-97`)의 `routineId`를 `String?`로 바꾸고 `taskId`(`String?`)를 더한다. 둘 중 정확히 하나가 있다(생성자 단언). `==`·`hashCode`·`toString`에 `taskId`를 넣는다. 기존 반복 알림 시험은 `routineId`가 있는 그대로 통과해야 한다.
  - `alarmPlanFor`(`:156`)의 상한을 56개로 줄이고(`maxAlarmRequests`), 새 함수 `callNoticePlanFor(Iterable<ScheduledCallNotice>, {now})`(`taskId`, `targetName`, `callAt`)가 예약 알림을 만든다. 각 예약은 한 번 울리는 항목(`AlarmRepeatKind.once`), id 10000부터, 글 "콜비가 {이름}에게 전화를 걸 시각이에요", payload `{"taskId": …}`, 가장 이른 8개.
- 따로 맞추는 길: 예약 알림은 반복 알림 목록 읽기와 상관없이 맞춘다. `NotificationScheduler`에 `replaceCallNotices(List<AlarmRequest>)`를 더하고, 반복 알림의 `replaceAll`과 id 범위를 나눈다: 반복 알림 1~9999(상한 56개로 줄임, 지금 64), 예약 알림 10000 이상(가장 이른 8개). 두 메서드는 각자 자기 범위의 대기 알림만 지우고 다시 건다. 그래서 반복 알림 목록 읽기가 실패해도 예약 알림은 맞춰지고, 예약 맞추기가 반복 알림을 지우지 않는다. 플랫폼 어댑터(`platform_notification_scheduler.dart`)는 대기 알림 목록에서 id 범위로 골라 지운다.
- 맞추기 계기: 지금 `replaceAll`은 반복 알림 맞추기(`app/lib/features/routines/routines_controller.dart:174-181` `_applyPlan`)에서만 불린다. 셸에 공급자 `scheduledCallNoticesProvider`(`app/lib/shell/task_feed.dart` 옆, 업무 목록 `callsControllerProvider`에서 `scheduled` 업무를 `ScheduledCallNotice`로)와 이를 `ref.listen`해 값(id·`callAt`·이름 목록)이 바뀔 때 `replaceCallNotices`를 부르는 작은 맞춤기(셸, `scheduled_call_alarms.dart`)를 둔다. routines 기능의 `_applyPlan`은 바꾸지 않고 상한만 줄어든다. 업무 목록은 목록 읽기·스트림·앱 시작·앞으로 돌아옴 때 바뀌므로 그 모두가 계기가 된다. 기능이 셸을 가져오는 것은 이미 있다(`app/lib/features/calls/presentation/approval_listener.dart:7-8`).
- 권한: 알림 권한이 `enabled`일 때만 예약 알림을 넣는다. 이 기능 때문에 권한 시트를 띄우지 않는다.
- 누름: `app/lib/shell/routine_feed.dart:64` `_routineIdOf`는 그대로 두고, 옆에 `_taskIdOf`를 더해 payload에 `taskId`가 있으면 비서 대화로 간다. `routineId`·`taskId`가 모두 없으면 지금처럼 아무것도 안 한다.

## 8. 서울 시각 표시(kolbi_core `format/seoul_time.dart`, 새 파일)

이미 있는 것을 다시 쓴다: `seoulOffset`(`packages/kolbi_core/lib/src/follow_up.dart:8`, `Duration(hours: 9)`), 시각 꼴 `clockLabel(hour, minute)`(`routines/reminder_text.dart:76`, "오전 9:00"), `chatClockLabel`(`chat/chat_layout.dart:58`). 새 파일은 날짜 부분만 더한다.

```dart
/// 짧은 표시: "오늘 오후 3:30" / "내일 오전 10:00" / "12월 5일(토) 오후 3:30". 서울 날짜 기준.
String scheduledLabel(DateTime callAt, {required DateTime now});
/// 긴 표시: "오늘(12월 2일 수) 오후 11:45" / "내일(12월 3일 목) 오전 10:00" / 그 밖은 짧은 표시와 같음.
String scheduledLongLabel(DateTime callAt, {required DateTime now});
/// 서울 22:00 ≤ t 또는 t < 07:00. 늦은(22~24시)·이른(0~7시)을 가름.
QuietHour? quietHourOf(DateTime callAt);
DateTime seoulToUtc(int y, int m, int d, int hh, int mm);
```

"오늘/내일"은 서울 날짜 기준이다. 시험은 입력을 UTC `DateTime`과 지역 `DateTime`(같은 순간) 둘로 넣어 같은 글이 나오는지 본다. 요일 이름은 `reminder_text.dart`의 `_weekdayNames`를 공유하도록 내보내거나 같은 파일로 옮긴다(복사하지 않음).

## 9. 연락처 맞추기(kolbi_core `contacts/contact_match.dart`, 새 파일)

```dart
class DeviceContact { final String displayName; final List<String> phones; }
class ContactCandidate { final String displayName; final String phone; }
/// REQ-024: 공백 제거·소문자 뒤 같음(먼저) 또는 포함, 중복 번호 하나, 최대 5개.
List<ContactCandidate> matchContacts(List<String> queries, List<DeviceContact> contacts);
```

- 한 글자 찾을 이름은 포함 비교를 하지 않고 같음만 본다("엄" 같은 한 글자가 모든 "엄…"에 걸리지 않게).
- 낱말표·편집 거리·초성 비교는 두지 않는다(12 §1.2).

## 10. 기능 알림과 섞인 판

| 서버 | 앱 | 동작 |
|---|---|---|
| 새(`scheduled_calls`) | 새 | 이 SPEC |
| 옛(SRV-001) | 새 | 걸 시각이면 SRV-001 문장과 지금 걸기 카드(`callAt`을 싣지 않음). 연락처 찾기는 `intake_target`만 있으면 됨(`contactQueries` 키가 없으면 `[targetName]`). `targetKind`는 옛 서버가 버림(지시문 그대로) |
| 새 | 옛 | 옛 앱은 `callAt`을 보내지 않으므로 예약이 생기지 않음. 다른 클라이언트가 만든 예약은 "실패"로 보임(OD-9) |
| 앱이 기억한 기능과 실제 서버가 다름 | 새 | `callAt`을 실은 요청에는 `autoStart`가 없어 그 자리에서 걸리지 않음. 응답이 `scheduled`가 아니면 앱이 취소(6.2) |
