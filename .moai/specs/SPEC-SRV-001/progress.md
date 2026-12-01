# SPEC-SRV-001 진행 기록

## §E.1 Plan-phase Audit-Ready Signal

```yaml
plan_status: audit-ready
plan_audit: review-1 FAIL 0.79 → 0.1.2; review-2 PASS 0.87 → 0.1.3 applied
spec_version: "0.1.3"
plan_complete_at: 2026-12-01
base_sha: 3e75e5c   # main, Merge pull request #11 (CHAT-005 completed 뒤)
branch: feat/SPEC-SRV-001
worktree: wt-srv-001
tier: L
artifacts: [spec.md, plan.md, acceptance.md, design.md, research.md, progress.md]
req_count: 25
ac_count: 25
milestones: 6   # M1 모델 계층, M2 업무 만들기 경로, M3 해석·장소·승인·개체·서버 정보, M4 평가 세트, M5 kolbi_core, M6 앱 화면과 회귀
planned_files:
  server_new_source: 13
  server_new_tests: 11
  server_eval_data: 10
  server_changed: 19   # heuristicBrain.ts 빠짐, domain/scenario.ts 들어옴
  kolbi_core_new: 2   # + 시험 3
  kolbi_core_changed: 11
  app_changed: 13     # + 새 시험 1 (조건 표시 화면 넷 더함)
existing_tests_changed: "plan.md §D (서버 14행 바뀜 + 7행 바뀌지 않음 확인, kolbi_core 6행, app 10행 + 가짜 지원 파일 2)"
server_change: additive (/v1 더하기만, D-1)
new_dependency: none   # 세 제공자 모두 fetch (OD-8)
open_decisions: 0   # OD-1~OD-9 모두 2026-12-01 소유자 결정(권장값), spec v0.1.1
dev_server_coordination: required (D-11) — run은 따로 띄운 시뮬레이터 서버만, 기본 체크아웃 병합 시각은 소유자와 맞춤
committed: true
```

- 작성: manager-spec, 2026-12-01. 작업 트리 `wt-srv-001`(브랜치 `feat/SPEC-SRV-001`, base `3e75e5c`).
- 입력: `docs/product/12_IMPLEMENTATION_PLAN.md` §1.2(소유자 원문 두 문장과 "AI로 옮길 직접 구현 규칙" 표), §2.10, §2.11, §2.14, §4 R-15~R-21, §5; `10_PRODUCT_PLAN.md` P-9·F-APPR-04; 에픽 overview(순서, D-1, D-6, D-11).
- 확인한 것: 인용한 줄 번호는 base에서 직접 읽어 맞춤(`research.md`). `.create(`는 대화 폴더에서 `chat_call_start.dart`에만 있음(`chat_test.dart:806-816`). 가짜 서버 정보에 새 필드가 없어 기능 알림으로 켜는 동작은 기존 시험을 바꾸지 않음(`fakes.dart:146`). KAT 상태 처리가 실패 상태보다 미디어 여부를 먼저 봄(`katProvider.ts:258-276`, R9).
- 확인하지 못한 것: 시험 실행(기준선은 CHAT-005 기록값, run M1에서 잼), Anthropic·Gemini 실제 응답 꼴, `@fastify/cors`의 `Idempotency-Key` 허용, KAT의 받지 않은 전화 알림 꼴, 시뮬레이터 실패 번호와 시뮬레이터 장소 번호의 겹침.
- 읽지 않은 것: `server/.env`. 개발 서버는 건드리지 않음.

## 소유자 결정 반영 (2026-12-01, spec v0.1.1)

- OD-1~OD-9 모두 권장값으로 결정: OD-1 (B) 돈 종류(`payment`·`fee`·`contract`) 승인은 버튼만, 말 승인 안내 줄 "돈이 걸린 승인은 [승인] 버튼으로 확정해 주세요"(CHAT-002 OD-1 (C)를 좁힘). OD-2 (A) 평가 전까지 모든 작업 OpenAI. OD-3 (B) 통화 글 구간은 통화 뒤 한 번. OD-4 (A) 규칙 계획으로 바로 걸고 AI 계획은 준비되면 뒤에서 교체. OD-5 (A) 업무에 키·지문 24시간. OD-6 (A) `callAt`이면 자동 시작을 막고 안내 줄과 확인 카드. OD-7 (A) 시뮬레이터 번호 끝 `0486`·`0487`·`0488`. OD-8 (A) 세 제공자 모두 `fetch`. OD-9 (A) 승인 `options`는 금액 칩 뒤 칩, 최대 3개.
- 바꾼 곳: spec.md(HISTORY, §1.1, §2.1, REQ-001·004·008·012·016·017·019·022, §5 표, §6 표), acceptance.md(AC-008·012·017·019), plan.md(§A 안내, §D.1 뒤 문단, R9), design.md §4.4.
- 다음: plan-auditor 1회차.

## plan-audit 1회차 반영 (2026-12-01, spec v0.1.2)

- 입력: `.moai/reports/plan-audit/SPEC-SRV-001-review-1.md`(FAIL 0.79, must-fix M1~M4, should-fix S1~S12, nit N1~N12).
- M1: 서버 시험의 `toEqual`·`toHaveBeenCalledWith`·키 목록·`/v1/config`·`/v1/intake` 단언을 grep으로 다시 대조해 plan §D.1을 다시 씀(바뀜 14행, 바뀌지 않음 확인 7행). 해석 새 필드는 해석기가 값이 있을 때만 내고 기본값은 서비스가 채움(`openaiBrain.test.ts:311`·`:522`, `heuristicBrain.test.ts:120` 그대로). 작업 이름 = 로그 `op` = `AI_ROUTE_*` 꼬리, 요약은 `summarize`. app §D.3도 `fakes.dart` 차례별 오류, 같은 요청 비교 시험을 더해 다시 씀.
- M2: REQ-015 필드별 관대한 읽기, AC-015 (f)(g)(h).
- M3: `callAtRequested`(서버가 읽지 못한 걸 시각도 신호로), `PlaceSearchStart.scheduled`, 장소 직접 고르기 뒤 확인 카드, 걸 시각 신호가 모든 자동 시작보다 앞섬(design §2.6 분기 표), REQ-011·012·AC-011·012.
- M4: 키 찾기와 만들기를 `await` 없는 한 동기 구간에, 지문은 `createHash` 동기, 자동 시작은 `store.flush()` 뒤에만 발신, 저장 실패면 `store_unavailable`로 막음. AC-004에 동시 요청·저장 전 종료·저장 실패 행.
- S1~S12, N1~N8, N10~N12 반영(spec HISTORY 0.1.2). N9는 spec §5 아래 소유자 확인 사항으로만 남김(OD-1 결정 그대로).
- 확인하지 못한 것: 시험 실행(대조는 단언문 읽기), KAT 미디어 소켓 시점, `env -i` 형식이 run 도구 가드를 지나는지(막히면 plan §A.1의 `unset` 형식).
- 다음: plan-auditor 2회차.

