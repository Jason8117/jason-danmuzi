# 콜비 — 데이터 흐름

모든 상태 변경은 `CallService`의 두 private 메서드를 지난다. `transition(task, to)`는 `assertTransition`으로 전이를 검사한 뒤 `persist`를 부르고, `persist(task)`는 `version += 1`, `updatedAt` 갱신, `store.save(task)`, `bus.publish({ type: "task.updated", task })`를 차례로 한다. 따라서 아래 흐름에서 「저장」이라고 적은 곳마다 버전이 오르고 스트림 이벤트가 하나 나간다.

## 작업 상태 전이 (`server/src/domain/stateMachine.ts`)

```mermaid
stateDiagram-v2
  [*] --> planning
  [*] --> scheduled
  scheduled --> planning
  scheduled --> failed
  scheduled --> canceled
  planning --> scheduled
  awaiting_approval --> scheduled
  awaiting_approval --> failed
  planning --> awaiting_approval
  planning --> failed
  planning --> canceled
  awaiting_approval --> dialing
  awaiting_approval --> canceled
  dialing --> ringing
  dialing --> in_progress
  dialing --> summarizing
  dialing --> failed
  dialing --> canceled
  ringing --> in_progress
  ringing --> summarizing
  ringing --> failed
  ringing --> canceled
  in_progress --> summarizing
  in_progress --> failed
  in_progress --> canceled
  summarizing --> completed
  summarizing --> failed
  completed --> [*]
  failed --> [*]
  canceled --> [*]
```

SPEC-SCHED-001부터 `callAt`이 있는 만들기는 `scheduled`에서 시작한다. `planning → scheduled`·`awaiting_approval → scheduled`·`awaiting_approval → failed`는 예약 분기(`callAt` 확인 뒤)에서만 쓰고, `callAt` 없는 업무에는 지금처럼 `awaiting_approval → failed`가 없다. 재시작 복구(`recoverInterruptedTasks`)는 `transition`을 거치지 않고 상태를 직접 `failed`로 바꾼다.

## 1. 작업 생성

1. 앱: `NewCallScreen` → `CallsController.create(NewCallRequest)` → `CallsRepository.create` → `POST /v1/tasks`.
2. 서버: 스키마 검증(`http/app.ts`) → `CallService.create`. 검사 순서는 503 `shutting_down` → 400 번호(`checkTargetNumber`: `invalid_phone` / `blocked_number`) → 429 상한(`services/callService.ts`). 발신 직전에도 저장된 번호를 다시 검사한다.
3. `create`는 `status: "planning"`, `version: 0`, 빈 대화록·승인 목록, `provider: this.provider.name`으로 작업을 만들어 저장한다(버전 1). 이어서 `plan()`을 기다리지 않고 실행한 뒤 바로 반환하므로 HTTP 응답은 201과 `planning` 상태다.
4. `plan()`: `brain.createPlan(input)`이 끝나면, 작업이 여전히 `planning`일 때만 `plan`을 채우고 `awaiting_approval`로 전이한다. 실패하면 `error`를 적고 `failed`로 간다. 그사이 취소되었으면 결과를 버린다.
5. 앱은 계획 완료를 HTTP가 아니라 `/v1/stream`의 `task.updated`로 받는다.

## 2. 계획 승인과 발신

1. 앱: `CallsController.approvePlan(id, openingLine?)` → `POST /v1/tasks/:id/approve-plan`. 앱은 수정한 첫 인사말만 `{ plan: { openingLine } }`으로 보낸다. 서버 스키마는 그 밖의 `plan` 필드도 받는다.
2. `approvePlan`: `awaiting_approval`이 아니거나 계획이 없으면 409 `invalid_state`. 다음으로 `assertWithinLimits()` — 진행 중 통화 수가 `maxConcurrentCalls` 이상이면 429 `too_many_active_calls`, 최근 24시간 안에 `startedAt`이 있는 작업 수가 `maxCallsPerDay` 이상이면 429 `daily_limit`. 상한 검사는 생성 시점이 아니라 이 시점에 한다.
3. 계획을 병합하고 `startedAt`을 기록한 뒤 `dialing`으로 전이한다.
4. `openSession(taskId)`가 `AbortController`와 최대 통화 시간 타이머(`maxCallDurationMs`, 만료 시 `hangup` 후 종료)를 만들고 `CallSession`을 돌려준다.
5. `provider.start(session)`. 예외가 나면 `session.end({ error })`로 바로 요약 단계로 넘긴다.
   - 시뮬레이션: 템플릿을 재생하며 `markRinging` → `markConnected` → `appendTranscript` → (승인 단계) `requestApproval` → `end()`.
   - KAT: `POST /group/{groupId}/media-stream/calls`(`Idempotency-Key: taskId`, `streamUrl`, `statusCallbackUrl`, `metadata.taskId`·`token`)로 발신만 요청하고 반환한다. 이후 상태 웹훅과 미디어 스트림이 세션 메서드를 호출한다(`entry-points.md` 「웹훅 처리」).

## 3. 통화 중

- `markRinging`, `markConnected`, `appendTranscript`는 작업이 진행 중 상태(`dialing`/`ringing`/`in_progress`)일 때만 반영된다. `markConnected`는 `connectedAt`을 적는다.
- 대화록 항목은 하나 추가될 때마다 저장되므로, 발화마다 `task.updated`가 나간다.

## 4. 통화 중 승인(코멘트 포함)

1. 제공자가 `session.requestApproval(question)`을 부른다. KAT 경로에서는 OpenAI Realtime이 `request_user_approval` 도구를 호출할 때다(`realtimeBridge.ts`).
2. `CallService.requestApproval`: 작업이 진행 중이 아니거나 세션이 이미 중단됐으면 바로 `{ approved: false, reason: "canceled" }`. 그렇지 않으면 `ApprovalRequest`(`pending`, `expiresAt = now + approvalTimeoutMs`)를 추가해 저장하고, `pendingApprovals`에 resolver와 타이머를 둔 Promise를 반환한다.
3. 앱: `pendingApprovalsProvider`가 대기 중인 승인을 모으고, `ApprovalListener`가 알림을, `ApprovalCard`가 응답 UI를 띄운다. 응답은 `CallsController.decide` → `POST /v1/tasks/:id/approvals/:approvalId` `{ decision: "approve" | "reject", comment? }`. 앱은 코멘트를 다듬어 비어 있으면 보내지 않는다. 서버 스키마의 코멘트 한도는 500자다(`tech.md`).
4. `respondToApproval`: 승인 레코드와 `pendingApprovals` 항목이 모두 있고 `pending`일 때만 처리하며, 아니면 409 `approval_closed`. `resolveApproval`이 타이머를 지우고 `status`·`resolvedAt`·`userComment`를 적어 저장한 뒤 Promise를 `{ approved, comment, reason }`으로 푼다.
5. 제한 시간이 지나면 `expired`/`expired`, 세션이 중단되면 `expired`/`canceled`로 같은 경로를 탄다.
6. KAT 경로에서는 결과가 도구 응답 `{ approved, reason, user_comment, instruction }`으로 Realtime 모델에 돌아간다. `instruction`은 코멘트를 조건으로 따르되 안전·결제·개인정보 정책을 넘지 말라는 지시를 붙인다(`approvalToolInstruction`).

## 5. 종료와 요약

1. `session.end(options)` → `endSession`: 중복 호출을 막고, 타이머를 지우고, `AbortController.abort()`(대기 중인 승인도 `canceled`로 풀림)를 한 뒤, 작업이 진행 중이면 `endedAt`과 `error`를 적고 `summarizing`으로 전이한다.
2. `summarize`: 상대나 에이전트의 발화가 하나도 없고 오류도 없으면, 연결 여부에 따라 오류 문구를 채운다. `brain.summarize(task)`로 `outcome`을 만들고(실패 시 오류만 남김), 「오류가 있고 발화가 없으면」 `failed`, 그 밖에는 `completed`로 전이한다. 발화가 있었다면 오류가 있어도 `completed`다.

## 6. 취소와 삭제

