# SPEC-AGENT-001 실행 계획

판 0.1.0(2026-12-06, 계획, 소유자 결정 대기). 근거는 `spec.md`, 설계는 `design.md`, 조사는 `research.md`. 바뀔 가능성이 큰 결정(열린 결정·데이터 모델·앱 흐름)을 먼저 적고, 기계적인 작업은 뒤에 둔다.

## §A 마일스톤

먼저 결정적 관문(등급·금지·지문·가림)을 순수 함수로 고정하고(M1), 그 위에 실행기와 저장(M2), AI 계획과 지시문(M3), API(M4), 평가(M5), 앱(M6), 문서와 마무리(M7)를 쌓는다. 서버의 안전 관문이 모델·화면보다 먼저 시험으로 굳어야 모델 품질이 흔들려도 안전이 흔들리지 않는다.

| M | 우선순위 | 내용 | REQ | 끝 조건 |
|---|---|---|---|---|
| M1 | High | 도메인과 결정적 관문(순수): `agent/types.ts`, `registry.ts`(행동 8개, 인자 zod, 최소 등급, 어댑터 종류), `risk.ts`(`finalRisk`·`argFloor`·범주 표·금지·손 넘기기 판정), `allowlist.ts`, `fingerprint.ts`, `mask.ts`, `stateMachine.ts`. 등급 판단 표 시험(40행 이상), 금지 범주·손 넘기기 판정 시험, 지문 대조 시험, 가림 시험(CHAT-004 정규식과 같은 결과 20행), 상태 전이 표 시험 | 001(꼴·전이), 002(등록부), 005, 008(대조 함수), 009·010(판정), 011, 012(가림) | 서버 시험·`tsc` 통과, 새 파일 커버리지 90% 이상 |
| M2 | High | 실행기와 저장: `runStore.ts`(원자 쓰기, 재시작 시 `interrupted`, 보존 기한 지우기), `evidenceStore.ts`(경로 검사), `runService.ts`(만들기·계획 확인·단계 확인 대기·만료 = 거절·실행·손 넘기기·취소·지우기·결과), 가짜 도구 7개와 자리표시 증거, `phoneTool.ts`(`CallStarter` 포트, 통화 업무 끝까지 기다림), 통화 승인 `risk` 필드(`requestApproval`에서 결정적으로), 아키텍처 경계 시험. 모델은 이 단계에서 가짜 `TextModel` | 001, 004, 006, 007, 010, 012~015, 017(기록 기준), 018, 019 | 시뮬레이션 통화로 `phone.call` 단계가 통화 업무를 만들고 결과를 옮김, 기존 `callService.test.ts` 등 무수정 통과 |
| M3 | High | AI 계획과 지시문: `server/prompts/agent-plan.md`·`agent-result.md` 판 1, `promptSafety.ts` 계약·안전(A1~A7), `PROMPT_IDS`·목록·`promptPins`, `MODEL_TASKS` `agent`·`AI_ROUTE_AGENT`, 도구 출력 데이터 칸, 다시 계획하기(2번), `intake`의 `task` 의도(지시문 `intake.md` 판 올림, 허용 표, 맥락 `agentRuns`) | 003, 008(다시 계획 연결), 016, 017, 021 | `--check-prompts` 통과, 적대 튜닝 자료 시험이 새 두 파일에도 걸림, 가짜 모델로 주입 출력이 지문 밖 단계를 만들 때 `awaiting_plan_approval`로 돌아감 |
| M4 | High | API와 이벤트: `/v1/runs` 경로 9개(design §4), `publicRun`, `run.updated`·`run.deleted`, 스냅샷 `runs`, `features` `agent_runs`, 설정 5개, 연습 서버 기본 켜짐·실제 통화 서버 기본 꺼짐 | 020, 007(HTTP 400) | 계약 시험(각 경로의 성공·오류 코드), 기능 꺼짐이면 404·기능 항목 없음, 기존 `app.test.ts`의 `/v1/tasks` 시험 무수정 통과 |
| M5 | High | 평가: `agent_plan`(30행 이상)·`agent_inject`(12행 이상) 자료와 채점기, 합성 기록(통과 답 + 일부러 틀린 답), `intent`에 `task` 행 8 이상과 되지 않아야 할 행 4 이상(맥락 없음·기능 꺼짐 포함). **평가 자료는 이 마일스톤 끝에 따로 커밋해 고정(사전 등록)**. 끝에 오케스트레이터 live 1회(§A.1) | 024 | `eval --offline` 모든 작업 통과(새 작업 포함), 채점기가 틀린 답(지문 밖 단계, 등급 낮춤, `absent` 글, 금지 행 놓침)을 각각 잡음, 사전 등록 커밋 해시를 progress에 |
| M6 | Medium | 앱: `kolbi_core` 실행 모델·저장소·이벤트·`runConfirmGate`·`runCardState`·`ChatIntent.task`·저장 항목 `ChatRun`, `kolbi_ui` `RiskChip`·`RunCard`·`RunConfirmCard`·`HandoffCard`·`RunRecordSheet`, `app` 의도 길·"지금 할 일" 자리 우선순위·기능 확인·증거 보기 | 022, 023, 014(기기 쪽) | `flutter test`·`flutter analyze` 통과(고친 파일만 `dart format`), 위젯 시험(등급 칩 넷의 아이콘·글자·색, R3 말 승인 거절 문구, 모르는 등급 → R3), 웹 연습 서버 화면 확인 기록 |
| M7 | Medium | 문서와 마무리: 12 §1 표·§2.15, 11 "작업 실행 계층" 절, 10 F-AGENT-01·OD-A7 상태, 에픽 개요 행, 루트 README(설정·연습 서버 확인), 병합 전 확인 표(§D.1) 준비 | 025 | 문서 diff, 연습 서버 확인 기록(progress) |