## plan-audit 2회차 반영 (2026-12-01, spec v0.1.3)

- 입력: `.moai/reports/plan-audit/SPEC-SRV-001-review-2.md`(PASS 0.87, must-fix 없음, should-fix S-1~S-6, nit N-1~N-8). REQ 25 / AC 25 그대로.
- S-1: 해석 프롬프트 `callAt` 규칙 문장 고정(이 전화를 걸 때만, 부탁할 일의 시각·"지금"은 null, design §2.3), 평가 두 방향 행 각 5개 이상과 오탐·놓침 따로 채점(design §9), AC-009·AC-024 행, plan R5 남는 위험.
- S-2: 터널 단서의 KAT `answered`/`in-progress` 의존을 design §8.2·research R9·R11에 적음. 받지 않은 `completed`+미디어 없음은 KAT 제공자가 `DIAL_UNCONFIRMED`(터널 단서를 남긴 문장)+`dial_failed`로 끝냄. AC-022 (d), plan §D.1 katProvider (c) 행, plan R2·R13, spec §5 소유자 확인 사항.
- S-3: 금액 경계 규칙 = 앞 글자가 숫자·쉼표·`.`·`만`·`천`·`백`·`억`이 아니고, 꼴 바로 뒤가 `원`/`won`일 때만 인정(design §4.3), AC-015 행. 감사 표의 "1인당 … 1만 원"의 1은 뒤 단위만 막아서는 통과하므로(앞뒤가 비숫자) `원` 꼬리 조건을 더함. 스크래치 폴더에서 node로 규칙을 옮겨 21행을 돌려 모두 기대와 같음을 확인하고 파일을 지움.
- S-4: 시뮬레이터 요금제 승인 = "할인 뒤 월 요금은 44,000원이고 12개월 약정이 붙습니다. 진행할까요?"(`contract`, 44000), 상대 답 줄도 맞춤(design §8.3, AC-015).
- S-5: plan §D.2에 `autopilot_test.dart:520-528` 행과 표 밖 단언 정지 규칙.
- S-6: plan §D.1 "(1) 계획 중 취소" 행 = 바뀌지 않음(`flush` 전 취소, 발신 0번), design §7 설명, AC-008 행.
- N-1 `callService.ts:612`, N-2 plan §E R1~R13 차례, N-3 출구 여덟과 `publicTask`(design §2.2, AC-004), N-4 `flush`~`dialing` 저장 창은 남는 위험으로 기록(design §2.2, plan R11), N-5 앱은 `intakeRoute`를 읽지 않음(AC-021, plan §B.3), N-6 plan §D.3 `:319`·`:324`, N-7 `Random.secure()` UUID v4(plan §B.3), N-8 `Idempotent-Replayed`는 앱이 읽지 않음(design §2.2). design 인용 `place_candidates_card.dart:129-151`.
- 다음: run(M1부터).

## §E.2 Run-phase Evidence

### 사전 확인과 기준선(2026-12-02, HEAD `0aa208f`, 계획 기준 `3e75e5c`)

- 작업 폴더 `wt-srv-001`, 브랜치 `feat/SPEC-SRV-001`, 시작 시 작업 트리 깨끗함. 출력 전문 `.moai/state/verify/SPEC-SRV-001/baseline/`.
- 서버 `npx vitest run` 469 통과(23 파일), `tsc --noEmit` exit 0. kolbi_core `dart test` +324 통과, `dart analyze` 문제 없음. kolbi_ui `flutter test` +92 통과. 앱 `flutter test` +441 통과, `flutter analyze` 기존 정보 1건(`test/support/fakes.dart:54:5 use_null_aware_elements`, exit 1).
- `server/.env`는 읽지 않음. 소유자 개발 서버는 건드리지 않음. `npm run dev`/`npm start`는 쓰지 않음. `--live` 평가는 돌리지 않음.

### 공식 문서 확인(M1, 2026-12-02)

- Anthropic: platform.claude.com/docs/en/api/overview(인증 머리 `x-api-key`, 필수 `anthropic-version`·`content-type`), /docs/en/api/versioning(최신 버전 `2026-10-21`, 이 버전은 `temperature`·`top_p`·`top_k`를 400으로 거절 — 요청에 넣지 않음), /docs/en/build-with-claude/working-with-messages(`POST https://api.anthropic.com/v1/messages`, 본문 `model`·`max_tokens`·`system`·`messages`, 응답 `content` 배열에서 `type: "text"` 블록을 종류로 찾음 — `thinking` 블록이 앞에 올 수 있음). 고정값: `ANTHROPIC_VERSION = "2026-10-21"`(`anthropicText.ts`).
- Gemini: aistudio.google.com/api-reference/generate-content/generate-content(`POST https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent`, 본문 `contents`·`systemInstruction`·`generationConfig`, 응답 `candidates[].content.parts[].text`·`finishReason`·`promptFeedback.blockReason`), aistudio.google.com/docs/text-generation(머리 `x-goog-api-key`). 문서 예시의 `?key=` 쿼리는 쓰지 않고 머리에만 둠(키가 URL 로그에 남지 않게). 막힌 요청·글 없는 후보는 `empty_content`.
- OpenAI: 기존 요청 그대로(`chat/completions`, `Bearer`, `response_format: json_object`).

### 마일스톤과 커밋(푸시하지 않음)

| M | 커밋 | 내용 |
|---|---|---|
| M1 | `b643add` | 모델 계층(라우터·제공자 셋·경로 설정·AiBrain·OpenAiBrain 겉면), `/v1/config intakeRoute`, 해석 입력 `now`·`timezone`, spec status draft → in-progress |
| M2 | `46c5e6d` | `Idempotency-Key`, `conditions`, Today 칸, 빠른 계획(OD-4), `failureCode`·KAT 순서·시뮬레이터 실패 번호 |
| M3 | `e7c0c8d` | 해석 새 필드, AI 경로 검색어, `judgeFirst`, 승인 세부, 개체 구간(해석·요약·통화 글), `mode`·`features` |
| M4 | `b6b63d5` | 평가 세트 다섯, 합성 기록, `eval.ts`·`evalCli.ts`, `npm run eval` |
| M5 | `b43b36e` | kolbi_core 모델·규칙(앱이 컴파일되도록 승인 카드 금액 읽기와 가짜 장소 저장소 시그니처 두 곳 포함) |
| M6 | `093c17f` | 앱 화면(다시 보내기, 사람·걸 시각 분기, 관련성 요청, 승인 칩, 이유 줄, 개체 원천, 조건 표시) |

