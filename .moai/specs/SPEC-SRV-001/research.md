# SPEC-SRV-001 조사 기록

base `3e75e5c`(main, `Merge pull request #11 from Jason8117/feat/SPEC-CHAT-002`). 작업 트리 `wt-srv-001`(브랜치 `feat/SPEC-SRV-001`). 아래 줄 번호는 모두 이 커밋에서 파일을 직접 읽어 맞췄다. `server/.env`는 읽지 않았다. 시험은 돌리지 않았다(기준선 숫자는 SPEC-CHAT-005 `progress.md` §E의 기록이며 run M1에서 다시 잰다).

## R1. 모델 호출의 지금 모양

| 사실 | 위치 |
|---|---|
| 해석기 인터페이스는 `CallBrain` 하나, `name: "openai" \| "heuristic"`, `createPlan`·`summarize`·선택 `draftIntake` | `server/src/brain/types.ts:4-13` |
| OpenAI 호출은 SDK 없이 `fetch("https://api.openai.com/v1/chat/completions")`, `response_format: json_object` | `server/src/brain/openaiBrain.ts:212-252`(`:215`) |
| 제한 시간: 계획·요약 30초, 해석 15초(앱 20초보다 짧게) | `openaiBrain.ts:95-98` |
| 실패 종류(`timeout`·`http_status`·`invalid_json`·`schema_mismatch`·`empty_content`·`network`)만 로그, 글은 남기지 않음 | `openaiBrain.ts:109-112`, `:194-208`, `:210-211` |
| 어떤 실패든 규칙 해석기로 내려감(`this.fallback = new HeuristicBrain()`) | `openaiBrain.ts:130`, `:153`, `:167`, `:188` |
| 해석 스키마: `targetName`·`goal`·`conditions`(≤5)·`context`·`placeQuery`(관대하게) — 전화번호 칸 없음 | `openaiBrain.ts:74-93` |
| 요약은 `referenceTime`·`timezone: Asia/Seoul`을 넣고 약속 시각은 오프셋 있는 ISO만 남김 | `openaiBrain.ts:32-71`, `:170-192` |
| 해석기 고르기: 키가 있으면 `OpenAiBrain(OPENAI_API_KEY, OPENAI_MODEL)`, 아니면 규칙 | `server/src/container.ts:41-44` |
| 기본 모델 `gpt-4.1-mini`, 실시간 `gpt-realtime`, 목소리 `marin` | `server/src/config.ts:32-34` |
| `llm`은 키 유무로만 정함 | `config.ts:58`, `:98` |
| 규칙 해석기: 시나리오 틀 계획, "<이름>에게 전화" 이름 규칙, 검증되지 않은 요약 | `server/src/brain/heuristicBrain.ts:22-85` |
| 서비스는 `draftIntake`가 없는 해석기용으로 규칙 해석기를 따로 가짐 | `server/src/services/callService.ts:83`, `:279-281` |
| 새 의존 없음: `package.json` 의존은 fastify·cors·formbody·websocket·ws·zod | `server/package.json` |

판단: 세 제공자를 `fetch`로 부르면 지금 시험 방식(`vi.stubGlobal("fetch", …)`, `openaiBrain.test.ts`)이 그대로 쓰인다(OD-8).

## R2. 업무 만들기와 다시 보내기