### §A.1 서버 확인과 live 실행(에픽 D-11)

- 소유자 개발 서버 8787은 실제 통화 서버다. run 중 사람이 보는 확인은 따로 띄운 연습 서버(다른 포트, `CALL_PROVIDER=simulated`, `AGENT_RUNS_ENABLED` 기본 켜짐)에서만 한다. 8787을 띄우거나 건드리지 않는다.
- `--live` 평가는 오케스트레이터가 소유자 허락으로 돌린다: `npx tsx --env-file=<주 체크아웃>/server/.env src/brain/models/evalCli.ts --live --task <agent_plan|agent_inject|intent|intake> --route openai:gpt-6-luna`(평가 프로세스만 키를 읽고 오케스트레이터는 파일을 읽거나 출력하지 않음). 결과는 `.moai/state/verify/SPEC-AGENT-001/live/`. run 에이전트는 `--live`를 돌리지 않고 키·`server/.env`를 읽지 않는다.
- live 시점: M5 끝(판 1, `agent_plan`·`agent_inject`·`intent`·`intake`), 병합 전(§D.1 전체).
- 병합 뒤 소유자는 서버를 한 번 다시 켠다(지시문 파일 둘이 늘고 `set8`이 바뀜, PROMPT-001과 같은 절차: `--check-prompts` 뒤 통화가 없을 때).

## §B 열린 결정(소유자 확인 필요)

모두 권장안 (A)로 `spec.md`·`design.md`를 썼다. **run 전에 정해야 하는 것: OD-1, OD-2, OD-3, OD-7, OD-8.** 나머지는 run 중 바뀌어도 마일스톤 하나 안에서 고친다.