### RED 증거(`.moai/state/verify/SPEC-SRV-001/red/`)

| 파일 | 내용 |
|---|---|
| `M1-server-red.txt` | 라우터·제공자·경로 시험 모듈 없음(4 파일 실패) + `openaiBrain.test.ts:287` 기대값 실패 |
| `M2-server-red.txt` | 44 실패: 키 재생·조건·Today·빠른 계획·failureCode·KAT 순서·다리 `ai_failed` |
| `M3-server-red.txt` | 31 실패: 개체·승인 세부·해석 새 필드·관련성·`features` |
| `M4-server-red-test-after.txt` | **시험을 코드 뒤에 씀(정직하게 적음)**. `eval.ts`·`evalCli.ts`를 치운 상태로 `eval.test.ts`를 돌려 모듈 없음으로 실패함을 보임 |
| `M5-kolbi_core-red.txt` | 새·고친 시험이 새 API 없음으로 컴파일 실패 |
| `M6-app-red-after-M5.txt` | M5 커밋 상태에서 앱 시험 9 실패(모두 plan §D.3 행: 금액 칩·장소 자동 고르기·계획 카드 조건) |
| `M6-app-srv_features-on-M5-tree.txt` | **새 앱 시험 `srv_features_test.dart`는 코드 뒤에 씀**. M5 커밋(`b43b36e`)을 임시 작업 트리로 꺼내 이 시험을 돌려 실패(로드 실패: `focusNumber`·`chatIntakeEntitiesProvider` 없음)를 보이고 임시 트리는 지움 |

### AC 결과표(HEAD `093c17f`)

| AC | 결과 | 시험 |
|---|---|---|
| AC-001 | PASS | `brain/models/routes.test.ts` "calls only the first provider…", "without AI_ROUTE_*…", "drops providers without a key…", "stops on a malformed route…", "adds no dependency to package.json"; `providers.test.ts` 요청 꼴 셋 |
| AC-002 | PASS | `brain/models/router.test.ts` 작업 다섯 × (a)~(d) + 모두 실패 시 마지막 로그 + 예산 + 단일 제공자 로그; `openaiBrain.test.ts` `:287`만 고침(아래 다른 점 1) |
| AC-003 | PASS | `routes.test.ts` "real calls still need OPENAI_API_KEY…", "brain keeps its old meaning; intakeRoute…" |
| AC-004 | PASS | `http/idempotency.test.ts` 재생·동시·422·지문 기본값·검사 차례·503·키 없음·24시간·재시작·flush 전 발신 없음·저장 전 종료·flush 실패·출구 여덟·CORS; KAT 시작 키 = `task.id`는 기존 `katProvider.test.ts` 그대로 통과; `domain/idempotency.test.ts` |
| AC-005 | PASS | `app/test/srv_features_test.dart` "one keyed resend" 넷; `kolbi_core/test/calls_repository_headers_test.dart`; 기존 `chat_test.dart:1053`·`chat_countdown_test.dart:904`·`plan_card_test.dart:249`·`chat_test.dart:806` `.create(` 그대로 통과 |
| AC-006 | PASS | `http/idempotency.test.ts` conditions 둘; `services/fastPlan.test.ts` "plan input and agent instructions…"; `brain/aiBrain.test.ts`; `kolbi_core/test/server_info_test.dart` displayGoal·fromTask·toJson; `plan_card_test.dart:181` 한 줄; `srv_features_test.dart` AC-006 |
| AC-007 | PASS | `domain/seoulTime.test.ts`; `brain/aiBrain.test.ts`; `srvIntake.test.ts` "intake input carries now and timezone"; `callService.test.ts:167` 시계 주입으로 고침; `prompts.test.ts` 그대로 |
| AC-008 | PASS | `services/fastPlan.test.ts` 일곱; `callService.test.ts` AC-016 (1) 그대로, (2)만 바뀜 |
| AC-009 | PASS | `http/srvIntake.test.ts` "intake target, place source and call time" 묶음(프롬프트 문장 포함) |
| AC-010 | PASS | `srvIntake.test.ts` "AI-path place query"; `server_info_test.dart` "placeSearchStartFor: server nearby wins…"; `places.test.ts:311-341` 그대로 |
| AC-011 | PASS | `srv_features_test.dart` 사람 분기 셋 |
| AC-012 | PASS | `srv_features_test.dart` (a)(b), (c)(d), "no call time" |
| AC-013 | PASS | `srvIntake.test.ts` judgeFirst 묶음(입력 키 셋, `not_relevant`·`unknown`, 3초 예산, 경로 없음); `architecture.test.ts:74-108` 그대로 |
| AC-014 | PASS | `kolbi_core/test/autopilot_test.dart` "autoPickFor follows the SRV-001 example table"(17행); `srv_features_test.dart` judgeFirst; 지역 낱말 grep 0줄(`final/grep-checks.txt`) |
| AC-015 | PASS | `domain/approvalDetails.test.ts`(금액 경계 22행 포함); `realtimeBridge.test.ts` "approval tool details" 다섯; `services/approvalDetails.service.test.ts`(시뮬레이터 세 시나리오) |
| AC-016 | PASS | `srv_features_test.dart` "the amount chip shows amountWon…"; `chat_approval_test.dart` 도우미만 바뀜; `approvalAmountFor` grep 0줄 |
| AC-017 | PASS | `kolbi_core/test/chat_approval_rules_test.dart` needsButton 넷; `server_info_test.dart` unrecognized; `srv_features_test.dart` 말 승인; 기존 관문 표 그대로 |
| AC-018 | PASS | `domain/entities.test.ts`; `srvIntake.test.ts` intake·summary entities; `openaiBrain.test.ts:404` 그대로 |
| AC-019 | PASS | `srvIntake.test.ts` "summary spans… transcript spans from one entities call", "a failed entities call…" |
| AC-020 | PASS | `kolbi_core/test/chat_entity_source_test.dart`; `srv_features_test.dart` 칩·가림·메모리만 |
| AC-021 | PASS | `srvIntake.test.ts` "serves mode and the feature list"; `server_info_test.dart` mode·features·isPracticeServer; `app.test.ts`·`places.test.ts`·`routines.test.ts` 기대값 바뀜(계획 행) |
| AC-022 | PASS | `services/failureCode.test.ts` (e)(f)(g)(d)(h)(k)(i); `katProvider.test.ts` (c)(c2)(e)(e2)(e3)·인증 실패; `realtimeBridge.test.ts` (g)(h) |
| AC-023 | PASS | `kolbi_core/test/chat_layout_test.dart` 이유 줄; `srv_features_test.dart` 이유 줄(2배 글자·360폭) |
| AC-024 | PASS | `brain/models/eval.test.ts` 다섯; `npm run eval -- --offline` exit 0(`final/server-eval-offline.txt`) |
| AC-025 | PASS | `final/grep-checks.txt`(지운 규칙 0줄, `placeQueryFor` 규칙 경로 한 곳), `final/deps-diff.txt`(eval 줄만), 네 묶음 시험·분석 통과(아래) |

