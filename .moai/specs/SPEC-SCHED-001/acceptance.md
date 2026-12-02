# SPEC-SCHED-001 인수 기준

모든 기준은 가짜 시계·가짜 저장소·시뮬레이터·가짜 연락처로 확인한다(에픽 D-6). "서버 계약 시험"은 `app.inject`·`CallService`·`ScheduleRunner` 단위 시험(vitest), "위젯 시험"은 Flutter `testWidgets`, "core 시험"은 `packages/kolbi_core`의 `dart test`이다. AC 번호는 REQ 번호와 같고, AC-025는 전체 확인이다. 시각 예시는 모두 가짜 시계 기준 "지금" = `2026-12-02T23:30:00+09:00`(= `2026-12-02T14:30:00Z`)이다.

## 서버 — 예약 업무

**AC-001** (REQ-001) — 서버 계약 시험
- Given 전이 표,
- When `scheduled`에서 각 상태로 `canTransition`을 부르면,
- Then `planning`·`canceled`·`failed`만 참이고 나머지(`dialing`·`completed` 등)는 거짓이다. `isActiveCall("scheduled")`·`isTerminal("scheduled")`는 거짓이다. 다른 상태의 행은 바뀌지 않는다(기존 전이 시험 그대로 통과).

**AC-002** (REQ-002) — 서버 계약 시험(서울 시각 계산 포함)
- Given 시뮬레이터 서버와 위 "지금",
- When `POST /v1/tasks`에 `callAt`을 넣어 보내면,
- Then 아래 표대로이다. 201인 경우 업무는 `status: "scheduled"`, `plan` 없음, 시뮬레이터 `start` 호출 0번, 저장 파일에 `callAt`이 원문 그대로 있다.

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
| `내일 10시` | 400 | 꼴 틀림 |

번호가 막힌 번호(`112`)이면 `callAt`과 상관없이 400 `blocked_number`이고 업무가 없다(번호 검사가 먼저). `autoStart: false`를 함께 보내도 업무의 `autoStart`는 참이다.

**AC-003** (REQ-003) — 서버 계약 시험
- Given `scheduled` 업무 20개(취소·실패 업무 5개는 세지 않음),
- When 21번째 예약을 보내면,
- Then 429 `too_many_scheduled`이고 업무 수는 그대로다. 하나를 취소한 뒤에는 201이다. `callAt` 없는 지금 바로 거는 요청은 이 한도와 상관없다.

**AC-004** (REQ-004) — 서버 계약 시험
- Given `Idempotency-Key: k-s1`,
- When 같은 예약 본문을 두 번 보내고, 다시 같은 키에 `callAt`만 다른 본문을 보내고, 같은 키 두 요청을 `Promise.all`로 동시에 보내면,
- Then 처음 201, 두 번째 200 + `Idempotent-Replayed: true` + 같은 `id`, 시각만 다르면 422 `idempotency_key_reused`이고, 동시 요청도 업무는 하나(201 하나·200 하나)다. 예약이 20개 찬 뒤에 같은 키를 다시 보내도 429가 아니라 200 재생이다.

## 서버 — 예약 실행

**AC-005** (REQ-005) — 서버 계약 시험(`ScheduleRunner`, 가짜 시계)
- Given `callAt = 2026-12-03T10:00:00+09:00`인 예약,
- When 시계를 `09:59:59+09:00`에 두고 `tick()`, 이어서 `10:00:00+09:00`에 `tick()`, 같은 시각에 한 번 더 `tick()`을 부르면,
- Then 첫 tick은 아무것도 안 하고, 두 번째 tick에서 업무가 `planning`·`autoStart: true`를 거쳐 시뮬레이터 통화(`dialing` 이후)로 가며 시뮬레이터 `start`는 정확히 한 번이다. 세 번째 tick은 아무것도 하지 않는다. 동시 통화 한도(`MAX_CONCURRENT_CALLS`)가 가득한 상태로 `10:00:00`에 tick하면 업무는 `scheduled`로 남고 로그에 `deferred_concurrency`가 있으며, 한도가 풀린 뒤 `10:05:00`의 tick에서 걸린다. 로그 전체에 `goal`·`targetName`·번호 글이 없다.

**AC-006** (REQ-006) — 서버 계약 시험
- Given 같은 예약,
- When (a) 시계를 `10:10:00+09:00`에 두고 tick (b) `10:10:01+09:00`에 두고 tick (c) 하루 통화 한도가 찬 상태로 `10:00:00`에 tick (d) 동시 한도가 `10:10:01`까지 계속 찬 상태로 tick하면,
- Then (a)는 건다(경계 포함), (b)·(c)·(d)는 걸지 않고 `failed`·`failureCode: "missed"`·`error: "정한 시각에 걸지 못했어요"`·`endedAt`이 있고 시뮬레이터 `start`는 0번이다.

