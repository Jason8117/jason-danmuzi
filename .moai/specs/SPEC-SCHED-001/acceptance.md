# SPEC-SCHED-001 인수 기준

모든 기준은 가짜 시계·가짜 저장소·시뮬레이터·가짜 연락처로 확인한다(에픽 D-6). "서버 계약 시험"은 `app.inject`·`CallService`·`ScheduleRunner` 단위 시험(vitest), "위젯 시험"은 Flutter `testWidgets`, "core 시험"은 `packages/kolbi_core`의 `dart test`이다. AC 번호는 REQ 번호와 같다(AC-001~AC-025). 연습 서버에서 처음부터 끝까지 보는 확인은 plan §D의 "완료 확인"이다. 시각 예시는 모두 가짜 시계 기준 "지금" = `2026-12-02T23:30:00+09:00`(= `2026-12-02T14:30:00Z`, 수요일)이다. 서버의 시각 검사·하루 한도는 모두 주입 시계(`clock`)로 센다.

## 서버 — 예약 업무

**AC-001** (REQ-001) — 서버 계약 시험
- Given 전이 표,
- When `scheduled`에서 각 상태로 `canTransition`을 부르면,
- Then `planning`·`canceled`·`failed`만 참이고 나머지(`dialing`·`completed` 등)는 거짓이다. `awaiting_approval → failed`가 참이다(예약에서 온 업무의 시작 실패용, design §1). `isActiveCall("scheduled")`·`isTerminal("scheduled")`는 거짓이다. 그 밖의 행은 바뀌지 않는다(기존 전이 시험 그대로 통과).

**AC-002** (REQ-002) — 서버 계약 시험(서울 시각 계산 포함)
- Given 시뮬레이터 서버와 위 "지금",
- When `POST /v1/tasks`에 `callAt`을 넣어 보내면,
- Then 아래 표대로이다. 201인 경우 업무는 `status: "scheduled"`, `plan` 없음, 시뮬레이터 `start` 호출 0번, 응답 전에 저장소 `flush()`가 한 번 불렸고(가짜 저장소의 호출 기록), 저장 파일에 `callAt`이 원문 그대로 있다.

| `callAt` | 결과 | 이유 |
|---|---|---|
| `2026-12-03T10:00:00+09:00` | 201 | 내일 오전 10시(서울), 자정 넘김 |
| `2026-12-03T01:00:00Z` | 201 | 같은 순간(UTC 표기) |
| `2026-12-02T23:31:00+09:00` | 201 | 정확히 1분 뒤(경계 포함) |
| `2026-12-02T23:30:59+09:00` | 400 `invalid_call_at` | 1분 안 |
| `2026-12-02T23:00:00+09:00` | 400 | 지난 시각 |
| `2027-01-01T23:30:00+09:00` | 201 | 정확히 30일 뒤(경계 포함) |
| `2027-01-01T23:30:01+09:00` | 400 | 30일 밖 |
| `2026-12-03T10:00:00` | 400 | 오프셋 없음 |
| `2026-12-30T24:00:00+09:00` | 400 | 없는 시각(달력 왕복 검사) |
| `2026-12-32T10:00:00+09:00` | 400 | 없는 날짜(꼴은 맞음, 달력 왕복 검사) |
| `2026-12-31T10:00:00+09:00` | 201 | 같은 달 마지막 날 |
| `내일 10시` | 400 | 꼴 틀림 |

번호가 막힌 번호(`112`)이면 `callAt`과 상관없이 400 `blocked_number`이고 업무가 없다(번호 검사가 시각 검사보다 먼저). `autoStart: false`를 함께 보내도 업무의 `autoStart`는 참이다.

**AC-003** (REQ-003) — 서버 계약 시험
- Given `scheduled` 업무 20개(취소·실패 업무 5개는 세지 않음),
- When 21번째 예약을 보내면,
- Then 429 `too_many_scheduled`이고 업무 수는 그대로다. 하나를 취소한 뒤에는 201이다. `callAt` 없는 지금 바로 거는 요청은 이 한도와 상관없다.

**AC-004** (REQ-004) — 서버 계약 시험
- Given `Idempotency-Key: k-s1`,
- When 아래 차례로 보내면,
- Then 표대로이고, 어느 경우에도 같은 키로 만든 예약은 하나다.

