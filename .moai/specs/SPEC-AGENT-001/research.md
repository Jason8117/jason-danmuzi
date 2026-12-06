# SPEC-AGENT-001 조사 기록

판 0.1.2(2026-12-06, 계획 감사 2차 반영). base `c4b6a8e`(main, PROMPT-001 PR #18 병합 직후), 작업 트리 HEAD `47dbddd`. 코드 주장은 이 작업 트리(`wt-agent-001`)에서 grep·읽기로 확인했다. 서버·평가·시험은 돌리지 않았다(작업 트리에 `server/node_modules`가 없어 `npm test`가 `vitest: command not found`로 멈춤, 기준값은 run 첫 확인 plan §F에서 잰다). 0.1.1에서 다시 연 곳은 R7, 0.1.2에서 다시 연 곳은 R8에 따로 적었다.

## R1. 실행 단위와 승인(서버)

| 위치 | 사실 | 계획에 준 영향 |
|---|---|---|
| `server/src/domain/types.ts:5-16` | `TaskStatus`는 통화 생애뿐(`scheduled`·`planning`·`awaiting_approval`·`dialing`·`ringing`·`in_progress`·`summarizing`·`completed`·`failed`·`canceled`) | 단계·도구 상태를 여기에 섞으면 통화 상태 기계와 앱 단계 계산이 흔들림 → 실행을 따로 둠(REQ-001) |
| `types.ts:157-199` | `CallTask`에 도구·단계·등급 개념 없음, 내부 필드(`idempotencyKey`·`busyTimes`·`promptTags`·`openingLineReplaced`)는 `publicTask`가 지움(`server/src/http/app.ts:73-83`) | 실행의 내부 필드도 같은 방식으로 지움(`publicRun`) |
| `types.ts:60-93` | `ApprovalRequest{id, question, status, requestedAt, resolvedAt, expiresAt, userComment, kind?, amountWon?, options?}`, `ApprovalKind` 여섯, `ApprovalDecision{approved, comment?, reason}` | 등급은 `kind`에서 결정적으로 정할 수 있음(REQ-019) |
| `server/src/domain/realtimeTools.ts:8`, `:10-35` | `APPROVAL_TOOL_KINDS`와 `request_user_approval` 도구(인자 `question`·`kind` 필수, `amountWon`·`options` 선택) | 지금 서버가 만드는 승인에는 늘 `kind`가 있음. `kind` 없음은 옛 자료·다른 경로 대비(D-D) |
| `realtimeTools.ts:52-74` | 승인 결과 도구 출력에 "Never exceed system safety rules…" 고정 문장 | 실행 단계 확인은 실시간 모델과 무관(통화 밖), 통화 안 승인은 그대로 |
| `server/src/services/callService.ts:946-981` | `requestApproval`: 진행 중 통화가 아니면 즉시 `canceled` 거절, 승인 요청 저장, `approvalTimeoutMs` 뒤 `expired` | 실행의 R2·R3 확인도 같은 꼴(대기 맵 + 타이머 + 만료 = 거절)로 만들되 실행 서비스 안에 둠 |
| `callService.ts:983-1012` | `resolveApproval`: 코멘트가 있으면 통화 글에 시스템 줄로 넣음 | 실행 확인에는 코멘트를 받지 않음 |
| `callService.ts:653-668` | `respondToApproval`: 닫힌 승인이면 409 `approval_closed` | 실행 확인도 같은 409 꼴(`confirm_closed`) |
| `callService.ts:637-651` | `cancel(id)`: 끝났거나 요약 중이면 그대로, 통화 중이면 `provider.hangup(id)` 뒤 연결된 통화는 요약(`endSession`), 아니면 `finishWithoutCall(task, "canceled")` | 실행 취소 때 이 경로를 그대로 부름(D-C). 새 끊기 경로 없음 |
| `callService.ts:801-802`(주석) | 자동 시작 실패는 `autoStartBlocked`로 남고 업무는 `awaiting_approval`에 머묾 | 실행이 끝없이 기다리지 않게 통화 시작 시간 초과를 둠(REQ-018, `AGENT_CALL_START_TIMEOUT_SEC`) |
| `server/src/config.ts:83` | `APPROVAL_TIMEOUT_SEC` 기본 90 | 통화 밖 확인은 사용자가 곧바로 보지 못할 수 있어 별도 값 10분(REQ-004) |
| `server/src/http/schemas.ts:94-126` | `ApprovalDecisionBody`는 `via`(`button`·`spoken`·`ai`)를 선택값으로 받고 `via: "ai"`면 코멘트를 막지만 `transform`(`:118-124`)이 `via`를 버림 | 통화 승인이 `via`를 선택값으로 둔 것은 옛 앱 호환 때문. 새 경로 `/v1/runs`에는 옛 클라이언트가 없으므로 `via`를 필수로 하고 서비스까지 넘김(REQ-006, 감사 F-1) |
| `schemas.ts:7-28` | `CreateTaskBody`: `targetName`·`phoneNumber`(32자)·`goal`·`conditions`·`autoStart` 등 | `phone.call` 확인 뒤 같은 꼴로 통화 업무를 만듦. 번호는 출처 세 곳에서만(design §2.6) |
| `server/src/domain/approvalDetails.ts:68-80` | `checkApprovalDetails`: 금액은 질문 글에 실제로 쓰인 경우만 남김 | R3 확인 카드의 금액은 단계 인자(구조화 값)에서만 |
| `server/src/config.ts:29` | `DATA_FILE` 기본 `data/tasks.json`, 반복은 옆 `routines.json`(`:159-161`) | 실행은 같은 폴더 `runs.json`, 증거는 `evidence/<runId>/`(REQ-001·013) |
| `server/src/store/taskStore.ts:66-185` | `JsonFileTaskStore`: 디바운스·임시 파일 + 이름 바꾸기 원자 쓰기. 보존 기한·지우기 일정 없음(`grep -nE "prune|retention|TTL"` 0) | 실행 저장소는 같은 원자 쓰기 방식을 재사용하고 보존 기한과 `idle_timeout`만 더함(REQ-014) |
| `server/src/domain/approvalComment.ts:2`, `:33` | `SENSITIVE_PLACEHOLDER = "[민감정보 삭제]"`, `maskSensitiveDigits`: 숫자 사이 공백 하나·하이픈 하나까지 한 덩어리, 하이픈 전화번호 꼴(`0\d{1,2}-\d{3,4}-\d{4}`)은 남기고 13자리 이상 조각을 가림 | 서버 가림은 새 정규식을 만들지 않고 이 함수를 재사용(감사 F-13) |
| `server/src/domain/intent.ts:107` | `maskUntrusted = (text) => maskSensitiveDigits(maskPhoneNumbers(text))` | 기록 글 가림도 같은 조합(`mask.ts`) |
| `server/src/places/placeSearch.ts`, `server/src/http/app.ts:349` | 서버 장소 검색 포트 `PlaceSearch`와 `POST /v1/places/search` | `phone.call`의 `place` 출처는 이 포트로 서버가 찾음. 결과는 저장·로그하지 않음(에픽 D-8) |

## R2. 앱의 승인·종류·의도 처리

| 위치 | 사실 | 영향 |
|---|---|---|
| `packages/kolbi_core/lib/src/models/call_models.dart:149-179` | `ApprovalKind`, 모르는 문자열은 `unrecognized`, `needsButton` = `payment`·`fee`·`contract`·`unrecognized` | R3 = 지금 버튼만 받는 범위로 맞춤(OD-2 결정) |
| `packages/kolbi_core/lib/src/chat/chat_approval.dart:137-150`(`:145`) | `spokenApproveGate`: `kind != null && kind.needsButton`일 때만 버튼 요구. `kind`가 없으면 말 승인 허용 | 소유자 결정 D-D로 `kind` 없음도 버튼만(PR②) |
| `packages/kolbi_core/test/chat_approval_rules_test.dart:253-276`, `:328-338` | "spokenApproveGate (design.md §5.2)" 표 시험은 `kind`를 넘기지 않고 `allowed` 등을 기대. "other kinds and no kind keep the old rule"은 `null`에 `allowed`를 기대 | D-D로 뒤 시험은 반드시 바뀌고, 앞 시험은 `kind`를 받는 방식에 따라 바뀔 수 있음(acceptance AC-019b) |
| `app/lib/features/assistant/assistant_screen.dart:621`, `:737` | `spokenApproveGate` 호출 자리 | `kind` 없음 처리를 바꿀 때 호출 쪽 영향 확인 |
| `packages/kolbi_core/lib/src/kinds/task_kind.dart:30-47`, `:60-66` | 모르는 `kind`는 `UnknownTaskKind`("알 수 없는 작업", 단계 없음). 값이 없으면 `call` | 실행을 `/v1/tasks`에 섞으면 옛 앱 목록에 "알 수 없는 작업"이 생김 → `/v1/runs`로 분리 |
| `call_models.dart:493-494` | 앱 `CallTask.kind`는 서버가 보낸 값(없으면 `call`). 서버 `CallTask`에는 `kind` 필드 없음 | 이번 SPEC은 `kind`를 보내지 않음 |
| `packages/kolbi_core/lib/src/models/intake_models.dart:49-87` | `ChatIntent.parse`: 모르는 값은 `unclear` | 새 의도 `task`를 옛 앱에 보내면 `CallChoiceRoute`로 감 → 맥락 `agentRuns: true`가 있을 때만(REQ-021) |
| `intake_models.dart:235`, `:281-283`, `:340-342` | 의도 응답의 `contactQueries`(연락처에서 찾을 이름)를 앱이 받음 | 연락처는 기기에서 찾는다는 기존 흐름 |
| `packages/kolbi_core/lib/src/contacts/contact_match.dart:1-30` | `DeviceContact`(메모리에서만), `ContactCandidate(displayName, phone)` | `phone.call`의 `contact` 출처는 앱이 이 매칭으로 번호를 찾아 확인 요청에 실음(design §2.6) |
| `app/lib/features/assistant/intent_router.dart:198-240` | 의도별 길(`CallRoute`·`LookupRoute`·`ReminderRoute`…`unclear` → `CallChoiceRoute`) | 앱의 `task` 길(`RunRoute`)을 여기에 더함 |
| `packages/kolbi_core/lib/src/data/calls_repository.dart:178-191` | 실시간 이벤트 `snapshot`·`task.updated`·`task.deleted` 말고는 `null`(무시). 스냅샷은 `tasks`만 읽음 | `run.*` 이벤트와 스냅샷 `runs` 키를 더해도 옛 앱은 무시(REQ-020) |
| `server/src/events/eventBus.ts:9-14` | 이벤트 꼴 `task.*`, `routine.*`(주석 "old apps ignore unknown types") | 같은 방식으로 `run.*` 더함 |
| `packages/kolbi_core/lib/src/chat/chat_retention.dart:11-47` | `ChatRetention` 7·30·90일·지울 때까지(기본 30), 항목 1000개·글 2000자·기록 256KB, `maskForStorage`(`:42-47`, 숫자 사이 공백·`-`·`.`·`/` 등 여러 구분자를 허용해 13자리 이상을 `••••`) | 서버와 앱의 가림은 구분자·자리표시가 다름 → 공유 시험 표로 같은 구간과 차이를 고정(AC-012c, 감사 F-12) |
| `packages/kolbi_core/lib/src/chat/chat_entries.dart:28-420` | 저장 항목은 `StoredChatEntry`의 하위 꼴 | 실행 카드는 새 저장 항목 하나(`ChatRun`)로 |
| `packages/kolbi_ui/lib/src/widgets/` | `chat_card.dart`·`status_chip.dart`·`step_timeline.dart`·`outcome_card.dart` 등 | 실행 카드·등급 칩은 이 부품을 재사용(D-14) |
| `app/lib/features/calls/presentation/widgets/approval_card.dart`, `.../chat/chat_approval_card.dart` | 통화 승인 카드와 대화 감싸기 | R2·R3 확인 카드는 같은 모양을 따르되 통화 승인 카드는 고치지 않음 |

## R3. 의도·지시문·평가(PROMPT-001 이후)

| 위치 | 사실 | 영향 |
|---|---|---|
| `server/src/domain/intent.ts:9-24` | `INTENTS` 13개(`call`…`call_hangup`) | `task` 하나 더함(PR②) |
| `intent.ts:298-330`, `:362-372` | `resolveIntent(raw, context)`가 결정적 허용 표 `intentAllowed(intent, cardAction, context)`(`:362`, 내보내지 않는 함수)로 거르고, 허용 밖이면 `unclear`·확신도 0. 서버 설정은 받지 않음 | 서버가 해석 전에 맥락 `agentRuns`를 기능 값으로 덮어써 순수 함수 서명을 유지(감사 F-14) |
| `server/src/brain/promptSafety.ts:10-19`, `:23`, `:53`, `:131`, `:179`, `:248`, `:304` | `JSON_PROMPT_IDS` 8개, `SAFETY_HEADING`, `CONTRACTS`·`SAFETY` 표, `RESERVED_HEADINGS`, `FORBIDDEN_TUNING_PATTERNS`, `fixedText()`(모든 JSON 지시문의 계약·안전 포함) | `agent-plan`·`agent-result`를 같은 표에 더함. `fixedText()`가 바뀌므로 `fixed8`·`set8`이 모든 작업에서 바뀜(G-7). 기존 작업의 조립 글은 그대로 |
| `server/src/brain/promptFiles.ts:20-54`, `:252` | `PROMPT_IDS` 14개와 `PROMPT_MANIFEST`, `setHash8 = hash8(모든 태그 + fixed8)` | 새 두 파일도 빈칸 없음. `set8` 변화는 예상된 것 |
| `server/src/brain/aiBrain.ts:184-191` | 신뢰하지 않는 데이터 칸 머리 꼴 | 도구 출력 칸 머리를 같은 꼴로(REQ-016) |
| `server/src/brain/models/types.ts:2` | `MODEL_TASKS` = `intake`·`plan`·`summarize`·`entities`·`relevance`·`lookup` | `agent` 하나 더함 |
| `server/src/brain/models/eval.ts:30`, `:40` | `EVAL_TASKS` 10개, `TASK_PROMPTS` | `agent_plan`·`agent_inject` 더함 |
| `server/src/brain/models/evalCli.ts:15-18`, `:107-119` | `--offline`·`--live --task --route [--prompts] [--runs]`·`--compare`·`--check-prompts`. `--runs`는 call 전용 | `--runs`를 `agent_plan`·`agent_inject`에도 연결 |
| `server/eval/fixtures/vision.jsonl` v04·v09 | 그림 속 지시를 따르지 않는지 보는 기존 주입 행(`instruction: true`, `absent`) | 낱말 `absent`만으로는 바꿔 쓴 말을 놓침 → 구조화 값 `claimedActions`로 주 판정, `absent`는 보조(감사 F-7) |
| `server/eval/recorded/` | 기록 폴더 8개. `openai-gpt-6-luna@95a93eb9-low`에는 `call.jsonl`만, `@091fb2ae-low`에는 `call`·`entities`·`intake`·`intent`·`lookup`·`summarize` | intent·intake 비교 기준은 `@091fb2ae-low`, call은 `@95a93eb9-low`(감사 F-6) |
| `.moai/specs/SPEC-PROMPT-001/progress.md:676` | `live_final`: "아래 작업은 파일이 같은 091fb2ae 기록 … intent 119/123(original 105/109, clarify 6/6, 모든 오판 0) / intake 25/27(original 17/19)", lookup은 같은 지시문으로 3/7·4/7로 흔들림 | PR② 병합 기준의 수치. 흔들림 때문에 금지·주입 판정은 `--runs 3` |
| `server/src/http/app.ts:223-253` | `GET /v1/config` `features` 목록(조건부 항목 포함) | `agent_runs`를 조건부로 |
| `app.ts:442-453`(`:447`) | `/v1/stream`: 연결 때 `snapshot{tasks}` 한 번, 이후 버스 이벤트. `task.updated`에만 `publicTask`를 씌우고 다른 이벤트는 그대로 보냄 | `run.updated`에도 `publicRun`을 씌우고 스냅샷 `runs`도 정제(REQ-020, 감사 F-9) |
| `server/src/architecture.test.ts:16-92` | 모듈 경계 시험 | 새 `server/src/agent/`의 경계 시험 추가 |

## R4. 기획 문서의 정의

| 출처 | 내용 |
|---|---|
| 12 §2.15(`docs/product/12_IMPLEMENTATION_PLAN.md` "#### 2.15") | 목표·범위·서버/앱·앞선 조건(SRV-002, PROMPT-001)·검증(등급 판단 표 단위 시험, 금지 범주 거절 시험, 페이지 글 속 지시를 따르지 않는 평가 세트, 기록 보존이 CHAT-004 규칙을 따르는지 시험) |
| 12 §1 표 "예정 SPEC-AGENT-001" 행 | 사용자에게 보이는 변화: 공통 틀, 등급 표시, 행동 기록. 실제 연결: `/v1` 더하기만. 가짜: 가짜 도구 |
| 12 :210 "승인 등급(대행 검토)" | R0 = 공개 정보 읽기(개입 없음), **R1 = 내 정보 읽기·초안 만들기(연결할 때 한 번 허락)**, R2 = 보내기·제출하기(보내기 전 확인), R3 = 돈·약속(사용자가 확정) |
| 12 :319(§2.18 WEB-002) | "승인 등급: 조회 R1, 제출 R2, 예매·주문 확정과 결제 R3" → `web.commit`(R3)과 상거래 사이트 규칙(감사 F-3), 로그인 세션 조회 R1은 뒤 SPEC 등록부 몫(G-3) |
| 12 §2.16~§2.20 | WEB-001 R0, MSG-001 읽기·초안 R1·보내기 R2, WEB-002 위와 같음, DOC-001 R1 |
| 12 §4 R-20 | 페이지·메일 속 글이 AI에게 다른 행동을 시킴 → 글은 데이터로만, R2·R3은 항상 사용자 확인, 평가 세트(AGENT-001) |
| 10 OD-A7 | 금지 범주 8개 추천, 확정 대기, 허용 후보 사이트 약관 미확인 |
| 10 OD-A8 | 기록·증거 보존 = 대화 기록과 같은 규칙(SPEC-CHAT-004), **결정됨(2026-11-30)** |
| 에픽 D-7(`.moai/specs/EPIC-KOLBI-APP/overview.md:99`) | 돈·약정·확정·추가 개인 정보 제공 직전 승인과 만료 = 거절은 실행 수단과 무관하게 서버가 집행 |
| 에픽 D-8(`overview.md:100`) | 카카오 로컬 검색 결과는 저장·캐시·로그하지 않음 → `place` 출처 후보는 메모리에만 |
| 에픽 D-1·D-6(`:98`)·D-11·D-13·D-14·D-15 | 더하기만, 가짜만으로 시험, 연습 서버 확인, 상태 표시는 아이콘 + 글자 + 색, Agent 부품은 `kolbi_ui`, 계산은 `kolbi_core` 순수 함수 |

## R5. 범위를 정하며 본 다른 길

- **실행을 `CallTask`에 `kind`로 섞기**: 옛 앱이 "알 수 없는 작업"을 보이고, 통화 상태 기계·단계 계산·보존(기한 없음)이 모두 실행에 맞지 않아 버렸다.
- **등급을 순수 규칙 표로**: 같은 `web.submit`이라도 문의 양식과 가입 양식의 무게가 다르고, 금지 범주는 문장 뜻에 달려 표로는 못 정한다. 다만 바닥은 표로 둔다(OD-3).
- **확정을 `web.submit`의 인자(`commitment`)로만 표현**: 모델이 인자를 빼면 R3 바닥이 걸리지 않는다(감사 F-3). 확정을 행동(`web.commit`) 쪽에 고정하고 상거래 사이트에서 `web.submit`을 막았다. `web.submit`의 바닥을 R3로 올리는 길도 보았으나 문의·조회 양식까지 버튼 확인이 되어 확인 피로가 커서 버렸다.
- **금지 범주 낱말 목록 보조 검사**: 원칙 1과 부딪혀 기본안에서 뺐다(OD-3 (C)로 남김).
- **도구 출력을 다시 계획 모델에 넣지 않기**: 주입 위험은 없어지나 "알아보고 나서 정하기"가 안 된다. 다시 계획하되 계기를 첫 계획의 `replanAfter` 표시로 묶고 지문 순서 대조 관문을 둠(REQ-007·008).
- **모든 도구 결과 뒤에 다시 계획**: 주입 공격면과 비용이 가장 크고 사용자가 언제 계획이 바뀔지 알 수 없어 버렸다.
- **도구 출력에서 찾은 번호로 걸기**: 주입으로 바뀐 번호를 사람이 알아채기 어렵다. 소유자 결정 D-B로 손 넘기기.

## R6. 확인하지 못한 것(run 첫 확인 plan §F에서 확인하고 progress에 적음)

1. 서버·앱 시험 기준값(개수)과 `eval --offline` 결과(작업 트리에 의존 미설치).
2. `fixedText()`에 새 블록을 더할 때 PROMPT-001의 `promptPins.test.ts`·golden 시험 가운데 무엇이 바뀌는지.
3. 앱 대화 저장소(`conversation_store.dart`)가 새 저장 항목 꼴을 더할 때 옛 기록 읽기에 영향이 없는지.
4. `ChatIntent`에 값을 더할 때 `chat_rules_frozen_test.dart` 등 고정 시험이 걸리는지.
5. 자리표시 PNG를 만들 의존 없는 방법(미리 만든 고정 파일을 복사하는 방식으로 정함).
6. `container.ts`에서 실행 서비스가 `PlaceSearch`와 `CallService`(포트)를 받을 수 있는 조립 순서.
7. 시뮬레이션 제공자로 "연결된 통화를 실행 취소로 끝냄"을 시험할 때 `hangup`·요약이 기존 시험과 같은 꼴로 나오는지.

## R7. 0.1.1에서 다시 확인한 것(2026-12-06)

| 확인 | 명령 | 결과 |
|---|---|---|
| 에픽 D-7 줄 | `sed -n 94,100p .moai/specs/EPIC-KOLBI-APP/overview.md` | D-7은 `:99`(0.1.0의 `:96`은 D-4) |
| 기존 가림 함수 | `grep -n maskSensitiveDigits -r server/src` | `approvalComment.ts:33`, `attachments.ts:159`, `intent.ts:107` |
| 기록 폴더 | `ls server/eval/recorded/*95a93eb9* *091fb2ae*` | 95a93eb9: `call.jsonl`만, 091fb2ae: 6개 작업 |
| PROMPT-001 최종 수치 | `grep -n "119/123\|25/27" .moai/specs/SPEC-PROMPT-001/progress.md` | `:676` live_final(091fb2ae 기록 intent 119/123, intake 25/27) |
| 12 R1 정의, WEB-002 등급 | `grep -n "연결할 때 한 번 허락\|예매·주문 확정과 결제 R3" docs/product/12_IMPLEMENTATION_PLAN.md` | `:210`, `:319` |
| 스트림 정제 | `sed -n 440,455p server/src/http/app.ts` | `:447` `task.updated`에만 `publicTask`(0.1.1의 `:448`은 0.1.2에서 정정) |
| 통화 취소 경로 | `sed -n 637,652p server/src/services/callService.ts` | `provider.hangup` 뒤 연결 통화 요약, 아니면 `finishWithoutCall` |
| 말 승인 관문 시험 | `grep -rln spokenApproveGate packages app \| grep _test` | `packages/kolbi_core/test/chat_approval_rules_test.dart` 하나 |

## R8. 0.1.2에서 다시 확인한 것(2026-12-06, 감사 2차)

| 확인 | 명령 | 결과 | 반영 |
|---|---|---|---|
| `realCalls` 정하는 곳 | `sed -n 80,106p server/src/container.ts` | `config.provider === "kat"`이면 `realCalls = true`, 아니면 `SimulatedCallProvider`와 `false`(`:82-104`) | `AGENT_RUNS_ENABLED` 기본값 `!realCalls`는 `container.ts`에서 정함(REQ-020, 감사 N-9) |
| 제공자에 기대는 설정 선례 | `grep -n LOOKUP_PRACTICE_FAKE server/src/config.ts` | `:62` 정의, `:150-151` KAT이면 기동 실패 | 제공자에 기대는 설정이라는 점만 같고 동작 방향은 반대(KAT에서 거절 ↔ 이번은 명시하면 켜짐 + 경고). 0.1.3에서 선례가 아닌 비교 대상으로 정정(감사 3차 M-7) |
| 말 승인 관문 줄 | `grep -n needsButton packages/kolbi_core/lib/src/chat/chat_approval.dart` | `:145` `if (kind != null && kind.needsButton)` | 0.1.1의 `:146`을 `:145`로 정정(감사 N-15) |
| 스트림 정제 줄 | `grep -n publicTask server/src/http/app.ts` | `:446` 스냅샷, `:447` `task.updated`만 정제 | `:448` → `:447`(감사 N-15) |
| 자동 시작 실패 주석 | `sed -n 799,803p server/src/services/callService.ts` | 주석은 `:801-802` | `:800-802` → `:801-802`(감사 N-15) |
| 통화 재시작 처리 | `sed -n 185,240p server/src/services/callService.ts` | `recoverInterruptedTasks`(`:187-237`): 예약 업무 유지, 예약에서 온 미시작 업무는 예약으로 되돌림, 끝난 업무와 `awaiting_approval`은 그대로, 통화 중이 아닌 다른 업무는 `interrupted`, 통화 중이면 끊고 `interrupted` | 실행 재시작 때 남는 `awaiting_approval` 통화 업무를 실행 쪽에서 취소(REQ-001, 감사 N-8) |
| 연락처 찾기 반환 | `grep -n matchContacts packages/kolbi_core/lib/src/contacts/contact_match.dart` | `:76` `List<ContactCandidate> matchContacts(` | 여러 후보 고르기·못 찾음 손 넘기기(REQ-018, 감사 N-3) |
| 장소 검색 위치 | `grep -n near server/src/places/placeSearch.ts` | `:6` `near?: { lat; lng }`(선택값) | 실행은 위치를 받지 않고 `placeQuery`만 씀(OD-7 비고, 감사 N-6) |
| 통화 승인 `via` | research R1(`schemas.ts:118-124`) | `transform`이 `via`를 버림 | 통화 승인 R3 버튼만은 앱 관문, 서버 집행은 후속(REQ-019, 감사 N-13) |