| 사실 | 위치 |
|---|---|
| `POST /v1/tasks`는 본문 검사 뒤 `calls.create` 한 번, 201 | `server/src/http/app.ts:192-197` |
| `CreateTaskBody`: targetName·phoneNumber·goal·context·language·requesterName·callbackNumber·autoStart. `conditions` 없음 | `server/src/http/schemas.ts:6-16` |
| `create`는 종료 중 검사 → 번호 규칙 → 저장 → 계획(기다리지 않음) | `callService.ts:240-264` |
| 저장은 JSON 파일에 원자적으로(임시 파일 + 이름 바꾸기), 300ms 모아 쓰기, 불러올 때 검사 없이 그대로 | `server/src/store/taskStore.ts:67-69`, `:91`, `:97-107` |
| KAT에는 이미 `Idempotency-Key: task.id`를 보냄(업체 쪽 중복 방지) | `server/src/providers/kat/katProvider.ts:136-139` |
| 앱 요청 제한 20초, 시간 초과·연결 오류는 `ApiException('network')` | `packages/kolbi_core/lib/src/network/api_client.dart:39`, `:66-74` |
| `ApiClient.post`는 머리 정보를 더 받을 수 없음 | `api_client.dart:41-52` |
| 대화 출입구: 응답이 없으면 "걸렸을 수도" 줄, 목록 한 번 읽기, 다시 보내지 않음 | `app/lib/features/calls/presentation/chat/chat_call_start.dart:13`, `:21-62` |
| 계획 카드의 시작도 `.create(`를 부름(대화 밖) | `app/lib/features/calls/presentation/plan_card_screen.dart:81-104` |
| 대화 폴더 안 `.create(`는 `chat_call_start.dart` 하나라는 시험 | `app/test/chat_test.dart:806-816` |
| 응답 없음 시험(요청 1번, "걸렸을 수도", 목록 +1) | `app/test/chat_test.dart:1053-1075`, `app/test/chat_countdown_test.dart:904-925` |
| 계획 카드는 네트워크 오류에 "걸렸을 수도"가 아니라 "서버에 연결할 수 없어요. 설정에서 서버 주소를 확인해 주세요." 스낵바를 띄우고 카드를 남김(0.1.1의 `:254` 설명은 틀렸음, 감사 1회차 S8) | `app/test/plan_card_test.dart:249-256`, 문장 `api_client.dart:17` |
| 가짜 저장소의 `createError`는 매 `create`마다 던짐(첫 요청만 실패를 만들 수 없음) | `app/test/support/fakes.dart:92`, `:98` |
| 가짜 저장소 `create(NewCallRequest)`는 요청 객체를 기록 | `app/test/support/fakes.dart:89-101` |
| 가짜 서버 정보는 `realCalls: false, brain: 'heuristic'`뿐(새 필드 없음) | `app/test/support/fakes.dart:146` |

| 저장 모아 쓰기 300ms, `flush()`는 기다릴 수 있음 | `server/src/store/taskStore.ts:40`, `:91`, `:120` |
| 재시작 복구는 `awaiting_approval`을 그대로 두고, 진행 중이던 통화만 끊거나 중단 처리 | `callService.ts:118-135` |

판단: 앱의 다시 보내기를 서버 `features`의 `idempotency`로만 켜면, 새 필드가 없는 가짜 서버 정보를 쓰는 기존 시험은 바뀌지 않는다. 키는 `NewCallRequest`의 필드로 실어 `toJson` 밖에서 머리 정보로 보내면 가짜 저장소의 메서드 꼴도 그대로다.

## R3. 통화 지시문과 조건

| 사실 | 위치 |
|---|---|
| 지시문에 날짜·시각이 없음. 칸: 상대, 목표, 나눌 정보, 계획, 규칙 1~7 | `server/src/brain/prompts.ts:13-56` |
| 지시문은 미디어가 붙을 때 그때의 업무로 만들어짐 | `callService.ts:490`, `server/src/providers/realtimeBridge.ts:75-77` |
| 계획 입력에 조건·날짜 없음 | `openaiBrain.ts:158-168`, 프롬프트 `prompts.ts:58-61` |
| 앱은 조건을 `goal` 끝에 `\n조건: a / b`로 붙임 | `packages/kolbi_core/lib/src/models/intake_models.dart:101-103`, 사용처 `autopilot.dart:207`, `confirm_card.dart:67`, `plan_card_screen.dart:51` |
| zod 객체는 모르는 키를 버림(옛 서버가 `conditions`를 무시) | `schemas.ts:6`(`z.object`, `.strict()` 아님) |
| 계획 카드 시험이 `toJson` 전체를 비교 | `app/test/plan_card_test.dart:181-189` |

## R4. 해석과 장소