- `cancel`: 종료 상태나 `summarizing`이면 그대로 반환한다. 진행 중이면 `provider.hangup()` 후, `in_progress`였으면 `endSession`으로 요약까지 진행하고 아니면 `canceled`로 끝낸다. `planning`·`awaiting_approval`은 바로 `canceled`.
- `delete`: 종료 상태나 `awaiting_approval`일 때만 허용(아니면 409). 저장소에서 지우고 `task.deleted`를 발행한다. 이 경로는 `persist`를 거치지 않는다.

## 클라이언트 병합 규칙 (`app/lib/features/calls/application/calls_controller.dart`)

`CallsController` 상태는 `Map<String, CallTask>`다.

| 입력 | 처리 |
|---|---|
| 첫 로드 | `/v1/stream` 채널을 열고 `connect()`한 뒤 `GET /v1/tasks` 결과를 `_merge` |
| `snapshot`(WS) 또는 `refresh()` | `_merge`: 스냅샷에 있는 작업만 남기고, 각 작업은 기존 것과 비교해 버전이 큰 쪽 |
| `task.updated`(WS) | 해당 작업만 `_newer`로 교체 |
| HTTP 응답(`create`, `approvePlan`, `cancel`, `decide`) | `_upsert` → `task.updated`와 같은 경로 |
| `task.deleted`(WS) 또는 `delete()` | 맵에서 제거 |

`_newer`는 기존 버전이 **더 클 때만** 기존 것을 남기므로, 버전이 같으면 새로 들어온 것으로 바꾼다. 상태가 아직 없을 때(`current == null`) 도착한 `task.updated`·`task.deleted`는 버려지며, 이어지는 HTTP 목록이나 다음 스냅샷이 메운다. 연결이 끊기면 `LiveChannel`이 최대 30초 간격으로 재연결하고, 서버가 재연결마다 스냅샷을 다시 보내므로 놓친 이벤트가 복구된다.

## JSON 파일 저장 (`server/src/store/taskStore.ts`)

- 경로: `DATA_FILE`(기본 `data/tasks.json`, 작업 디렉터리 기준 상대 경로).
- 형식: `list()` 결과(생성 시각 내림차순) 배열을 들여쓰기 2칸 JSON으로 쓴다. 대화록·승인·결과를 포함한 작업 전체가 들어간다.
- 쓰는 시점: `save` 또는 성공한 `delete`가 300ms 타이머를 건다. 타이머가 이미 있으면 새로 걸지 않으므로, 300ms 안의 변경은 한 번에 기록된다. `flush`는 디렉터리를 만들고 `<path>.tmp`에 쓴 뒤 `rename`으로 바꿔치기하며, 쓰기 작업은 Promise 체인으로 직렬화된다.
- 종료 시 `index.ts`가 `flush()`를 직접 불러 대기 중인 변경을 기록한다. 강제 종료되면 마지막 300ms 안의 변경은 잃을 수 있다.

## 반복 알림 (SPEC-ROUTINE-001)

서버는 반복 정의만 두고, 알림은 앱이 기기에 예약한다.

1. **만들기·고치기**: 업무 탭 [반복 알림 만들기] 또는 비서의 알림 부탁(`reminderDraftFor`, 문장은 서버로 가지 않음) → H06 → `POST /v1/routines`(고치기·멈추기·다시 켜기도 `POST`, 지우기는 `DELETE`). 서버는 검증(`openUrl`은 `checkOpenUrl`) → 직렬화된 사슬 안에서 한도 검사 → `routines.json`에 바로 쓰기(임시 파일 + `rename`) → 성공한 뒤에만 메모리 교체와 `routine.updated`/`routine.deleted` 발행. 쓰기가 실패하면 500이고 메모리·이벤트는 그대로다.
2. **알림 권한**: 첫 저장 뒤 한 번만 목적 안내(CMP-23) → OS 요청 → `routines.notificationAsked` 저장. 거부해도 반복은 남고 안내 줄만 보인다.
3. **맞추기**: 앱 시작(`startRoutines`), 목록을 읽을 때, 앱에서 바꾼 뒤, 실시간 반복 이벤트를 받을 때, 연결이 끊겼다 다시 이어질 때(목록을 새로 읽음), T07을 열 때 `alarmPlanFor(목록, now)` → `NotificationScheduler.replaceAll`. 플랫폼 구현(`AlarmRanges`)은 예약만 지우는 `cancelAllPendingNotifications()` 뒤 반복 계획과 마지막 예약 전화 알림 계획을 모두 다시 건다. 예약 전화 알림만 바꿀 때(`replaceCallNotices`)는 id 10000 이상의 예약된 한 번짜리 알림만 id별로 지우고 다시 건다. 그래서 반복 알림을 건드리지 않고, 이미 떠 있는 알림도 지우지 않는다(SPEC-SCHED-001 sync 감사 1 M1). 멈춘 반복은 계획에 없으므로 예약이 남지 않는다. 앱이 꺼진 동안 다른 기기에서 지운 반복은 다음에 앱을 열 때까지 한 번 더 울릴 수 있다.
4. **울림**: OS가 정한 시각(Android는 부정확 알람이라 늦을 수 있음)에 "{가린 제목} 시간이에요" / "눌러서 바로 열고, 처리는 직접 해 주세요."를 보인다.
5. **누름**: `handleReminderTap`이 payload에서 `routineId`만 읽는다. 목록이 없으면 2초까지 기다리고, 그래도 없거나 그 반복이 지워졌거나 멈췄거나 주소가 없거나 다시 본 주소가 거절이면 열지 않고 T07(`/routines/:id`)을 연다. 아니면 목록의 주소를 `UrlOpener.open`으로 열고, 실패하면 T07과 "정한 곳을 열지 못했어요". 알림으로 앱이 켜졌을 때는 첫 프레임 뒤 `launchPayload`로 같은 처리를 한다.
6. **웹·플러그인 없음**: 예약기는 `unsupported`를 돌려주고 반복 관리만 된다.

## 전화 거는 방식과 자동 진행 (SPEC-AUTOPILOT-001)

서버는 바뀌지 않았다. 앱이 접수 결과와 서버 정보로 판단하고, 만드는 요청은 계획 카드의 [이대로 시작]과 같다.

1. **방식 읽기**: `AppSettings.callStartMode`(키 `callStartMode`). 값이 없으면 `auto`, 모르는 값이면 `confirm`. `confirm`이면 아래 2~4를 건너뛰고 지금 흐름(장소 목록·계획 카드)이다.
2. **부탁 해석 갈래**: 비서 보내기 → 알림 부탁 분기·이름 확인(그대로) → `POST /v1/intake`. 해석이 휴리스틱이면 `serverInfoWithin(ref, 2초)`로 `/v1/config`를 기다린다(그동안 보내기 버튼 막힘, 실패·초과는 "모름"). `autoDialReady(result, server)`가 참이면 `openAssistantDial`(출처 `intake`), 아니면 지금처럼 장소 목록이나 계획 카드다.
3. **장소 갈래**: 장소 선택이 열리면 `currentServerInfo`로 서버 정보 읽기를 시작한다. 첫 자동 검색(`PlaceResults.automatic`)의 결과에 한 번만 `autoPickFor(start, result, server, usedPosition:)`를 부르고, 후보가 있으면 `draftFor` 초안과 주소로 `openAssistantDial`(출처 `place`). 연습 서버·모름·검사 위반이면 목록 그대로다.
4. **카운트다운(SCR-A02)**: 첫 통화면 신뢰 안내 먼저 → 5초 세기(화면 낭독기면 세지 않고 누르기를 기다림, 앱을 벗어나면 멈춘 뒤 다시 세지 않음) → 0초 또는 [지금 걸기]에서 `newCallRequestFor` → `POST /v1/tasks`(`autoStart: true`, 한 번만) → `openTask`. 그 전에 화면이 사라지면 아무것도 보내지 않는다. 실패면 스낵바 뒤 같은 초안의 계획 카드(다시 보내지 않음). [수정]은 계획 카드 또는 장소 목록, [취소]는 비서로.
5. **그 뒤**: 서버의 `autoStart` 경로(계획 승인과 고정 첫인사), 번호 정책 재검사, 통화 중 승인(D-7)은 그대로다.