| 차례 | 요청 | 결과 |
|---|---|---|
| 1 | 같은 예약 본문 두 번 | 201, 200 + `Idempotent-Replayed: true` + 같은 `id` |
| 2 | 같은 키, `callAt`만 다름 | 422 `idempotency_key_reused` |
| 3 | 같은 키 두 요청 `Promise.all` | 업무 하나, 201 하나·200 하나 |
| 4 | 지금+1분 5초로 예약(201) → 가짜 시계를 10초 앞으로 → 같은 키·같은 본문 다시 보냄 | 200 재생(같은 `id`, 상태 `scheduled`). 400 `invalid_call_at`이 아님 |
| 5 | 예약 20개를 채운 뒤 20번째의 키로 같은 본문 다시 보냄 | 200 재생. 429가 아님 |

## 서버 — 예약 실행

**AC-005** (REQ-005) — 서버 계약 시험(`ScheduleRunner`, 가짜 시계)
- Given `callAt = 2026-12-03T10:00:00+09:00`인 예약, `MAX_CONCURRENT_CALLS = 2`,
- When 아래 경우마다 `tick()`을 부르면,
- Then 표대로이고, 로그 전체에 `goal`·`targetName`·번호 글이 없다.

| 경우 | 결과 |
|---|---|
| (a) 시계 `09:59:59`에 tick | 아무것도 안 함 |
| (b) 시계 `10:00:00`에 tick, 이어서 같은 시각 tick | 첫 tick에서 `planning`·`autoStart`를 거쳐 시뮬레이터 통화(`dialing` 이후), `start` 정확히 한 번. 둘째 tick은 아무것도 안 함 |
| (c) 진행 중 통화 1개, 같은 시각 예약 둘(A, B)을 한 tick에서 | A만 `planning`으로 가고 B는 `scheduled`로 남으며 로그 `deferred_concurrency`. A가 끝난 뒤 `10:05:00` tick에서 B가 걸림. B가 `awaiting_approval`에 남는 일이 없음 |
| (d) 진행 중 통화 2개로 `10:00:00` tick, 한도가 풀린 뒤 `10:05:00` tick | 첫 tick은 미룸, 둘째 tick에서 걸림 |
| (e) 첫 `tick()`의 처리 중(가짜 계획이 끝나지 않은 상태)에 둘째 `tick()`을 부름 | 둘째는 바로 돌아가고(한 번에 하나만), `start`는 한 번 |
| (f) tick이 업무 목록을 받은 뒤 그 업무에 `cancel`이 먼저 처리됨(목록과 처리 사이에 취소를 끼움) | 업무는 `canceled` 그대로, 전이 예외 없음, 같은 tick의 다른 업무는 처리됨 |
| (g) 업무 하나의 처리에서 예외가 남 | `tick_failed` 로그, 다른 업무와 다음 tick은 정상 |
| (h) 한도 2, `autoStartBlocked`로 `awaiting_approval`에 남은 업무 하나(`autoStart: true`) + 통화 중 하나 | 자리는 1/2로 세어 예약이 걸림(`starting`에 없는 오래 남은 업무는 세지 않음). 재시작 뒤 남은 `awaiting_approval` 업무가 있어도 같음 |
| (i) (c)의 A가 `dialing`에 이른 뒤 | A는 `starting`에서 빠지고 통화 중으로 셈(이중으로 세지 않음) |

**AC-006** (REQ-006) — 서버 계약 시험
- Given 같은 예약,
- When (a) 시계를 `10:10:00+09:00`에 두고 tick (b) `10:10:01+09:00`에 두고 tick (c) 동시 한도가 `10:10:01`까지 계속 찬 상태로 15초마다 tick하면,
- Then (a)는 건다(경계 포함), (b)·(c)는 걸지 않고 `failed`·`failureCode: "missed"`·`error: "정한 시각에 걸지 못했어요"`·`endedAt`이 있고 시뮬레이터 `start`는 0번이다. (c)는 `10:10:00`까지는 `scheduled`로 남는다.