### 계획과 다른 점

1. `openaiBrain.test.ts`: `:287` 기대값 말고 같은 시험의 `:281`(해석기 만들기)도 고정 시계를 주려고 바꿈(plan "고정 시계를 준 해석기로"를 따르려면 필요).
2. M5 커밋에 앱 파일 둘(`chat_approval_card.dart` 금액 = `amountWon`, `fake_places_repository.dart` 시그니처)을 넣음. 커밋 전 검사(`moai gate` = 저장소 전체 `dart analyze`)가 앱 컴파일 오류로 커밋을 막았기 때문. M5 커밋 시점 앱 시험 9개는 실패 상태였고 M6에서 모두 통과.
3. plan에 없는 파일: `domain/seoulTime.ts`를 M1에 만듦(해석 `now` 때문), 시험 파일 이름이 plan과 일부 다름(`services/fastPlan.test.ts`·`failureCode.test.ts`·`approvalDetails.service.test.ts`, `http/srvIntake.test.ts`, `brain/aiBrain.test.ts`, `brain/models/providers.test.ts`). kolbi_core `chat_entries.dart`(`ConfirmPrompt.focusNumber`), kolbi_ui `chat_bubble.dart`(사용자 말풍선이 주어진 구간을 그림, AC-020 "사용자 말풍선에 칩"을 위해, 더하기만)도 고침. app `chat_thread.dart` 한 곳.
4. `callService.test.ts` AC-015(막힌 자동 시작 넷)은 고치지 않아도 통과해 그대로 둠(plan은 "다시 맞춤"). AC-014 두 시험도 그대로 통과.
5. 장소 카드의 `judgeFirst`: `/v1/config`를 아직 모를 때도 자동 고르기가 남아 있으면 `judgeFirst`를 보냄(기다리는 시험 "a late server answer…"·"acting during the wait…"이 지금처럼 동작하게). 옛 서버는 필드를 버리고, 연습 서버로 확인되면 보내지 않음. plan의 "realCalls·place_relevance일 때만"보다 넓음 — 남은 위험 4.
6. `chat_countdown_test.dart`: `realServer`에 `features: {'place_relevance'}`, 규칙 때문에 목록이던 행(파스타집·이름·"guarded results" 넷)은 가짜 저장소 `judged = notRelevant`. 가짜 장소 저장소는 `judgeFirst`가 오면 `judged` 값을 `firstRelevance`로 돌려줌.
7. 대화 확인 카드의 요청은 `newCallRequestFor(_currentDraft())`로 만듦(두 경로가 `conditions`를 같게 싣도록, plan §D.3 행의 지시).
8. `dart format`을 고친 Dart 파일에만 돌림. `call_detail_screen.dart`는 서식이 새 정보 4건을 만들어 되돌리고 한 줄만 바꿈. 다른 파일(`plan_card_test.dart` 등)은 서식 변경이 함께 들어감(의미 변경 없음).
9. 평가 `approval`은 모델 작업이 아니라 eval 전용 프롬프트(`APPROVAL_EVAL_PROMPT`)로 글 모델을 부르고 `checkApprovalDetails`로 후처리함(design §9 "글 모델로 분류 품질만").
10. 텍스트 모델에 선택 `onUsage`(토큰 수)를 더함: `--live` 표의 토큰 수용, 로그에 쓰지 않음.

### 최종 검증(HEAD `093c17f`, 출력 전문 `.moai/state/verify/SPEC-SRV-001/final/`)

| 명령 | 결과 |
|---|---|
| `npx vitest run`(server) | 648 passed (37 files), exit 0 — 기준 469 |
| `tsc -p tsconfig.json --noEmit` | exit 0 |
| `npm run eval -- --offline` | exit 0, intake 13/15(callAt 오탐 1·놓침 1, 일부러 넣은 행), 나머지 만점 |
| kolbi_core `dart test` / `dart analyze` | +320 All tests passed / No issues found — 기준 +324(지운 금액 읽기 26행·지역 낱말 표 등, 새 시험 더함) |
| kolbi_ui `flutter test` | +92 All tests passed |
| app `flutter test` / `flutter analyze` | +458 All tests passed(기준 +441) / 기존 정보 1건만(`fakes.dart:67:5`, 줄 번호만 옮김) |
| `.create(` 출입구 | `app/lib/features/calls/presentation/chat/chat_call_start.dart`만(`final/grep-checks.txt`) |
| 의존 | `git diff --stat 3e75e5c..HEAD -- '*pubspec.yaml' server/package.json` → `server/package.json`의 `eval` 스크립트 줄(앞 줄 쉼표 하나 포함)만 |
| 키 기록 | `final/key-logging-grep.txt`: 로그 호출에 키·머리 이름 0건, 키 값은 요청 머리에만 |

### 연습 서버 확인(따로 띄운 시뮬레이터, `final/practice-server-check.txt`)

- `env -i PATH HOME CALL_PROVIDER=simulated PORT=8797(·8798) HOST=127.0.0.1 SIMULATION_SPEED=20 DATA_FILE=<스크래치>`로 `npx tsx src/index.ts`를 띄우고 curl로 확인한 뒤 종료(포트 LISTEN 0 확인). 시작 로그 `aiRoutes`는 모두 빈 목록(키 없음).
- 결과: `/v1/config` `mode: practice`, `features` 다섯(키가 없어 `entities`·`place_relevance` 없음). 해석 응답에 새 필드 여섯과 번호 구간. 같은 키 두 번 → 201·200 + `idempotent-replayed: true`, 다른 본문 → 422. `0486`·`0487` → `busy`·`no_answer`와 KAT 문장. 조건은 `conditions`로 따로 저장. 업무 응답에 `idempotencyKey` 없음. 예약 시나리오 승인 `kind: payment`, `amountWon: 10000`. (동시 한도 2라 `0488`·예약 업무는 `too_many_active_calls`로 막힌 자동 시작이 됨 — 정상 동작)
- 확인 중 8797 서버에 `/v1/stream` 연결 둘이 들어옴(이 작업이 연 것 아님, 같은 기기의 다른 클라이언트로 보임). 연습 서버라 해는 없음.