위 2~4의 화면 이동(`openAssistantDial`, SCR-A02, 장소 선택 화면의 자동 고르기)은 SPEC-CHAT-001에서 아래 대화 흐름으로 바뀌었다. 판단 함수(`autoDialReady`·`autoPickFor`·`newCallRequestFor`)와 `callStartMode`는 그대로 쓴다.

## 대화 속 부탁 흐름 (SPEC-CHAT-001)

서버는 바뀌지 않았다. 대화는 기존 `/v1`(`/v1/intake`, `/v1/config`, `/v1/places/search`, `/v1/tasks`)만 쓴다.

1. **보내기**: 대화 입력줄(글 또는 받아쓰기) → 사용자 말을 기록(`ConversationController.said`) → 입력칸 비움 → 대기 카드가 있으면 `chatCommandFor(문장, 대기 카드)`로 명령을 먼저 본다. 명령이면 그 카드의 `ChatCardHandle.apply`로 넘기고 끝(취소·수정·"걸어"=새 5초 카운트다운·"두 번째 거" 고르기·되묻기). 명령표는 작업을 만들지 않는다.
2. **새 부탁**: 앞 대기 카드는 "앞의 부탁은 걸지 않고 새 부탁으로 넘어갔어요" 요약으로 닫힌다(`moveOn`). 알림 부탁(`reminderDraftFor`)이면 H06, 이름이 없으면 대화 속 이름 양식, 그 뒤 `requestIntakeResult` → 처리 중 줄. 오류는 스낵바가 아니라 비서 말이다.
3. **갈래**: 방식 `auto` + `autoDialReady`(휴리스틱 해석이면 서버 정보를 2초까지 기다림)면 카운트다운 카드, `placeSearchStartFor`가 값을 주면 장소 후보 카드(방식 `auto`면 첫 자동 검색 결과에 한 번 `autoPickFor`, 입력·명령이 있으면 하지 않음), 그 밖은 확인 카드. 대기 카드는 많아야 하나이고 입력줄 바로 위 스크롤 밖 자리에 있다.
4. **카운트다운 카드**: 5초를 세고 입력·마이크·창이 덮음·앱 벗어남이면 멈춘다(멈춘 뒤에는 다시 세지 않음, "걸어"로 새 5초). 화면 낭독기가 꺼짐→켜짐으로 바뀌면 세지 않고 누르기를 기다린다. 다시 그린 카드(`claimFirstPresentation` 거짓)는 멈춘 채 시작한다.
5. **단일 출입구**: 확인 카드의 [이대로 시작], 카운트다운의 0초·[지금 걸기]는 모두 `startCallFromChat`을 지난다 → 첫 통화면 신뢰 안내([확인했어요]로만 확인, 말로는 확인하지 않음) → `beginStart`(보내는 중 표시, 카드마다 한 요청) → `POST /v1/tasks` 한 번 → `finishStart`. 카드 위젯이 사라져도 제어기가 결과를 받아 진행 상태 항목(`ChatTaskStatus`) 하나와 "{이름}에 전화를 시작했어요" 요약을 남긴다. 화면을 옮기지 않는다. 실패는 다시 보내지 않는다: 카운트다운이 실패하면 같은 초안의 확인 카드로 바뀌고, 번호 오류는 확인 카드의 번호 칸, 그 밖은 비서 말, `network`(응답 없음·20초 초과)면 "전화가 걸렸을 수도 있어요. 업무 탭에서 먼저 확인해 주세요"와 작업 목록 한 번 새로 읽기.
6. **진행 상태 카드**: `ChatTaskStatus`의 `taskId`로 작업 목록(실시간 채널)을 읽어 상태 칩을 보인다. [자세히 보기]는 `openTask`. SPEC-CHAT-002부터 통화 글·승인·끊기는 아래 "대화 안 통화 중 진행과 승인"대로 대화 안에서 한다.
7. **저장**: 기록은 `conversationStoreProvider`(기본 `MemoryConversationStore`)에 저장용 네 종류만 `add`된다. 대기 카드·처리 중 줄은 저장되지 않는다. 비서를 닫았다 열어도 남고 앱을 다시 켜면 비어 있다(기기 저장은 SPEC-CHAT-004). SPEC-CHAT-004부터는 아래 "대화 기록 기기 저장"대로 기기에 남는다.

## 대화 기록 기기 저장 (SPEC-CHAT-004)

서버는 바뀌지 않았다. 저장소가 대화 기록의 유일한 원본이고, 제어기는 항목을 하나씩 `add`한다(목록 통째 쓰기 없음).

1. **쓰기**: `ConversationController`가 저장용 네 종류를 `add` → `DeviceConversationStore`가 `appendForStorage`(`sanitizeForStorage`: 13자리 이상 숫자를 `••••`로 가린 뒤 2,000자로 자름 → 항목 1,000개·256KB 상한) → `SharedPreferences` `chatHistory.<localProfileId>`에 `{schemaVersion: 1, profileId, entries}`를 씀. 제어기는 저장소를 다시 읽으므로 보낸 직후의 말풍선도 가린 값이다. 서버로 가는 요청(`/v1/intake`, `POST /v1/tasks`의 `goal`)은 가리지 않는다.
2. **앱 시작**: `main.dart`가 첫 프레임 뒤 `startChatHistory(container)` → `ChatHistory.start` → `purgeOtherProfiles`(지금 ID 밖의 `chatHistory.*` 지움) + `purge(now, chatRetention)` → `chatStoreChangeProvider` 올림.
3. **불러오기**: 제어기 `build`가 보존 기간 지우기 뒤 저장소를 읽는다(깨진 레코드는 빈 대화, 높은 버전 레코드는 숨기고 그동안 새 대화는 메모리에만). 대기 카드는 저장되지 않아 카운트다운은 이어지지 않고, 진행 상태 카드는 `taskId`로 작업 목록을 다시 읽는다. 비서 화면은 첫 프레임 뒤 `load()`로 한 번 더 지운다.
4. **지우기**: 메시지 하나(⋮·길게 누르기·맞춤 동작)·날짜별(서울 날짜 머리줄, 확인 창)·모두(대화 메뉴 또는 설정, 확인 창)는 모두 `ChatHistory`(`remove`·`clearAll`)를 지나 저장소를 바꾼 뒤 `chatStoreChangeProvider`를 올린다. 제어기는 `ref.listen`으로 받아 목록을 다시 읽고, `cleared`(모두 지우기)일 때만 대기 카드와 보내는 중 표시를 비운다. 보내는 중 모두 지우기 뒤 늦게 온 응답은 빈 기록에 진행 상태와 요약만 더한다. 업무·설정·반복 알림·`localProfileId`는 지우지 않는다.
5. **보존 기간 바꾸기**: 설정 "대화 기록" 칸에서 고르면 `setChatRetention`이 `chatRetention`을 바로 저장하고 `ChatHistory.purge`가 바로 지운다.
6. **확장 자리**: `exportAll`/`importAll(archive, {now, retention})`과 사용자 ID로 묶은 레코드는 나중의 계정·서버 저장을 위한 것이고, 지금 부르는 화면은 없다. SPEC-AUTH-001부터 `accounts` 서버에서는 레코드 키가 계정 ID(`chatHistory.<계정 ID>`)이고, 아래 「계정·로그인·탈퇴·번호 확인」의 기기 자료 규칙을 따른다.

## 대화 안 통화 중 진행과 승인 (SPEC-CHAT-002)

서버는 바뀌지 않았다. 실시간 채널의 작업 스냅숏(`transcript`, `approvals`)과 기존 `CallsController.decide`·`cancel`만 쓴다.