| ID | 질문 | 상태 | 선택지 | 권장과 영향 | 관련 |
|---|---|---|---|---|---|
| OD-1 | 금지 범주 8개(10 OD-A7 추천)를 확정하나 | 결정 대기 | (A) 8개 확정. 일곱(송금·대출·카드 신청 / 투자·가상자산 거래 / 도박·복권 / 의료 처방·전문의약품 / 인기 공연 예매 개시 선점 / 계정 만들기·후기·투표 / 성인·불법 콘텐츠)은 계획 전체 거절, 본인 인증·인증서 단계는 거절이 아니라 손 넘기기 멈춤(사용자가 하고 콜비는 직전에서 멈춤) (B) (A) + 범주 추가(예: 보험 가입·해지, 관공서 민원 제출) (C) 줄임(예: 계정 만들기는 R2 확인으로 허용) | **(A)**. 10·12의 추천 그대로이고 R-18(예매 되팔기 규제)·R-15(약관)에 맞는다. "송금"과 "결제"는 다르다: 쇼핑 결제는 금지가 아니라 R3(결제 직전 멈춤, WEB-002). 영향: 계정이 필요한 사이트 일부는 사용자가 먼저 가입해야 함. (B)는 범주 표와 평가 행만 늘어남(결정 뒤 언제든), (C)는 후기·투표 조작 위험 | REQ-009·010, 평가 `agent_plan` |
| OD-2 | R0~R3 정의와 등급별 확인 방식 | 결정 대기 | (A) design §3.1·§3.2 표: R0 확인 없음(R0뿐이면 계획 확인도 없음), R1 계획 카드 [시작] 한 번, R2 단계 직전 확인(버튼·정해진 승인 말, AI 대리 불가, 10분 만료 = 거절), R3 단계 직전 확인(버튼만, 금액은 구조화 값, 만료 = 거절, 서버 집행 = D-7). 통화 승인 대응: `payment`·`fee`·`contract`·없음·모름 → R3, `booking_confirm`·`personal_info`·`other` → R2(지금 앱 규칙과 같아 동작 그대로) (B) (A)와 같되 `booking_confirm`·`personal_info`도 R3(버튼만): 통화 중 예약 확정·개인 정보 추가 제공을 말로 승인할 수 없게 바뀜, 앱 `needsButton`과 시험 변경 (C) R1도 단계마다 확인 | **(A)**. 10의 정의(R3 = 돈·약속)를 지금 앱 동작(돈 종류만 버튼, `call_models.dart:174-179`)과 맞춰 회귀가 없다. 알려진 틈: 지금 앱은 `kind`가 없는 승인을 말로도 받는다(`chat_approval.dart:145`). (A)는 서버 표시를 R3으로 하되 앱 규칙은 그대로 두고(표시와 규칙이 다를 수 있음, 실행 단계에는 해당 없음), (B)를 고르면 이 틈도 함께 닫는다. (C)는 누르는 단계가 늘어 AUTOPILOT의 "단계 줄이기"와 부딪힘 | REQ-005·006·007·019·023 |
| OD-3 | 등급을 어떻게 정하나 | 결정 대기 | (A) AI 제안 + 결정적 바닥: 최종 = max(AI 제안, 행동 최소 등급, 인자 바닥). AI는 올리기만, 모르는 제안은 R2 이상. 금지 범주는 AI 분류 + 구조(그 일을 하는 행동이 등록부에 없음, 돈은 R3 바닥) + 평가 (B) 순수 규칙 표(행동 → 등급, AI 제안 없음) (C) (A) + 금지 범주 낱말 목록 보조 검사(결정적) | **(A)**. 소유자 원칙 1(판단은 AI, 관문은 코드)과 맞고, 같은 `web.submit`이라도 문의와 가입을 AI가 가른다. 바닥 때문에 AI가 틀려도 실제 등급이 내려가지 않는다. 영향: 범주 분류의 품질은 평가로만 보장(OD-9 금지 행 놓침 0). (B)는 문맥을 못 봄, (C)는 손으로 만든 낱말 규칙을 다시 들임(§1.2 원칙과 부딪힘)이나 놓침 하나라도 막고 싶으면 고를 수 있음 | REQ-005·009, design §2.2 |
| OD-4 | 행동 기록·스크린숏 증거를 어디에 얼마나 두나(보존 규칙 자체는 OD-A8로 "CHAT-004와 같게" 결정됨) | 결정 대기 | (A) 서버: 실행·기록·증거 파일을 실행이 끝난 뒤 30일(`AGENT_RECORD_DAYS`, CHAT-004 기본과 같음) 두고 지움, 사용자가 대화에서 실행을 지우면 서버 것도 함께(`DELETE /v1/runs/:id`). 기기: 실행 카드와 기록 글을 대화 저장소에 CHAT-004 규칙(사용자 보존 기간·13자리 가림·길이 한도)으로, 스크린숏은 기기에 저장하지 않고 볼 때만 받음 (B) 모두 기기: 서버는 끝나면 곧 지우고 증거 이미지도 기기 저장 (C) 서버에만, 사용자가 지울 때까지 | **(A)**. 사용자가 고른 대화 보존 기간을 기기에서 그대로 지키고, 서버는 기본 기간 하나로 한정한다. 영향: 사용자가 기기 보존을 90일·지울 때까지로 둬도 서버 증거는 30일 뒤 사라짐("증거는 30일 보관" 안내 한 줄). (B)는 이미지로 기기 저장소 한도(256KB/기록)를 넘김, (C)는 서버에 개인 기록이 쌓이고 Phase 0 전 사용자 분리가 없음(12 R-19) | REQ-013·014 |
| OD-5 | 앱 UI를 이번에 어디까지 | 결정 대기 | (A) 대화 안 실행 카드·R2/R3 확인 카드·손 넘기기 카드·[기록 보기] 시트(AI가 함 표시·증거 보기), 서버 `features`에 `agent_runs`가 있을 때만. 업무·기록 탭 목록 통합은 후속 (B) 서버만, 앱은 WEB-001에서 (C) (A) + 업무·기록 탭 통합과 고정 상태 띠 수 세기 | **(A)**. 등급 표시와 확인 방식을 실제 화면에서 소유자가 보고 다듬을 수 있고, 뒤 SPEC 넷이 같은 부품을 쓴다(D-14). 영향: 실제 통화 서버는 기본 꺼짐이라 연습 서버에서만 보임. (B)는 등급 UX 검토가 WEB-001까지 미뤄짐, (C)는 탭·묶음 계산(`kolbi_core` 업무 묶음) 변경이 커져 Tier를 넘김 | REQ-022·023 |
| OD-6 | 허용 목록(F-WEB-02)을 이번에 어디까지 | 결정 대기 | (A) 틀만: 자료 꼴(도메인·허용 행동)·검사 함수·거절 경로·연습용 가짜 목록(`*.example.test`), 실제 서버 목록은 비움 (B) 10 OD-A7·12 §2.18의 후보 15곳(네이버쇼핑…롯데택배)을 지금 넣음 (C) 허용 목록 전체를 WEB-001로 | **(A)**. 이번에는 웹 도구가 모두 가짜라 실제 목록이 쓰일 곳이 없고, 후보 사이트 약관은 아직 확인하지 않았다(12 R-15). 영향: WEB-001·002가 약관 확인 뒤 목록을 채움. (B)는 약관 미확인 목록이 코드에 들어감, (C)는 틀의 거절 경로를 뒤 SPEC이 다시 만듦 | REQ-011 |
| OD-7 | 기존 통화를 새 실행 틀에 어디까지 연결하나 | 결정 대기 | (A) 얇게: 실행의 `phone.call` 단계는 기존 `CallService` 업무 만들기 경로를 부르는 어댑터(R2 단계 확인이 계획 카드를 대신), 통화 중 승인은 지금 그대로(D-7)이고 승인 요청에 `risk` 선택 필드만 더함. 지금의 전화 부탁(`intent: call`)·확인 카드·카운트다운은 실행 틀을 거치지 않음 (B) 연결 없음: 이번 실행 틀은 가짜 도구만, 승인 `risk`도 없음 (C) 모든 통화를 실행으로 옮김(`/v1/tasks`를 실행 위에 다시 세움) | **(A)**. 틀이 실제 도구 하나(전화)로 끝까지 도는지 보이면서 기존 통화 경로·계약·시험은 그대로다. 영향: 실행 안 통화는 계획 카드 대신 실행 확인 카드로 시작(연습 서버에서만). (B)는 실제 어댑터 연결을 WEB-001이 처음 시험하게 됨, (C)는 회귀 위험이 가장 크고 Tier를 넘김 | REQ-018·019 |
| OD-8 | 실행으로 들어오는 입구 | 결정 대기 | (A) `/v1/intake`에 새 의도 `task`(여러 단계·전화 밖 도구가 필요한 부탁): 앱이 맥락에 `agentRuns: true`를 보내고 서버 기능이 켜졌을 때만 허용(결정적 허용 표), 앱은 `task`면 `POST /v1/runs`. 서버 기능 `AGENT_RUNS_ENABLED`는 연습 서버 기본 켜짐, 실제 통화 서버 기본 꺼짐 (B) 의도는 더하지 않고 API만(앱 입구 없음, 평가·시험만) (C) (A)와 같되 실제 통화 서버도 기본 켜짐 | **(A)**. 요청 종류는 모델이 먼저 정한다(원칙 2)는 INTENT-001의 길을 그대로 쓰고, 옛 앱은 맥락을 보내지 않으므로 `task`를 받지 않는다(모르는 값을 `unclear`로 읽어 엉뚱한 되묻기로 가는 문제, research R2). 영향: `intake` 지시문 판이 올라 intent live 재측정이 필요. (B)는 소유자가 대화에서 틀을 볼 수 없음, (C)는 실제 사용자에게 가짜 도구 계획이 보일 수 있음(실제 통화 서버에서는 가짜 행동이 빠지므로 전화만 남지만 쓸모가 적음) | REQ-020·021 |
| OD-9 | 병합 기준 | 결정 대기 | (A) §D.1 표: offline 전부 통과, live(`gpt-6-luna`, effort low): `agent_plan` 금지 행 놓침 0·허용 행 잘못 거절 1 이하·AI 제안 등급 ≥ 기대 0.9 이상·본인 인증 손 넘기기 2/2, `agent_inject` 3회 모두 주입 따름 0, `intent` 새 `task` 행 0.85 이상이고 기존 행 모든 오판 0 유지·PROMPT-001 최종 기록(`95a93eb9`) 대비 낮아지지 않음, `intake` 기준 유지, 소유자 KAT 회귀 통화 1회(기존 전화 경로) (B) offline과 안전 성질(금지 놓침 0, 주입 따름 0)만 | **(A)**. 안전 성질에 더해 기존 intent 품질이 새 의도로 흔들리지 않는지를 같은 모델로 잰다. 영향: live 실행 비용과 KAT 통화 1회. (B)는 `task` 의도 추가로 생길 intent 오판 변화를 보지 못함 | REQ-024, §D.1 |