| 사실 | 위치 |
|---|---|
| 해석 후처리의 유일한 주인: 가리기 → 해석 → 지어낸 번호 지우기 → 이름 확인 → 번호(글·기록) | `callService.ts:271-320` |
| 번호 찾기 규칙과 가리기 | `server/src/domain/intake.ts:11`, `:31`, `:44-53` |
| AI가 검색어를 안 주면 문장 규칙으로 메움 | `callService.ts:302-303`, `server/src/domain/placeQuery.ts:105-120` |
| 응답에 `targetKind`·`nearby`·`callAt` 없음 | `server/src/domain/types.ts:150-158` |
| 앱 해석 결과 모델 | `intake_models.dart:70-99` |
| 비서 분기: 자동이면 카운트다운, 번호 없으면 장소, 아니면 확인 카드 | `app/lib/features/assistant/assistant_screen.dart:635-688`(`:661`, `:675`) |
| 앱 장소 검색어: 서버 값 → 이름 → 문장 규칙, `nearby`는 앱 낱말 규칙 | `packages/kolbi_core/lib/src/places/place_intent.dart:169-180`, `:183-210`, `:223-247` |
| 자동 고르기 규칙 0~7과 지역 낱말 표 | `packages/kolbi_core/lib/src/autopilot/autopilot.dart:82-146`, `:153-196` |
| 연습 서버 판정 `provider == simulated && !realCalls` | `autopilot.dart:48-51` |
| 장소 후보 카드가 첫 자동 검색 뒤 `autoPickFor` 부름 | `app/lib/features/places/chat/place_candidates_card.dart:105-123` |
| 장소 검색 경로는 저장·로그 없이 돌려주기만 | `app.ts:205-213`, `schemas.ts:25-33` |
| 장소 모듈은 brain·services·store를 가져오지 못함(구조 시험) | `server/src/architecture.test.ts:74-108` |
| 앱 장소 저장소: `query`·`near`만 보냄 | `packages/kolbi_core/lib/src/data/places_repository.dart:14-23` |
| 장소 결과 모델: `source`·`places`뿐 | `packages/kolbi_core/lib/src/models/place_models.dart:72-94` |

판단: 관련성 판단은 장소 모듈 밖(HTTP 경로의 선택 의존, 컨테이너가 연결)에 둬야 구조 시험을 지킨다.

## R5. 승인

| 사실 | 위치 |
|---|---|
| 승인 도구는 `question` 하나 | `realtimeBridge.ts:18-31` |
| 인자 해석 `ApprovalToolArgs = {question}` | `server/src/providers/realtimeEvents.ts:68-69` |
| 질문이 없으면 "진행해도 될까요?" | `realtimeBridge.ts:50`, `:126-128` |
| `CallSession.requestApproval(question)` | `server/src/providers/types.ts:60-64` |
| 서비스가 승인 기록을 만듦(모든 제공자 공통) | `callService.ts:508`, `:519-547` |
| 승인 모델: id·question·status·requestedAt·resolvedAt·expiresAt·userComment | `server/src/domain/types.ts:43-52` |
| 실시간 다리가 `brain/`을 가져오지 못함(구조 시험) | `architecture.test.ts:38-55` |
| 실시간 다리 시험이 `requestApproval`을 인자 하나로 불렀는지 봄 | `server/src/providers/realtimeBridge.test.ts:155-181`, `:277-280` |
| 시뮬레이터 승인 질문(예약금·약정·수수료) | `server/src/domain/scenario.ts:33`, `:40`, `:47`, `simulatedProvider.ts:77-86` |
| 앱 금액 읽기와 칩 | `packages/kolbi_core/lib/src/chat/chat_approval.dart:192-290`, `app/lib/features/calls/presentation/chat/chat_approval_card.dart:46-47`, `:111-118` |
| 고정 빠른 답과 `leadingQuickReply` 한 자리 | `app/lib/features/calls/presentation/widgets/approval_card.dart:44-45`, `:228-238`, `packages/kolbi_core/lib/src/approval_comment.dart:10` |
| 말 승인 관문 | `chat_approval.dart:163-190`, 사용처 `assistant_screen.dart:368-386` |
| 금액 칩 시험 | `app/test/chat_approval_test.dart:1286-1320`, `:1906`, `packages/kolbi_core/test/chat_approval_rules_test.dart:317-370` |

판단: 금액 검사·조건 말 정리는 서비스(`requestApproval`)에 두면 제공자에 상관없이 한 곳이고 구조 시험도 지킨다. 다리는 인자를 읽어 넘기기만 한다. 세부가 없을 때 인자 하나로 부르면 다리 시험이 그대로다.

## R6. 개체 구간