1. **대기열**: `chatApprovalQueueProvider`(`shell/chat_approvals.dart`)가 작업 목록에서 대화에서 만든 작업(대화에 `ChatTaskStatus`가 있는 작업)의 대기 중 통화 중 승인을 `chatApprovalQueue`로 줄 세운다(초점 쌍이 먼저). 자리, 말 명령, 알림 띠, 만료 요약이 모두 이 목록 하나를 읽는다.
2. **자리**: 머리 승인이 있으면 "지금 할 일" 자리에 `ChatApprovalCard`(승인 ID 키)가 SPEC-CHAT-001 대기 카드 대신 그려진다. 대기 카드는 제어기에 그대로 있고, 세던 카운트다운은 자리를 떠나 멈추며 그동안 생긴 대기 카드는 첫 표시를 미리 소비한다(카운트다운은 멈춘 채, 장소 후보는 [다시 찾기]로 시작). 승인이 자리에 처음 오면 "승인 요청: {곳} — {질문}"을 단호하게 한 번 알린다.
3. **답하기**: [승인]·[거절]은 조건 칸 값을 담아 `decide`를 한 번 보낸다(보내는 동안 모두 비활성, 409면 카드와 조건 유지·요약 없음). 승인 카드가 있을 때 보낸 문장은 먼저 `chatApprovalCommandFor`로 읽는다: 승인 말(그리고 `spokenApproveGate` 통과)이면 [승인]과 같고 되읽기 줄(메모리만)을 남김, 거절 말이면 [거절], 애매하면 되묻기, 그 밖의 문장은 새 부탁이 아니라 조건 칸 끝에 덧붙임. 성공하면 요약 "승인 요청에 답했어요(승인/거절)"을 남긴다.
4. **만료**: 스냅숏에서 `expired`가 되면 그 승인마다 "승인 요청에 답하지 않아 거절됐어요" 요약을 한 번 남긴다(`Future.microtask`로 미룸). 앱은 `decide`를 보내지 않는다(만료 = 거절은 서버).
5. **통화 글과 끊기**: 통화 중인 대화 작업의 진행 상태 카드 아래 `ChatCallTranscript`가 마지막 3줄과 [전체 보기], [통화 끊기]를 보인다. [통화 끊기]는 확인 창 없이 `cancel`을 한 번 보내고 성공하면 "통화를 끊었어요" 요약. 통화가 끝나면 "통화 글 보기 (N줄)"로 접힌다. "끊어"는 `chatCommandFor(…, liveCall:)`가 버튼 안내만 한다.
6. **알림 띠와 업무 탭**: `ApprovalListener`는 비서가 지금 화면이면 대화 승인의 띠를 띄우지 않고(알린 것으로 치지 않음), 띠마다 승인 ID별 컨트롤러를 두어 비서가 지금 화면이 되면 머리 승인의 띠만 닫는다. 띠의 [답하기]와 업무 탭 "승인 요청"의 통화 중 승인 행은 `openApprovalInChat` → 초점 쌍을 정하고 `openAssistantForApproval`로 비서를 연다(끝난 승인이면 "그 승인 요청은 이미 끝났어요"만).
7. **저장**: 저장되는 것은 요약 넷과 정해진 비서 말, 명령으로 처리된 짧은 사용자 말뿐이다. 통화 글·질문·금액·조건 칸 값·되읽기 줄은 저장하지 않는다.

## 대화 화면의 업무 카드·칩·첨부 (SPEC-CHAT-005)

서버는 바뀌지 않았다.

1. **표시 항목**: `ChatThread`가 저장 항목을 `chatThreadItems`로 바꿔 하루 머리줄·시간 구분선·묶음 말풍선으로 그린다. 시작 요약은 업무 카드 위 비서 말로 놓인다. 새 사용자 말·첨부는 늘 맨 아래로, 그 밖은 맨 아래에 있을 때만 따라가고 아니면 "새 메시지 N".
2. **업무 카드**: `ChatTaskStatus` 항목은 등록부 `taskStatus(context, entry, ChatTaskActions)`로 `ChatTaskStatusCard`가 된다. 카드는 작업 스냅숏에서 `chatTaskCardOf(task, now)`를 만들어 통화 중 파형·지난 시간(1초 시계)·카드 안 통화 글 창, 승인 대기의 테두리와 [승인하러 가기](`goToApproval` → 초점 쌍 + 자리 승인 카드의 키보드 초점), 끝난 뒤 결과 표지·통화 시간·[다시 걸기](`redial` → 대화 제어기 `openConfirm`, 요청 없음)·결과 말풍선(서버 요약, 화면 가림)을 보인다. 이 화면에서 끝나지 않은 상태로 본 업무가 끝나면 비서 화면이 공손한 알림을 한 번 낸다.
3. **칩**: 비서 말풍선·결과 말풍선·카드 안 통화 글 줄은 `chatEntitySourceProvider`에 구간을 묻고(CHAT-005 때는 빈 목록, SPEC-SRV-001부터 서버 구간), 업무 카드의 번호는 자기 글 전체를 구간으로 넘긴다. `KolbiLinkedText`가 `chatEntitiesFor`로 다듬은 구간만 칩으로 그리고, 누르면 칩 시트 → [복사](구간 값) 또는 [콜비에게 이 번호로 전화 부탁](`PlanDraft(goal: '', phoneNumber: value)` 확인 카드, 요청 없음). 자유 글 구간은 SPEC-SRV-001의 서버 AI 추출에서 온다.
4. **첨부**: [+] → `AttachmentPicker`(고르기 창) → `AttachmentFileStore`에 `{항목 ID}-…` 이름으로 복사(플러그인 임시 사본은 지움) → 입력 막대 위 미리보기 줄 → 보내기 → 저장 항목 `UserAttachment`(메타데이터만)와 오른쪽 첨부 말풍선. 파일 정리(폴더 500MB 넘음, 지운 항목의 파일)와 보내기는 저장소의 한 줄에서 차례로 돈다. 서버로는 아무것도 가지 않는다.
5. **연결 시트**: SPEC-INTG-001부터 연결 화면과 같은 `ConnectionsList`를 보인다. 위치 줄은 권한을 묻지 않고 읽은 상태만 보인다(CHAT-005의 `ChatLocationPort`는 SPEC-INTG-001 sync 감사 1차 뒤 쓰지 않아 지움).

## 모델 계층·중복 없는 생성·서버 새 필드 (SPEC-SRV-001)

1. **글 작업**: 해석·계획·요약·개체·관련성은 `AiBrain` → `ModelRouter.run(task, …)`이 `AI_ROUTE_<TASK>`의 제공자를 차례로 부른다. 시도마다 제한 시간, 작업 전체 예산이 있고 실패는 종류만 로그에 남긴다. 모두 실패하면 `HeuristicBrain`으로 내려가고, 키가 하나도 없으면 조립이 처음부터 `HeuristicBrain`이다. 모델은 번호를 가린 글만 받는다(`maskPhoneNumbers`).
2. **해석**: `/v1/intake` → `draftIntake`가 해석 새 필드를 만든다. 모델 값은 있을 때만 쓰고 서비스가 기본값을 채운다(`targetKind: unknown`, `nearby: false`, `callAt`은 `usableCallAt`이 확인한 값만, 비지 않은 걸 시각이면 `callAtRequested: true`). `entities`는 번호 구간(규칙) + 모델이 말한 시각·금액의 위치. 앱은 `intake_target` 기능이 있을 때 걸 시각 → 안내와 확인 카드(또는 자동 고르기 없는 장소 후보), 번호 없는 사람 → 번호를 묻는 확인 카드, 아니면 지금 갈래. 해석 구간은 `ChatIntakeEntities`(화면 메모리)에만 두어 사용자 말풍선의 칩이 된다.
3. **장소**: 자동 고르기가 남아 있으면 앱이 `search(judgeFirst: true)`를 보내고, 서버가 첫 걸 수 있는 곳의 이름·분류·주소만 관련성 작업에 넘겨 `firstRelevance`를 붙인다(3초 예산, 실패는 `unknown`). `autoPickFor`는 `relevant`일 때만 고른다.
4. **만들기**: 대화 출입구가 `features`에 `idempotency`가 있으면 새 키를 붙여 `POST /v1/tasks`를 보낸다. 서버는 키 찾기와 만들기를 한 동기 구간에서 하고(같은 키·같은 본문 → 200 + `idempotent-replayed: true`, 다른 본문 → 422), 키·지문은 업무 내부 필드로 저장된다(24시간, 응답에 없음). 네트워크 오류면 앱이 같은 요청 객체를 한 번 다시 보내고, 그래도 실패하면 "전화가 걸렸을 수도 있어요"와 목록 새로 읽기. 조건은 `conditions`로 따로 가고 옛 서버용 `goal` 꼬리는 서버가 같을 때만 뗀다.
5. **자동 시작**: `autoStart` 업무는 규칙 계획을 바로 넣고 저장을 끝까지 쓴 뒤 건다(OD-4 (A)). AI 계획은 뒤에서 만들어 통화 지시문을 만들기 전이면 `steps` 등만 바꾼다. 지시문에는 `# Today` 줄(서울)과 조건이 실린다. KAT 시작 요청의 `Idempotency-Key`는 `task.id`.
6. **승인**: 통화 모델의 `request_user_approval` 인자 `kind`·`amountWon`·`options`를 `checkApprovalDetails`가 필드마다 검사해 승인에 저장한다. 앱 승인 카드는 `amountWon`으로 "{금액}까지만" 칩, `options`로 조건 칩을 만들고, 돈 종류면 말·글 "승인"에 `needsButton` 안내 줄만 낸다(결정 0개).
7. **끝**: `failed`로 끝나면 `failureCode`를 남기고(KAT 상태 순서, 시뮬레이터 끝 번호 `0486`·`0487`·`0488`), 앱 업무 카드가 `failureReasonText`로 이유 줄을 보인다. AI 요약에는 `outcome.entities`, 대화가 오간 통화는 요약 뒤 `entities` 작업 한 번으로 통화 글 줄마다 `entities`가 붙고 한 번 더 저장된다. 앱 `chatEntitySourceProvider`가 이 구간만 칩으로 넘긴다.