**AC-007** (REQ-007) — 서버 계약 시험 + 시뮬레이터 서버 수동 짝(plan §A.1)
- Given 임시 `DATA_FILE`의 `JsonFileTaskStore`에 `scheduled` 업무 하나와 `dialing` 업무 하나를 저장한 뒤,
- When 저장소를 다시 열고 `recoverInterruptedTasks()`를 부르고 실행기를 `start()`하면,
- Then `dialing`은 지금처럼 `failed`·`interrupted`이고 `scheduled`는 그대로(버전도 그대로)이며, 시각이 되면 tick에서 걸린다. `beginShutdown()`(실행기 `stop()`) 뒤에는 시각이 지나도 tick이 걸지 않고 업무는 `scheduled`로 남는다. 수동 짝: 시뮬레이터 서버를 같은 `DATA_FILE`로 껐다 켜도 `GET /v1/tasks`에 예약이 남고 시각에 시뮬레이터 통화가 된다(progress에 명령과 결과를 적음).

**AC-008** (REQ-008) — 서버 계약 시험
- Given `scheduled` 업무,
- When `DELETE /v1/tasks/:id`, 이어서 `POST /v1/tasks/:id/cancel`, 다시 `DELETE`를 보내면,
- Then 첫 `DELETE`는 409 `invalid_state`, 취소는 200 `canceled`(제공자 `hangup`·`start` 0번), 그 뒤 `DELETE`는 204다. 취소한 업무는 시각이 되어도 tick이 걸지 않는다.

**AC-009** (REQ-009) — 서버 계약 시험
- Given `scheduled` 업무(버전 v),
- When `POST /v1/tasks/:id/reschedule`에 (a) `2026-12-03T11:00:00+09:00` (b) 지난 시각 (c) 30일 밖을 보내고, (d) `planning`으로 넘어간 업무에 보내고, (e) 없는 id에 보내면,
- Then (a) 200, `callAt` 바뀜, `version` v+1, 스트림에 `task.updated` 하나이고 `10:00` tick은 걸지 않고 `11:00` tick이 건다. (b)(c) 400 `invalid_call_at`·업무 그대로, (d) 409 `invalid_state`, (e) 404다.

**AC-010** (REQ-010) — 서버 계약 시험
- Given 시뮬레이터 서버,
- When `GET /v1/config`, `GET /v1/tasks`, `GET /v1/tasks/:id`를 부르면,
- Then `features`에 `scheduled_calls`가 있고 SRV-001의 값은 그대로이며, 업무 목록과 단건에 `scheduled` 업무의 `callAt`·`targetKind`가 있고 `idempotencyKey`·`requestFingerprint`는 없다.

## 서버 — 사람 상대와 AI

**AC-011** (REQ-011) — 서버 계약 시험(가짜 `fetch`)
- Given 해석 모델 응답이 (a) `targetKind: "person"`, `contactQueries: ["엄마","어머니"]` (b) `contactQueries: ["엄마","010-1234-5678","[전화번호]"]` (c) `contactQueries`가 문자열이 아님 (d) `targetKind: "business"`, `contactQueries: ["치과"]` (e) 모든 제공자 실패(규칙 해석기, 이름 "단무지"),
- When "엄마한테 내일 7시에 모닝콜 해 줘"류 요청으로 `POST /v1/intake`를 부르면,
- Then (a) `["엄마","어머니"]` (b) `["엄마"]`(번호 꼴·가림 표시 버림) (c) `targetName`이 있으면 `[targetName]` (d) `[]` (e) `["단무지"]`이다. 모델 요청 본문에 연락처 데이터 필드가 없다(서버는 연락처를 받지 않음). 평가 `npm run eval -- --offline`이 exit 0이고 결과에 `contactQueries` 줄이 있다.

**AC-012** (REQ-012) — 서버 계약 시험
- Given `targetKind: "person"` 업무와 `targetKind` 없는 업무,
- When `buildAgentInstructions`와 `openingLine`, 규칙 계획(`HeuristicBrain.createPlan`)을 부르면,
- Then 사람 상대 지시문에 `# Who this is` 칸과 "Do not book, buy, pay" 문장이 있고 Hard rules 1~7은 그대로이며, 첫 말은 "안녕하세요, {요청자}님 부탁으로 전화드린 AI 비서예요."이고 규칙 계획 단계는 셋이다. `targetKind` 없는 업무와 `business` 업무의 지시문·첫 말은 이 SPEC 전과 바이트 단위로 같다.