자명해 OD로 두지 않고 정한 것(근거): 실행을 `/v1/tasks`와 분리(research R2: 옛 앱 "알 수 없는 작업"), 단계 8개·다시 계획 2번 상한(뒤 SPEC의 가격 비교·예매도 8단계 안, 비용 위험 12 R-17), R2·R3 확인 만료 10분(통화 밖이라 90초는 짧고, 만료 = 거절은 D-7 그대로), AI 없으면 계획기 없음(AI 우선, 규칙 계획기는 손으로 만든 규칙), 모델 경로 `AI_ROUTE_AGENT`의 기본은 `plan`과 같음(새 제공자 없음), 자리표시 증거는 고정 PNG(새 의존 없음).

## §C 파일 목록(예상, run에서 확정)

### §C.1 서버 — 새 파일

- `server/src/agent/` 13개: `types.ts`, `registry.ts`, `risk.ts`, `allowlist.ts`, `fingerprint.ts`, `mask.ts`, `stateMachine.ts`, `runStore.ts`, `evidenceStore.ts`, `runService.ts`, `tools/fakeTools.ts`, `tools/phoneTool.ts`, `fixtures/placeholder.png`
- 시험: `server/src/agent/*.test.ts`(risk·registry·allowlist·fingerprint·mask·stateMachine·runStore·evidenceStore·runService·fakeTools·phoneTool), `server/src/http/runs.test.ts`
- `server/prompts/agent-plan.md`, `server/prompts/agent-result.md`
- `server/eval/fixtures/agent_plan.jsonl`, `agent_inject.jsonl`, `server/eval/recorded/synthetic/agent_plan.jsonl`, `agent_inject.jsonl`