## 예약 전화와 사람 상대 (SPEC-SCHED-001)

1. **해석**: `/v1/intake`가 `callAt`·`callAtRequested`·`targetKind`와 사람 상대면 `contactQueries`(`contactQueriesFor` 한 규칙)를 준다.
2. **사람 상대의 번호**: 번호가 없으면 앱이 기기 연락처를 본다. 권한을 묻지 않았으면 허락 시트 → OS 창, 거부·웹·오류면 번호 묻기. 읽은 연락처는 `matchContacts(contactQueries, contacts)`로 메모리에서 맞추고 버린다. 하나면 번호를 채운 확인 카드, 여럿이면 고르기 카드, 없으면 번호 묻기. 서버로는 고른 번호 하나만 간다.
3. **예약 모드**: 걸 시각 신호가 있고 서버가 `scheduled_calls`를 알리면 확인 카드(또는 자동 고르기 없는 장소 후보 → 고른 뒤 확인 카드)가 예약 모드로 열린다. [예약하기]는 `chat_call_start.dart`를 지나 `POST /v1/tasks`에 `callAt`(서울 `+09:00` ISO)·`targetKind`를 싣고 `autoStart`는 싣지 않는다. 응답이 `scheduled`가 아니면 그 업무를 취소한다. 옛 서버면 SRV-001의 안내 뒤 지금 걸기 카드다.
4. **서버 만들기**: 번호 검사 → `validCallAt`(1분~30일) → 걸지 않은 예약 20개 확인 → `scheduled` 저장 → `flushStore` → 201. 같은 `Idempotency-Key`면 처음 업무를 다시 준다.
5. **기다림**: 앱은 대화 업무 카드에 "예약됨 · {시각}에 걸 예정", 업무 탭 "예정" 묶음을 보이고, `ScheduledCallAlarms`가 이른 8개의 정보 알림(id 10000부터)을 기기에 건다. [시간 바꾸기]는 `POST /v1/tasks/:id/reschedule`, [취소]는 기존 취소(둘 다 저장을 끝까지 쓴 뒤 응답).
6. **거는 시각**: `ScheduleRunner`가 15초마다 `scheduledIds()`를 이른 순으로 보고 `fireScheduled(id)`를 부른다. 아직이면 그대로, 10분 넘게 늦었으면 `failed`·`missed`, 자리(통화 중 + `starting`)가 없으면 다음 확인으로, 하루 한도를 넘으면 `failed`·`schedule_blocked`, 아니면 `starting`에 넣고 `planning`으로 옮겨 지금의 자동 시작(빠른 계획 → 저장 → 발신)으로 건다. 그 뒤 시작에 실패하면 `failSchedule`(`schedule_blocked`와 이유), 종료 중 503이면 `scheduled`로 되돌린다.
7. **끝**: 통화가 끝나면 지금처럼 요약과 업무 카드. 사람 상대 통화는 사람용 첫 말과 `# Who this is` 지시로 말을 전하기만 한다.

## 연결 서비스와 바쁜 시간 (SPEC-INTG-001)

1. **연결**: 내 정보 → 연결 앱 · 스킬(또는 대화 [+] 시트)의 `ConnectionsList`가 저장 값과 OS 권한 상태만 읽어 줄마다 상태를 보인다(권한 질문·네트워크 없음). 캘린더 [연결]은 동의 시트(판 1을 기기에 기록) → 기기는 OS 권한 창, Google은 `google_sign_in` 로그인과 `calendar.events.owned` 권한. 토큰은 기기에만 있다.
2. **새 업체 통화**: 대화·계획 카드·업무 화면이 `createWithOneResend`를 부르기 전에 `busyTimesFor`가 한 번 계산한다. 검토 모드·사람 상대·`busy_times` 없는 서버·스위치 꺼짐·연결된 캘린더 없음이면 null. 아니면 걸 시각부터 14일 일정을 2초 안에 읽어 `busyRangesFor`로 시작·끝만(30개) 남긴다. 실패·시간 초과면 구간 없이 만든다.
3. **서버 만들기**: 같은 키 찾기 → `busyTimesShapeOk`(틀리면 400 `invalid_busy_times`, 앱은 구간 없이 새 키로 한 번 더) → `keepBusyTimes`(걸 시각 전에 끝난 것·15일 뒤 것을 조용히 버림) → 업무 저장(내부 필드, 응답에는 없음) → 로그 `{taskId, busyCount}`.
4. **통화**: `buildAgentInstructions`가 만드는 시각에 아직 끝나지 않은 구간으로 `# User is unavailable (Asia/Seoul)` 칸을 붙인다. 상대에게는 그 시간이 어렵다고만 말하고, 다른 시각이 없으면 `request_user_approval`로 묻는다.
5. **지우기**: `persist`가 저장할 때마다 끝난 상태면 구간을 모두, 아니면 끝난 구간을 지운다(재시작 복구 포함). `reschedule`은 구간을 지운다.
6. **통화 뒤 일정**: 결과의 [캘린더에 추가] → 서버 AI `outcome.appointment`로 만든 미리 보기(넣을 곳·겹침) → [추가]가 고른 캘린더에 한 번 넣는다. 같은 업무는 다시 넣지 않는다. [캘린더에 추가]는 연결된 캘린더가 있을 때만 보이고, 기존 [캘린더 파일 보내기](`.ics`)는 그대로다.
7. **지도**: 장소 상세·후보 카드의 [지도에서 보기] → `mapLinkFor`(고른 지도 앱, 카카오 장소면 id 링크) → `UrlOpener`, 열리지 않으면 Google 지도 웹 링크.

## 내 메일 찾기 (SPEC-INTG-002)

1. **판단**: 대화 문장 → `POST /v1/intake`(`features`에 `mail_read`가 있으면 `mailConnected`를 함께) → `mail_lookup`과 `mailQuery`. 연결이 없으면 `answer` + `mailNotConnected`라 [연결하기] 카드만 보인다.
2. **검색(기기)**: `runMailLookup`이 `clampMailQuery` 뒤 연결한 메일함(Gmail API, Microsoft Graph)을 기기 토큰으로 함께 찾는다. 일부 계정이 실패하면 성공한 결과로 진행하고 카드에 한 줄씩 알린다. 0통이면 서버를 부르지 않는다.
3. **읽기(서버)**: `prepareMailBatch`(최신 5통, 통당 4,000자, 합 16,000자, 가림) → `POST /v1/mail/read` → `checkMailRead` → 하루 한도 → 메일을 데이터 줄로 실은 모델 호출 → `shapeMailReading`. 저장 없음, 로그는 수치만.
4. **결과**: 대화 기록 `MailLookupResult`(본문 없음)와 카드 하나. [캘린더에 추가] → `openCalendarAddSheetFor`의 미리 보기 → [추가]가 고른 캘린더에 넣는다.
5. **다음 문장**: `history`에는 `mailHistoryLine` 한 줄(역할 `mail`)만 가고, 서버가 번호·링크 꼴을 다시 지운다. 메일 결과만으로는 아무것도 시작하지 않는다.