**AC-007** (REQ-007) — 서버 계약 시험 + 시뮬레이터 서버 수동 짝(plan §A.1)
- Given 임시 `DATA_FILE`의 `JsonFileTaskStore`에 `scheduled` 업무 하나와 `dialing` 업무 하나를 저장한 뒤,
- When 저장소를 다시 열고 `recoverInterruptedTasks()`를 부르고 실행기를 만들면,
- Then `dialing`은 지금처럼 `failed`·`interrupted`이고 `scheduled`는 그대로(버전도 그대로)이며, 시각이 되면 tick에서 걸린다. `beginShutdown()`(실행기 `stop()`) 뒤에는 시각이 지나도 tick이 걸지 않고 업무는 `scheduled`로 남는다. 예약에서 온 업무 중 `startedAt` 없는 `planning`·`awaiting_approval`을 저장해 두고 다시 열면 그 업무는 `interrupted`가 아니라 `scheduled`로 돌아오고, `callAt`이 늦은 창 안이면 다음 tick에서 걸리며 밖이면 `missed`다. `callAt` 없는 `planning`은 지금처럼 `interrupted`다. 실행기가 업무를 `planning`으로 바꾼 뒤 `beginShutdown()`이 불려 `approvePlan`이 503을 내면 그 업무는 `scheduled`로 돌아오고 `schedule_blocked`가 아니다. `SCHEDULER_ENABLED=false` 설정이면 `start()`가 불리지 않고(인터벌 없음), 예약 만들기·취소·바꾸기는 그대로 되며, 시작 로그에 `scheduler: "off"`와 `scheduledTasks` 수만 있다(이름·시각 없음). `SCHEDULER_ENABLED=maybe`면 `loadConfig`가 키 이름만 든 오류로 멈춘다. 수동 짝: 시뮬레이터 서버를 같은 `DATA_FILE`로 껐다 켜도 `GET /v1/tasks`에 예약이 남고 시각에 시뮬레이터 통화가 된다(progress에 명령과 결과를 적음).

**AC-008** (REQ-008) — 서버 계약 시험
- Given `scheduled` 업무,
- When `DELETE /v1/tasks/:id`, 이어서 `POST /v1/tasks/:id/cancel`, 다시 `DELETE`를 보내면,
- Then 첫 `DELETE`는 409 `invalid_state`, 취소는 200 `canceled`(제공자 `hangup`·`start` 0번, 응답 전 `flush()` 한 번), 그 뒤 `DELETE`는 204다. 취소한 업무는 시각이 되어도 tick이 걸지 않는다. 따로, tick이 먼저 걸어 `planning`인 업무에 취소를 보내면 200 `canceled`이고 시뮬레이터 `start`는 불리지 않거나(계획 중) 지금 취소 규칙대로 끊긴다.

**AC-009** (REQ-009) — 서버 계약 시험
- Given `scheduled` 업무(버전 v),
- When `POST /v1/tasks/:id/reschedule`에 (a) `2026-12-03T11:00:00+09:00` (b) 지난 시각 (c) 30일 밖 (d) `2026-12-30T24:00:00+09:00`을 보내고, (e) tick이 먼저 걸어 `planning`이 된 업무에 보내고, (f) 없는 id에 보내면,
- Then (a) 200, `callAt` 바뀜, `version` v+1, 스트림에 `task.updated` 하나, 응답 전 `flush()` 한 번이고 `10:00` tick은 걸지 않고 `11:00` tick이 건다. (b)(c)(d) 400 `invalid_call_at`·업무 그대로, (e) 409 `invalid_state`·업무 그대로, (f) 404다.

**AC-010** (REQ-010) — 서버 계약 시험
- Given 시뮬레이터 서버(`SCHEDULER_ENABLED` 켬과 끔 두 설정),
- When `GET /v1/config`, `GET /v1/tasks`, `GET /v1/tasks/:id`를 부르면,
- Then `SCHEDULER_ENABLED`가 켜진 설정에서만 `features`에 `scheduled_calls`가 있고(꺼진 설정에는 없음) SRV-001의 값은 두 설정 모두 그대로이며, 업무 목록과 단건에 `scheduled` 업무의 `callAt`·`targetKind`가 있고 `idempotencyKey`·`requestFingerprint`는 없다.

## 서버 — 사람 상대와 AI

**AC-011** (REQ-011) — 서버 계약 시험(가짜 `fetch`)
- Given "엄마한테 내일 7시에 모닝콜 해 줘"류 요청과 해석 모델 응답,
- When `POST /v1/intake`를 부르면,
- Then 표대로이다. 모델 요청 본문에 연락처 데이터 필드가 없다(서버는 연락처를 받지 않음). 평가 `npm run eval -- --offline`이 exit 0이고 결과에 `contactQueries` 줄이 있다.

| 모델 응답 | `contactQueries` |
|---|---|
| (a) `targetKind: "person"`, `targetName: "엄마"`, `contactQueries: ["엄마","어머니"]` | `["엄마","어머니"]` |
| (b) person, `["엄마","010-1234-5678","[전화번호]","엄마123"]` | `["엄마"]`(숫자 셋 이상·가림 표시 버림) |
| (c) person, `contactQueries`가 문자열 | `["엄마"]`(모델 값 없음 → `[targetName]`) |
| (d) person, `contactQueries` 없음, `targetName: null` | `[]` |
| (e) `targetKind: "business"`, `contactQueries: ["치과"]` | `[]` |
| (f) person, 값 다섯 개 | 앞의 넷 |
| (g) 모든 제공자 실패(규칙 해석기, `targetName: "단무지"`) | `[]`(규칙 해석기는 `targetKind: "unknown"`) |