## kolbi_core

**AC-013** (REQ-013) — core 시험
- Given 업무 JSON `{"status":"scheduled","callAt":"2026-12-03T01:00:00Z","targetKind":"person",…}`와 서울 표시 함수,
- When 파싱하고 `scheduledLabel`을 "지금" `2026-12-02T14:30:00Z`로 부르면,
- Then `TaskStatus.scheduled`(라벨 "예약됨"), `isLiveCall`·`isTerminal`·`isOngoing` 모두 거짓, 라벨 "내일 오전 10:00"이다. 아래 표가 모두 맞고, 입력을 UTC `DateTime`으로 주든 기기 지역 시간 `DateTime`(같은 순간)으로 주든 같은 글이다.

| 지금(서울) | `callAt`(서울) | 라벨 | `isQuietHour` |
|---|---|---|---|
| 12-02 23:30 | 12-02 23:45 | 오늘 오후 11:45 | 참 |
| 12-02 23:30 | 12-03 00:10 | 내일 오전 12:10 | 참 |
| 12-02 23:30 | 12-03 07:00 | 내일 오전 7:00 | 거짓(경계) |
| 12-02 23:30 | 12-03 06:59 | 내일 오전 6:59 | 참 |
| 12-02 23:30 | 12-03 21:59 | 내일 오후 9:59 | 거짓 |
| 12-02 23:30 | 12-05 15:30 | 12월 5일(토) 오후 3:30 | 거짓 |
| 12-31 10:00 | 01-01 09:00 | 내일 오전 9:00 | 거짓(해 넘김) |

`NewCallRequest(callAt:…, targetKind: person).toJson()`에 `callAt`(오프셋 있는 ISO)·`targetKind`가 있고, 없으면 두 키가 없다. 옛 업무 JSON(`callAt` 없음)은 지금처럼 읽힌다. `app/lib`·`packages/kolbi_core/lib`에서 `package:timezone`을 가져오는 파일은 지금의 알림 스케줄러 하나뿐이다.

## 앱 — 예약

**AC-014** (REQ-014) — 위젯 시험
- Given 서버 정보 `features: ['intake_target','scheduled_calls']`, 자동 진행 설정, 해석 결과 (a) 번호 있음·`callAt` 내일 10시 (b) 번호 있음·`callAtRequested: true`·`callAt: null` (c) 업체·번호 없음·`callAt` 있음,
- When 부탁을 보내면,
- Then 카운트다운 카드·자동 고르기가 없고 (a) 비서 줄 "내일 오전 10:00에 걸게요. 확인하고 예약해 주세요"와 `plan-call-at`이 "내일(12월 3일 목) 오전 10:00"인 확인 카드, `chat-confirm-schedule` 켜짐 (b) 줄 "언제 걸지 골라 주세요", `chat-confirm-schedule` 꺼짐, 시각을 고르면 켜짐 (c) 자동 고르기 없는 장소 후보 → 장소를 고르면 예약 모드 확인 카드다. 같은 결과에 `scheduled_calls`가 없으면 SRV-001 문장 "정한 시각에 거는 전화는 아직 못 해요…"와 지금 카드다.

**AC-015** (REQ-015) — 위젯 시험
- Given AC-014 (a)의 카드와 가짜 저장소,
- When [예약하기]를 누르면(신뢰 안내 확인 뒤), 그리고 가짜 저장소가 (b) `ApiException('invalid_call_at')` (c) `ApiException('too_many_scheduled')` (d) 첫 번째만 `network`를 던지면,
- Then 저장소 `create`는 한 번, 요청에 `callAt`·`targetKind`·`Idempotency-Key`가 있고 대화 업무 카드가 예약 상태다. (b) "예약 시각은 지금부터 30일 안에서 골라 주세요" (c) "예약은 20개까지 할 수 있어요"이고 카드는 다시 고를 수 있다. (d) 같은 키로 한 번만 다시 보내 업무가 하나다(SRV-001 REQ-005 그대로). [지금 걸기]는 `callAt` 없는 지금 요청을 보낸다.