### 연습 서버에서 브라우저로 보는 법(소유자용)

1. 작업 트리에서 위 형식으로 시뮬레이터 서버를 띄우고(`npm run dev` 말고), 웹 앱 설정의 서버 주소를 그 포트로 맞춘다. 키가 없으니 해석은 규칙 해석기다.
2. 실패 이유 줄: 대화에서 "연습 02-111-0486에 영업시간 물어봐 줘" → 업무 카드 아래 "상대가 통화 중이었어요". `0487` "상대가 전화를 받지 않았어요", `0488` "상대가 전화를 거절했어요".
3. 금액 칩·말 승인 관문: "라 파스타 02-111-0000 금요일 7시 2명 예약" → 통화 중 승인 "1인당 예약금 1만 원을 결제할까요?"에 칩 "1만 원까지만". "승인"이라고 말하거나 쓰면 "돈이 걸린 승인은 [승인] 버튼으로 확정해 주세요". 요금 문의("요금 할인 문의")는 `contract` 44,000원 → 칩 "4만 4천 원까지만". 취소("주문 취소")는 `fee`, 금액 칩 없음.
4. 조건 표시: 확인 카드에서 조건을 더해 시작 → 업무 목록·상세·통화 중 화면에 "목표\n조건: …".
5. 같은 키 다시 보내기·사람/걸 시각 분기·관련성·칩은 AI 해석과 실제 통화 서버가 있어야 보인다(규칙 해석기는 `targetKind: unknown`, 걸 시각 없음). 시험으로 덮음.

### 새·고친 파일 커버리지

- 측정하지 못함: 서버에 `@vitest/coverage-v8`이 없고(새 의존 금지), Dart 쪽 `coverage` 패키지도 없음. 대신 새 소스마다 전용 시험 파일이 있음(위 AC 표). 갭으로 적음.

### 확인하지 못한 것

- 실제 제공자 호출(Anthropic·Gemini·OpenAI 응답 꼴): 공식 문서 예시와 기록 꼴 시험으로만 확인. 소유자 `--live` 평가 몫.
- 웹 앱 화면을 브라우저로 직접 보지 않음(위젯 시험과 서버 curl만).
- 커버리지 수치.

### 남은 위험(병합 뒤 실제 통화에서 볼 것)

1. KAT가 받은 전화에 `media_stream.call.answered` 또는 `in-progress` 알림을 보내는지. 보내지 않으면 터널 고장으로 음성이 붙지 않은 통화가 `media_failed`가 아니라 `DIAL_UNCONFIRMED`(터널 단서가 남은 "통화가 연결되지 않았습니다…") 문장과 `dial_failed`로 보임(design §8.2, plan R2·R13).
2. KAT 미디어 소켓 시점: 울리기 전에 열면 AI 계획이 통화에 거의 쓰이지 않음(안전하지만 품질 낮음, plan R13).
3. KAT 시작 요청 `Idempotency-Key`(= `task.id`) 중복 차단을 KAT가 지키는지(plan R11 남는 창: `flush` 뒤 `dialing` 저장 전 서버가 죽은 경우).
4. `/v1/config`를 모를 때의 `judgeFirst`(다른 점 5): 실제 통화 서버에서 앱 시작 직후 첫 자동 검색이면 판단 호출이 한 번 더 생길 수 있음(비용 작음, 3초 예산).
5. `callAt` 오탐률(예약 부탁을 걸 시각으로 읽어 자동 진행이 꺼지는 쪽)은 평가 전에는 모름(plan R5) — `--live` 평가로 잼.
6. 터널 문장: 받지 않은 `completed`에서도 터널 단서 문장이 보여 사용자가 혼동할 수 있음. 1번이 확인되면 sync에서 둘째 문장을 뺄지 정함.

### 소유자 웹 검토 전 오케스트레이터 확인(2026-12-02)

- 발견: Chrome 1456×839, 연습 서버에서 "라파스타 02-1234-5678에 내일 저녁 7시 2명 예약해 줘"와 "연습식당 02-555-0486에 영업시간 물어봐 줘"의 사용자 말풍선에서 전화번호가 보이지 않고 그 자리가 빈칸처럼 벌어졌다.
- 원인: M6 편차 3으로 사용자 말풍선도 `KolbiLinkedText` 칩을 그리게 되었는데, 칩 글자가 링크 색(`colorScheme.primary`, 어두운 테마에서 Periwinkle)이라 Periwinkle 말풍선 위에서 묻혔고, 48px 최소 상자 때문에 줄 높이도 24px 늘었다. 구간 출처는 `/v1/intake` 응답의 `entities`로, 전화번호 구간은 규칙으로 늘 붙는다(REQ-018). 서버의 `entities` 기능(통화 글 구간 모델 경로)과 무관하므로 연습 서버에서도 나오는 것이 의도된 동작이다.
- 수정(`a0db2fb`): `KolbiLinkedText`에 `inlineColor`를 더해, 사용자 말풍선은 칩을 말풍선 글자색(Midnight)과 실선 밑줄로, 글자와 같은 크기·기준선으로 그린다. 도우미 말풍선 칩은 그대로다. 사용자 말풍선 칩의 누를 곳은 글자 높이라 48px보다 작다(도우미 말풍선은 48px 유지).
- 증거: RED `red/review-user-chip.txt`(색 Periwinkle, 높이 차 24px로 실패), 검증 `review-fix/`(kolbi_ui 95개 통과, app 458개 통과, analyze는 이전부터 있던 `app/test/support/fakes.dart:67` info 1건).

## §E.3 Run-phase Audit-Ready Signal