**AC-012** (REQ-012) — 서버 계약 시험
- Given `targetKind: "person"` 업무와 `targetKind` 없는 업무,
- When `buildAgentInstructions`와 `openingLine`, 규칙 계획(`HeuristicBrain.createPlan`)을 부르면,
- Then 사람 상대 지시문에 `# Who this is` 칸과 "Do not book, buy, pay" 문장이 있고 Hard rules 1~7은 그대로이며, 첫 말은 "안녕하세요, {요청자}님 부탁으로 전화드린 AI 비서예요."이고 규칙 계획 단계는 셋이다. `targetKind` 없는 업무와 `business` 업무의 지시문·첫 말은 이 SPEC 전과 바이트 단위로 같다. `callAt` 없이 `targetKind: "person"`으로 만든 지금 바로 거는 업무도 사람 상대 지시문을 받는다.

## kolbi_core

**AC-013** (REQ-013) — core 시험
- Given 업무 JSON `{"status":"scheduled","callAt":"2026-12-03T01:00:00Z","targetKind":"person",…}`와 서울 표시 함수,
- When 파싱하고 두 표시 함수를 "지금" `2026-12-02T14:30:00Z`로 부르면,
- Then `TaskStatus.scheduled`(라벨 "예약됨"), `isLiveCall`·`isTerminal`·`isOngoing` 모두 거짓이다. 아래 표가 모두 맞고, 입력을 UTC `DateTime`으로 주든 지역 `DateTime`(같은 순간)으로 주든 같은 글이다.

| 지금(서울) | `callAt`(서울) | 짧은 표시 `scheduledLabel` | 긴 표시 `scheduledLongLabel` | 조용한 시간 |
|---|---|---|---|---|
| 12-02 23:30 | 12-02 23:45 | 오늘 오후 11:45 | 오늘(12월 2일 수) 오후 11:45 | 늦은 |
| 12-02 23:30 | 12-03 00:10 | 내일 오전 12:10 | 내일(12월 3일 목) 오전 12:10 | 이른 |
| 12-02 23:30 | 12-03 07:00 | 내일 오전 7:00 | 내일(12월 3일 목) 오전 7:00 | 없음(경계) |
| 12-02 23:30 | 12-03 06:59 | 내일 오전 6:59 | 내일(12월 3일 목) 오전 6:59 | 이른 |
| 12-02 23:30 | 12-03 10:00 | 내일 오전 10:00 | 내일(12월 3일 목) 오전 10:00 | 없음 |
| 12-02 23:30 | 12-03 21:59 | 내일 오후 9:59 | 내일(12월 3일 목) 오후 9:59 | 없음 |
| 12-02 23:30 | 12-05 15:30 | 12월 5일(토) 오후 3:30 | 12월 5일(토) 오후 3:30 | 없음 |
| 12-31 10:00 | 01-01 09:00 | 내일 오전 9:00 | 내일(1월 1일 금) 오전 9:00 | 없음(해 넘김) |

`NewCallRequest(callAt:…, targetKind: person).toJson()`에 `callAt`(오프셋 있는 ISO)·`targetKind`가 있고 `autoStart` 키가 없다. `callAt` 없는 요청은 지금처럼 `autoStart: true`이고 `targetKind`만 더해진다. 옛 업무 JSON(`callAt` 없음)은 지금처럼 읽힌다. `app/lib`·`packages/kolbi_core/lib`에서 `package:timezone`을 가져오는 파일은 지금의 알림 스케줄러 하나뿐이다. 새 `seoul_time.dart`는 `seoulOffset`·`clockLabel`을 가져다 쓴다(같은 상수·꼴을 새로 정의하지 않음, grep).

## 앱 — 예약

**AC-014** (REQ-014) — 위젯 시험
- Given 서버 정보 `features: ['intake_target','scheduled_calls']`, 자동 진행 설정, 해석 결과가 아래 경우,
- When 부탁을 보내면,
- Then 어느 경우에도 카운트다운 카드·자동 고르기가 없고 표대로이다. 같은 결과에 `scheduled_calls`가 없으면 SRV-001 문장 "정한 시각에 거는 전화는 아직 못 해요…"와 지금 카드다.

