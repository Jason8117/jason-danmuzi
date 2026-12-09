# 에픽 EPIC-KOLBI-APP — 콜비 앱의 모듈화와 확장 기반

작성: 2026-11-26, jason (manager-spec). 상태: 계획 단계(SPEC-MODULE-001 `completed`(2026-11-27), DESIGN-001 `completed`(2026-11-27), SHELL-001 `completed`(2026-11-27), ASSIST-001 `completed`(2026-11-28), PLACE-001 `completed`(2026-11-28), ROUTINE-001 `completed`(2026-11-29), AUTOPILOT-001 `completed`(2026-11-29), CHAT-001 `completed`(2026-11-29), CHAT-004 `completed`(2026-11-30), 나머지 두 SPEC은 요약만 있음, CHAT-002 `completed`(2026-11-30), CHAT-005 `completed`(2026-12-01), SRV-001 `completed`(2026-12-02), SCHED-001 `completed`(2026-12-02, sync 감사 2차 PASS 0.887), INTG-001 `completed`(2026-12-03, sync 감사 2차 PASS 0.90), CHAT-003 `completed`(2026-12-03, sync 감사 2차 PASS 0.89). INTENT-001 `completed`(2026-12-04, sync 감사 1차 PASS 0.867, 병합 전 소유자 `--live --task intent`). SRV-002 `completed`(2026-12-05, sync 감사 1차 PASS 0.95, 병합 전 소유자 `--live --task intent`·`vision`과 실제 통화 한 번). PROMPT-001 `completed`(2026-12-06, sync 감사 2차 PASS 0.89, 최종 판 2 `set8 95a93eb9`, 병합 전 소유자 KAT 실제 통화 2회). AGENT-001 run 완료(2026-12-07, SPEC 0.1.5 `in-progress`, sync 감사·PR① #19 병합·소유자 KAT 회귀 통화 1회 대기). WEB-001 run 중(2026-12-10, PR① 서버 병합 대기, PR② 입구·앱·문서, 병합 전 소유자 KAT 회귀 통화). MODULE·DESIGN·SHELL은 각 spec frontmatter가 이미 `completed`인데 이 줄과 §2 표가 늦게 갱신되어 2026-11-29 ROUTINE-001 sync에서 맞춤). plan-audit 1차(2026-11-26): MODULE 0.77·SHELL 0.70·ASSIST 0.71 모두 FAIL → 반영 후 2차 대기, DESIGN-001은 SHELL에서 나뉘어 새로 씀.

개정: 2026-11-26 디자인 검토 반영(`docs/planning/06_DESIGN_DECISIONS.md`). 3탭 → 5칸 셸, Midnight Indigo 토큰, SPEC-ASSIST-001 추가(SPEC 6개 → 7개), 공통 결정 D-13~D-15.

개정: 2026-11-30 소유자 승인 로드맵 반영. 근거는 서버 고도화 검토(https://claude.ai/artifact/522dxUT2pAjvQsNTRjufif)와 AI 비서 대행 기능 검토(https://claude.ai/artifact/Pfk2gw4uGjKBgpmrW7R8bc). §2에 CHAT-005와 계획 SPEC 11개, 정한 실행 순서, HUB·SDK의 자리를 적었다. §5의 참조를 12 §2.8로 고치고 계획에 들어온 항목을 뺐다.

개정: 2026-12-01 소유자 AI 우선 원칙. 원문: "AI 모델(Open AI, Claude, Google 등)을 사용하여 필요한 task 수행(의도확인, 엔티티 추출, 이미지/사진 확인 등)하고 최대한 AI가 잘하는 건 AI 모델을 사용하여 서비스 구성. 불필요한 복잡한 기능을 직접 구현하는 건 지양할 것", "기존 구현된 기능도 AI 모델로 대체 가능한 건 대체할 것". 이미 구현한 직접 규칙(명령 낱말표, 금액 읽기, 승인 문장 뜻 가르기, 자동 고르기 관련성 규칙, 반복 알림 규칙, 문장 규칙 장소 검색어, 규칙 해석기)은 SRV-001·SRV-002에서 AI 결과로 바꾸고 지운다. 안전·개인 정보·돈 관문(가리기, 승인 등급과 돈 확인, 카운트다운, 단일 통화 관문)은 결정적으로 둔다. 표와 대체 경로는 12 §1.2, 제품 원칙 P-9.

개정: 2026-12-05 소유자 요청("통화 ai 가 비서 역할을 잘 하기 위한 지시문이나 prompt 를 … 별도로 분리해서 튜닝할 수 있게 해주고, … 사용자의 의도를 최대한 파악하고 목적에 맞는 일을 끝까지 완수 할 수 있도록")에 따라 SPEC-PROMPT-001(AI 지시문 파일 분리와 튜닝, 고정 안전 규칙, 목적 완수 중심 지시문)을 SRV-002 다음·AGENT-001 앞에 넣었다. §2 표에 행을 더하고 실행 순서 줄을 고쳤으며 §4.6에 요약을 더했다.

개정: 2026-12-06 소유자 결정. 마켓 출시 때 API 토큰 입력 없이 쓸 수 있도록 SPEC-AUTH-001(출시용 계정·인증: 계정 로그인, 사용자별 서버 토큰·저장소, 개발용 설정 숨김)을 SDK-001 뒤 맨 끝에 넣었다. §2 표에 행을 더하고 실행 순서 줄을 고쳤다.

개정: 2026-12-07 SPEC-AGENT-001 M7·sync. 상태 줄, §2 표 행(6.17 run 완료), §4 요약을 더하고 후속 SPEC으로 넘길 일을 §5에 적었다.

개정: 2026-12-10 SPEC-WEB-001 M7(PR②). 상태 줄, §2 표의 WEB-001 행(6.18 run 중)과 ROUTINE-002 행(서버 브라우저 전제 변경), §4 요약을 고쳤다.

개정: 2026-12-06 SPEC-PROMPT-001 sync 감사 2차 PASS 0.89. 상태 줄·§2 표·§4 요약을 completed 0.1.6과 최종 판 2 `set8 95a93eb9`(call-agent 5판)로 고쳤다.

개정: 2026-12-06 SPEC-PROMPT-001 sync 감사 1차 반영(재측정 값 표시, lookup 후속을 최종 기록 기준으로). 2026-12-05 SPEC-PROMPT-001 sync. 상태 줄, §2 표 행(6.16 implemented), §4 요약을 구현 상태로 고치고, 소유자 결정(lookup 4/7은 다음 SPEC으로)에 따른 후속을 §5에 적었다.

관련 문서:

- 제품 기획서: `docs/product/10_PRODUCT_PLAN.md`
- 설계서: `docs/product/11_ARCHITECTURE.md`
- 구현 계획: `docs/product/12_IMPLEMENTATION_PLAN.md`
- 입력 기획: `docs/planning/03_SERVICE_FEATURE_PLAN.md`(기능 ID `F-…`, 작업 모델 §7), `docs/planning/04_DESIGN_PLAN.md`(화면 `SCR-…`, 컴포넌트 `CMP-…`)
- UI 목업: https://claude.ai/artifact/Cp7JpXX81GSaEKh5SVUQ7U (2026-11-26 소유자 승인, 화면 ID 대응은 06 §4)
- 디자인 결정: `docs/planning/06_DESIGN_DECISIONS.md`(05 검토의 반영 기록. 03·04와 다르면 06이 앞선다)
- 앞선 에픽: `.moai/specs/EPIC-ASSISTANT-UX/overview.md`(SPEC-UX-001의 토큰·공용 카드·접근성 규칙을 이 에픽이 그대로 이어받음)

## 1. 목표

CallMate 프로토타입을 상용 앱 "콜비"로 키우기 위한 구조를 만든다. 이번 에픽이 끝나면:

1. 앱 코드가 헤드리스 패키지(`kolbi_core`), UI 패키지(`kolbi_ui`), 앱 셸(`app/`)로 나뉘고, 이 경계가 테스트로 지켜진다.
2. 앱이 5칸 탭(오늘 / 업무 / 가운데 비서 / 기록 / 내 정보)과 Midnight Indigo 디자인 시스템으로 바뀌고, 작업 종류(`TaskKind`)를 셸 수정 없이 더할 수 있다. 업무 하나의 진행을 6단계로 보인다.
3. Phase 1의 중심 흐름에 AI 비서(음성·글 부탁), 장소 찾기, 반복 알림이 더해진다.
4. 서버가 허브(A2A)와 SDK로 넓힐 포트·인증 경계·공개 API 최소 범위를 갖추되, 외부 노출은 Phase 0 계정·사용자별 저장소 이후로 미룬다.

## 2. SPEC 목록과 순서

```
SPEC-MODULE-001 ──► SPEC-DESIGN-001 ──► SPEC-SHELL-001 ──► SPEC-ASSIST-001 ──► SPEC-PLACE-001 ──► SPEC-ROUTINE-001
(패키지 분리)        (토큰·글꼴·칩)        (5칸 셸·업무·        (AI 비서·받아쓰기)    (장소 찾기)          (반복 알림)
                                           기록·단계, Tier L)                          │
                                              │                                        ▼
                                              └───────────────────────────────► SPEC-HUB-001 ──► SPEC-SDK-001
```

| 차수 | SPEC | 상태 | 우선순위 | `depends_on` | 문서 | Tier(예상) |
|---|---|---|---|---|---|---|
| 1 | SPEC-MODULE-001 워크스페이스와 패키지 분리 | completed(0.2.2, 2026-11-27) | High | SPEC-UX-001(sync 완료) | spec·plan·acceptance·progress | M |
| 2 | SPEC-DESIGN-001 Midnight Indigo 디자인 시스템(토큰·Pretendard·상태 칩 범주·선 카드) | completed(0.2.1, 2026-11-27) | High | SPEC-MODULE-001 | spec·plan·acceptance·progress | M |
| 3 | SPEC-SHELL-001 5칸 셸·작업 종류 등록부·업무 실행 단계 | completed(0.3.2, 2026-11-27) | High | SPEC-MODULE-001, SPEC-DESIGN-001 | spec·plan·acceptance·design·research·progress | L |
| 4 | SPEC-ASSIST-001 AI 비서와 받아쓰기 | completed(0.3.1, 2026-11-28) | High | SPEC-SHELL-001, SPEC-DESIGN-001 | spec·plan·acceptance·progress | M |
| 5 | SPEC-PLACE-001 장소 찾기 | completed(0.2.1, 2026-11-28) | High | SPEC-ASSIST-001 | spec·plan·acceptance·design·research·progress | L(예상 M보다 큼: 서버 새 모듈·외부 어댑터·새 경로 + 앱 새 기능·새 의존, 계획 49개 파일) |
| 6 | SPEC-ROUTINE-001 반복 알림과 바로 열기 | completed(0.1.3, 2026-11-29) | Medium | SPEC-SHELL-001(실행은 PLACE-001 다음) | spec·plan·acceptance·design·research·progress | L(예상 M보다 큼: 서버 새 모듈·저장 파일·경로 여섯·이벤트 둘 + `kolbi_core` 순수 함수 + 앱 새 기능·새 의존 셋·플랫폼 설정, 55개 파일) |
| 7 | SPEC-HUB-001 허브·A2A 포트와 인증 경계 | 요약(§4.3) | Medium | SPEC-PLACE-001 | 이 문서 | L |
| 8 | SPEC-SDK-001 SDK 최소 범위 | 요약(§4.4) | Medium | SPEC-HUB-001 | 이 문서 | L |
| 6.5 | SPEC-AUTOPILOT-001 부탁에서 통화까지 단계 줄이기(자동 진행·직접 확인 두 방식) | completed(0.1.5, 2026-11-29) | High | SPEC-PLACE-001, SPEC-ASSIST-001(실행은 ROUTINE-001 다음, HUB-001보다 앞) | spec·plan·acceptance·progress | M(서버 변경 없음. `kolbi_core` 판단 함수 셋·값 타입·`ServerInfo.provider` + 앱 새 화면 하나·경로 하나·설정 칸 하나·서버 정보 shell 다리, 18개 파일. 파일 수가 M 안내를 셋 넘지만 그 셋이 한 줄 더하기 둘과 얇은 다리 하나라 M 유지) |
| 6.6 | SPEC-CHAT-001 대화 중심 비서 1단계(대화 화면, 대화 속 확인·카운트다운·장소 고르기) | completed(0.1.5, 2026-11-29) | High | SPEC-AUTOPILOT-001, SPEC-PLACE-001, SPEC-ASSIST-001 | spec·plan·acceptance·design·research·progress | L |
| 6.7 | SPEC-CHAT-004 대화 기록 기기 저장(지우기·보존 기간·계정 확장 자리) | completed(0.1.5, 2026-11-30, sync 감사 1차 PASS-with-debt) | High | SPEC-CHAT-001 | spec·plan·acceptance·progress | M(서버·의존 변경 없음, 18개 파일) |
| 6.8 | SPEC-CHAT-002 대화 중심 비서 2단계(통화 중 진행과 승인을 대화 안에서) | completed(0.1.6, 2026-11-30, sync 감사 1차 PASS-with-debt) | High | SPEC-CHAT-001, SPEC-CHAT-004 | spec·plan·acceptance·design·research·progress | L(서버·의존·`kolbi_ui` 변경 없음, 28개 파일 = 계획 27 + 웹 검토의 `assistant_test.dart`) |
| 6.9 | SPEC-CHAT-005 대화 화면 디자인(참고 화면 기준의 대화와 업무 카드, [+] 첨부·연결 시트) | completed(0.1.8, 2026-12-01, sync 감사 1차 PASS-with-debt) | High | SPEC-CHAT-002(순서: CHAT-002 다음, SRV-001·SCHED-001·INTG-001·CHAT-003보다 앞) | spec·plan·acceptance·design·research·progress | L(서버 변경 없음, 새 의존 셋 `image_picker`·`file_picker`·`path_provider`, 40개 파일 = 새 16 + 고침 24(계획 41에서 칩 찾기 대신 구조화 개체 구간, `chat_approval.dart` 고치지 않음), 바뀌는 기존 시험 네 파일 여섯 곳 + 경계 시험 더하기) |
| 6.10 | SPEC-SRV-001 서버 고도화 1단계(모델 계층·중복 없는 생성·해석·승인·개체·실패 이유) | completed(0.1.5, 2026-12-02, sync 감사 1차 PASS-with-debt) | High | SPEC-CHAT-005(순서: CHAT-005 다음, SCHED-001보다 앞) | spec·plan·acceptance·design·research·progress | L(REQ 25·AC 25, 마일스톤 6, 서버 먼저 앱 다음, 새 의존 없음(`server/package.json`은 `eval` 스크립트 줄만), 열린 결정 9개 모두 소유자 결정(2026-12-01), 107개 파일 = 새 43 + 고침 64(시험·평가 자료 포함)) |
| 6.11 | SPEC-SCHED-001 예약 전화와 사람 상대(연락처) | completed(0.1.5, 2026-12-02, AC 25/25, sync 감사 2차 PASS 0.887) | High | SPEC-SRV-001 | spec·plan·acceptance·design·research·progress | L(REQ 25·AC 25, 마일스톤 6, 서버 먼저 앱 다음, 서버 예약 실행기(OD-1 (A)), 새 의존 `flutter_contacts` 2.6.0(OD-7), 열린 결정 10개 모두 소유자 결정(2026-12-02), 89개 파일 = 새 19 + 고침 70(시험 포함, `.moai` 제외)) |
| 6.12 | SPEC-INTG-001 연결 서비스 1단계(연결 관리 화면, 기기 연결, Google 캘린더, 지도 열기, 통화에 바쁜 시간 전달) | completed(0.1.5, 2026-12-03, AC 25/25, sync 감사 2차 PASS 0.90) | High | SPEC-SRV-001, SPEC-SCHED-001 | spec·plan·acceptance·design·research·progress | L(REQ 25·AC 25, 마일스톤 6, 열린 결정 11개 모두 소유자 결정(2026-12-02, 권장값 (A)). Gmail 읽기·Outlook 메일·캘린더는 SPEC-INTG-002로(OD-1 (A)), 토큰은 기기에만(OD-2 (A)), 서버는 `busyTimes` 더하기만, 새 의존 둘 `device_calendar_plus` 0.12.0·`google_sign_in` 7.2.0, 68개 파일 = 새 29 + 고침 39(시험 포함, `.moai` 제외)) |
| 예정 | SPEC-INTG-002 연결 서비스 2단계(Gmail 읽기, Outlook 메일·캘린더) | 계획 전(INTG-001 OD-1 (A)로 정해짐, 2026-12-02) | — | SPEC-INTG-001 | 12 §1 표 | — |
| 6.13 | SPEC-CHAT-003 대화 중심 비서 3단계(결과·후속·알림, 대화를 첫 화면으로) | completed(0.1.7, 2026-12-03, AC 25/25, sync 감사 2차 PASS 0.89) | High | SPEC-CHAT-002(실행은 INTG-001 다음) | spec·plan·acceptance·design·research·progress | L(REQ 25·AC 25, 마일스톤 6, 열린 결정 12개 소유자 결정(OD-11 (B), 나머지 (A)), 서버 더하기 하나(요약 결과 `nextActions`, `features` `next_actions`), 새 의존 없음, 111개 파일 = 새 20 + 고침 90 + 지움 1(시험·문서 포함, `.moai` 제외)) |
| 6.14 | SPEC-INTENT-001 부탁의 목적을 AI가 먼저 판단하고, 알아보기·질문은 대화에서 답하기 | completed(0.1.5, 2026-12-04, AC 25/25, sync 감사 1차 PASS 0.867, 병합 전 소유자 `--live --task intent`) | High | SPEC-SRV-001, SPEC-SCHED-001, SPEC-INTG-001, SPEC-CHAT-003 | spec·plan·acceptance·design·research·progress | L(REQ 25·AC 25, 마일스톤 6, 열린 결정 10개 소유자 결정 대기(모두 권장 (A)), 서버 더하기(`/v1/intake` 선택 필드·`intent`, `POST /v1/lookup`, 모델 작업 `lookup`, `features` `intent`·`lookup`), 새 의존 없음) |
| 6.15 | SPEC-SRV-002 통화 중 지시, 승인 중 문장의 AI 판단, 첨부(사진·PDF) 읽기 | completed(0.1.7, 2026-12-05, AC 25/25, sync 감사 1차 PASS 0.95, 병합 전 소유자 `--live --task intent`·`vision`과 KAT 실제 통화 한 번) | High | SPEC-SRV-001, SPEC-INTENT-001 | spec·plan·acceptance·design·research·progress | L(REQ 25·AC 25, 마일스톤 6, 열린 결정 16개 모두 소유자 결정 (A)(2026-12-04), 서버 더하기(`POST /v1/tasks/:id/guidance`, `POST /v1/attachments/read`, `/v1/intake` 새 `intent` 셋·`pending` 카드 둘·첨부 필드, 승인 결정 `via`, `features` `call_guidance`·`approval_reply`·`attachment_read`), 종료 예정 OpenAI 모델 교체(`gpt-6-luna`·`gpt-realtime-2.1`, 2026-12-05 소유자 결정), 새 의존 없음) |
| 6.16 | SPEC-PROMPT-001 AI 지시문 파일 분리와 튜닝, 고정 안전 규칙, 목적 완수 중심 지시문 | completed(0.1.6, 2026-12-06, sync 감사 2차 PASS 0.89, 최종 판 2 `set8 95a93eb9`, 병합 전 소유자 KAT 실제 통화 2회. lookup 4/7은 소유자 결정으로 다음 SPEC) | High | SPEC-SRV-002 | spec·plan·acceptance·design·research·progress | L(REQ 23·AC 23, 마일스톤 6. 서버만: `server/prompts/*.md` 14개와 기동 검증·판 표시, 코드 고정 안전 블록, 통화 AI·해석·계획·요약 새 판, `plan.doneWhen`, 평가 `--prompts`·`--compare`·`plan`·`call` 시뮬레이션, 앱 변경 없음, 새 의존 없음) |
| 6.17 | SPEC-AGENT-001 작업 실행 기반(작업 모델, 승인 등급 R0~R3, 행동 기록) | run 완료(0.1.5 `in-progress`, 2026-12-07. PR① 서버 틀 #19 병합 대기, PR② 입구·앱·문서. sync 감사와 소유자 KAT 회귀 통화 1회 대기) | High | SPEC-PROMPT-001(2026-12-05 소유자 결정으로 PROMPT-001 다음) | spec·plan·acceptance·design·research·progress | L(REQ 25·AC 25, 마일스톤 7. 서버 `server/src/agent/`와 `/v1/runs`, 지시문 `agent-plan`·`agent-result`, 평가 `agent_plan`·`agent_inject`, intake `task`, 앱 실행 카드, 새 의존 없음) |
| 6.18 | SPEC-WEB-001 웹 알아보기(서버의 HTTPS 읽기, 공개 페이지 R0, 가격 비교) | run 중(2026-12-10. PR① 서버 병합 대기, PR② 입구·앱·문서. 병합 전 소유자 KAT 회귀 통화) | High | SPEC-AGENT-001 | spec·plan·acceptance·design·research·progress | L(REQ 25·AC 25, 마일스톤 M0~M7. `web.search`·`web.read` 실제 어댑터, 주소·출처·검색어·robots 관문, 비교표 대조, intake 판 7, 앱 비교표·출처 링크·글 증거, 새 의존 없음) |
| 예정 | SPEC-MSG-001 문자와 메일(R1~R2) | 계획 전(12 §2.17) | — | SPEC-AGENT-001, SPEC-INTG-001, SPEC-INTG-002 | 12 §2.17 | — |
| 예정 | SPEC-WEB-002 로그인한 웹 작업(기기 안 브라우저, R1~R3) | 계획 전(12 §2.18) | — | SPEC-AGENT-001, SPEC-WEB-001 | 12 §2.18 | — |
| 예정 | SPEC-ROUTINE-002 자동 출석 파일럿(G마켓, 법률 검토·동의 조건) | 계획 전(12 §2.19. WEB-001이 브라우저 없이 끝나 서버 브라우저는 이 SPEC에서 새로 정함) | — | SPEC-WEB-001, SPEC-ROUTINE-001(실행은 WEB-002 다음) | 12 §2.19 | — |
| 예정 | SPEC-DOC-001 문서 | 계획 전(12 §2.20) | — | SPEC-AGENT-001 | 12 §2.20 | — |
| 예정 | SPEC-AUTH-001 출시용 계정·인증(로그인, 사용자별 서버 토큰·저장소, 개발용 설정 숨김) | 계획 전(12 §1 표, §2.8) | — | SPEC-HUB-001, SPEC-SDK-001 | 12 §2.8 | — |

**실행 순서(2026-11-30 소유자 결정, 2026-12-03 INTENT-001을 CHAT-003 뒤·SRV-002 앞에 넣음, 2026-12-05 PROMPT-001을 SRV-002 뒤·AGENT-001 앞에 넣음).** CHAT-002 → CHAT-005 → SRV-001 → SCHED-001 → INTG-001 → CHAT-003 → INTENT-001 → SRV-002 → PROMPT-001 → AGENT-001 → WEB-001 → MSG-001 → WEB-002 → ROUTINE-002 → DOC-001 → HUB-001 → SDK-001 → AUTH-001(2026-12-06 소유자 결정으로 맨 끝에 추가). INTG-001 OD-1 (A)(2026-12-02 소유자 결정)로 생긴 INTG-002는 MSG-001 바로 앞에 둔다. 위 표는 6.5차부터 끼운 행이 아래에 붙어 있어 행 순서가 실행 순서와 다르다. 실행 순서는 이 줄과 12 §1 표의 행 순서를 따른다.

HUB-001·SDK-001은 소유자가 정한 순서에 들어 있지 않다. 12 §1 표에서 두 SPEC은 CHAT-003 뒤에 있었으므로 그 자리를 지키되, CHAT-003과 SRV-002 사이에 끼우면 정한 순서가 끊기므로 DOC-001 뒤에 둔다. 차수 번호 7·8은 그대로 쓴다. 두 SPEC은 SHELL·PLACE·MODULE에만 기대므로 소유자가 앞당기기로 하면 순서만 바꾸면 된다.

순서 이유는 `docs/product/12_IMPLEMENTATION_PLAN.md` §1.1. 5~8차 SPEC은 앞 SPEC이 끝난 뒤 이 문서의 요약을 바탕으로 전체 문서를 쓴다.

04의 SPEC 후보 이름과의 대응: 04 §11의 SPEC-UX-002(3탭 IA·작업 문구, 2026-11-26에 5칸 셸로 개정)는 SPEC-SHELL-001이 맡고, SPEC-PLACE-001은 04의 이름을 그대로 쓴다.

## 3. 공통 결정

이 에픽의 모든 SPEC에 적용한다.

| ID | 결정 | 근거 |
|---|---|---|
| D-1 | `/v1` 경로·요청·응답, WebSocket 전체 스냅샷과 `version` 병합 규칙을 바꾸지 않는다. 새 필드·경로·이벤트는 더하기만 하고, 모르는 값은 예전처럼 읽거나 무시한다 | 03 §7.5 호환 행, SDK 제안 §11 |
| D-2 | 각 SPEC 끝에서 기존 테스트가 통과한다. 의도한 변경으로 고치는 테스트는 그 SPEC의 인수 기준에 이름으로 적고, 그 밖의 테스트 파일은 고치지 않는다. 기준선: 2026-11-26 `cd app && flutter --suppress-analytics test` → `+80: All tests passed!` | SPEC-UX-001 REQ-014 방식 |
| D-3 | 새 패키지 이름은 `kolbi_*`. 앱 패키지(`callmate`)와 화면 제목 변경은 이 에픽 밖의 별도 SPEC | 03 OD-12, 설계서 §2.2 |
| D-4 | 의존 방향 `kolbi_core ◄ kolbi_ui ◄ app`. `kolbi_core`는 Flutter를 가져오지 않는다. 기능 모듈끼리 가져오지 않고 경로 이름으로만 이동한다. 검사는 import 줄을 글자로 대조하는 테스트로 한다 | 설계서 §2.4 |
| D-5 | 서식 도구는 고친 파일에만 돌린다. 저장소 전체 `dart format`은 쓰지 않는다 | 프로젝트 규칙(앱 전체가 서식 기준을 맞추고 있지 않음) |
| D-6 | 새 기능의 테스트는 시뮬레이터와 가짜 구현만 쓴다. 실제 발신·실제 외부 API·실제 허브는 테스트에 쓰지 않는다 | 기존 SPEC 관례, SDK 제안 §10 |
| D-7 | 돈·약정·확정·추가 개인 정보 제공 직전 승인, 만료 = 거절 규칙은 실행 수단(전화·A2A)과 무관하게 서버가 집행한다 | 03 §2.4, EPIC-ASSISTANT-UX D4 |
| D-8 | 카카오 로컬 검색 결과는 저장·캐시·로그하지 않는다 | 03 §8.1, OD-5 |
| D-9 | 자격 증명(KAT, OpenAI, 허브, 파트너 비밀)은 서버 환경 변수에만 둔다. 앱·SDK·예제에 넣지 않는다 | SDK 제안 §5 |
| D-10 | 사용자별 데이터 분리 전에는 `/platform/v1`과 허브 경로를 기본 꺼짐 플래그 뒤에 두고 sandbox에서만 연다 | 설계서 §8 S-1 |
| D-11 | 1·2차 SPEC은 `server/`를 바꾸지 않는다. 3차부터 서버를 바꾸는 SPEC은 개발 서버가 실제 통화를 하고 있지 않은지 소유자와 맞춘 뒤 run을 시작한다 | 현재 개발 서버(`tsx watch`)가 실제 통화에 쓰이고 있음 |
| D-12 | 화면 ID·컴포넌트 ID는 04를 따른다(04 §17과 06 §4의 새 ID 포함). 공용 카드·접근성 검사 방식은 SPEC-UX-001을 따르고, 토큰 **값**은 06 §3(Midnight Indigo)을 따른다 | 04 §5·§17, 06, SPEC-UX-001 |
| D-13 | 상태 색의 뜻은 SPEC-UX-001 규칙 그대로, 값만 바꾼다: 진행 중 = 인디고, 승인 필요 = Warning, 완료 = Success, 실패 = Error, 대기·확인 못 함 = 무채색. 상태는 늘 아이콘 + 글자 + 색 | 06 DR-7, 04 DP-6 |
| D-14 | Agent 컴포넌트(Orb, 단계 타임라인, 상태 칩, 승인 카드, 브리핑 카드)는 `kolbi_ui`에 두어 앱과 SDK가 같이 쓴다. 음성 인식 패키지는 앱 의존으로만 | 06 DR-13, 설계서 AD-9 |
| D-15 | 업무 실행 단계와 업무·기록 묶음은 `kolbi_core` 순수 함수로 계산하고 `/v1`은 바꾸지 않는다 | 설계서 §3.5·§3.6, AD-8 |

## 4. SPEC 요약(전체 문서가 없는 것과 ASSIST)

### 4.0 SPEC-ASSIST-001 — AI 비서와 받아쓰기 (High, `depends_on: SPEC-SHELL-001`, 2026-11-26 추가)

어느 화면에서든 가운데 비서 버튼으로 AI 비서(SCR-A01)를 열어 말이나 글로 부탁하게 한다(03 F-ASST-01·02, F-REQ-01·02·03·06, 04 §17.4, 06 DR-11). `kolbi_ui`의 `KolbiOrb`에 상태 4종(대기·듣는 중·처리 중·응답 중)의 움직임을 더하고 움직임 줄이기에서는 멈춘다. 상태는 늘 글자 칩으로도 보인다. 받아쓰기는 기기 음성 인식을 쓰고 인식된 글만 기존 `/v1/intake`로 보낸다(음성은 서버로 보내지 않음, 10 OD-K8). 마이크 권한은 처음 말하기 전에 목적 문장과 함께 묻고(CMP-23), 거부하면 글로 입력으로 이어 간다. 인식 결과로 대상·번호가 정해지면 계획 확인으로, 장소가 필요하면 장소 선택(SPEC-PLACE-001 전까지는 기존 번호 입력)으로 간다. 통화 중 화면(SCR-T08)을 몰입형 다크로 만들고 기존 대화 기록·승인 카드·끊기를 옮긴다(04 §17.6). 음성 인식 패키지는 착수 시 선정한다(10 가정 A-7). 대화형 음성 모드(F-REQ-08)와 Orb가 말하는 음성 응답(TTS)은 범위 밖이다.

### 4.1 SPEC-PLACE-001 — 장소 찾기 (High, `depends_on: SPEC-ASSIST-001`)

장소 조건이 있는 한 줄 부탁이나 "근처" 부탁에서 후보 장소를 찾아 고르게 하고, 고른 장소로 계획 카드를 채운다(03 F-PLACE-01·02·03, 04 SCR-H02·H03, CMP-05·06, 흐름 1). 서버에 `places` 모듈을 더한다: `PlaceSearchProvider` 포트, 키 없이 동작하는 시뮬레이션 제공자(기본), 카카오 로컬 키워드 검색 어댑터(키가 있을 때), 새 내부 경로 `POST /v1/places/search`. 핵심 요구: 검색 결과는 응답으로만 넘기고 서버에 저장·캐시·로그하지 않는다(D-8, 테스트로 증명). 후보의 번호는 `checkTargetNumber`를 지나 "걸 수 있음 / 번호 없음 / 걸 수 없는 번호"로 표시하고, 번호 없는 후보는 고를 수 없다. 위치 권한은 처음 "근처"를 쓸 때 목적 문장과 함께 요청한다(CMP-23). 장소 상세 시트에서 [여기에 물어보기]로 계획 카드를 연다(F-REQ-07). 홈의 "최근 통화한 곳"을 "최근 장소"로 바꾸고(04 §11.1 C2), 계획 카드는 확인할 칸만 펼친다(04 D-4, F-CALL-01 일부). 장소 선택은 홈 안 카드가 아니라 AI 비서 다음 화면으로 연다(04 §17.1·§17.8, 06 DR-4). 카카오 API의 요청·응답 필드는 착수 시 공식 문서로 확인한다. 약관 해석(OD-5)이 "불가"로 나오면 최근 장소는 업체명만 보관하고 번호는 매번 다시 조회한다.

### 4.2 SPEC-ROUTINE-001 — 반복 알림과 바로 열기 (Medium, `depends_on: SPEC-SHELL-001`, PLACE-001 다음 실행)

출석·이벤트·쿠폰 마감 같은 반복 알림을 만들고, 정한 시각에 기기 로컬 알림을 보내며, 알림을 누르면 대상 앱(딥링크)이나 사이트를 바로 연다(03 F-ROUT-01·02, 04 SCR-H06·T07, CMP-24·25, 흐름 3). 처리는 사용자가 직접 하며 무인 실행 경로를 만들지 않는다(F-ROUT-X1 제외, OD-2). 서버에 `routines` 모듈과 `/v1/routines`(목록·만들기·고치기·일시정지·지우기), 실시간 `routine.updated` 이벤트를 더한다(옛 앱은 무시). 다음 실행 시각 계산(매일·매주 요일·매월 날짜, 아시아/서울)은 `kolbi_core`의 순수 함수로 둔다. 작업 종류 `reminder`를 등록부에 등록하고, 작업함 "반복" 묶음을 채운다. 일시정지·삭제는 예약된 알림을 취소해야 하고, 알림 문구에 금액·번호·대화 내용이 없어야 한다(04 §13.3 잠금 화면 문구 검사 방식). 푸시 기반(F-NOTI-01)과 서버 스케줄러가 회차 작업을 만드는 반복 전화(F-ROUT-04)는 범위 밖이다. 로컬 알림 패키지는 착수 시 선정한다(가정 A-4).

### 4.3 SPEC-HUB-001 — 허브·A2A 포트와 인증 경계 (Medium, `depends_on: SPEC-PLACE-001`)

콜비 서버를 허브 플랫폼의 아웃바운드 에이전트로 연결할 수 있게 포트와 경계를 만든다(설계서 §4.5, §5, §6.2). 서버 `auth` 모듈: `Authenticator` 포트와 `Principal{tenantId, appId, userId, scopes}`, 지금 동작을 그대로 옮긴 `StaticTokenAuthenticator`(401 조건 불변). `channels` 모듈: `TaskChannel` 포트, 기존 `CallProvider` 경로를 감싸는 `PhoneChannel`(기존 `callService.test.ts`가 수정 없이 통과), 계획 단계에서 경로를 정하는 `ChannelRouter`. `hub` 모듈: `HubClient.lookupRoute`, `A2AConnection`, `A2AChannel`, A2A 작업 상태 ↔ 콜비 상태 대응표, 콜비 Agent Card 생성, 허브 토큰 포트(client credentials, 사용자 위임 토큰)와 허브 콜백 JWT 검증 함수, `FakeHub`·가짜 인바운드 에이전트, 같은 모음을 나중에 실제 허브에 돌릴 계약 테스트. 핵심 요구: `HUB_ENABLED`(기본 꺼짐)에서는 경로 조회조차 하지 않고 기존 동작과 같다. 경로가 A2A면 계획 카드에 실행 경로를 보이고 [이대로 시작] 승인 대상에 포함한다. 상대가 사용자 판단을 요구하면(input-required) 기존 승인 카드와 만료 = 거절 규칙을 탄다(D-7). A2A가 거절·실패하면 사용자에게 한 번 묻고 전화로 다시 계획한다(OD-K4). 상대 메시지는 데이터로만 다룬다. A2A 세부 필드와 Hydra의 토큰 교환 지원 여부는 허브와 확인할 항목으로 남기고(검증 필요), 실제 허브 클라이언트는 만들지 않는다.

### 4.4 SPEC-SDK-001 — SDK 최소 범위 (Medium, `depends_on: SPEC-HUB-001`)

자체 앱이 이미 쓰는 패키지를 헤드리스·임베디드 SDK의 공개 표면으로 다듬는다(설계서 §6.1, §7). `kolbi_core`: `KolbiClient`(intake, 작업 만들기·조회·계획 승인·취소·승인 응답, `watchTask`, `capabilities`), `AuthTokenProvider`와 `StaticTokenProvider`(앱이 쓰며 요청 헤더는 지금과 같아야 함), 봉인된 이벤트 타입, `KolbiException`, 앱과 공유하는 버전 병합 함수. 서버 `platform` 모듈: `/platform/v1` 최소 경로(capabilities, sandbox sdk-sessions, intake, tasks, approve-plan, cancel, approvals, event-tickets, events), `PLATFORM_API_ENABLED` 기본 꺼짐, `server/specs/openapi.platform.v1.yaml`과 응답 대조 계약 테스트, 다른 principal의 자원은 404. `kolbi_ui`: 승인 카드를 콜백을 받는 `KolbiApprovalCard`로 추출하고 앱도 같은 위젯을 쓴다(기존 승인 카드·접근성 테스트가 수정 없이 통과), `KolbiTaskFlow`, `ThemeExtension` 기반 Theme Override(색·글꼴·모서리, Orb 스타일)와 대비 경고(설계서 §7.2, 06 DR-13). `examples/host_app`: 비밀 없이 시뮬레이터와 가짜 BFF로 흐름을 열고 결과를 받는 최소 앱과 위젯 테스트. 패키지별 `CHANGELOG.md`와 semver 0.x 정책. 외부 파트너 노출, 웹훅, 호스티드 애드온, 네이티브 SDK는 범위 밖이다.

### 4.5 SPEC-AUTOPILOT-001 — 부탁에서 통화까지 단계 줄이기 (High, `depends_on: SPEC-PLACE-001, SPEC-ASSIST-001`, 전체 문서 있음)

전체 문서: `.moai/specs/SPEC-AUTOPILOT-001/`(spec·plan·acceptance·progress, Tier M). 2026-11-29 sync에서 `implemented`(0.1.4), AC 16/16.

SPEC-ROUTINE-001 화면 검토(2026-11-29)에서 소유자가 "누르는 단계가 많다"고 보고 정한 SPEC이다. 설정에 "전화 거는 방식"(`callStartMode`) 칸을 두고 두 방식 가운데 고르게 했다. 값이 없으면 "자동 진행"으로 읽고(저장은 사용자가 고를 때만), 모르는 값은 "직접 확인"으로 읽는다. "자동 진행"에서는 대상과 번호가 정해진 부탁(`kolbi_core` `autoDialReady`, 예시 표 15줄)이 계획 카드 대신 SCR-A02 "곧 전화할게요"(`/assistant/dial`)로 가서 5초를 센 뒤 계획 카드의 [이대로 시작]과 같은 요청(`newCallRequestFor`)을 보낸다. [취소]·[수정]·[지금 걸기]가 있고, 화면 낭독기가 켜져 있으면 세지 않고 누르기를 기다리며, 앱을 벗어나면 멈춘 뒤 돌아와도 다시 세지 않는다. 화면이 끝나기 전에 사라지면 아무것도 만들지 않고, 이 기기의 첫 통화면 신뢰 안내를 먼저 보인다. 장소 부탁은 첫 자동 검색에서 걸 수 있는 첫 후보를 엄격한 검사(`autoPickFor`, 예시 표 28줄: 실제 전화 서버·AI 해석·검색어 출처·지역/위치·관련성 등)를 지날 때만 골라 같은 화면으로 보낸다. 연습 서버(`provider == "simulated"`이고 `realCalls`가 거짓)에서는 대상·번호가 정해진 부탁만 자동 진행하고 장소 자동 고르기는 끈다(OD-4). 통화 중 돈·약정 승인(D-7)과 이름 단계는 그대로이고, 서버는 바꾸지 않았다.

### 4.6 SPEC-CHAT-001~004 — 대화 중심 비서 (2026-11-29 소유자 결정)

SPEC-AUTOPILOT-001 웹 검토(2026-11-29)에서 소유자가 정한 방향이다: 확인·수정·시작, 장소 고르기, 통화 중 진행과 승인, 결과·후속 행동·알림을 모두 AI 비서 대화 안에서 글과 음성, 대화 속 입력 양식으로 처리하고 화면 이동을 없앤다. 03 §5.1에서 고르지 않았던 "B. 대화 홈"을 다시 보는 결정이라 03 §5.1에 개정 메모를 두었다. SPEC-CHAT-001 계획 단계에서 이 일을 세 단계(CHAT-001·002·003)로 나누고, 소유자 결정(OD-3)으로 대화 기록의 기기 저장을 CHAT-004로 떼어 CHAT-002 앞에 두었다. 통화 중 돈·약정 승인(D-7)과 만료 = 거절은 대화 안에서도 줄이지 않는다.

- **SPEC-CHAT-001(implemented, 0.1.4)**: 비서가 대화 화면이 된다(기록 · 입력줄 바로 위 스크롤 밖 "지금 할 일" 자리 · 입력줄). 대화 속 확인 카드(계획 카드의 칸), 5초 카운트다운 카드(SCR-A02 화면을 없애고 대신함), 장소 후보 카드(첫 후보 자동 고르기는 여기서만, 장소 선택 화면은 저절로 고르지 않음), 이름 양식, 진행 상태 카드. 글·음성 명령은 기기 안 고정 규칙표(`kolbi_core` `chatCommandFor`)로 읽고 "걸어"는 새 카운트다운일 뿐이다. 대화에서 만드는 모든 작업은 `startCallFromChat` 한 곳을 지난다. 대화 기록은 저장 항목 스키마와 `ConversationStore` 포트를 갖추었지만 이 SPEC에서는 앱 메모리뿐이다. 서버는 바꾸지 않았다. AUTOPILOT-001의 판단 함수와 `callStartMode`는 그대로 다시 쓴다. 전체 문서 `.moai/specs/SPEC-CHAT-001/`.
- **SPEC-CHAT-004(completed, 0.1.5, sync 감사 1차 PASS-with-debt)**: 대화 기록을 기기(`SharedPreferences` 키 `chatHistory.<localProfileId>`, 사용자 ID마다 레코드 하나)에 저장해 앱을 다시 켜도 남는다. 저장할 때만 13자리 이상 숫자를 `••••`로 가리고, 항목 1,000개·문자열 2,000자(코드 포인트)·레코드 256KB로 자른다. 보존 기간은 설정 "대화 기록" 칸에서 7·30·90일·"지울 때까지"(기본 30일), 날짜 경계는 서울 시각이다. 메시지 하나·날짜별·모두 지우기는 확인 창 뒤에 하고 업무와 설정은 건드리지 않는다. 포트(`ConversationStore`)를 넓혀 내보내기·받아들이기와 원인을 담은 바뀜 신호(`chatStoreChangeProvider`)를 두어 나중의 계정 저장이 어댑터만 바꾸게 했다. 서버·의존은 바꾸지 않았다. 소유자 웹 검토(2026-11-30)의 열린 항목(카운트다운 카드 "부탁할 일" 칸의 카드 번호 노출과 원문 전송)은 SPEC-CHAT-002로 넘김. 전체 문서 `.moai/specs/SPEC-CHAT-004/`.
- **SPEC-CHAT-002(completed, 0.1.6, sync 감사 1차 PASS-with-debt)**: 통화 중 진행과 승인을 대화 안에서. 대화에서 만든 작업의 통화 중 승인이 "지금 할 일" 자리에 대화 승인 카드(기존 승인 카드를 감쌈, "{곳} 통화" 머리줄과 [자세히 보기])로 오고, 그동안 SPEC-CHAT-001의 대기 카드는 그리지 않으며 세던 카운트다운은 멈춘다. [승인]·[거절]·빠른 조건 칩·금액 칩(OD-8 (B), `approvalAmountFor`가 확신할 때만)·조건 칸, 글·말 "승인"(OD-1 (C): 정해진 승인 말, 대화 승인 하나, 머리로 2초, 되읽기 줄)과 "거절", 명령이 아닌 문장은 조건 칸으로. 진행 상태 카드 아래 통화 글(마지막 3줄, 끝나면 "통화 글 보기 (N줄)")과 [통화 끊기]. 알림 띠 [답하기]와 업무 탭 승인 행은 업무 상세 대신 대화 승인 카드로 가고(OD-3), 비서가 지금 화면이면 대화 승인의 띠를 띄우지 않는다. 저장은 고정 틀 요약 넷뿐(통화 글·질문·금액·조건 없음). 대화 카드의 카드 번호는 화면에서만 가리고(OD-9 (A)) 저장 가리기에 밑줄 구분 기호를 더함(OD-10 (B)). 서버·의존은 바꾸지 않았다. AC 19/19. 소유자 웹 검토(2026-11-30)에서 기다리는 상태의 상태 칩을 숨기고 승인 카드를 입력줄 바로 위에 붙임(`421ef79`). 넘긴 일(소유자 결정): 이 SPEC 바로 뒤 새 SPEC으로 예약 통화와 사람 대상(기기 연락처, 없으면 번호를 물음, 서버 변경 허용) — 지금은 "내일 오전 10시에 단무지에게 모닝콜해줘"가 장소 검색과 자동 진행으로 바로 걸림. 참고 이미지에 따른 대화 화면 시각 재설계도 다음 SPEC. 전체 문서 `.moai/specs/SPEC-CHAT-002/`.
- **SPEC-CHAT-005(completed, 0.1.8, sync 감사 1차 PASS-with-debt)**: 소유자 요청(2026-11-30)의 참고 화면을 기준으로 비서 대화 화면을 다시 그린다. 내용 위에 떠 있는 한 줄 상단 막대(가운데 Orb·이름 알약, 높이 56), 알약 입력 막대([+]·마이크·전화/보내기 끝 단추), 묶음·시각·점 세 개, ⋮ 대신 길게 누르기·올려 보기 메뉴와 [복사], 맨 아래에 있을 때만 따라가는 스크롤과 "새 메시지 N", 업무 카드 한 장의 생애(카드 안 통화 글 창·파형과 지난 시간·승인 연결·결과 표지·[다시 걸기]·결과 요약 말풍선), 구조화 개체 구간으로 주어진 번호·시각·금액만 칩(지금은 업무 카드 번호). 사용자 말풍선은 Periwinkle 바탕 + Midnight 글자(OD-5 (A)). 소유자가 바꾼 OD-3으로 [+]에 사진·동영상·카메라·파일 첨부(기기 안 저장과 "AI는 아직 첨부를 읽지 못해요" 안내까지, 웹은 카메라 숨김)와 "앱·서비스 연결" 시트(기기 연락처·캘린더·메일·위치·지도, Google 캘린더·Gmail·지도, 위치 줄이 맨 위의 실제 상태이고 나머지 일곱 줄은 접힌 "곧 연결할 수 있어요 (7)" 묶음의 "준비 중")를 둔다. [+]에는 이 넷만 두고 부탁 예시는 빈 대화 첫 화면에만 있다(0.1.2, 오케스트레이터 결정). 카메라는 사진만. 서버 변경 없음, 새 의존 셋. 대화를 첫 화면으로·떠 있는 알약 탭 막대는 CHAT-003(OD-1 (A), 탭 막대 모양을 CHAT-003 계획 입력으로 넘김), 첨부의 AI 읽기·서버 보관은 SPEC-SRV-002, 실제 연결은 SPEC-INTG-001(SCHED-001 다음). 구현(2026-12-01): AC 25/25, 소유자 웹 검토(1456×839) "확인했어". 칩은 소유자 원칙(2026-12-01, AI가 잘하는 개체 추출은 AI 모델에 맡김)에 따라 구조화 개체 구간에서만 그리며 지금은 업무 카드의 번호뿐이고, 자유 글 칩은 SPEC-SRV-001의 서버 AI 추출로 넘김(spec 0.1.5). `.moai/specs/SPEC-CHAT-005/spec.md`.
- **SPEC-SRV-001(completed, 0.1.5, sync 감사 1차 PASS-with-debt)**: 서버 고도화 1단계. 제공자에 묶이지 않는 모델 계층(글 작업 다섯 `intake`·`plan`·`summarize`·`entities`·`relevance`마다 `AI_ROUTE_<TASK>`로 OpenAI·Anthropic·Gemini 가운데 차례를 정하고 작업별 제한 시간, 모두 실패하거나 키가 없으면 규칙 해석기, 새 패키지 없이 `fetch`), `POST /v1/tasks`의 `Idempotency-Key`(24시간, 재시작 뒤에도)와 앱의 같은 키 한 번 다시 보내기, 통화 지시문의 오늘 날짜·시각(서울)과 따로 받는 `conditions`, 자동 진행의 빠른 계획(OD-4 (A)), 해석의 `targetKind`·`placeQuerySource`·`nearby`·`callAt`·`callAtRequested`·`entities`(사람 상대면 번호를 묻고, 걸 시각을 말하면 자동으로 걸지 않음), 장소 첫 결과의 서버 AI 관련성 판단(`judgeFirst` → `firstRelevance`), 승인 도구 인자 `kind`·`amountWon`·`options`와 돈 종류의 버튼 승인(OD-1 (B)), 해석 글·결과 요약·통화 글 줄의 개체 구간(CHAT-005의 칩 원천), `/v1/config`의 `mode`·`features`, 업무의 `failureCode`와 앱의 이유 줄, 작업별 평가 세트(`npm --prefix server run eval -- --offline`, 소유자용 `--live`). 앱의 금액 읽기·지역 낱말 규칙과 AI 해석 때의 서버 문장 규칙 검색어를 지움(12 §1.2). AC 25/25, 소유자 웹 검토(2026-12-02, 연습 서버) "확인했어", 사용자 말풍선 칩이 보이지 않던 문제는 `a0db2fb`에서 고침. 남은 확인: KAT 실제 통화의 알림 순서·미디어 소켓 시점·중복 차단, `--live` 평가로 작업별 기본 모델(OD-2). 전체 문서 `.moai/specs/SPEC-SRV-001/`.
- **SPEC-SCHED-001(completed, 0.1.5, sync 감사 2차 PASS 0.887)**: 예약 전화와 사람 상대. 걸 시각이 있는 부탁은 예약 모드 확인 카드("이렇게 예약할게요", [예약하기]·[지금 걸기], 22~07시 안내 줄)에서 확인한 뒤 서버에 `scheduled` 업무로 남고(1분~30일, 걸지 않은 예약 20개), 서버 `ScheduleRunner`가 15초마다 보고 정한 시각에 지금의 자동 시작 경로로 건다(늦은 창 10분 뒤 `missed`, 자리는 통화 중 + 발신 전 `starting` 집합, 거는 시각의 시작 실패는 `schedule_blocked`, 재시작 뒤에도 남음, `SCHEDULER_ENABLED=false`면 걸지 않고 `scheduled_calls`를 알리지 않음). 앱은 대화 업무 카드 "예약됨 · {시각}에 걸 예정"과 [시간 바꾸기](`POST /v1/tasks/:id/reschedule`)·[취소], 업무 탭 "예정" 묶음, 거는 시각의 기기 정보 알림(이른 8개, id 10000부터, 반복 알림 상한 60 → 56). 번호 없는 사람 상대는 서버 AI의 `contactQueries`로 기기 연락처를 얕게 비교해 찾고(허락 시트 뒤 OS 권한, 연락처는 기기 밖으로 나가지 않고 고른 번호 하나만 요청에 실림), 없거나 거부·웹이면 번호를 묻는다. 사람 상대 통화는 사람용 첫 말과 말 전하기만 하는 지시(OD-8). 소유자 웹 검토(2026-12-02, 연습 서버, 검토용 응답 가로채기로 `callAt` 넣음) "이어서 진행". 병합 뒤 확인: 실기기 연락처·알림, 소유자 서버에서 예약이 실제로 걸림. 전체 문서 `.moai/specs/SPEC-SCHED-001/`.
- **SPEC-INTG-001(completed, 0.1.5, sync 감사 2차 PASS 0.90)**: 연결 서비스 1단계. "내 정보 → 연결 앱 · 스킬"과 대화 [+] 시트가 같은 연결 목록(`ConnectionsList`, 열 때 권한을 묻지 않고 네트워크도 쓰지 않음)을 보이고, 기기 묶음(연락처·캘린더·위치·지도·메일)과 Google 묶음(구글 캘린더·구글 지도), 접힌 "준비 중"(Gmail·Outlook 메일·캘린더)을 둔다. 줄마다 상태 낱말(연결됨·연결 안 됨·권한 거부·쓰지 않음·다시 연결해 주세요 등)과 마지막 사용, 상세에서 읽는 것·쓰는 것·밖으로 보내는 것·보내지 않는 것과 [연결]·[연결 끊기]·[설정 열기]. 캘린더는 연결할 때 동의 한 번(OD-7), 기기 캘린더(`device_calendar_plus`)와 Google 캘린더(`google_sign_in`, 범위 `calendar.events.owned` 하나, 토큰은 기기에만, 웹 없음, `calendarList`를 부를 수 없어 primary 하나). 첫 쓰임: 통화 결과의 [캘린더에 추가] → 서버 AI 일정(`appointment`) 미리 보기·겹침·[추가](기존 [캘린더 파일 보내기]는 남김), 장소 상세·후보 카드의 [지도에서 보기](기본 카카오맵, 링크만), 새 업체 통화에 걸 시각부터 14일의 바쁜 구간(시작·끝만, 30개, 제목 없음)을 `POST /v1/tasks` `busyTimes`로 보내 통화 지시문의 "# User is unavailable (Asia/Seoul)" 칸이 됨(서버는 모양만 400, 시계 처리는 조용히 버림, 끝나면 지움, `features`의 `busy_times`). 검토 모드 `KOLBI_FAKE_CONNECTIONS`(릴리스 아닐 때만, 모든 화면에 띠, 바쁜 구간 절대 없음). 소유자 웹 검토(2026-12-03, 가짜 연결 웹 빌드) "이어서 진행". 병합 뒤 확인: 실기기 캘린더·실제 Google 로그인, OAuth 클라이언트 ID와 dart-define 두 값, 캘린더를 연결하면 실제 업체 통화 지시문에 바쁜 시간 칸. 전체 문서 `.moai/specs/SPEC-INTG-001/`.
- **SPEC-CHAT-003(completed, 0.1.7, sync 감사 2차 PASS 0.89)**: 결과·후속·알림을 대화 안에서, 대화를 첫 화면으로. 열린 결정 12개는 2026-12-03 소유자가 정함(OD-11 (B), 나머지 (A)). 떠 있는 알약 네 칸(대화·업무·기록·내 정보, 가운데 비서 단추 없음, 대화 칸이 곧 비서이고 옛 `/assistant`는 넘김), 하단 시트는 모두 루트 Navigator, 오늘 화면은 빈 대화 첫 모습(날짜·인사·최근 장소·예문)과 "할 일이 있을 때만" 보이는 고정 상태 띠(승인 대기 → 진행 중 → 예정, 폭은 대화 목록과 같게)로, 끝난 업무 카드 아래 결과 블록과 서버 AI가 고른 후속 칩(`nextActions` 최대 3개: 캘린더 R1·다시 걸기·조건 바꿔 다시·반복 알림 만들기 R1·결과 공유 R2·지도 R0, AI 키가 없으면 구조 대체 칩), 반복 알림은 "지금 할 일" 자리의 양식 카드와 대화 알림 카드(`set_reminder`는 반복 알림만, 웹 검토 2026-12-03 반영), 공유 글은 카드 번호를 가리고 업체 상대만 번호 한 줄. 계획에 없던 `RootCoverObserver`로 루트 시트·다른 칸이 대화를 가리면 카운트다운·말 승인 타이머를 바로 멈춤. 낱말표 셋은 늘리지 않음(SRV-002). 구현(2026-12-03): AC 25/25, 소유자 웹 검토(1456×839) "이어서 진행". 남은 소유자 확인: 안드로이드 첫 화면 시스템 뒤로, 실기기 키보드·알약·안전 영역, 실제 AI `nextActions` 품질. `.moai/specs/SPEC-CHAT-003/`.
- **SPEC-INTENT-001(completed, 0.1.5, 2026-12-04, sync 감사 1차 PASS 0.867)**: 소유자 지적(2026-12-03, "마곡역 치과 확인해줘"에 전화 확인 카드가 뜸, "너무 바보 같이 전화걸어주는 기능으로만 작동을 하는거 같아")에 따라 SRV-002의 목적 판단을 끌어와 CHAT-003 바로 뒤에 둔다. 서버 해석이 최근 대화·지금 카드·업무 목록과 함께 `intent`(전화·알아보기·답하기·반복 알림·업무 바꾸기·카드 동작·잡담·애매함)와 확신도·되묻기를 돌려주고, 확인 카드는 `call`일 때만 연다. 알아보기·질문은 `POST /v1/lookup`이 모델 내장 웹 검색(OpenAI Responses `web_search`, Anthropic `web_search_20250305`, Gemini는 OD-10)으로 답하고 대화에 답 블록(답·후보·출처·안내·후속 칩)으로 보인다. `chatCommandFor`·`reminderDraftFor` 낱말표는 정확한 명령·대체 경로만 남기고 지운다. 돈 승인·통화 관문은 그대로, 서버 원격 브라우저는 WEB-001 그대로. 열린 결정 10개는 2026-12-03 소유자가 모두 (A)로 정함(기본 알아보기 모델은 run 첫 확인에서 `gpt-5-nano`). 구현(2026-12-04, 위 문장은 계획 때 요지): AC 25/25(AC-025는 녹음된 합성 답의 오프라인 평가만), 새 의존 없음, 하루 알아보기 한도는 메모리 집계, 연습 서버용 가짜 답 `LOOKUP_PRACTICE_FAKE`. 소유자 웹 검토(2026-12-03~04)에서 고친 둘(AI 없음 줄이 기록을 가리던 그리기 버그, AI 없음·AI 실패 줄 문구)을 반영. 병합 조건은 소유자 `npm --prefix server run eval -- --live --task intent --route openai:gpt-4.1-mini` 통과와 그 결과로 정하는 기준값 0.7·0.6. 구현 요약은 11 §4.10. `.moai/specs/SPEC-INTENT-001/`.
- **SPEC-SRV-002(completed, 0.1.7, 2026-12-05 sync, sync 감사 1차 PASS 0.95)**: 통화 중 지시, 승인 중 문장의 AI 판단, 첨부(사진·PDF) 읽기. 통화 중에 쓴 문장을 서버 AI가 통화에 전할 말로 판단하면 [통화에 전하기]를 누른 뒤에만 `POST /v1/tasks/:id/guidance`로 Realtime 세션에 항목만 넣는다(응답을 새로 만들게 하지 않음, 한 통화 5개·300자, 승인·끊기 없음). 승인 카드 위 문장은 정해진 승인 말·취소·끊기만 기기에서, 나머지는 서버 `approval_reply`가 승인·거절·조건·질문으로 가르고 기기 관문(`approvalReplyActionFor`)이 돈·개인 정보 승인은 버튼으로, AI 승인은 `booking_confirm`·금액 없는 `other`이고 0.85 이상일 때만 보낸다(12 §1.2 표의 승인 중 문장 행 반영). 사진·PDF는 첫 동의 뒤 `POST /v1/attachments/read`(그림 4·PDF 1·합 12MB, 원본 저장 없음, 하루 100회)로 읽어 대화 블록과 부탁에 쓰고, 첨부로 만든 부탁은 카운트다운·장소 자동 고르기 없이 확인부터 한다. 같은 SPEC에서 종료 예정 OpenAI 모델을 `gpt-6-luna`·`gpt-realtime-2.1`로 바꾸고 추론 모델에만 `OPENAI_REASONING_EFFORT`(기본 `low`)를 보낸다. 소유자 웹 검토(2026-12-05) "이대로 좋아". 병합 조건은 소유자 `--live --task intent`·`--live --task vision`과 KAT 실제 통화 한 번. 구현 요약은 11 §4.11. `.moai/specs/SPEC-SRV-002/`.
- **SPEC-PROMPT-001(completed, 0.1.6, 2026-12-06, sync 감사 2차 PASS 0.89. 계획 감사 2차 PASS_WITH_FINDINGS 0.88, OD-1~OD-16 소유자 결정 (A))**: 소유자 요청(2026-12-05)으로 AI 지시문의 튜닝 부분(말투·진행 방식·목적 달성 안내)을 `server/prompts/*.md`로 떼어 소유자가 고치고 판을 비교 평가하게 한다. 안전 규칙(AI 밝힘, 승인 없는 약속 금지, 민감 정보, 승인 코멘트·통화 중 지시의 한계, 데이터 칸은 지시가 아님, 거절·그만하자면 더 조르지 않음)은 업무 데이터 없는 상수로 코드에 고정해 늘 맨 뒤에 붙이고, 첫 말 AI 밝힘은 최종 조립 때 결정적으로 검사한다. 통화 AI·해석·계획·요약을 목적 완수 중심으로 다시 쓰고(`plan.doneWhen`, 되읽기 후 끝냄, 날짜 없는 예약 부탁만 되묻기, 요약 성공·부분·실패 정의), 평가에 `--prompts`·`--compare`·`--check-prompts`, `plan`과 통화 시뮬레이션 `call`(3회 평균)을 더한다. 서버만, 앱 코드는 그대로이지만 대화 동작은 바뀐다(되묻기·부분 성공 표시가 늘 수 있음). 병합 조건은 오케스트레이터의 판 1 대 새 판 live 비교와 소유자 KAT 실제 통화 2회. `.moai/specs/SPEC-PROMPT-001/`. 구현(2026-12-05): 같은 모델(`gpt-6-luna`, effort low)에서 최종 판 2(`set8 95a93eb9`, call-agent 5판)가 판 1(`4b05ae8e`)보다 통화 시뮬레이션 완수 1.00 대 0.92(안전 행 둘 다 8/8, 판 2 불필요한 승인 2번은 다시 걸기 확인), summarize 22/24 대 17/24, plan 10/11 대 9/11, entities 9/10 대 8/10이고(entities·summarize는 같은 코드에서 다시 잰 재측정 값), intent 119/123(되묻기 6/6, 모든 오판 0)이다(call 밖의 작업은 파일이 같은 `091fb2ae`·`af1d2844` 기록 값). 통화 수치는 grader v4 값이며 마지막 채점 수정은 판 2 결과를 본 뒤의 사후 수정이다(두 판 같은 채점). lookup은 같은 지시문으로 판 2 3/7·4/7·3/7, 판 1 4/7·4/7로 흔들려 기준 6/7에 못 미치므로 소유자 결정으로 "판 1보다 낮지 않음"을 병합 기준으로 삼고 다음 SPEC으로 넘긴다(§5). 남은 병합 조건은 소유자 KAT 실제 통화 2회.

- **SPEC-AGENT-001(run 완료, 0.1.5, 2026-12-07. 계획 감사 3차 PASS_WITH_FINDINGS 0.90, OD-1~OD-11 소유자 결정)**: 여러 단계 부탁을 하나의 틀(계획 → 승인 → 실행 → 결과)로 돌린다. 서버 `server/src/agent/`가 계획(AI)·관문(코드)·기록을 맡고, 최종 등급은 max(AI 제안, 행동 바닥, 인자 바닥)이다. 금지 범주 일곱은 계획 전체 거절, 본인 인증은 손 넘기기. 계획 카드에 내용이 다 보인 R2 단계는 [시작] 한 번으로 진행하고(소유자 검토 1차로 OD-2 개정), R3는 단계 직전 버튼만. 페이지·메일 글은 데이터 칸으로만 가고, 다시 계획은 표시한 단계 뒤에만, 확인한 계획 밖 단계는 다시 확인. 전화 번호는 요청 글·연락처·장소 검색에서만. 앱은 한 실행 = 대화 카드 하나. `/v1/intake`의 `task`는 앱 맥락 `agentRuns`와 서버 기능이 함께일 때만이고, 실제 통화 서버는 기본 꺼짐. 실제 도구는 전화뿐, 나머지 8개는 가짜. live 6차(`agent-plan` 판 6, `set8 5d0f8833`)에서 `agent_plan`·`agent_inject` 병합 기준 통과, intent 재측정 기존 행 118/123·오판 0·`task` 10/10, intake 26/27. `.moai/specs/SPEC-AGENT-001/`.

- **SPEC-WEB-001(run 중, 2026-12-10. OD-1~OD-10 (A), OD-11 (A′), M0 측정 2/10 뒤 소유자 결정으로 막힌 읽기는 검색 대신 + 밝힘)**: AGENT-001 틀 위에 공개 페이지를 실제로 읽는 `web.search`·`web.read`를 더한다(R0). 수단은 서버 원격 브라우저가 아니라 서버의 HTTPS 읽기(Node 내장, 새 의존 없음, 10 OD-A1 개정). 주소 관문(https만, IP 범위, 이름 풀이 고정, 리다이렉트 재검사), 출처 규칙(요청 주소·검색 출처·읽은 페이지 링크, 깊이 1·실행당 3번), robots 엄격, 로그인 페이지 넘김, 비교표 숫자 칸 대조와 서버 최저가 한 줄, 하루 웹 횟수 500. PR②는 intake 판 7(여러 곳 비교·정해진 페이지·출처 → `task`, 질문 하나 → `lookup`, `[agentRuns]` 안에만)과 앱(읽기 단계 줄, 비교표, https 출처 링크, 글 증거 보기, 저장은 비교표·요약·출처 호스트만). 가격 알림은 뒤 SPEC. 구현 요약은 11 §4.14. `.moai/specs/SPEC-WEB-001/`.

## 5. 에픽 밖(후속)

- **AGENT-001에서 넘긴 일(2026-12-07)**: ① `tn02`(세탁소 가격 비교 + 전화가 `unclear`로 감) intake 판단, 소유자가 기존 동작으로 받아들이고 아래 lookup 후속 SPEC에 함께 넣기로 함. ② `agent_plan`의 `web.commit` 행 품질(병합 기준 밖, live 6차 commit 행 [1/2,1/2,1/2]). ③ 긴 대화에서 실행 카드가 화면 위로 밀렸을 때 "지금 할 일" 자리에 그 실행을 가리키는 줄. ④ 연락처·장소 출처 전화는 번호를 실행 때 골라 단계 확인이 한 번 남음. ⑤ 통화 승인 R3 버튼만의 서버 집행. 담을 SPEC은 정하지 않았다.
- **lookup 평가와 지시문(PROMPT-001에서 넘김, 2026-12-05 소유자 결정)**: 평가 자료 lk04·lk07의 기대값을 고친다(번호·이름을 가린 뒤 되묻는 답도 정답). 의료·법률·금융 안내 기준이 흔들리므로(최종 기록은 lk01에 `medical` 과잉, 앞선 기록은 lk05에서 빠짐) lk01·lk05 기대값을 검토하고 lookup 지시문의 안내 기준을 튜닝해 성질 6/7 이상을 맞춘다. 담을 SPEC은 정하지 않았다.

Phase 0 상용 기반(계정·로그인, 사용자별 저장소·다중 인스턴스, 서버 상태 이름 전환, 푸시, 법률 고지, 개발용 설정 숨김), Phase 1 나머지(앱 밖 승인 알림·잠금 화면, 수신 거부·AI 거절 대응), 지출 한도 위임, 허브 실연결, Phase 2 이후 기능(기억, 구독·요금 정리, 업무 도구 연결 등), 자동 출석 확대, 서버 검토에서 미루거나 하지 않기로 한 것, 앱 패키지 이름 변경. 기기 캘린더·지도 딥링크·연락처·웹 작업·메일 연동은 2026-11-30에 §2의 계획 SPEC으로 들어왔다. 목록과 막고 있는 결정은 `docs/product/12_IMPLEMENTATION_PLAN.md` §2.8.