```yaml
run_status: audit-ready
run_complete_at: 2026-12-02
base_sha: 3e75e5c
plan_head_sha: 0aa208f
head_sha: 093c17f            # 이 문서 커밋 직전의 마지막 코드 커밋
commits: [b643add, 46c5e6d, e7c0c8d, b6b63d5, b43b36e, 093c17f]
ac_pass: "25/25"
server_tests: "648 passed (37 files)"   # 기준 469
server_typecheck: "exit 0"
eval_offline: "exit 0 (intake 13/15: callAt fp 1, miss 1 by design)"
core_tests: "+320 All tests passed"     # 기준 +324 (지운 규칙 표 행 빠짐)
kolbi_ui_tests: "+92 All tests passed"
app_tests: "+458 All tests passed"      # 기준 +441
analyze: "app 1 issue (baseline info, test/support/fakes.dart:67:5); kolbi_core no issues"
dependency_change: "server/package.json eval script only; no pubspec change"
create_gate: "app/lib/features/calls/presentation/chat/chat_call_start.dart only"
red_evidence: .moai/state/verify/SPEC-SRV-001/red/
test_after: [M4 eval.test.ts, M6 srv_features_test.dart]   # 둘 다 이전 상태에서 실패함을 보인 기록 있음
evidence: .moai/state/verify/SPEC-SRV-001/{baseline,red,final}/
deviations: 10
pushed_state: not-pushed
owner_checks_pending: [KAT answered/in-progress events, KAT media socket timing, KAT Idempotency-Key, tunnel sentence wording, --live eval, web review on practice server]
```

## §E.4 Sync-phase Audit-Ready Signal