| 해석 결과 | 결과 |
|---|---|
| (a) 번호 있음, `callAt` 내일 10시 | 비서 줄 "내일 오전 10:00에 걸게요. 확인하고 예약해 주세요", `plan-call-at` "내일(12월 3일 목) 오전 10:00", `chat-confirm-schedule` 켜짐, `chat-call-at-range` 없음 |
| (b) 번호 있음, `callAtRequested: true`, `callAt: null` | 줄 "언제 걸지 골라 주세요", `chat-confirm-schedule` 꺼짐, 시각을 고르면 켜짐 |
| (c) 업체, 번호 없음, `callAt` 있음 | 자동 고르기 없는 장소 후보 → 장소를 고르면 예약 모드 확인 카드 |
| (d) 번호 있음, `callAt` 40일 뒤(해석은 366일까지 줌) | `chat-confirm-schedule` 꺼짐, `chat-call-at-range` "30일 안의 시각을 골라 주세요", 시각을 30일 안으로 고치면 켜짐 |
| (e) 번호 있음, `callAt` 30초 뒤 | 꺼짐, "1분 뒤부터 예약할 수 있어요" |

**AC-015** (REQ-015) — 위젯 시험 + core 시험
- Given AC-014 (a)의 카드와 가짜 저장소, 해석 `targetKind: person`,
- When 아래처럼 누르면,
- Then 표대로이다.

| 누름·저장소 응답 | 결과 |
|---|---|
| (a) [예약하기](신뢰 안내 확인 뒤), 저장소가 `scheduled` 업무를 돌려줌 | `create` 한 번, 요청에 `callAt`·`targetKind: person`·`Idempotency-Key`가 있고 `autoStart` 키가 없음, 대화 업무 카드가 예약 상태 |
| (b) [예약하기], `ApiException('invalid_call_at')` | "예약 시각은 지금부터 30일 안에서 골라 주세요", 카드 다시 고를 수 있음 |
| (c) [예약하기], `ApiException('too_many_scheduled')` | "예약은 20개까지 할 수 있어요" |
| (d) [예약하기], 첫 번째만 `network` | 같은 키로 한 번만 다시 보내 업무 하나(SRV-001 REQ-005 그대로) |
| (e) [예약하기], 저장소가 `status: planning` 업무를 돌려줌(옛 서버가 `callAt`을 버린 흉내) | 그 업무에 `cancel` 한 번, "이 서버가 예약을 받지 못해 취소했어요" |
| (f) [지금 걸기] | `callAt` 없음, `autoStart: true`, `targetKind: person` |
| (g) 사람 상대·지금 바로 거는 부탁의 카운트다운 0초 | 요청에 `targetKind: person`, `callAt` 없음 |
| (h) 서버 정보에 `scheduled_calls`가 없는 카드(SRV-001 지금 걸기 카드)의 시작 | 요청에 `callAt` 없음 |

**AC-016** (REQ-016) — 위젯 시험
- Given `scheduled` 업무(내일 10시)의 대화 업무 카드,
- When 아래처럼 하면,
- Then 표대로이다. 처음 카드에는 "내일 오전 10:00에 걸 예정", "앱을 닫아도 정한 시각에 걸려요", `chat-task-cancel-schedule`·`chat-task-reschedule`이 있다.

| 행동·응답 | 결과 |
|---|---|
| [취소] → 확인 | 저장소 `cancel` 한 번 |
| [시간 바꾸기] → "+1시간" → [바꾸기] | `reschedule(id, 11:00+09:00)` 한 번, 카드 "내일 오전 11:00에 걸 예정" |
| 시트에서 30일 밖·1분 안 고름 | [바꾸기] 꺼짐, 범위 안내 줄 |
| [시간 바꾸기] 응답 409 `invalid_state` | "이미 전화를 걸기 시작했어요", 목록 다시 읽기 한 번 |
| [시간 바꾸기] 네트워크 오류 | "연결이 안 돼 바꾸지 못했어요. 다시 해 주세요", 카드 그대로 |
| [취소] 네트워크 오류 | "연결이 안 돼 취소하지 못했어요. 다시 해 주세요" |
| 서버 정보에 `scheduled_calls`가 없는 채로 `scheduled` 업무 카드 | "앱을 닫아도 정한 시각에 걸려요" 대신 "이 서버는 지금 예약 전화를 걸지 않아요", [취소]는 있음 |
| 스트림이 같은 업무를 `dialing`으로 | 지금 업무 카드의 진행 표시 |
| 스트림이 `failed`+`missed` | 이유 줄 "정한 시각에 걸지 못했어요" |
| 스트림이 `failed`+`schedule_blocked`+`error: "다른 통화가 이어지고 있어 정한 시각에 걸지 못했어요"` | 그 문장의 이유 줄 |