## 대화 첫 칸, 결과와 후속 행동 (SPEC-CHAT-003)

1. **첫 화면**: 앱을 열면 셸의 첫 갈래 `/`가 대화 칸(`AssistantScreen`)이다. 대화가 비어 있으면 `ChatWelcome`(서울 날짜·인사)과 요청 상자(최근 장소·예시), 이름이 없으면 이름 안내. 연습 서버면 위 막대 왼쪽 "연습 서버" 알약. 옛 `/assistant` 주소는 넘김이고 채울 문장은 `chatRequestsOf(router)`로 온다.
2. **고정 띠**: 업무 목록·대화 승인 대기열 → `chatPinnedStatus`(승인 대기·진행 중·예정) → 할 일이 있을 때만 위 막대 아래 띠. 누르면 하나면 그 업무, 여럿이면 목록 시트 → `showTaskInChat`(승인 대기면 초점 승인, 대화에 카드가 있으면 스크롤·강조, 없으면 상세). 예약 통화 알림 누름도 같은 길이며, 꺼진 앱이면 대화 기록(동기)에 카드가 있을 때 목록을 기다리지 않는다.
3. **다른 곳에서 만든 업무**: 업무 화면 직접 만들기·계획 카드 [이대로 시작] → `recordTaskInChat` → 대화 기록에 업무 카드 항목(업무 ID·상대 이름). 다른 칸에 있는 동안 대화 업무가 끝나면 `trackChatResults` → 대화 탭 점과 "새 결과 N".
4. **요약과 후속 행동(서버)**: 통화가 끝나면 요약 모델이 결과와 함께 `nextActions`(최대 3개)를 고른다 → `aiBrain.ts`가 `sanitizeNextActions`로 항목마다 검사(종류·글 길이·전화번호 가림·`followUp` 범위·결과 조건, `set_reminder`는 반복 일정 필수) → 업무 `outcome.nextActions` → 로그는 종류별 개수만 → `task.updated` 이벤트·`GET /v1/tasks/:id`. 규칙 해석기(키 없음)는 내지 않는다.
5. **결과 블록과 칩(앱)**: 업무 카드 아래 `task_result_block.dart`가 약속·알아낸 내용 3줄 + "+N개 더"(누르면 상세)·해야 할 일을 그리고, `followUpChipsFor(task)`가 `nextActions`와 실행 조건만으로 칩을 고른다(없으면 구조 대체: 캘린더·공유). 결과 글과 `nextActions`는 대화 기록에 저장하지 않고 업무에서 그때그때 읽는다.
6. **칩 실행**: 캘린더 → 연결이 있으면 INTG-001 미리 보기 `openCalendarAddSheet` → [추가] → 요약 `calendarAdded`·칩 "캘린더에 넣음", 없으면 [캘린더 연결하기]·[일정 파일 받기] 시트. 조건 바꿔 다시 → 확인 카드(`ConfirmPrompt.editGoal`, 바로 걸지 않음). 알림 → "지금 할 일" 자리의 양식 카드(`RoutineForm`, 서버 일정으로 채움) → [저장] → `POST /v1/routines` → 대화 기록 `ChatRoutine{routineId, title}` → 알림 카드(반복 목록에서 일정·다음 알림·켜짐을 읽음, 스위치는 `pause`·`resume`). 공유 → `buildShareText`(카드 번호 가림, 업체만 "전화 {번호}" 줄, 다른 번호 꼴 가림) → 운영체제 공유 시트(첫 번만 안내 줄, `chat.shareNoticeSeen`). 지도 → 상대 이름 검색 링크(`openTargetInMap`).
7. **가림**: 루트 Navigator의 시트·대화 상자·통화 화면이나 다른 칸이 대화 칸을 가리면 `RootCoverObserver` → `isRouteShown`이 거짓 → 카운트다운 틱·말 승인 2초 타이머·장소 자동 고르기가 바로 멈춘다.

## 부탁의 목적 판단과 대화 안 알아보기 (SPEC-INTENT-001)

1. **보내기(앱)**: 사용자 문장 → 정확한 기기 명령(`exactChatCommandFor`: 취소·걸어·끊어)이면 바로 처리. 아니면 `features`에 `intent`가 있는 서버에 `intakeContextFor`(말풍선 글 6개·300자, 지금 카드 종류·장소 후보·답 후보 이름, 업무 5개)를 실어 `requestIntakeResult` → `POST /v1/intake`. 옛 서버·네트워크 오류는 지금 흐름과 기기 대체 규칙.
2. **해석(서버)**: `parseIntakeContext`(꼴이 틀린 필드는 뺌, 글은 번호 가림) → 해석 모델 한 번이 전화 초안과 함께 `intent`·확신도·되묻기·`lookupQuery` 등을 돌려줌 → `resolveIntent`가 필드마다 검사(`tasks`의 사람 이름이 든 `lookupQuery`는 `null`). 키가 없거나 모델이 모두 실패하면 `heuristicIntent`(`call` 0.7 또는 `unclear` 0, `intentSource` `heuristic`·`fallback`).
3. **갈래(앱)**: `routeFor`가 `CallRoute`(확인 카드, `llm`이고 0.7 이상일 때만 자동 진행 가능), `AskRoute`(되묻는 줄과 칩), `LookupRoute`(0.6 이상), `ReminderRoute`(양식), `CardActionRoute`(그 카드의 명령, `start`는 카운트다운까지), `TaskRoute`(업무 카드 또는 목록 시트), `ChitchatRoute`, `NoAiRoute`(AI 없음·AI 실패 줄) 가운데 하나를 고름. 되묻기·AI 없음 줄은 화면 메모리에만 두고 다음 해석 요청의 `history` 끝에 붙인다.
4. **알아보기(앱 → 서버)**: "찾는 중이에요"(10초 뒤 "조금 더 걸리고 있어요")와 [그만 찾기] → `requestLookup` → `POST /v1/lookup {query: lookupQuery 또는 지금 문장, kind}`(이 경로만 50초). [그만 찾기]·제한 시간이면 요청을 끊는다.
5. **알아보기(서버)**: `LookupService.lookup` → 서울 날짜의 시작 수가 `LOOKUP_DAILY_LIMIT` 이상이면 제공자 없이 `limitReached` → 아니면 수를 올리고(끊겨도 되돌리지 않음) 번호를 가린 300자 `query` → 검색 모델(가린 한 문장 + `KR`·`Asia/Seoul`, 최대 3회, 실패하면 다음 제공자) → 정리 모델(검색 답 글·번호 붙인 출처, 실패하면 다음 정리 모델, 검색은 다시 안 함) → `shapeLookupAnswer`(인용 메타데이터의 `https` 출처만, 출처 있는 번호만, 칩 세 종류). 응답 쪽 `close`가 `writableFinished` 전에 오면 `AbortSignal`로 멈추고, 받지 못한 검색 수는 3회로 추정해 로그에 숫자만 남긴다. 예산 40초를 넘거나 모두 실패하면 503 `lookup_failed`.
6. **답 블록(앱)**: `LookupResult` → 대화 기록 항목 `LookupAnswer`(저장 때 카드 번호 가림·출처 URL의 `utm_` 값 지움, 다시 켜도 그려짐) → `LookupAnswerBlock`(답·후보 줄과 첫 출처·출처 셋까지 링크·[출처 N곳 더]·안내 줄·칩). 칩: [전화로 물어보기]·[예약 전화]는 번호가 있으면 확인 카드, 없으면 그 이름으로 장소 찾기(카운트다운·자동 고르기 없음), [지도]는 지도 앱. "첫 번째 치과에 전화해 줘"는 해석의 `candidateIndex`로 같은 길.
7. **연습 서버**: `LOOKUP_PRACTICE_FAKE=true`(`simulated`만)면 `practiceLookupSteps()`가 네트워크 없이 고정 가짜 답을 내고 `features`에 `lookup`이 생겨, AI 없음 줄에도 [검색으로 알아보기]가 보인다.

## 통화 중 지시·승인 중 문장·첨부 읽기 (SPEC-SRV-002)