```yaml
sync_complete_at: 2026-12-02
sync_commit_sha: c8e02ba
sync_status: implemented   # completed로 올리는 일은 sync 감사 뒤 오케스트레이터(소유자 규칙)
sync_audit: "audit-1 PASS-with-debt 0.887, S1·N1·N2·N4 fixed → completed 0.1.5"   # .moai/reports/sync-audit/SPEC-SRV-001-audit-1.md, 고침 c638e8b
spec_version: 0.1.4
run_start_sha: 3e75e5c   # 코드 기준선(main, CHAT-005 completed). 계획 커밋은 0aa208f까지
run_commit_sha: 3d60b6c   # 웹 검토 수정 기록(문서만). 코드는 a0db2fb에서 끝남. 이 sync 커밋 직전 HEAD
milestone_commits: [b643add (M1), 46c5e6d (M2), e7c0c8d (M3), b6b63d5 (M4), b43b36e (M5), 093c17f (M6), 7eb562a (run 증거), a0db2fb (웹 검토 수정), 3d60b6c (수정 기록)]
route: B   # 작업 폴더 /Users/jason/Documents/Jason-Danmuzi/wt-srv-001의 feat/SPEC-SRV-001, PR은 아직(병합은 소유자)
pushed_state: not-pushed
measured_by: "run 단계 기록에서 옮김. manager-docs는 시험을 다시 돌리지 않았고 .moai/state/verify/SPEC-SRV-001/final/(HEAD 093c17f)과 review-fix/(a0db2fb 뒤)의 출력 끝줄, git diff, grep만 직접 읽음. a0db2fb는 kolbi_ui 세 파일만 바꿈(chat_bubble.dart·chat_text.dart·chat_chrome_test.dart). sync는 문서만 바꿈"
server_tests_at_sync: "npx vitest run -> Test Files 37 passed (37), Tests 648 passed (648), exit 0 (final/server-test.txt, 기준 469). a0db2fb 뒤 서버 변경 없음"
server_typecheck_at_sync: "tsc -p tsconfig.json --noEmit -> exit 0 (final/server-typecheck.txt)"
server_eval_offline_at_sync: "npm run eval -- --offline -> exit 0 (final/server-eval-offline.txt). intake 13/15(callAt 오탐 1·놓침 1, recorded/synthetic에 일부러 넣은 행), relevance 10/10, approval 13/13, summarize 10/10, entities 10/10"
app_tests_at_sync: "flutter test -> 00:44 +458: All tests passed! (review-fix/app-test.txt, final/app-test.txt와 같음, 기준 +441)"
app_analyze_at_sync: "flutter analyze -> 1 issue found. (기존 info test/support/fakes.dart:67:5 use_null_aware_elements, 기준선의 :54:5에서 줄 번호만 옮김, 새 문제 0; review-fix/analyze.txt)"
kolbi_core_tests_at_sync: "dart test -> 00:01 +320: All tests passed! (final/kolbi_core-test.txt, 기준 +324: 지운 금액 읽기·지역 낱말 표 행이 빠지고 새 시험이 더해짐). dart analyze -> No issues found! (final/kolbi_core-analyze.txt)"
kolbi_ui_tests_at_sync: "flutter test -> 00:01 +95: All tests passed! (review-fix/kolbi_ui-test.txt, final의 +92에 웹 검토 수정 시험 셋, 기준 +92)"
create_call_sites: "grep -rln '.create(' app/lib/features/calls/presentation/chat -> chat_call_start.dart 하나뿐(final/grep-checks.txt, 대화의 단일 출입구 그대로)"
key_logging: "final/key-logging-grep.txt: 로그 호출(log·logger·console)에 키·인증 머리 이름 0건. 키 값은 config.ts에서 읽어 각 제공자의 요청 머리(x-api-key, Authorization Bearer, x-goog-api-key)에만 들어감. Gemini는 ?key= 쿼리를 쓰지 않음"
acceptance_distinct_ac_ids: 25   # AC-001~AC-025, REQ/AC 25/25
ac_result: "25 / 25 PASS (§E.2 AC 결과표)"
coverage: "재지 않음. 서버에 @vitest/coverage-v8이 없고(새 의존 금지) Dart 쪽도 coverage 패키지가 없음. 새 소스마다 전용 시험 파일이 있음(§E.2 AC 표)"
frontmatter_status_transitions:
  spec.md: in-progress -> implemented   # version 0.1.3 -> 0.1.4, updated 2026-12-02, HISTORY 0.1.4 행
spec_body_annotation:   # sync 커밋은 본문 요구사항·인수 기준을 바꾸지 않음
  spec.md: "HISTORY 0.1.4 행만(sync 기록, AC 결과, 측정, 커밋, 계획과 다른 점 10개 요약, 소유자 웹 검토, 알려진 한계)"
  acceptance.md: "끝에 sync 주석 6줄(AC 결과, AC-024 해석 13/15, AC-025 확인, 계획과 다른 점, 웹 검토로 본 AC, 알려진 한계)"
changelog_entry_position: not-applicable   # 저장소에 CHANGELOG.md 없음. 사용자에게 보이는 변화는 README「대화로 부탁하기」·「실제 전화 걸기」에 적음
mx_scan: skipped   # 문서만 바꾼 sync. run이 단 @MX 표지(chat_call_start.dart의 @MX:WARN, assistant_screen.dart의 @MX:NOTE, domain/idempotency.ts·callService.ts의 표지)는 그대로
divergence:
  changed_files: "git diff --name-status 3e75e5c..HEAD (.moai 제외) -> 107개(추가 43, 고침 64), 6975 더함·1194 뺌. 영역별: server/src 52, server/eval 10, server/package.json 1, packages/kolbi_core 20, packages/kolbi_ui 3, app/lib 15, app/test 6"
  protected_paths: "git diff --stat 3e75e5c..HEAD -- '*pubspec.yaml' server/package.json -> server/package.json 한 파일(2 더함, 1 뺌: eval 스크립트 줄과 앞 줄 쉼표). pubspec.yaml 변경 0, pubspec.lock 변경 0"
  plan_deviations: 10   # 전문은 §E.2 "계획과 다른 점" 1~10
  test_notes:
    - "M1~M6 RED는 §E.2 'RED 증거'. M4 eval.test.ts와 M6 srv_features_test.dart는 test-after이며 이전 상태에서 실패함을 보인 기록이 있음"
    - "웹 검토 수정 a0db2fb의 RED는 red/review-user-chip.txt(색 Periwinkle, 높이 차 24px로 실패)"
owner_decisions:
  - "OD-1~OD-9: 2026-12-01 소유자 결정, 모두 권장값(spec HISTORY 0.1.1). OD-1 (B) 돈 종류 승인은 버튼만"
  - "plan-audit: review-1 FAIL 0.79 -> 0.1.2, review-2 PASS 0.87 -> 0.1.3(권고 반영)"
  - "웹 검토(2026-12-02): 소유자 \"확인했어\", 바꿀 것 없음. 사용자 말풍선 칩의 누를 곳이 글자 높이인 맞바꿈을 받아들임"
  - "서버 다루기: run·sync는 server/.env를 읽지 않음. sync는 서버를 띄우거나 멈추지 않음. 소유자 웹 검토의 연습 서버(8797)와 웹 앱(8790)은 오케스트레이터가 다룸"
owner_screen_review:   # 2026-12-02, AI 키 없는 연습 서버, Chrome 1456x839. 화면 내용은 오케스트레이터가 확인해 전함
  - note: "예약 부탁의 통화 중 승인 '1인당 예약금 1만 원을 결제할까요?', 첫 칩 '1만 원까지만'"
    decision: "확인(REQ-015, REQ-016, AC-015, AC-016)"
  - note: "글로 쓴 '승인'에 '돈이 걸린 승인은 [승인] 버튼으로 확정해 주세요'로 답하고 승인하지 않음"
    decision: "확인(REQ-017, AC-017, OD-1 (B))"
  - note: "끝 번호 0486: 업무 카드 '실패 · 통화 중', '상대가 통화 중이었어요', [다시 걸기]"
    decision: "확인(REQ-022, REQ-023, AC-022 (i), AC-023)"
  - note: "사용자 말풍선의 번호 칩이 Periwinkle 바탕 위 Periwinkle 글자로 보이지 않고 줄이 벌어짐"
    decision: "a0db2fb에서 고침: 말풍선 글자색과 밑줄의 글 안 칩, 누를 곳은 글자 높이(글 흐름을 위한 맞바꿈, 받아들임), 도우미 말풍선 칩은 48px 그대로. 다시 확인함(REQ-020, AC-020)"
  - note: "연습 요약은 키가 없어 '자동 요약(검증되지 않음)'"
    decision: "그대로(키 없는 연습 서버의 기존 동작)"
known_limits:
  - "KAT가 받은 전화에 answered/in-progress 알림을 보내는지 모름. 보내지 않으면 터널 고장이 media_failed 대신 DIAL_UNCONFIRMED 문장과 dial_failed로 보임(§E.2 남은 위험 1)"
  - "KAT 미디어 소켓 시점(울리기 전에 열면 AI 계획이 통화에 거의 쓰이지 않음, 남은 위험 2)"
  - "KAT 시작 요청 Idempotency-Key(= task.id) 중복 차단을 KAT가 지키는지(남은 위험 3)"
  - "받지 않은 completed에서도 터널 단서 문장이 보임(남은 위험 6). answered 알림이 확인되면 둘째 문장을 뺄지 정함"
  - "--live 평가 전이라 callAt 오탐률과 작업별 기본 모델(OD-2)을 정하지 않음. 지금은 모든 작업이 OPENAI_MODEL"
  - "/v1/config를 모를 때도 judgeFirst를 보냄(다른 점 5): 실제 통화 서버에서 첫 자동 검색에 판단 호출이 하나 더 생길 수 있음(3초 이하)"
  - "커버리지 수치 없음(커버리지 패키지 없음)"
  - "AI 키 없는 연습 서버라 사람·걸 시각 분기, 관련성, AI 개체 구간은 화면으로 보지 않음(시험으로만)"
debt_carried:
  - "실제 제공자(Anthropic·Gemini·OpenAI) 응답 꼴은 공식 문서 예시와 기록 꼴 시험으로만 확인"
  - "server/.env.example에 새 환경 변수 이름(ANTHROPIC_API_KEY, GEMINI_API_KEY, AI_ROUTE_*, AI_TIMEOUT_*_MS)이 없음. README 표에만 적음"
handoff:
  - "SPEC-SCHED-001: callAt·targetKind로 예약 전화와 사람 상대(연락처). 지금 앱은 걸 시각이면 자동으로 걸지 않고 안내, 사람이고 번호가 없으면 번호를 물음"
  - "SPEC-SRV-002: 대화 맥락 해석(intent·edits), 통화 중 지시, 첨부 읽기, 12 §1.2 표의 SRV-002 행"
  - "소유자: --live 평가(npm --prefix server run eval -- --live --task <task> --route <provider:model,…>)로 작업별 기본 모델 결정(OD-2)"
owner_checks_pending: ["실제 통화(KAT)의 answered/in-progress 알림과 미디어 소켓 시점", "KAT Idempotency-Key 중복 차단", "받지 않은 통화의 터널 문장", "--live 평가(callAt 오탐, 작업별 기본 모델)"]
docs_updated: [".moai/project/structure.md", ".moai/project/tech.md", ".moai/project/codemaps/{modules,dependencies,data-flow,entry-points}.md", ".moai/specs/EPIC-KOLBI-APP/overview.md", "docs/product/11_ARCHITECTURE.md", "docs/product/12_IMPLEMENTATION_PLAN.md", "README.md"]
```

### sync 감사 1차 후속 (2026-12-02)