**AC-017** (REQ-017) — 위젯 시험
- Given `scheduled` 업무 둘(모레 9시 "B", 내일 10시 "A"), `in_progress` 하나, 승인 대기 하나,
- When 업무 탭을 열고, 예정 행 "A"를 누르고, 업무 상세를 열면,
- Then 묶음 차례가 승인 요청 → 예정(`tasks-group-scheduled`) → 진행 중 → 반복이고, 예정 행은 "A · 내일 오전 10:00", "B · 12월 4일(금) 오전 9:00" 차례다. "진행 중" 칸 수는 1이다. 예약이 없으면 예정 묶음이 없다. 행을 누르면 비서 대화의 그 업무 카드로 간다(대화에 없으면 업무 상세). 업무 상세는 "예약됨 · 내일 오전 10:00에 걸 예정"과 [예약 취소]를 보이고 지우기 단추가 없다. 상태 칩은 무채색 "예약됨"이다.

**AC-018** (REQ-018) — 위젯 시험
- Given 예약 모드 카드,
- When 걸 시각이 (a) 내일 06:30 (b) 내일 07:00 (c) 오늘 22:00 (d) 내일 21:59이면,
- Then (a)에 "이른 시각이에요. 상대가 불편할 수 있어요", (c)에 "늦은 시각이에요. 상대가 불편할 수 있어요"(키 `chat-quiet-hours`)가 있고 [예약하기]는 켜져 있으며, (b)(d)에는 줄이 없다. 시간 시트에서도 같다.

**AC-019** (REQ-019) — core 시험 + 위젯 시험
- Given 반복 알림 하나와 예약 둘(A, B), 알림 권한 `enabled`인 가짜 스케줄러,
- When 맞추기를 하고, 이어서 B를 취소한 업무를 스트림으로 받고, A의 시간을 바꾼 업무를 받으면,
- Then 반복 알림은 `replaceAll`(id 1~9999, `routineId` 있음)로, 예약 둘은 `replaceCallNotices`(id 10000 이상, `callAt` 시각, 글 "콜비가 A에게 전화를 걸 시각이에요", payload `{"taskId":…}`, `routineId` 없음)로 맞춰진다. B 취소 뒤 `replaceCallNotices`가 다시 불리고 B 항목이 빠지며 `replaceAll`은 다시 불리지 않는다. A 시간 바꾸기 뒤 A 항목의 시각이 바뀐다. 반복 알림 목록 읽기가 실패하는 가짜 저장소에서도 `replaceCallNotices`는 불린다. 가짜 스케줄러에서 `replaceCallNotices`는 반복 알림 항목을, `replaceAll`은 예약 알림 항목을 지우지 않는다. 권한이 `disabled`·`unsupported`(웹)이면 예약 알림 항목이 없고 권한 시트도 뜨지 않는다. 예약 12개면 예약 알림은 이른 8개, 반복 알림 60개면 56개가 남는다(합쳐 64개 이하). `taskId` payload를 누르면 비서 화면으로 가고, `routineId` payload의 지금 동작은 그대로다(기존 반복 알림 누름 시험 그대로 통과).

## 앱 — 연락처

**AC-020** (REQ-020) — 위젯 시험(가짜 연락처)
- Given 서버 정보 `intake_target`, iOS 흉내 플랫폼, 해석 결과 `targetKind: person`·번호 없음·`targetName: "엄마"`·`contactQueries: ["엄마","어머니"]`, 가짜 연락처 권한 `notAsked`,
- When 부탁을 보내고 허락 시트에서 [허락하기]를 누르고(가짜 OS가 허락), 연락처가 아래 경우이면,
- Then 표대로이다. 걸 시각도 있으면 번호가 정해진 뒤 카드가 예약 모드다. 두 번째 부탁에서는 허락 시트가 다시 뜨지 않는다(권한 granted).

| 연락처 | 결과 |
|---|---|
| (a) "어머니 010-1111-2222" 하나 | 줄 "연락처에서 어머니를 찾았어요"(조사는 받침에 맞춤, `korean_particle.dart`), 번호 칸 `010-1111-2222`인 확인 카드, 이름 칸은 "엄마" |
| (b) "엄마 010-3333-4444", "엄마(회사) 02-555-6666", "어머니 010-1111-2222" | `chat-contact-pick`에 셋, "엄마"가 맨 위, 번호는 가운데 가림, 하나를 고르면 그 번호의 확인 카드 |
| (c) 맞는 것 없음 | "엄마의 전화번호를 알려 주세요"와 번호 칸 포커스 카드 |
| (d) 응답에 `contactQueries` 키가 없음(옛 서버), "엄마 010-3333-4444" | `["엄마"]`로 찾아 (a)처럼 하나 |