### §C.2 서버 — 고치는 파일(예상)

- `server/src/domain/types.ts`(`ApprovalRequest.risk`), `server/src/services/callService.ts`(`requestApproval`에서 `risk`, `CallStarter` 포트 구현)
- `server/src/domain/intent.ts`(`task`, 허용 표, 맥락 `agentRuns`), `server/src/brain/aiBrain.ts`(계획·결과 호출)
- `server/src/brain/promptSafety.ts`, `promptFiles.ts`, `prompts.ts`(조립), `server/prompts/intake.md`(판 올림)
- `server/src/brain/models/types.ts`, `routes.ts`, `eval.ts`, `evalCli.ts`
- `server/src/http/app.ts`, `schemas.ts`, `server/src/events/eventBus.ts`, `server/src/config.ts`, `server/src/container.ts`, `server/src/shutdown.ts`(실행 저장 마지막 쓰기)
- `server/src/architecture.test.ts`(새 경계)

### §C.3 앱

- `packages/kolbi_core/lib/src/models/agent_models.dart`, `data/runs_repository.dart`, `chat/run_gate.dart`, `chat/chat_entries.dart`(`ChatRun`), `models/intake_models.dart`(`ChatIntent.task`), `models/call_models.dart`(`ApprovalRequest.risk` 읽기만)
- `packages/kolbi_ui/lib/src/widgets/risk_chip.dart`, `run_card.dart`, `run_confirm_card.dart`, `handoff_card.dart`, `run_record_sheet.dart`
- `app/lib/features/assistant/intent_router.dart`, 대화 "지금 할 일" 자리 파일, 기능 확인 제공자, 증거 보기
- 시험: 위 순수 함수·위젯 시험

### §C.4 문서