감사 1차(`SPEC-SRV-001-audit-1.md`, PASS-with-debt 0.887, M# 0건)의 S1·N1·N2·N4를 PR 전에 고쳤다. 코드 커밋은 `c638e8b`(`fix(SPEC-SRV-001): honour the call-time signal on every auto-start path; tighten the 원 boundary`).

- **S1 (걸 시각 신호를 기능 목록과 상관없이 따름)**: 원인은 `assistant_screen.dart`의 `_intake`가 사람 분기와 걸 시각 분기를 함께 `targetAware`(`/v1/config`에 `intake_target`이 있음)로 묶은 것. AI 해석이면 `server`가 null이라 `currentServerInfo`만 보는데, 설정을 아직 못 읽었거나 실패했거나 기능 목록에 `intake_target`이 없으면 걸 시각 분기를 건너뛰고 `autoDialReady`(걸 시각을 보지 않음)로 카운트다운이 열렸다. 고침: `_targetBranch`를 늘 부르고 `targetAware`는 사람 분기에만 쓴다. 옛 서버는 `callAt`·`callAtRequested`를 보내지 않으므로 이 신호 자체가 새 서버의 증거다. 장소 카드 쪽(`place_candidates_card.dart`의 자동 고르기와 직접 고른 장소)은 이미 `PlaceSearchStart.scheduled`(= `result.scheduled`)만 보아 기능 목록과 상관없이 막고 있었고, 이제 그 앞에 안내 줄도 나온다. 확인 카드의 "시작" 명령(사용자가 직접 누름)은 자동 시작이 아니라 그대로 둠.
  - 시험(`app/test/srv_features_test.dart`): 서버 정보 모름(`/v1/config` 실패)·`features {}`·`features {idempotency}` 셋 × `callAt`+`callAtRequested`·`callAtRequested`만 둘 = 여섯 경우에서 10초 뒤 카운트다운 0, 시작 요청 0, 안내 줄 1, 확인 카드. `intake_target` 없는 장소 부탁 + `callAtRequested`: 안내 줄, 자동 고르기 없음, 직접 고른 장소는 확인 카드, 시작 요청 0. 시험 도구 `HoldingCallsRepository`에 `serverInfoError`를 더함(`app/test/chat_test.dart`).
  - RED: `.moai/state/verify/SPEC-SRV-001/red/audit1-s1-app.txt`(두 시험 모두 안내 줄 `Expected: <1> Actual: <0>`로 실패).
- **N1 (`원` 경계)**: 원인은 공백을 뺀 글에서 "꼴 바로 뒤가 `원`"만 본 것이라 "2 원하시면"이 "2원하시면"이 되어 2를 원 단위 금액으로 읽음. 고침(`server/src/domain/approvalDetails.ts`): 공백을 빼기 전 원문에서 `원` 다음 글자를 보아, 끝·공백·한글 아닌 글자이거나 붙는 조사·셈 낱말(`을`·`를`·`이`·`은`·`는`·`의`·`에`·`으로`·`로`·`까지`·`만`·`씩`·`도`·`과`·`와`·`부터`·`권`·`어치`·`짜리`·`입니다`·`인데`·`정도`)일 때만 단위로 인정. 영어 `won`도 뒤에 영문자가 오면 거절("wonderful"). 기존 경계 22행은 그대로 통과하고, 인정 7행("1만 원 결제", "원어치", "원권", "원씩", "원입니다", "원까지", "원.")과 거절 5행("2 원하시면", "2 원하시나요", "3 원해요", "2원한다면", "10 wonderful")을 더함. RED: `red/audit1-n1-server.txt`(거절 5행 실패).
  - design.md §4.3의 경계 규칙 (2)는 "꼴 바로 뒤가 `원`"이라고만 적었다. 이번 고침은 그 안에서 더 좁히는(놓치는 쪽, 안전) 것이라 SPEC 본문(design·acceptance)은 바꾸지 않고 여기에만 기록한다. 붙여 쓴 "1만원결제"처럼 목록 밖 낱말이 바로 붙으면 이제 금액 칩이 생기지 않는다(놓치는 쪽).
- **N2 (금액 상한 표현)**: SPEC REQ-015는 "1 이상 1억 미만", 코드는 `amount < MAX_AMOUNT`. 문서를 코드에 맞춤: `docs/product/11_ARCHITECTURE.md` §4.6 "1억 원 미만", `.moai/project/structure.md` "1억 미만".
- **N3 (받은 뒤·미디어 전의 AI 계획을 버림)**: 고치지 않음. 지시문을 보낸 뒤 바꾸는 일이 없어 안전한 쪽이고 AC-008 범위 밖. KAT 미디어 시점(알려진 한계)과 함께 볼 일로 남김.
- **N4 (버튼만 범위)**: 11 §4.6에 "앱이 모르는 승인 종류도" 말·글 승인을 받지 않고 버튼으로만 결정한다고 더함(코드 `ApprovalKind.needsButton`의 `unrecognized`, AC-017).

측정(`.moai/state/verify/SPEC-SRV-001/audit1-fix/`, 고침 뒤 작업 트리):

- `npm --prefix server test` → `Test Files  37 passed (37)`, `Tests  660 passed (660)`, exit 0 (648 + 12행)
- `cd server && npx tsc --noEmit` → exit 0
- `cd app && flutter test` → `00:44 +460: All tests passed!`, exit 0 (458 + 2)
- `cd app && flutter analyze` → `1 issue found.` 기존 info `test/support/fakes.dart:67:5 use_null_aware_elements`뿐, 새 문제 0 (exit 1은 기준선과 같음)
- `cd packages/kolbi_core && dart test` → `00:01 +320: All tests passed!`, exit 0

## §F Phase 4 Mode Selection

- 입력: Tier L, 마일스톤 6, 파일 60개 이상, 서버(TypeScript)·kolbi_core(Dart)·app(Flutter) 세 영역, 코딩 위주, 병렬 이득 낮음(M4는 M3, M5는 M3, M6은 M5에 기댐).

| 방식 | 선택 | 이유 |
|---|---|---|
| direct | 아님 | 작은 수정이 아님 |
| serial | **선택** | 마일스톤이 차례로 기대고 같은 파일(`call_models.dart`, `callService.ts`)을 여러 마일스톤이 고침 |
| fanout | 아님 | 코딩 위주, 동시에 쓰면 충돌 |
| sweep | 아님 | 같은 변환을 많은 파일에 하는 일이 아님 |

Decision: serial

한 manager-develop이 M1부터 M6까지 차례로 했다. 코딩 작업은 병렬로 나눌 몫이 적고(Anthropic 안내), 서버 응답 모양이 정해져야 kolbi_core·앱을 쓸 수 있어 차례 실행이 맞다.