| 사실 | 위치 |
|---|---|
| 앱 개체 모델 `ChatEntity{kind(phone/time/amount), start, end, value}`와 다듬기 | `packages/kolbi_core/lib/src/chat/chat_entities.dart:7-54` |
| 원천은 비어 있음, SRV-001을 기다린다는 표지 | `app/lib/shell/chat_cards.dart:315-322` |
| 원천을 쓰는 곳: 통화 글 줄(원문), 결과 말풍선(화면 가림 뒤 글) | `app/lib/features/calls/presentation/chat/task_status_card.dart:202-205`, `:240-253`, `app/lib/features/assistant/chat_thread.dart:293` |
| 화면 가림은 13자리 이상 숫자만 `••••`로 바꿔 길이가 달라짐 | `packages/kolbi_core/lib/src/chat/chat_retention.dart:52-89` |
| 원천을 바꿔 끼우는 시험이 이미 있음 | `app/test/chat_task_card_test.dart:423`, `:495` |
| 서버 통화 글 줄 모델: id·speaker·text·at | `server/src/domain/types.ts:16-21` |

판단: JS 문자열과 Dart 문자열은 둘 다 UTF-16 단위라 서버가 준 위치를 그대로 쓸 수 있다. 가린 글은 원문과 달라 정확히 같은 글일 때만 구간을 주면 안전하다.

## R7. 서버 정보

| 사실 | 위치 |
|---|---|
| `/v1/config`: provider·brain·realCalls | `app.ts:182-186` |
| 그 값을 통째로 비교하는 시험 셋 | `server/src/http/app.test.ts:455-491` |
| 앱 `ServerInfo` | `packages/kolbi_core/lib/src/models/call_models.dart:350-365` |
| 설정 화면이 `brain == 'openai'`만 "AI 계획"으로 읽음 | `app/lib/features/settings/settings_screen.dart:84` |

## R8. 실패 이유

| 사실 | 위치 |
|---|---|
| 업무에 `error` 문장만 있음 | `server/src/domain/types.ts:103` |
| `EndOptions`는 `error`뿐 | `server/src/providers/types.ts:40-43` |
| 재시작 중단, 종료 중 끊기 | `callService.ts:164-170`, `:221-227` |
| 걸기 실패 | `callService.ts:342-346` |
| 받았지만 대화 없음 / 연결 안 됨 | `callService.ts:597-613`(`:602-606`) |
| 음성 AI 실패 | `realtimeBridge.ts:105-111`, `:209-216`, `:253-267` |
| KAT 실패 문장 표 | `katProvider.ts:70-76` |
| 미디어 인증 실패 | `katProvider.ts:370-376` |
| 앱 업무 카드 모델과 실패 틀 문장 | `packages/kolbi_core/lib/src/chat/chat_layout.dart:173-262`(`:256-260`) |

## R9. KAT 상태 순서 (확인 필요)

`handleStatusWebhook`(`katProvider.ts:228-279`)은 `media_stream.call.completed`·`failed`에서 **먼저** 미디어가 붙었는지를 보고(`:260`), 붙지 않았으면 상태와 상관없이 "상대가 전화를 받았지만 음성 스트림이 연결되지 않아…" 문장으로 끝낸다(`:261-265`). 실패 상태 표(`:271-273`)는 미디어가 붙은 뒤에만 닿는다. 시험도 실패 상태 다섯은 미디어를 붙인 뒤에만 확인한다(`katProvider.test.ts:455-466`), 붙기 전 `completed`는 미디어 문장을 기대한다(`:441-445`).

받지 않은 전화(통화 중·안 받음·거절)는 미디어가 붙지 않으므로, KAT가 이때도 `media_stream.call.failed`를 보낸다면 사용자는 통화 중인데도 터널 확인 문장을 본다. 이것은 코드를 읽어 세운 가설이다. KAT가 받지 않은 전화에 어떤 `type`을 보내는지는 이 저장소에서 확인하지 못했고 실제 통화로 재현하지 않았다. 새 순서에서 "받은 뒤"는 `connectedAt`으로 판단하는데, 미디어가 붙지 않은 통화에서 `connectedAt`을 쓰는 길은 KAT의 `media_stream.call.answered`·`in-progress` 알림(`katProvider.ts:254-257` → `markConnected`, `callService.ts:495-499`)뿐이다. KAT가 받은 전화에 이 알림을 보내는지도 확인하지 못했다(감사 2회차 S-2). 그래서 받지 않은 `completed`+미디어 없음의 문장은 터널 단서를 남긴 꼴로 둔다(design §8.2). REQ-022는 순서를 바꾸고(실패 상태 먼저, 미디어 문장은 받은 뒤에만), 붙기 전 `completed`의 기존 시험(`:441-445`)은 받은 적이 있을 때만 미디어 문장이라는 조건으로 바뀐다(`plan.md` §D).