기기 수동 확인(시험 밖, plan §A.3): iOS 실기기 또는 시뮬레이터에서 허락 시트 → OS 권한 → 연락처 하나 찾기가 되는지 progress에 적는다. 빌드 설정 문제로 늘 거부로 읽히면 blocker다.

**AC-021** (REQ-021) — 위젯 시험
- Given AC-020과 같은 해석 결과,
- When (a) 웹(`kIsWeb` 흉내: 가짜 포트 `unsupported`) (b) 플러그인 없음 (c) 허락 시트 [번호 직접 입력] (d) OS 거부 (e) 영구 거부이면,
- Then 모두 예외 없이 "엄마의 전화번호를 알려 주세요"와 번호 칸 포커스 카드이고, (e)에만 [설정 열기] 칩이 있다. (c) 뒤 같은 실행의 다음 사람 부탁에서는 허락 시트가 뜨지 않는다.

**AC-022** (REQ-022) — 구조 시험 + grep + 위젯 시험
- Given run이 끝난 트리,
- When `app/test/architecture_test.dart`와 plan §D의 grep을 돌리고, AC-020 (b) 흐름에서 가짜 API 클라이언트가 받은 모든 요청 본문과 대화 저장소(`shared_preferences` 가짜)에 쓰인 값을 모으면,
- Then `package:flutter_contacts`를 가져오는 파일은 `app/lib/features/assistant/contacts/platform_contacts.dart` 하나이고 시험 파일에는 없다. 요청 본문에는 고른 번호 하나(`phoneNumber`)만 있고 다른 연락처 이름·번호("엄마(회사)", "02-555-6666", "어머니")가 없다. 저장된 대화 기록에도 그 값들이 없다. `server/src` 로그 호출에 `contactQueries`가 없다.

## AI 우선 원칙

**AC-023** (REQ-023) — 위젯 시험 + grep
- Given `scheduled_calls`가 있는 서버,
- When 걸 시각 부탁을 보내면,
- Then "정한 시각에 거는 전화는 아직 못 해요" 문장이 대화에 없다. `app/lib`·`packages/kolbi_core/lib`에 문장에서 시각을 찾는 새 정규식·낱말 목록이 없다(diff에서 `RegExp(` 더한 줄을 보고, 더한 것은 번호 가림·전화번호 꼴뿐이어야 함). 앱의 예약 시각은 `IntakeResult.callAt` 또는 사용자가 고른 값에서만 온다.

**AC-024** (REQ-024) — core 시험
- Given `matchContacts`,
- When 표의 입력을 넣으면,
- Then 표대로이다.

| 찾을 이름 | 연락처 | 결과 |
|---|---|---|
| `["엄마"]` | 엄마, 엄마(회사), 우리엄마 | 엄마, 엄마(회사), 우리엄마(같음 먼저) |
| `["Danmuzi"]` | danmuzi kim | danmuzi kim(대소문자·공백 무시) |
| `["단 무지"]` | 단무지 | 단무지 |
| `["엄"]` | 엄마, 엄 | 엄(한 글자는 같음만) |
| `["엄마","어머니"]` | 어머니(같은 번호 두 번 저장) | 하나 |
| `["김"]`×10명 | 김…(같음 없음) | 0(한 글자 포함 안 함) |
| `["친구"]` | 친구1~친구8 | 5개 |
| `["엄마"]` | 모친 | 0(호칭 풀이는 서버 AI 몫) |

## 서버 — 거는 시각의 시작 실패

**AC-025** (REQ-025) — 서버 계약 시험(가짜 시계, 가짜 저장소)
- Given `callAt = 10:00`인 예약과 아래 경우,
- When `10:00:00` tick과 그 뒤 자동 시작 경로를 끝까지 돌리면,
- Then 어느 경우에도 업무가 `awaiting_approval`에 남지 않고 `autoStartBlocked`가 없으며, 표대로 끝난다. 예약에서 오지 않은 자동 시작 업무(`callAt` 없음)의 같은 실패는 지금처럼 `awaiting_approval`+`autoStartBlocked`다(기존 시험 그대로).