**AC-016** (REQ-016) — 위젯 시험
- Given `scheduled` 업무(내일 10시)의 대화 업무 카드,
- When 보고, [취소]→확인, 또는 [시간 바꾸기]→"+1시간"→[바꾸기], 또는 날짜·시각 고르기로 30일 밖을 고르고, 이어서 스트림이 같은 업무를 `dialing`·`failed`+`missed`로 보내면,
- Then 카드에 "내일 오전 10:00에 걸 예정"과 `chat-task-cancel-schedule`·`chat-task-reschedule`이 있다. 취소는 저장소 `cancel` 한 번, 시간 바꾸기는 `reschedule(id, 11:00+09:00)` 한 번이고 카드가 "내일 오전 11:00에 걸 예정"이 된다. 30일 밖·1분 안은 [바꾸기]가 꺼져 있다. `dialing`이면 지금 업무 카드의 진행 표시, `missed`면 이유 줄 "정한 시각에 걸지 못했어요"다.

**AC-017** (REQ-017) — 위젯 시험
- Given `scheduled` 업무 둘(모레 9시 "B", 내일 10시 "A"), `in_progress` 하나, 승인 대기 하나,
- When 업무 탭을 열면,
- Then 묶음 차례가 승인 요청 → 예정(`tasks-group-scheduled`) → 진행 중 → 반복이고, 예정 행은 "A · 내일 오전 10:00", "B · 12월 4일(금) 오전 9:00" 차례다. "진행 중" 칸 수는 1이다. 예약이 없으면 예정 묶음이 없다.

**AC-018** (REQ-018) — 위젯 시험
- Given 예약 모드 카드,
- When 걸 시각이 (a) 내일 06:30 (b) 내일 07:00 (c) 오늘 22:00이면,
- Then (a)(c)에 `chat-quiet-hours` 줄이 있고 [예약하기]는 켜져 있으며, (b)에는 줄이 없다. 시간 시트에서도 같다.

**AC-019** (REQ-019) — core 시험 + 위젯 시험
- Given 반복 알림 하나와 예약 둘(하나는 취소됨), 알림 권한 `enabled`인 가짜 스케줄러,
- When 맞추기를 하면,
- Then `replaceAll`에 반복 알림 항목과 `scheduled` 예약 하나의 한 번 알림(`callAt` 시각, 글 "콜비가 지금 A에게 전화를 걸어요", payload `{"taskId":…}`)만 있다. 권한이 `disabled`·`unsupported`(웹)이면 예약 알림 항목이 없고 권한 시트도 뜨지 않는다. 예약 70개 + 반복이면 항목은 64개이고 이른 것이 남는다. 예약 알림 payload를 누르면 비서 화면으로 간다.

## 앱 — 연락처

**AC-020** (REQ-020) — 위젯 시험(가짜 연락처)
- Given 서버 정보 `intake_target`, iOS 흉내 플랫폼, 해석 결과 `targetKind: person`·번호 없음·`targetName: "엄마"`·`contactQueries: ["엄마","어머니"]`, 가짜 연락처 권한 "묻지 않음",
- When 부탁을 보내고 허락 시트에서 [허락하기]를 누르고(가짜 OS가 허락), 연락처가 (a) "어머니 010-1111-2222" 하나 (b) "엄마 010-3333-4444", "엄마(회사) 02-555-6666", "어머니 010-1111-2222" (c) 맞는 것 없음이면,
- Then (a) 줄 "연락처에서 어머니를 찾았어요"(조사는 받침에 맞춤, `korean_particle.dart`)와 번호 칸이 `010-1111-2222`로 찬 확인 카드 (b) `chat-contact-pick`에 셋, "엄마"가 맨 위, 번호는 가운데 가림, 하나를 고르면 그 번호의 확인 카드 (c) "엄마의 전화번호를 알려 주세요"와 번호 칸 포커스 카드다. 걸 시각도 있으면 번호가 정해진 뒤 카드가 예약 모드다. 두 번째 부탁에서는 허락 시트가 다시 뜨지 않는다(권한 granted).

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

## 전체

**AC-025** (전체, D-11) — 연습 서버 수동 확인
- Given plan §A.1처럼 따로 띄운 시뮬레이터 서버(포트 8896, 스크래치 `DATA_FILE`)와 그 서버를 가리키는 웹 앱,
- When "3분 뒤에 단무지에게 전화해 줘" 대신(규칙 해석기는 `callAt`이 없으므로) 확인 카드의 시각 고르기로 3분 뒤를 골라 [예약하기]를 누르고 기다리면,
- Then 대화 카드가 "오늘 오후 …에 걸 예정" → 진행 → 결과로 바뀌고, 업무 탭 예정 묶음에서 사라진다. 서버를 껐다 켜는 경우(AC-007 수동 짝)도 progress에 명령·결과를 적는다. 소유자 개발 서버·`server/.env`는 쓰지 않는다. 앱 `flutter test` 전체와 `flutter analyze`(기준선 info 그대로), 서버 `npm test`·`typecheck`, core `dart test`가 모두 통과한다.