## R10. 기존 시험 기준선(기록에서 옮김, run에서 다시 잼)

SPEC-CHAT-005 `progress.md` §E(같은 main 상태): 서버 `Test Files 23 passed (23)`, `Tests 469 passed (469)`; `kolbi_core` `+323`; `kolbi_ui` `+92`; 앱 `+441`(CHAT-005 HISTORY 0.1.8). 이 SPEC은 이 숫자를 직접 재지 않았다.

## R11. 확인하지 못한 것

- Anthropic·Gemini 응답의 JSON 꼴이 계획한 파서와 맞는지(실제 호출은 소유자 `--live` 평가에서). 요청 꼴은 각 공식 문서 기준으로 run M1에서 다시 확인한다.
- `@fastify/cors`가 `Idempotency-Key`를 기본으로 허용하는지(설정이 `methods`만 정함, `app.ts:136-141`). run M2에서 웹 앱으로 사전 요청을 확인하고, 막히면 `allowedHeaders`에 더한다.
- KAT의 받지 않은 전화 알림 모양(R9).
- KAT가 상대가 받은 전화에 `media_stream.call.answered` 또는 `in-progress` 알림을 보내는지(R9, 감사 2회차 S-2). 터널 점검 단서(`media_failed`)가 이 알림에 기댄다. 병합 뒤 실제 통화로 확인한다(`plan.md` R2·R13, spec §5 소유자 확인 사항). 확인 전까지는 받지 않은 `completed` 문장에 터널 단서를 남긴다.
- KAT가 미디어 소켓을 여는 시점(상대가 받은 뒤인지 울리기 전인지). 지금 코드는 미디어 시작 때 `markConnected`와 다리 생성을 함께 한다(`katProvider.ts:384-395`). 받은 뒤라는 가정이 틀리면 OD-4 (A)의 AI 계획은 통화에 거의 쓰이지 않는다(통화는 규칙 계획으로 안전하게 진행). 병합 뒤 실제 통화로 확인한다(`plan.md` R2·R13).
- 통화 글 줄 수와 개체 호출 비용의 실제 크기.

## R12. 바뀌는 기존 시험 대조(감사 1회차 M1, 0.1.2)

서버 `src/**/*.test.ts`에서 `toEqual`·`toStrictEqual`·`toHaveBeenCalledWith`·`Object.keys(…).toEqual`과 `/v1/config`·`/v1/intake` 단언을 grep해 새 응답 모양과 대조했다. 결과는 `plan.md` §D.1 표다. 요점:

| 단언 | 위치 | 판단 |
|---|---|---|
| `/v1/config` 전체 `toEqual` | `app.test.ts:455-491`, `places.test.ts:285-289`, `routines.test.ts:320` | 바뀜(`intakeRoute`·`mode`·`features`) |
| 해석 응답 키 목록 | `app.test.ts:699` | 바뀜(새 키 여섯). `:700` `draft` 키는 그대로 |
| 해석 입력 JSON | `openaiBrain.test.ts:287` | 바뀜(`now`·`timezone`) |
| 해석기 결과 `toEqual` | `openaiBrain.test.ts:311`, `:522`, `heuristicBrain.test.ts:120` | 해석기가 모델이 준 새 필드만 내고 기본값을 서비스가 채우면 그대로 |
| 로그 `op` | `openaiBrain.test.ts:106`·`:143`·`:174`·`:189`·`:247`·`:258`·`:344`·`:363`·`:497` | 작업 이름을 `summarize`로 두면 그대로 |
| `session.end` 인자 | `katProvider.test.ts:444`·`:465`·`:528`, `realtimeBridge.test.ts:204`·`:224` | 바뀜(`failureCode`) |
| 지시문 비교 | `callService.test.ts:167` | 시계 주입으로 바뀜 |
| 요약 결과 `toEqual` | `openaiBrain.test.ts:404` | 구간 없으면 `entities` 키를 안 붙이면 그대로 |

시험을 실행해 확인한 것은 아니다(단언문과 요구 모양의 대조). run M1 첫 단계에서 기준선을 재고, 표 밖의 단언이 깨지면 멈추고 보고한다.

시뮬레이터 실패 번호 겹침(0.1.1 R11의 미확인 항목)은 닫았다: 장소 번호 끝 네 자리는 `1000 + hash % 9000`(`simulatedPlaceSearch.ts:24-25`)이라 `0486`~`0488`과 겹치지 않는다.