| 경우 | 결과 |
|---|---|
| (a) 자리 확인을 지난 뒤 계획이 끝나기 전에 다른 지금 바로 거는 통화가 마지막 자리를 잡음(가짜 계획의 끝을 늦추고 그 사이 `approvePlan`을 먼저 부름) | `failed`·`schedule_blocked`·`error` "다른 통화가 이어지고 있어 정한 시각에 걸지 못했어요" |
| (b) 지난 24시간(가짜 시계 기준) `startedAt` 수가 `MAX_CALLS_PER_DAY` | tick에서 바로 `failed`·`schedule_blocked`·"오늘 걸 수 있는 통화 수를 넘어 걸지 못했어요", 시뮬레이터 `start` 0번 |
| (c) 저장 파일의 번호가 그 사이 막힌 번호로 바뀜(파일을 손으로 고친 흉내) | `failed`·`schedule_blocked`·"걸 수 없는 번호라 걸지 못했어요" |
| (d) `planForAutoStart`의 `flush()`가 실패 | `failed`·`schedule_blocked`·"정한 시각에 걸지 못했어요" |
| (f) 전이 사용처 확인: `callAt` 없는 자동 시작 업무로 (a)~(d)를 돌림, 그리고 `planning → scheduled`·`awaiting_approval → scheduled`·`awaiting_approval → failed`를 부르는 코드를 grep | `callAt` 없는 업무는 모두 지금처럼 `awaiting_approval`+`autoStartBlocked`. 세 전이를 부르는 곳은 예약 분기(`callAt` 확인 뒤)뿐 |
| (e) 하루 한도 확인이 실제 시계가 아닌 주입 시계를 씀: 고정 자료의 `startedAt`을 가짜 시계 기준 23시간 전으로 두고 실제 시각과 크게 다르게 함 | (b)와 같은 판정(실제 시각과 무관) |

sync 주석(2026-12-02, 본문 기준은 바꾸지 않음):

- AC-001~AC-025 25/25 PASS. 시험 이름 대응 표와 명령 출력은 `progress.md` §E.2(출력 전문 `.moai/state/verify/SPEC-SCHED-001/final/`, 검토 수정 뒤 `review-fix/`, RED 원문 `red/`, 기준선 `baseline/`).
- 부분 확인: AC-014 (c)는 장소 후보 카드가 자동 고르기 없이 열리는 데까지 시험하고, 장소를 고른 뒤 예약 모드 카드가 열리는 것은 코드(`place_candidates_card.dart`)로만 확인했다. AC-017의 "대화에 있으면 그 업무 카드로" 분기와 "진행 중 칸 수"도 코드와 약한 시험으로만 확인했다. AC-020은 위젯 시험으로만 통과했고 iOS·Android 기기 확인은 하지 못했다.
- AC-007 수동 짝: 시뮬레이터 서버(8896, 스크래치 `DATA_FILE`)에서 예약을 만들고 서버를 다시 켠 뒤 시각에 걸림(`"event":"fire","lateMs":3847`), `SCHEDULER_ENABLED=false`면 `"scheduler":"off"`·`scheduled_calls` 없음·시각이 지나도 `scheduled` 그대로(`final/sim-server{1,2,3}.log`).
- 계획과 다르게 한 점 14개는 `progress.md` §E.2 "계획과 다른 점"에 있다. 판정 기준을 바꾼 것은 없다.
- 오케스트레이터 확인과 소유자 웹 검토(2026-12-02, AI 키 없는 연습 서버, Chrome): 키 없는 규칙 해석기는 `callAt`을 내지 않으므로, 오케스트레이터가 검토용으로만 탭 안에서 `/v1/intake` 응답에 `callAt`·`targetKind`·`contactQueries`를 넣었다(제품 코드는 그대로). 화면으로 본 AC: AC-014(예약 모드 확인 카드 "이렇게 예약할게요", 웹은 연락처가 없어 번호를 물음, AC-021의 대체 길), AC-015·AC-016([예약하기] 뒤 "예약됨 · 내일 오전 10:00에 걸 예정"·"앱을 닫아도 정한 시각에 걸려요"·"내일 오전 10:00에 단무지에게 걸도록 예약했어요", [시간 바꾸기] +1시간으로 11:00, [취소] 뒤 "취소됨"·"예약을 취소했어요. 전화는 걸지 않아요"), AC-005(20:09 예약 업체 통화가 저절로 걸림, `lateMs` 7641, `in_progress`), AC-017(업무 탭 "예정" 묶음). 검토에서 나온 문구 문제는 `5ba931d`·`d069bc2`에서 고쳤고, 소유자는 "이어서 진행"으로 답했다.
- 알려진 한계(병합 뒤 소유자 확인): 실기기 연락처 권한·찾기(AC-020), 실제 OS 예약 알림(AC-019), 소유자 서버에 새 앱을 붙이면 예약이 실제로 걸림(`SCHEDULER_ENABLED=false`로 멈춤), `DATA_FILE` 하나에 서버 하나, 부하 중 한 번 난 서버 시험 실패(다시 일으키지 못함, 기존 실제 시계 단언으로 추정), 예약 모드의 말 "예약해"는 명령이 아님, 사람 상대 통화의 녹음 안내 법률 질문.