1. **통화 중 문장(앱)**: 대화에서 건 통화가 진행 중이면 `pendingFor`가 `pending.card`(부탁 카드가 없으면 `inCall`)와 `pending.call`(업무 ID·상대 이름)을 실어 `POST /v1/intake`. 서버가 `call_guidance`로 판단하면 `routeFor(..., inCall: true)` → `CallGuidanceRoute` → 화면 메모리 노트 "통화에 이렇게 전할까요? “…”" + [통화에 전하기]·[새 부탁으로]. 부탁 카드·멈춘 카운트다운은 닫지 않는다. AI가 없으면 통화 맥락의 문장은 `unclear`다.
2. **지시 전달(앱 → 서버 → 통화)**: [통화에 전하기] → `requestGuidance` → `POST /v1/tasks/:id/guidance` → `addGuidance`(가림 → 세션 5개 → `CallSession.onGuidance`) → Realtime 다리가 열려 있으면 `conversation.item.create`(system, `GUIDANCE_FRAME` + JSON 문자열) `sent`, 열리기 전이면 큐 `queued`(열릴 때 `session.update` 다음), 닫혔으면 `dropped`(409). `response.create`는 보내지 않는다. 통화 글에 "요청자 지시: …" 줄. 앱은 `sent`면 저장되는 한 줄 "통화에 전했어요", `queued`면 메모리 줄 "통화가 연결되면 전할게요", 409·429·네트워크는 정해진 실패 문장.
3. **승인 카드 위 문장**: `deviceApprovalCommandFor`(정해진 승인 말·정확한 취소·끊기)는 기기에서 끝. 그 밖은 `features`에 `approval_reply`가 있으면 `pending.card: approval` + 승인 내용을 실은 `pending.call`로 해석 → 서버 허용 표(`approval_reply`는 승인 카드만, 첨부·빈 글의 승인·거절은 `other`) → 앱이 답이 온 때의 카드 값으로 `approvalReplyActionFor` → 승인·거절은 `decide(via: ai)`(조건 글 없음), 조건은 조건 칸, 질문은 `reply` 말풍선, 그 밖은 버튼 안내. 기다리는 동안 두 번째 문장은 "앞 문장을 확인하고 있어요". 서버에 보낸 문장과 노트는 화면 메모리에만 둔다. 옛 서버·AI 없음은 조건 칸.
4. **첨부 읽기(앱)**: 보낸 첨부는 먼저 기기에 저장 → `attachment_read`가 있고 `attachmentReadPlan`이 고른 항목(그림 4·PDF 1·합 12MB, 앞 바이트 판정, 정지 GIF)이 있으면 첫 동의 시트(값은 `core/chat/attachment_read_consent.dart`) → "첨부를 읽는 중이에요"+[그만 읽기] → `requestAttachmentRead` → `POST /v1/attachments/read`(45초).
5. **첨부 읽기(서버)**: `checkAttachments` → `VisionService.read`(서울 날짜의 시작 수가 `ATTACHMENT_DAILY_LIMIT` 이상이면 제공자 없이 `limitReached` → 제공자 차례, 시도 20초·예산 35초, PDF를 4xx로 거절하면 다음 제공자) → `shapeAttachmentRead`(가림·번호 검사·자르기). 원본은 요청 본문으로만 나가고 서버에 저장되지 않는다. 로그는 숫자와 종류만.
6. **읽은 뒤(앱)**: 결과를 대화 기록 `AttachmentReading`(번호·카드 번호 가림)으로 저장하고 `AttachmentReadingBlock`을 그림. 승인 카드가 있으면 첨부 해석은 늘 버튼 안내. 없으면 `attachmentNotes`·`attachmentPhones`·`fromAttachment`(+ `history`의 `[첨부]` 줄)로 `/v1/intake`. 서버는 빈 글 첨부의 전화·업무 바꾸기·카드 동작·통화 지시를 `unclear`로, 번호는 글 → 지난 통화 → 첨부 번호가 정확히 하나일 때(`phoneSource: "attachment"`). 실패·한도·[그만 읽기]면 정해진 한 줄(저장)과 문장만 보통 해석.
7. **첨부 흐름 관문(앱)**: `_callFlow` 안 한 곳에서 `attachmentFlowFor`(저장된 기록의 최근 6개 창에 `AttachmentReading`이 있고 그 뒤 `started`·`cancelled` 요약이 없으면 켜짐, 계산할 수 없으면 켜짐)를 보고, 켜져 있으면 카운트다운 없음, 장소 카드 `autoPick: false`, `CardActionRoute`의 `start`·`pick`은 안내만, 확인·장소·계획 카드에 "첨부 내용으로 만든 부탁이에요" 표지(`PlanDraft.fromAttachment`).
8. **연습 서버**: `ATTACHMENT_PRACTICE_FAKE=true`(`simulated`만)면 `practiceVisionModels()`가 네트워크 없이 고정 결과를 내고 `features`에 `attachment_read`가 생긴다.

## 지시문 읽기와 조립 (SPEC-PROMPT-001)

1. **기동**: `index.ts`가 `loadConfig()` 바로 뒤 `startPromptSet`으로 `server/prompts/*.md` 14개(있으면 `PROMPTS_DIR`의 같은 이름 파일이 대신)를 읽는다. 머리·주석·빈칸·예약 칸 머리·금지 꼴·크기·첫 말 AI 밝힘을 검사하고, 하나라도 틀리면 `<파일>: <이유>` 줄을 로그에 남기고 exit 1. 통과하면 "Prompts loaded"(파일별 판 표시, `override`, `fixed8`, `set8`, 글은 없음). 묶음은 동결되어 다시 읽지 않는다.
2. **JSON 작업(해석·계획·요약·개체·관련성·알아보기·첨부 읽기)**: `composeSystemPrompt` = 튜닝 본문 → 출력 계약 → 안전 블록(상수). 모델 라우터는 성공·실패 로그에 `prompt: <id>@<version>#<hash8>`만 남기고, 업무가 있으면 `CallService`가 `promptTags.plan`·`summary`에 적는다.
3. **통화 지시문**: `composeAgentInstructions` = 통화 본문(빈칸 `{{requesterName}}`·`{{languageName}}`, 값은 한 번 치환·정규화) → 데이터 칸(`# Today` … `# Done when` … `# Plan`, 칸 머리처럼 보이는 값 줄은 `- `를 붙임) → 안전 블록(S1~S8, 사람 상대면 P1). 계획의 첫 말이 AI를 밝히지 않으면 첫 말 파일 줄로 바꾸고 `openingLineReplaced`와 로그를 남긴다(모델 계획·늦게 온 AI 계획·앱이 고친 첫 말 모두). `promptTags.call`은 `callPromptTag`, Realtime 다리는 "Realtime socket open" 로그에 판 표시만.
4. **응답**: `publicTask`는 `promptTags`·`openingLineReplaced`를 빼고 내보낸다. 업무 `plan.doneWhen`(선택)은 통화 지시문의 `# Done when` 칸과 요약 입력에 쓰이고 응답에도 실린다.
5. **평가**: `npm --prefix server run eval -- --prompts <폴더>`는 같은 검증을 거친 다른 묶음으로 채점하고, `call` 작업은 `simulateCall`(통화 AI와 상대 텍스트 모델) → `gradeCall`로 회차마다 채점한다. 기록 폴더 이름의 `set8`로 판이 섞이지 않는다.

## 계정·로그인·탈퇴·번호 확인 (SPEC-AUTH-001)

`AUTH_MODE=static` 서버에는 아래 흐름이 없다(주인은 늘 `owner`, 앱은 지금처럼 바로 들어감). `accounts` 서버만 해당한다.