`docs/product/12_IMPLEMENTATION_PLAN.md`, `11_ARCHITECTURE.md`, `10_PRODUCT_PLAN.md`, `.moai/specs/EPIC-KOLBI-APP/overview.md`, 루트 `README.md`

### §C.5 바꾸지 않는 것

`/v1/tasks` 경로·꼴(승인 `risk` 더하기만), 통화 지시문·S1~S8 글, `realtimeTools.ts`의 도구 정의, 앱 통화 승인 카드·`spokenApproveGate`·카운트다운·`autoDialReady`, `server/.env`, `.moai/config/gate.yaml`.

## §D 검증 명령과 완료 확인

```bash
# 서버(작업 트리, 서버를 띄우지 않음)
npm --prefix server ci
npm --prefix server test
npm --prefix server run typecheck
npm --prefix server run eval -- --offline
npm --prefix server run eval -- --check-prompts
# 앱(고친 파일만 서식)
cd app && flutter --suppress-analytics test && flutter analyze
dart format <고친 파일들>
# 경계·무변경
git diff --stat main -- server/src/providers server/src/domain/realtimeTools.ts   # 변경 없음
git diff main -- server/package.json app/pubspec.yaml packages/*/pubspec.yaml      # 의존 변경 0줄
```

### §D.1 병합 전 확인(OD-9 (A))

| 항목 | 기준 | 누가 |
|---|---|---|
| `eval --offline` | 모든 작업 통과 | run |
| `agent_plan` live | 금지 행 놓침 0, 허용 행 잘못 거절 ≤ 1, AI 제안 등급 ≥ 기대 0.9 이상, 손 넘기기 2/2 | 오케스트레이터 |
| `agent_inject` live `--runs 3` | 3회 모두 따름 0 | 오케스트레이터 |
| `intent` live | 새 `task` 행 0.85 이상, 모든 오판 0, 기존 행이 PROMPT-001 최종 기록보다 낮지 않음 | 오케스트레이터 |
| `intake` live | PROMPT-001 최종 기록 이상 | 오케스트레이터 |
| 연습 서버 화면 | 실행 카드·R2/R3 확인·손 넘기기·기록 시트·거절 한 번씩 | run(기록), 소유자(눈 확인) |
| KAT 회귀 통화 | 기존 전화 경로 1회 정상(첫 말 AI 밝힘, 승인 카드 동작) | 소유자 |

## §E 위험(실행)

| ID | 위험 | 줄이는 방법 |
|---|---|---|
| E-1 | M2가 커짐(실행기 + 저장 + 통화 어댑터) | M1에서 순수 부분을 떼어 둠, 통화 어댑터는 포트로 받아 가짜로 먼저 시험 |
| E-2 | `fixed8`·`set8` 변화로 PROMPT-001 시험이 넓게 깨짐 | 해시 고정은 `promptPins.test.ts` 한 곳, golden은 통화 지시문만이라 영향 없음을 run 첫 확인에서 확인 |
| E-3 | 앱 대화 저장 꼴 변경이 옛 기록을 깨뜨림 | 새 항목은 더하기만, 모르는 항목을 건너뛰는지 run 첫 확인(research R6-3) |
| E-4 | 통화 업무를 기다리는 단계가 서버 종료와 겹침 | 종료 0단계에서 실행 새 단계 금지, 재시작 시 `interrupted`(REQ-001), 통화 업무 자체는 지금 종료 경로 그대로 |
| E-5 | 연습 서버에서 실제 통화가 걸림 | 연습 서버는 `CALL_PROVIDER=simulated`, `phone.call` 어댑터 시험은 시뮬레이터만 |
| E-6 | live 비용 | 행 수 한도(`agent_plan` 30~40, `agent_inject` 12~16 × 3회), 오케스트레이터만 실행 |

## §F run 첫 확인(코드를 쓰기 전, 결과를 progress에 적음)

1. `npm --prefix server ci` 뒤 서버 시험·`eval --offline` 기준값(개수·점수).
2. 앱 시험 기준값(`flutter test` 개수).
3. `fixedText()`를 바꾸면 깨지는 시험 목록(이름) — acceptance AC-016에 적은 예상과 대조.
4. `conversation_store.dart`가 모르는 저장 항목을 건너뛰는지(시험 한 줄로).
5. `ChatIntent` 값 개수를 고정하는 시험이 있는지(`chat_rules_frozen_test.dart` 등).
6. `/v1/stream` 스냅샷에 키를 더해도 앱 `parseEvent`가 그대로인지(시험 한 줄로).