1. **로그인**: 앱 `POST /v1/auth/challenge`(제공자) → 일회 값 → 기기 SDK(카카오·Apple·Google)가 ID 토큰을 받음 → `POST /v1/auth/login` → 서버가 서명(JWKS)·`iss`·`aud`·`exp`·발급 10분·`nonce`·이미 쓴 토큰을 확인 → (제공자, `sub`)로 계정을 찾거나 만든다. 이메일·번호가 같아도 계정을 합치지 않는다. 응답의 접근 토큰(30분)·갱신 토큰(쓰지 않고 90일이면 만료)은 저장소에 해시만 남고, 앱은 보안 저장소에만 둔다. 이 기기의 옛 갱신 토큰을 함께 보내면 그 로그인을 폐기한다. 연습 서버의 `FAKE_LOGIN`은 `{"provider":"fake","practiceUser":"A"}`처럼 고른 연습 사용자로 들어간다.
2. **동의·번호·이름**: 응답의 다음 단계에 따라 `AuthStage`가 `consent` → (`phone`) → `name` → `ready`로 간다. 동의는 `{termsVersion, privacyVersion, over14: true}`이고, 판이 다르면 409 `consent_outdated`. 동의하지 않은 계정은 마지막 로그인 24시간 뒤 탈퇴와 같은 길로 지운다. 번호 확인 단계는 서버에 문자 발송기가 있을 때만 보이고 [나중에 할게요]로 넘길 수 있다(계정별로 기억).
3. **요청마다**: `ApiClient`가 접근 토큰을 머리글로 보낸다. 401이면 `SessionTokenProvider`가 갱신을 한 번 하고 원래 요청을 한 번 다시 보낸다. 갱신은 앞 쌍을 무효로 하고, 무효가 된 갱신 토큰이 다시 오면 뒤에 쓰인 쌍이 없을 때만 다시 주고, 쓰인 쌍이 있으면 그 로그인의 토큰을 모두 폐기한다. 통신 실패는 로그인 만료로 다루지 않는다.
4. **기록의 주인**: 작업·실행·반복·이벤트·멱등 키·`intake`의 지난 통화·예약·복구·청소·증거 파일이 모두 `userId`로 걸러진다. 남의 기록은 없는 기록과 같은 404다. 실시간 연결은 주인 것만 받고, 연결에 쓴 접근 토큰의 원래 만료 시각이나 로그아웃·폐기·탈퇴에 4401로 닫힌다. 하루 한도는 사용자별·서버 전체를 함께 보고 데이터베이스 `usage`에 서울 날짜로 센다.
5. **번호 확인**: `POST /v1/account/phone/start`(010 번호, E.164로 저장) → 6자리 인증번호 문자(HMAC으로 저장, 3분, 5번 틀리면 버림) → `POST /v1/account/phone/verify`. 한도: 번호당 하루 5번·1분에 1번, 계정당 5번, IP당 100번, 서버 전체 500번(넘으면 429). 발송이 실패하면 502 `sms_failed`. 확인되면 같은 번호를 확인해 둔 다른 계정의 번호는 미확인으로 돌아가고 기록은 옮기지 않는다. `accounts` + 실제 전화에서는 확인된 번호가 없으면 통화 시작·예약이 403 `phone_verification_required`이고, 회신 번호는 확인된 번호로 자동으로 채운다(다른 번호를 보내면 400 `callback_not_verified`). 연습 서버는 입력한 번호를 그대로 쓴다.
6. **로그아웃·계정 전환**: 기기 대화 기록은 지우지 않고 숨긴다(`DeviceAccounts`). 다른 계정이 로그인하면 앞 계정의 자료는 있다는 사실까지 보이지 않는다. 숨긴 기록은 사용자가 지우기로 했을 때, 그 계정의 보존 기간이 지났을 때, 서버가 탈퇴를 알렸을 때만 지운다. 첨부 읽기 동의도 계정별이다.
7. **탈퇴**: `POST /v1/account/withdraw` `{confirm: true, hangUp}` → 진행 중인 통화가 있는데 `hangUp`이 거짓이면 아무것도 바꾸지 않고 409 `call_in_progress` → 계정 잠금 → 예약 취소·통화 끊기 → 요약·실행이 멈추기를 기다림 → 서버 자료 삭제(지운 사용자의 늦은 저장은 거부, 오늘 사용량은 HMAC 값으로 옮김) → 열린 연결 닫기 → 응답 `{}` 또는 `{manualRevoke: ["apple"]}`(Apple 폐기용 토큰이 없어 사용자가 직접 끊어야 할 때). 그 뒤 서버가 카카오 연결 끊기와 Apple 토큰 폐기를 부르고, 실패하면 최대 7일 다시 시도한다. 서버가 중간에 꺼지면 다시 켤 때 이어서 끝낸다. 앱은 탈퇴한 계정의 기기 자료만 지운다.
8. **제공자 알림**: `POST /webhooks/apple`·`/webhooks/kakao/account`가 알림을 확인하고 알림 번호와 탈퇴 시작을 저장한 뒤 성공으로 답한다. 알림으로 시작한 탈퇴는 그 제공자에게 폐기·연결 끊기를 부르지 않는다(소유자 결정 2026-12-17).
9. **옮기기**: `static`에서 쓰던 기록은 `accounts`로 바꿔도 아무 사용자에게도 저절로 가지 않는다. 운영자가 `npm run move-records`로 한 계정에 옮기며, 증거 파일도 복사한다.

## 재시작 복구 (`CallService.recoverInterruptedTasks`)

기동 시 한 번, 저장소의 모든 작업을 훑는다.

- 종료 상태와 `awaiting_approval`은 그대로 둔다. 승인 대기 작업은 재시작 뒤에도 승인해 발신할 수 있다.
- SPEC-SCHED-001부터 `scheduled`도 그대로 두고(늦은 창은 실행기가 판단), `callAt`이 있고 발신 전(`startedAt` 없음)인 `planning`·`awaiting_approval` 업무는 `scheduled`로 되돌린다.
- 나머지(`planning`, `dialing`, `ringing`, `in_progress`, `summarizing`)는 `failed`로 바꾸고 `"서버가 재시작되어 작업이 중단되었습니다."`를 적으며, `endedAt`이 없으면 채우고, `pending` 승인은 `expired`로 바꾼 뒤 저장한다.
- 메모리에만 있던 세션·승인 Promise·KAT 통화 매핑은 복구하지 않는다. KAT 쪽 실제 통화가 재시작 후 어떻게 끝나는지는 미확인이다.

---

Generated by /moai project on 2026-11-20; based on repository state at commit c95953f. Updated by /moai sync on 2026-11-29 for SPEC-ROUTINE-001 (reminder routines flow; state at 36d8f33). Updated by /moai sync on 2026-11-29 for SPEC-AUTOPILOT-001 (call start mode and countdown flow; state at 6aa880d). Updated by /moai sync on 2026-11-29 for SPEC-CHAT-001 (chat request flow; state at 6edb151). Updated by /moai sync on 2026-11-30 for SPEC-CHAT-004 (chat history on device; state at 1d0e01f). Updated by /moai sync on 2026-11-30 for SPEC-CHAT-002 (in-chat approvals, call text and hang-up; state at 8026b9e). Updated by /moai sync on 2026-12-01 for SPEC-CHAT-005 (task card, entity chips, attachments and connections sheet flow; state at c56319d). Updated by /moai sync on 2026-12-02 for SPEC-SCHED-001 (scheduled state, schedule runner, contacts flow; state at d069bc2). Updated by /moai sync on 2026-12-03 for SPEC-INTG-001 (connections, busy times on task creation and in the call instructions, calendar add, map links; state at 70cee21). Updated by /moai sync on 2026-12-03 for SPEC-CHAT-003 (chat first tab, pinned status, nextActions, result block and follow-up chips, reminder cards; state at 0be63fb). Updated by /moai sync on 2026-12-04 for SPEC-INTENT-001 (intent routing with context, lookup two steps, abort and daily limit, answer block storage; state at 2b59266). Updated by /moai sync on 2026-12-05 for SPEC-SRV-002 (in-call guidance to the Realtime session, approval sentences through the server with the device gate, attachment reading and the attachment-flow gate; state at f1347c3). Updated by /moai sync on 2026-12-05 for SPEC-PROMPT-001 (prompt load and compose flow; state at 0da8322). Updated by /moai sync on 2026-12-16 for SPEC-INTG-002 (mail lookup flow; state at f8b5894). Updated by /moai sync on 2026-12-26 for SPEC-AUTH-001 (login, consent, token refresh, per-user records, phone check, device data per account, withdrawal and provider notices, record moving; state at 1d29e70).
