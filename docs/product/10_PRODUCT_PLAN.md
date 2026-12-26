# 10. 제품 기획서 — 콜비(Kolbi) 상용 앱

- 작성일: 2026-11-26, 작성: jason (manager-spec)
- 문서 성격: 콜비 앱을 만들기 위한 제품 방향, 기능 목록, 출시 범위, 배포 채널(허브·SDK) 기획. 설계는 `11_ARCHITECTURE.md`, 구현 순서는 `12_IMPLEMENTATION_PLAN.md`, SPEC 묶음은 `.moai/specs/EPIC-KOLBI-APP/overview.md`.
- 입력 자료: `docs/planning/03_SERVICE_FEATURE_PLAN.md`(이하 "03"), `docs/planning/04_DESIGN_PLAN.md`(이하 "04"), `docs/planning/01_SERVICE_BENCHMARK.md`(이하 "01"), `docs/planning/02_UIUX_BENCHMARK.md`(이하 "02"), `docs/04_SDK_ADDON_PLATFORM_ARCHITECTURE.md`(이하 "SDK 제안"), `.moai/project/product.md`, 현재 코드(`app/lib`, `server/src`).
- UI 목업: `docs/mockups/`의 HTML 목업(별도 작성). 이 문서는 목업의 화면 ID(SCR-…)를 04와 같이 쓴다.
- 표기: **가정**은 근거 자료 없이 기획 판단으로 둔 값이다. 기능 ID(`F-…`)는 03의 번호를 그대로 쓴다.
- 개정 이력
  - 2026-12-26: SPEC-AUTH-001 sync. §3의 F-ACCT-01·02·05·06 행에 구현 상태를 적고, §4.1 Phase 0 행에 이번에 만든 것을 더하고, §6 OD-9를 결정됨(카카오·Apple·Google)으로 고쳤다.
  - 2026-12-10: SPEC-WEB-001 M7(PR②). §6 OD-A1에 공개 페이지 수단 개정(서버 원격 브라우저 → 서버의 HTTPS 읽기)을 표시하고, OD-A5를 결정됨으로 고쳤다. §3 F-WEB-08과 §3.6 F-WEB-09 행, §3.7 F-WEB-08 행에 구현 상태를 적었다.
  - 2026-12-13: SPEC-WEB-001 sync. §3.6 F-WEB-09 행에 화면 확인 뒤 동작(최저가 줄의 가게, 작업 뒤 한 줄 질문, 이름 묻는 때)을 더했다.
  - 2026-12-16: SPEC-INTG-002 sync. §3.2의 F-INTG-06·08 상태와 §3.7의 같은 행에 구현 내용을 적고(implemented, 실제 계정 확인 전), F-INTG-07 행과 §6 OD-A4의 계획 SPEC을 맞췄다.
  - 2026-12-07: SPEC-AGENT-001 M7·sync. §3.6 F-AGENT-01 행의 서버 모듈과 이번 계획 칸에 구현 상태를 적고, §6 OD-A7을 결정됨(2026-12-06)으로 고쳤다.
  - 2026-12-06: SPEC-PROMPT-001 sync 감사 2차 PASS 0.89. §3.7 행을 completed와 최종 지시문 판(`set8 95a93eb9`)으로 고쳤다.
  - 2026-12-05: SPEC-PROMPT-001 sync. §3.7 표에 AI 지시문 튜닝과 목적 완수 중심 통화 행을 더했다(implemented, 병합 전 소유자 실제 통화 2회 대기).
  - 2026-12-05: SPEC-SRV-002 sync. §3.7 표의 F-REQ-09 행에 구현 내용을 적고, F-DOC-02 첨부 읽기·통화 중 추가 지시·승인 중 문장 판단 행을 더했다(implemented, 병합 전 소유자 실제 모델 평가·실제 통화 대기).
  - 2026-12-04: SPEC-INTENT-001 sync. §3.7 표에 부탁의 목적 판단과 대화 안 알아보기·질문 행을 더했다: F-REQ-01·F-REQ-06이 SPEC-INTENT-001에서 AI 목적 판단으로 바뀌고, 공개 정보 알아보기·질문 답하기(R0)가 대화 안에 들어옴(implemented, 병합 전 소유자 실제 모델 평가 대기).
  - 2026-12-03: SPEC-CHAT-003 sync. §3.7 표에 대화 중심 비서 3단계 행을 더했다: F-RES-02·F-RES-03·F-ASST-02·F-INBOX-03이 SPEC-CHAT-003에서 대화 안으로 들어옴(implemented).
  - 2026-12-03: SPEC-INTG-001 sync. §3.7 표의 연결 서비스 두 행을 실제 나눔(INTG-001 OD-1 (A))에 맞췄다: F-INTG-02·03·04·09와 F-SET-03은 SPEC-INTG-001에서 구현(implemented), F-INTG-06·08은 SPEC-INTG-002.
  - 2026-12-01: 소유자의 AI 우선 원칙을 P-9로 더했다(의도·엔티티·이미지 읽기·요약·분류는 AI 모델, 기존 직접 규칙도 대체, 안전·개인 정보·돈 관문은 결정적). 대체할 규칙과 대상 SPEC은 `12_IMPLEMENTATION_PLAN.md` §1.2.
  - 2026-11-30: 소유자가 승인한 로드맵 반영. 근거는 "콜비 서버 고도화 검토와 적용 계획"(https://claude.ai/artifact/522dxUT2pAjvQsNTRjufif, 이하 "서버 검토")과 "콜비 AI 비서 대행 기능 검토와 추가 계획"(https://claude.ai/artifact/Pfk2gw4uGjKBgpmrW7R8bc, 이하 "대행 검토"). P-4를 고치고, F-ROUT-X1을 제외에서 조건부 파일럿으로 바꿨다. 대행 기능 12개를 §3.6에 새 ID로 더하고(기존 ID와 겹치는 것은 기존 ID를 씀), §3.7에 기존 기능의 계획 SPEC과 단계 변경을 적었다. §3.3 집계, §4.1 단계 표, §6 결정 표를 고쳤다. 구현 순서는 `12_IMPLEMENTATION_PLAN.md` §1.
  - 2026-11-29: SPEC-AUTOPILOT-001 sync. F-CALL-01·F-APPR-01 행 비고에 자동 진행(5초 카운트다운)을 적었다.
  - 2026-11-29: SPEC-CHAT-001 sync. F-CALL-01·F-APPR-01 행 비고에 대화 속 확인 카드·카운트다운 카드(SCR-A02 화면은 없앰)를 적었다.
  - 2026-11-29: SPEC-ROUTINE-001 sync. 가정 A-4에 패키지 문서·소스 확인 결과를 적었다.
  - 2026-11-26: 디자인 검토 반영. 근거는 `docs/planning/06_DESIGN_DECISIONS.md`(이하 "06"), 승인된 목업은 https://claude.ai/artifact/Cp7JpXX81GSaEKh5SVUQ7U(화면 ID는 06 §4). 앱 이름 콜비 확정(OD-12), 5칸 탭(SHELL-001 범위 변경), 새 기능 9개(§3.5), 음성 비서 SPEC 추가(SPEC-ASSIST-001, §4.2).

---

## 1. 제품 방향

### 1.1 한 줄 정의

콜비는 "한 줄로 맡기면 장소를 찾아 대신 전화하고, 중요한 순간에만 묻고, 결과를 일정·지도·공유로 이어 주는 한국어 개인 비서"다(03 §1). 전화는 첫 실행 수단이며, 같은 작업·승인 규칙 위에 웹 작업, 알림, 연동, 그리고 기업 인바운드 에이전트와의 에이전트 간(A2A) 연결을 차례로 더한다.

### 1.2 제품 원칙

| # | 원칙 | 이 계획에서의 뜻 |
|---|---|---|
| P-1 | 작업 하나, 실행 수단 여럿 | 사용자는 "작업"을 맡기고, 전화·웹·알림·연동·A2A는 작업 안의 실행 수단이다(03 §2.1). 앱 구조도 실행 수단이 아니라 작업 종류(`TaskKind`)로 확장한다 |
| P-2 | 맡기되 통제한다 | 돈·약정·확정·제출·로그인 직전에는 항상 멈추고, 만료는 거절이다(03 §2.4). 이 규칙은 실행 수단이 A2A로 바뀌어도 서버가 집행한다 |
| P-3 | 확인한 것만 확정처럼 보인다 | "확인 못 함"을 확정처럼 보이지 않게 한다(03 F-RES-01) |
| P-4 | 무인 자동화는 정한 예외에서만 한다 | 사용자 계정으로 무인 로그인·클릭을 하지 않는다. **개정(2026-11-30, 소유자 결정)**: 예외는 자동 출석(F-ROUT-X1) 하나이며, 법률 검토·명시적 동의·하루 한 번을 조건으로 G마켓 파일럿부터 한다(SPEC-ROUTINE-002). 로그인한 웹 작업은 기기 안 브라우저에서 사용자가 지켜볼 때만 한다 |
| P-5 | 검색 결과를 쌓지 않는다 | 카카오 로컬 검색 결과는 응답으로만 넘기고 저장하지 않는다(03 §8.1, 01 §5.2) |
| P-6 | 비밀은 서버에만 있다 | KAT·OpenAI·허브 자격 증명과 파트너 비밀은 앱·SDK에 넣지 않는다(SDK 제안 §5) |
| P-7 | 한 번 만들어 여러 곳에 쓴다 | 화면과 도메인 로직을 패키지로 나누어 자체 앱, 임베디드 UI SDK, 헤드리스 SDK가 같은 코드를 쓴다 |
| P-8 | 깨지지 않게 넓힌다 | 기존 `/v1` API, WebSocket 전체 스냅샷과 `version` 병합, 기존 테스트를 모든 단계에서 유지한다 |
| P-9 | AI가 잘하는 일은 AI 모델에 맡긴다(2026-12-01 소유자 결정) | 의도 파악, 엔티티 추출(금액·시각·전화번호·상대 종류·걸 시각), 이미지·사진·문서 읽기, 요약, 분류는 서버의 AI 모델이 한다. 모델은 제공자에 묶이지 않는 계층 하나에서 작업마다 품질·비용·지연을 보고 OpenAI·Claude·Google 가운데 고른다. 이미 구현한 직접 규칙도 대체할 수 있으면 대체하고, 앱에는 옛 서버·오프라인용 얇은 대체 경로만 남긴다. 안전·개인 정보·돈을 지키는 관문(카드 번호 가리기, 승인 등급과 돈 확인, 카운트다운과 단일 통화 관문, 동의)은 결정적 코드로 두며, AI는 분류만 하고 관문이 결정한다(P-2). 소유자 원문과 대체할 규칙 표는 `12_IMPLEMENTATION_PLAN.md` §1.2 |

### 1.3 이 계획이 답하는 질문

1. 지금 있는 CallMate 프로토타입에서 무엇을 그대로 쓰고 무엇을 새로 만드는가(§3 기능 목록의 상태 열).
2. 이 저장소에서 이번에 무엇을 만들고 무엇을 뒤로 미루는가(§4 출시 범위).
3. 허브 플랫폼과 SDK는 제품에서 어떤 자리에 있는가(§5 배포 채널).
4. 구현을 막는 결정은 무엇이고, 결정 전까지 어떤 기본값으로 진행하는가(§6).

---

## 2. 대상 사용자

03 §3.1의 페르소나를 그대로 쓴다(모두 가정, 출시 전 인터뷰로 검증).

| ID | 사용자 | 콜비에 바라는 것 | 이 계획에서 먼저 닿는 기능 |
|---|---|---|---|
| PS-1 | 근무 중 통화가 어려운 회사원 | 한 줄로 맡기고 결과만 받기, 앱 밖에서 승인 | 한 줄 부탁, 장소 찾기, 작업함 "내 차례" |
| PS-2 | ARS·대기가 부담스러운 중장년 자영업자 | 협상은 맡기되 결정은 직접, 큰 글자 | 승인 카드, 큰 글자 2.0(보유) |
| PS-3 | 출석·쿠폰 마감을 놓치는 대학원생 | 마감 전 알림, 바로 열기 | 반복 알림(F-ROUT-01·02) |
| PS-4 | 일정이 흩어진 맞벌이 부모 | 병원 예약 변경, 메일 속 일정 정리 | 다시 걸기(보유), 캘린더 연동(후속) |

배포 채널이 늘면 대상이 둘 더 생긴다.

| ID | 대상 | 바라는 것 |
|---|---|---|
| PT-1 | 파트너 앱(가정: 생활·예약·금융 앱 운영사) | 자기 앱 안에서 "대신 전화" 기능을 화면째 또는 데이터만 가져다 쓰기 |
| PT-2 | 기업 인바운드 에이전트(허브 플랫폼 쪽, 소유자의 별도 프로젝트) | 콜비가 보내는 작업을 전화가 아닌 에이전트 간 채널로 받아 처리하기 |

---

## 3. 기능 목록

### 3.1 읽는 법

- 03 §4의 103개 기능을 한 표로 모았다. 기능 이름·우선순위·출시 단계는 03을 그대로 옮겼다.
- **앱 모듈**과 **서버 모듈**은 `11_ARCHITECTURE.md`의 모듈 이름이다. `kind:call`·`kind:web`은 작업 종류 확장 단위, `kolbi_ui(…)`는 SDK로도 내보내는 공용 UI다. "(후속)"은 이번 계획에서 모듈 자리만 정하고 만들지 않는 서버 모듈이다.
- **상태**: 구현됨 = 03에서 "보유"로 표시되고 현재 코드에 있음, 부분 = 03에서 "보유(…개선)"으로 표시되어 핵심은 있으나 개선 범위가 남음, 신규 = 아직 없음, 제외 = 제공하지 않기로 함.
- 상태 열은 03의 보유 표시를 따랐고, 다음 항목은 코드에서 직접 확인했다: F-CALL-02·F-TRUST-01 첫인사 AI 고지(`server/src/brain/prompts.ts:6`, `:39`), F-CALL-04 끊기(`server/src/http/app.ts:178`), F-TRUST-05 긴급·특수번호 차단(`server/src/domain/phone.ts:22`), F-PLACE-04 최근 장소(`app/lib/features/calls/domain/counterparties.dart:24`), F-INTG-01 일정 파일(`app/lib/features/calls/domain/follow_up.dart:45`), F-RES-03 공유(`app/lib/features/calls/presentation/widgets/follow_up_actions.dart:31`), F-TRUST-04 민감정보 검사(`app/lib/features/calls/domain/approval_comment.dart:68`). 나머지 보유 항목은 03의 표시를 근거로 삼았다.

### 3.2 전체 기능 표

| ID | 기능 | 우선순위 | 출시 단계 | 앱 모듈 | 서버 모듈 | 상태 |
|---|---|---|---|---|---|---|
| F-REQ-01 | 한 줄 부탁 입력 | P0 | 보유(Ph1 문구 개선) | home | intake | 부분 |
| F-REQ-02 | 받아쓰기 | P0 | Ph1 | assistant | intake | 신규 |
| F-REQ-03 | 예시 칩 | P0 | 보유(Ph1 문구 개선) | home | intake | 부분 |
| F-REQ-04 | 자주 하는 부탁 저장 | P1 | Ph2 | home | intake | 신규 |
| F-REQ-05 | 공유하기로 받기 | P1 | Ph2 | home | intake | 신규 |
| F-REQ-06 | 한 번에 한 질문 | P0 | 보유(Ph1 확장) | home | intake | 부분 |
| F-REQ-07 | 맥락 진입점 | P0 | Ph1 | home | intake | 신규 |
| F-REQ-08 | 대화 모드 음성 | P2 | Ph3 | home | intake | 신규 |
| F-REQ-09 | 사진으로 부탁 | P2 | Ph3 | home | intake | 신규 |
| F-PLACE-01 | 장소 키워드 검색 | P0 | Ph1 | places | places | 신규 |
| F-PLACE-02 | 후보 카드와 선택 | P0 | Ph1 | places | places | 신규 |
| F-PLACE-03 | 내 주변 검색 | P0 | Ph1 | places | places | 신규 |
| F-PLACE-04 | 최근 장소 | P0 | 보유 | places | places | 구현됨 |
| F-PLACE-05 | 내 장소 | P1 | Ph2 | places | places | 신규 |
| F-PLACE-06 | 온라인 예약 경로 안내 | P1 | Ph2 | places | places | 신규 |
| F-PLACE-07 | Google Places 보조 검색 | P2 | Ph3 | places | places | 신규 |
| F-CALL-01 | 계획 카드 | P0 | 보유(Ph1 개선) | task_detail · kind:call | calls · channels | 부분(2026-11-29 SPEC-AUTOPILOT-001: "자동 진행" 방식에서는 대상·번호가 정해진 부탁이 계획 카드 대신 5초 카운트다운 SCR-A02로 감, "직접 확인"은 그대로; 2026-11-29 SPEC-CHAT-001: 비서에서 온 부탁은 계획 카드 화면 대신 대화 속 확인 카드로 확인·고치고 시작하며, 계획 카드는 [자세히 보기]로 열림. SCR-A02 화면은 대화 속 카운트다운 카드로 바뀜) |
| F-CALL-02 | 실제 발신과 AI 고지 첫인사 | P0 | 보유 | task_detail · kind:call | calls · channels | 구현됨 |
| F-CALL-03 | 진행 단계와 실시간 대화 기록 | P0 | 보유(Ph1 타임라인) | task_detail · kind:call | calls · channels | 부분 |
| F-CALL-04 | 통화 끊기 | P0 | 보유 | task_detail · kind:call | calls · channels | 구현됨 |
| F-CALL-05 | 다시 걸기·조건 바꿔 다시 | P0 | 보유 | task_detail · kind:call | calls · channels | 구현됨 |
| F-CALL-06 | 여러 곳 차례로 전화해 비교 | P1 | Ph2 | task_detail · kind:call | calls · channels | 신규 |
| F-CALL-07 | ARS 메뉴 탐색 | P1 | Ph2 | task_detail · kind:call | calls · channels | 신규 |
| F-CALL-08 | 정해진 시각에 걸기 | P1 | Ph2 | task_detail · kind:call | calls · channels | 신규 |
| F-CALL-09 | 수신 거부 목록과 재발신 제한 | P0 | Ph1 | task_detail · kind:call | calls · channels | 신규 |
| F-CALL-10 | AI 거절 대응 | P0 | Ph1 | task_detail · kind:call | calls · channels | 신규 |
| F-CALL-11 | 대기 대신 기다리기 | P2 | Ph3 | task_detail · kind:call | calls · channels | 신규 |
| F-CALL-12 | 통화 넘겨받기 | P2 | Ph3 | task_detail · kind:call | calls · channels | 신규 |
| F-WEB-01 | 웹 작업 실행기(기기 안, 지켜보는 실행) | P1 | Ph2 | kind:web | web(후속) | 신규 |
| F-WEB-02 | 허용 사이트 목록과 고위험 범주 차단 | P1 | Ph2 | kind:web | web(후속) | 신규 |
| F-WEB-03 | 행동 기록과 AI 조작 표시 | P1 | Ph2 | kind:web | web(후속) | 신규 |
| F-WEB-04 | 웹 양식 대신 작성 | P1 | Ph2 | kind:web | web(후속) | 신규 |
| F-WEB-05 | 증거 저장 | P1 | Ph2 | kind:web | web(후속) | 신규 |
| F-WEB-06 | 페이지 내용 지시 차단 | P1 | Ph2 | kind:web | web(후속) | 신규 |
| F-WEB-07 | 로그인 세션 관리 | P1 | Ph2 | kind:web | web(후속) | 신규 |
| F-WEB-08 | 서버 원격 브라우저(공개 페이지 조회). 2026-12-10 개정: 수단은 서버의 HTTPS 읽기(브라우저 없음, SPEC-WEB-001) | P2 | Ph3 | kind:web | agent(`server/src/agent/web/`) | 신규 |
| F-ROUT-01 | 마감 알림과 바로 열기 | P0 | Ph1 | routines | routines | 신규 |
| F-ROUT-02 | 반복 일정 관리 | P0 | Ph1 | routines | routines | 신규 |
| F-ROUT-03 | 지켜보는 한 번 실행(출석) | P1 | Ph2 | routines | routines | 신규 |
| F-ROUT-04 | 반복 전화 | P1 | Ph2 | routines | routines | 신규 |
| F-ROUT-05 | 공식 API·제휴처 자동 처리 | P2 | Ph3 | routines | routines | 신규 |
| F-ROUT-X1 | 무인 자동 출석(서버가 사용자 계정으로 정기 로그인) | P2(조건부, 2026-11-30 제외 → 파일럿) | Ph2 파일럿(G마켓) | routines | routines · 자격 증명 보관소(후속) | 신규(조건부: 법률 검토·명시적 동의·하루 한 번, SPEC-ROUTINE-002) |
| F-INTG-01 | 일정 파일 저장(.ics) | P0 | 보유 | results · integrations | integrations(후속) | 구현됨 |
| F-INTG-02 | 기기 캘린더에 추가 | P0 | Ph1 | results · integrations | integrations(후속) | 신규 |
| F-INTG-03 | Google Calendar 연결 | P1 | Ph2 | results · integrations | integrations(후속) | 신규 |
| F-INTG-04 | 지도 앱 길찾기 | P0 | Ph1 | results · integrations | integrations(후속) | 신규 |
| F-INTG-05 | 연락처에서 번호 고르기 | P0 | Ph1 | results · integrations | integrations(후속) | 신규 |
| F-INTG-06 | Gmail 읽기(일정·예약 메일) | P1 | Ph2 | results · integrations | integrations(후속) | 구현됨(2026-12-16, SPEC-INTG-002. 실제 계정 확인 전, 출시 빌드는 기본 꺼짐) |
| F-INTG-07 | 메일 초안 작성 | P2 | Ph3 | results · integrations | integrations(후속) | 신규 |
| F-INTG-08 | Outlook 메일·캘린더 | P2 | Ph3 | results · integrations | integrations(후속) | 구현됨(2026-12-16, SPEC-INTG-002. 실제 계정 확인 전, 출시 빌드는 기본 꺼짐) |
| F-INTG-09 | 일정 겹침 확인 | P1 | Ph2 | results · integrations | integrations(후속) | 신규 |
| F-NOTI-01 | 푸시 알림 기반 | P0 | Ph0 | shell(notifications) | notifications(후속) | 신규 |
| F-NOTI-02 | 내 차례 긴급 알림 | P0 | Ph1 | shell(notifications) | notifications(후속) | 신규 |
| F-NOTI-03 | 잠금 화면 진행 표시 | P0 | Ph1 | shell(notifications) | notifications(후속) | 신규 |
| F-NOTI-04 | 완료·실패·마감 알림 | P0 | Ph1 | shell(notifications) | notifications(후속) | 신규 |
| F-NOTI-05 | 예상 소요 시간 안내 | P0 | Ph1 | shell(notifications) | notifications(후속) | 신규 |
| F-NOTI-06 | 결과 이메일 받기 | P2 | Ph3 | shell(notifications) | notifications(후속) | 신규 |
| F-APPR-01 | 계획 확인 후 한 번에 시작 | P0 | 보유(Ph1 개선) | kolbi_ui(approval) · task_detail | calls(approvals) | 부분(2026-11-29 SPEC-AUTOPILOT-001: 설정 "전화 거는 방식" 자동 진행(기본)/직접 확인, 자동 진행은 누르지 않아도 5초 뒤 시작; 2026-11-29 SPEC-CHAT-001: 확인·카운트다운이 대화 안 카드가 되고, 시작은 모두 한 출입구를 지나며 화면을 옮기지 않음(대화에 진행 상태 카드)) |
| F-APPR-02 | 고정 승인 카드 | P0 | 보유 | kolbi_ui(approval) · task_detail | calls(approvals) | 구현됨 |
| F-APPR-03 | 빠른 답과 조건 코멘트 | P0 | 보유 | kolbi_ui(approval) · task_detail | calls(approvals) | 구현됨 |
| F-APPR-04 | 금액 상한 승인 | P0 | Ph1 | kolbi_ui(approval) · task_detail | calls(approvals) | 신규 |
| F-APPR-05 | 승인 제한 시간 재설계 | P0 | Ph1 | kolbi_ui(approval) · task_detail | calls(approvals) | 신규 |
| F-APPR-06 | 손 넘기기 화면 | P1 | Ph2 | kolbi_ui(approval) · task_detail | calls(approvals) | 신규 |
| F-APPR-07 | 지켜보기 모드 | P1 | Ph2 | kolbi_ui(approval) · task_detail | calls(approvals) | 신규 |
| F-APPR-08 | 알림에서 바로 답하기 | P1 | Ph2 | kolbi_ui(approval) · task_detail | calls(approvals) | 신규 |
| F-RES-01 | 결과 카드 | P0 | 보유 | results · kolbi_ui(result) | calls(outcome) | 구현됨 |
| F-RES-02 | 후속 행동 | P0 | 보유(Ph1 개선) | results · kolbi_ui(result) | calls(outcome) | 부분 |
| F-RES-03 | 공유 문구 | P0 | 보유 | results · kolbi_ui(result) | calls(outcome) | 구현됨 |
| F-RES-04 | 증거 첨부 | P1 | Ph2 | results · kolbi_ui(result) | calls(outcome) | 신규 |
| F-RES-05 | 비교표 | P1 | Ph2 | results · kolbi_ui(result) | calls(outcome) | 신규 |
| F-RES-06 | 확정 증거로 올리기 | P2 | Ph3 | results · kolbi_ui(result) | calls(outcome) | 신규 |
| F-RES-07 | 실패 뒤 다음 길 | P0 | Ph1 | results · kolbi_ui(result) | calls(outcome) | 신규 |
| F-INBOX-01 | 업무 탭 | P0 | Ph1 | inbox | store | 신규 |
| F-INBOX-02 | 내 차례 배지와 오늘 노출 | P0 | Ph1 | inbox | store | 신규 |
| F-INBOX-03 | 새 결과 표시 | P0 | Ph1 | history | store | 신규 |
| F-INBOX-04 | 삭제와 보관 기간 | P0 | Ph1 | history | store | 신규 |
| F-INBOX-05 | 기기 간 동기화 | P0 | Ph0 | inbox | store | 신규 |
| F-INBOX-06 | 검색·필터 | P1 | Ph2 | history | store | 신규 |
| F-MEM-01 | 기억 카드 | P1 | Ph2 | me | memory(후속) | 신규 |
| F-MEM-02 | 말로 기억시키기 | P1 | Ph2 | me | memory(후속) | 신규 |
| F-MEM-03 | 기억 사용 표시 | P1 | Ph2 | me | memory(후속) | 신규 |
| F-MEM-04 | 기억 일시정지·끄기·전체 삭제 | P1 | Ph2 | me | memory(후속) | 신규 |
| F-MEM-05 | 기본 프로필 | P0 | 보유(Ph1 서버 동기화) | me | memory(후속) | 부분 |
| F-ACCT-01 | 계정과 로그인 | P0 | Ph0 | me · onboarding | auth | 신규 → 구현됨(SPEC-AUTH-001, 2026-12-26: 카카오·Apple·Google 로그인, 소개·동의·이름, 로그아웃·계정 전환. 실제 제공자 확인 전) |
| F-ACCT-02 | 사용자별 인증·데이터 분리 | P0 | Ph0 | me · onboarding | auth | 신규 → 구현됨(SPEC-AUTH-001, 2026-12-26: `AUTH_MODE=accounts`, 사용자별 기록·한도, SQLite 저장소. 다중 인스턴스는 미룸) |
| F-ACCT-03 | 사용량과 한도 표시 | P0 | Ph1 | me · onboarding | auth | 신규 |
| F-ACCT-04 | 구독·결제 | P1 | Ph2 | me · onboarding | auth | 신규 |
| F-ACCT-05 | 탈퇴와 데이터 삭제 | P0 | Ph0 | me · onboarding | auth | 신규 → 구현됨(SPEC-AUTH-001, 2026-12-26: 바로 삭제, 카카오 연결 끊기·Apple 폐기, 제공자 알림으로 탈퇴) |
| F-ACCT-06 | 본인 확인(휴대폰 번호) | P0 | Ph0 | me · onboarding | auth | 신규 → 구현됨(SPEC-AUTH-001, 2026-12-26: 문자 6자리, 실제 전화 서버는 확인 필수, 회신 번호 자동. 문자 업체 실제 확인 전) |
| F-TRUST-01 | 통화 첫인사 AI 고지 | P0 | 보유 | me · onboarding | policy | 구현됨 |
| F-TRUST-02 | 앱 내 AI 사전 고지 | P0 | Ph0 | me · onboarding | policy | 신규 |
| F-TRUST-03 | 녹음·전사 처리 고지와 보관 정책 | P0 | Ph0 | me · onboarding | policy | 신규 |
| F-TRUST-04 | 민감정보 입력 차단·마스킹 | P0 | 보유 | me · onboarding | policy | 구현됨 |
| F-TRUST-05 | 발신 차단과 남용 방지 | P0 | 보유(Ph1 확장) | me · onboarding | policy | 부분 |
| F-TRUST-06 | 안전하게 쓰는 법 | P1 | Ph1 | me · onboarding | policy | 신규 |
| F-TRUST-07 | 감사 기록 | P1 | Ph1 | me · onboarding | policy | 신규 |
| F-TRUST-08 | 신고·문의 창구 | P0 | Ph1 | me · onboarding | policy | 신규 |
| F-SET-01 | 자율성 단계 | P1 | Ph2 | me | — | 신규 |
| F-SET-02 | 알림 설정 | P0 | Ph1 | me | — | 신규 |
| F-SET-03 | 연결한 앱 관리 | P1 | Ph2 | me | — | 신규 |
| F-SET-04 | 언어 | P0 | 보유 | me | — | 구현됨 |
| F-SET-05 | 접근성 | P0 | 보유 | me | — | 구현됨 |
| F-SET-06 | 개발용 설정 숨김과 쉬운 오류 문구 | P0 | Ph0 | me | — | 신규 |

### 3.3 집계

| 상태 | 개수 | 비고 |
|---|---|---|
| 구현됨 | 13 | 그대로 쓰고 새 구조로 옮긴다 |
| 부분 | 9 | 이번 계획의 SHELL·PLACE에서 일부 개선(F-REQ-01·03·06, F-CALL-01·03) |
| 신규 | 89 | 이 가운데 이번 계획이 만드는 것은 §4.2. 2026-11-26 추가 9개(§3.5) 포함 |
| 제외 | 1 | F-ROUT-X1(무인 자동 출석) |
| 합계 | 112 | 03 §4.16과 같음(반영 전 103) |

2026-11-30 개정: F-ROUT-X1이 조건부 신규로 바뀌어 제외는 0, §3.6의 새 기능 12개를 더해 신규는 102, 합계는 124다. 위 표의 구현됨·부분 개수는 2026-11-26 기준이며 그 뒤 SPEC 구현으로 바뀐 상태는 이번에 다시 세지 않았다.

### 3.5 디자인 검토로 더한 기능(2026-11-26)

03 §4.17의 기능이다. 앱 모듈은 11 §2.5 개정 배치를 따른다.

| ID | 기능 | 우선순위 | 출시 단계 | 앱 모듈 | 서버 모듈 | 상태 | 이번 계획 |
|---|---|---|---|---|---|---|---|
| F-ASST-01 | AI 비서 화면과 Orb 상태 | P0 | Ph1 | assistant · kolbi_ui(orb) | intake | 신규 | SPEC-ASSIST-001 |
| F-ASST-02 | 어디서든 비서 부르기 | P0 | Ph1 | shell | — | 신규 | SPEC-SHELL-001(버튼) · ASSIST-001(화면) |
| F-TASK-01 | 업무 실행 단계 화면 | P0 | Ph1 | task_detail · kolbi_core(단계 계산) · kolbi_ui(타임라인) | — | 신규 | SPEC-SHELL-001 |
| F-HIST-01 | 기록 탭 | P0 | Ph1 | history | store | 신규 | SPEC-SHELL-001 |
| F-HOME-01 | 오늘의 브리핑 | P1 | Ph2 | home · kolbi_ui(briefing) | (후속) | 신규 | 작업 기반 요약만 SHELL-001(04 DOD-12) |
| F-HOME-02 | 제안 업무 | P1 | Ph2 | home | memory(후속) | 신규 | 후속 |
| F-HOME-03 | 오늘의 일정 타임라인 | P1 | Ph2 | home | integrations(후속) | 신규 | 후속 |
| F-HOME-04 | 위젯 순서 바꾸기·숨기기 | P2 | Ph3 | home | — | 신규 | 후속 |
| F-SKILL-01 | 스킬 둘러보기 | P2 | Ph3 | me | platform(후속) | 신규 | 후속(자리만) |

### 3.6 AI 비서 대행 기능(2026-11-30)

대행 검토에서 더한 기능이다. 원칙: 모든 일을 알아보기·준비하기·실행하기·끝까지 챙기기로 보고, 하나의 틀(계획 → 승인 → 실행 → 결과) 위에 얹는다. **승인 등급** 열의 R0~R3은 대행 검토의 정의를 따른다(R0 공개 정보 읽기, R1 내 정보 읽기·초안, R2 보내기·제출, R3 돈·약속). 우선순위와 단계는 `12_IMPLEMENTATION_PLAN.md` §1의 순서에 맞춘 계획값이다.

기존 ID와 겹치는 후보는 새 ID를 만들지 않았다: 신청·접수 양식은 F-WEB-04, 하루 브리핑은 F-HOME-01을 넓혀 쓴다(§3.7).

| ID | 기능 | 우선순위 | 출시 단계 | 앱 모듈 | 서버 모듈 | 승인 등급 | 이번 계획 |
|---|---|---|---|---|---|---|---|
| F-AGENT-01 | 작업 실행 기반·승인 등급(계획 → 승인 → 실행 → 결과, R0~R3, 행동 기록) | P1 | Ph2 | assistant · kolbi_core(runs) · kolbi_ui(RiskChip·RunCard) | agent(`server/src/agent/`, `/v1/runs`) | R0~R3 | SPEC-AGENT-001: run 완료(2026-12-07, sync 감사·소유자 KAT 회귀 통화 대기). 틀과 가짜 도구 8개, 실제 도구는 전화뿐. 실제 통화 서버는 기본 꺼짐(`AGENT_RUNS_ENABLED`) |
| F-WEB-09 | 가격 비교·가격 알림 | P1 | Ph2 | assistant · kolbi_core(runs) · kolbi_ui(RunCard 비교표) | agent(`server/src/agent/web/`, `web.search`·`web.read`) | R0 | SPEC-WEB-001: 가격 비교만(PR① 서버, PR② 입구·앱·문서). 여러 곳 비교·정해진 페이지 읽기·출처를 남기는 알아보기는 실행 카드(`task`)로, 질문 하나는 그대로 알아보기(`lookup`). 비교표의 숫자 칸은 서버가 읽은 글과 대조해 "확인 못 함"을 표시하고 최저가 한 줄은 서버가 만든다("가장 싼 곳은 mall.example.test의 무선 이어폰 A(57,000원)예요"처럼 가게를 한 번 말함). 직접 읽기를 막은 사이트는 검색 결과로 대신하고 그 사실을 요약에 밝힌다. 작업 뒤의 한 줄 질문은 다시 실행하지 않고 알아보기로 간다. 웹만 읽는 실행은 요청자 이름을 묻지 않는다. 가격 알림은 뒤 SPEC(OD-4 (A)) |
| F-WEB-10 | 예매·예약 대행(결제 직전까지) | P1 | Ph2 | kind:web | web(후속) | R2~R3 | SPEC-WEB-002 |
| F-WEB-11 | 주문·재주문(결제 직전까지) | P1 | Ph2 | kind:web | web(후속) | R2~R3 | SPEC-WEB-002 |
| F-MSG-01 | 문자 보내기(기기 발송: Android 바로, iOS 작성 화면) | P1 | Ph2 | assistant | messaging(후속) | R2 | SPEC-MSG-001 |
| F-MSG-02 | 메일 보내기·답장(Gmail·Outlook·기기 메일) | P1 | Ph2 | assistant · integrations | messaging(후속) | R1(초안)·R2(보내기) | SPEC-MSG-001 |
| F-MSG-03 | 메일·문자 분류 | P2 | Ph2 | assistant | messaging(후속) | R1 | SPEC-MSG-001 |
| F-DOC-01 | 문서·표 만들기 | P2 | Ph2 | assistant | docs(후속) | R1 | SPEC-DOC-001 |
| F-DOC-02 | 첨부 읽기(사진·파일) | P1 | Ph2 | assistant | intake | R1 | SPEC-SRV-002 |
| F-LIFE-02 | 끝까지 챙기기(결과 뒤 확인·재시도·마감 추적) | P1 | Ph2 | assistant · routines | agent(후속) | 작업에 따름 | 틀은 AGENT-001, 기능 SPEC은 미정 |
| F-LIFE-03 | 구독·요금 정리 | P2 | Ph3 | assistant | agent(후속) | R1~R3 | 후속(SPEC 미정) |
| F-WORK-01 | 업무 도구 연결 | P2 | Ph3 | integrations | integrations(후속) | R1~R2 | 후속(SPEC 미정) |

공통 규칙(대행 검토): AI는 비밀번호와 카드 번호를 다루지 않는다. 로그인은 사용자가 기기 안 브라우저나 공식 로그인 화면에서 하고, 결제는 사용자가 확정한다. 페이지·메일 속 글은 지시가 아니라 데이터다. 모든 행동은 기록하고 스크린숏을 증거로 남긴다. 허용 목록 방식이며 금지 범주를 둔다(§6 OD-A7).

### 3.7 기존 기능의 계획 갱신(2026-11-30)

§3.2 표의 우선순위·단계 열은 03을 옮긴 값이라 그대로 두고, 바뀐 계획은 이 표에 적는다.

| ID | 바뀐 점 | 계획 SPEC |
|---|---|---|
| F-CALL-08 정해진 시각에 걸기 | Ph2 → 다음 차례 | SPEC-SCHED-001 |
| F-INTG-05 연락처에서 번호 고르기 | 사람 상대는 기기 연락처에서 찾고 없으면 물음 | SPEC-SCHED-001 |
| F-INTG-02·03·04·09, F-SET-03 | 연결 서비스 묶음으로. 구현(2026-12-03): 기기 캘린더에 추가·Google Calendar 연결(기기에서, 토큰은 기기에만)·지도 앱으로 열기(길찾기가 아니라 장소 열기, 기본 카카오맵)·일정 겹침 보기·연결한 앱 관리(내 정보 → 연결 앱 · 스킬) | SPEC-INTG-001 |
| F-RES-02 후속 행동, F-RES-03 공유 문구, F-ASST-02 어디서든 비서 부르기, F-INBOX-03 새 결과 표시 | 대화 안으로. 구현(2026-12-03): 대화가 앱의 첫 칸이 되어 가운데 비서 단추 대신 떠 있는 알약 네 칸(대화·업무·기록·내 정보), 끝난 업무 카드 아래 결과 블록과 서버 AI가 고른 후속 칩(캘린더에 넣기·조건 바꿔 다시·반복 알림 만들기·결과 공유·지도에서 보기, AI 키가 없으면 구조 대체 칩. 같은 내용 다시 걸기는 카드의 [다시 걸기]), 공유 글은 카드 번호를 가리고 업체 상대만 번호 한 줄, 다른 칸에 있을 때 끝난 결과는 대화 칸 점과 "새 결과 N". 오늘 화면(SCR-H01)은 빈 대화 첫 모습과 고정 상태 띠로 바뀜 | SPEC-CHAT-003 |
| F-REQ-01 한 줄 부탁 입력, F-REQ-06 한 번에 한 질문, 대화 안 알아보기·질문 답하기(F-WEB-08의 가벼운 앞 단계) | 부탁의 목적을 AI가 먼저 판단. 구현(2026-12-04): 서버 해석이 최근 대화·지금 카드·업무 목록과 함께 목적(전화·알아보기·답하기·반복 알림·업무 바꾸기·카드 동작·잡담·애매함)을 돌려주고, 확인 카드는 전화일 때만 열림. 알아보기·질문은 모델 내장 웹 검색으로 대화 안 답 블록(답·후보·출처 링크·의료·법률·금융 안내·후속 칩 [전화로 물어보기]·[지도]·[예약 전화], 전화 칩은 확인 카드(번호가 있을 때)나 장소 찾기를 거치고 자동으로 걸지 않음), 하루 한도, 검색에는 가린 한 문장과 나라·시간대만. 애매하면 [전화로 알아보기]·[검색으로 알아보기]로 되물음. AI 키 없는 서버는 전화 동사꼴·번호가 있을 때만 확인 카드, 그 밖은 솔직한 안내. 기기 낱말 규칙은 정확한 취소·걸기·끊기만 남음. 공개 정보 읽기(R0). 서버 원격 브라우저는 그대로 SPEC-WEB-001 | SPEC-INTENT-001 |
| F-INTG-06 Gmail 읽기, F-INTG-08 Outlook 메일·캘린더 | P2·Ph3 → Google·기기와 함께(소유자 결정 4). INTG-001 OD-1 (A)(2026-12-02)로 둘째 단계에 나눔. 구현(2026-12-16, 실제 계정·실기기 확인 전): 대화에서 물을 때만 연결한 메일함(Gmail·Outlook)을 함께 검색해 예약·일정을 카드 하나로 보이고, 항목마다 [캘린더에 추가](미리 보기의 [추가] 뒤에만 들어감). 로그인 토큰은 기기에만 있고, 고른 메일 최대 5통의 일부만 서버 AI가 읽으며 서버는 저장하지 않음. 메일 속 지시는 따르지 않고 메일의 번호로 걸지 않음. Outlook 캘린더는 기본 캘린더 읽기·넣기, 일정 겹침과 바쁜 시간에 들어감. 메일 보내기·지우기·첨부는 없음. 웹은 안내만. 출시 빌드는 Google 검증·Microsoft 게시자 확인 전까지 "준비 중" | SPEC-INTG-002 |
| F-INTG-07 메일 초안 작성 | Ph3 → 메일 보내기와 함께(INTG-002가 만든 메일 연결 위에) | SPEC-MSG-001 |
| F-REQ-09 사진으로 부탁, F-DOC-02 첨부 읽기(사진·파일) | Ph3 → 첨부 읽기와 함께. 구현(2026-12-05): 대화에 보낸 사진(JPEG·PNG·WebP·정지 GIF)과 PDF를 처음 한 번 동의("내 정보"의 "AI가 사진·PDF 읽기" 스위치) 뒤 AI가 읽어 대화에 "첨부에서 읽은 내용" 블록(요약, 전화·날짜·금액 칩)으로 보이고, 그 내용으로 부탁을 만들 수 있음. 첨부로 만든 부탁은 카운트다운·장소 자동 고르기 없이 확인 카드부터, 첨부에서 읽은 번호는 "첨부에서 읽은 번호"로 표시. 원본은 서버에 남기지 않고 AI 제공자로만, 읽은 요약은 기기에 저장(번호 가림). 사진 4장·PDF 1개, 합 12MB, 하루 한도. 그림 속 지시는 따르지 않음. 첨부 읽기(R1) | SPEC-SRV-002 |
| 통화 중 추가 지시(F-CALL-03의 확장), 승인 중 문장 판단(F-APPR-01의 확장) | 구현(2026-12-05): 통화 중에 쓴 문장을 AI가 통화에 전할 말로 판단하면 "통화에 이렇게 전할까요?"와 [통화에 전하기]를 누른 뒤에만 통화 AI에 전함(한 통화 5번, 300자, 승인·끊기는 하지 않음). 승인 카드 위의 자유 문장은 AI가 승인·거절·조건·질문으로 나누되, 돈·개인 정보 승인은 늘 버튼으로 확정하고 그 밖의 승인도 AI가 충분히 확신할 때만 대신 답함. 옛 서버·AI 없음이면 조건 칸으로 | SPEC-SRV-002 |
| AI 지시문 튜닝과 목적 완수 중심 통화(기능 ID 없음, 2026-12-05 소유자 요청) | 구현(2026-12-06 completed, 최종 지시문 판 `set8 95a93eb9`, 병합 전 소유자 실제 통화 2회 대기): 통화 AI는 부탁의 목적(예약·문의)을 끝까지 확인하고 확정 내용을 되읽은 뒤 끝내며, 조건 안의 확정은 스스로 하고 조건 밖은 요청자 승인을 받는다. 날짜·시각이 전혀 없는 예약 부탁은 전화 전에 먼저 되묻고, 통화 결과는 목적 기준으로 성공·부분·실패를 판정한다. 앱 화면은 그대로이지만 되묻기와 부분 성공 표시가 늘 수 있다. 말투·진행 방식은 서버 지시문 파일로 다듬고, 안전 규칙(AI 밝힘, 승인 없는 약속 금지, 민감 정보 등)은 코드에 고정된다. 알아보기 답의 품질 기준(lookup)은 다음 SPEC | SPEC-PROMPT-001 |
| F-WEB-08 서버 원격 브라우저 | P2·Ph3 → 웹 알아보기의 실행 수단(공개 페이지, R0). 구현(SPEC-WEB-001): 브라우저 대신 서버의 HTTPS 읽기(Node 내장 요청, 새 의존 없음). 요청에 있던 주소·검색 출처·읽은 페이지의 링크만 열고(깊이 1, 실행당 3번), robots를 엄격히 따르며, 로그인 페이지는 넘기고, 자바스크립트로만 그리는 페이지는 못 읽음. 실제 국내 페이지 측정(M0)은 10개 가운데 2개만 읽혀, 막힌 읽기는 검색 결과로 대신하고 그 사실을 밝히기로 소유자가 정함(2026-12-09) | SPEC-WEB-001 |
| F-WEB-01·04·07, F-APPR-06·07 | 로그인한 웹 작업(기기 안 브라우저, 결제 직전까지) | SPEC-WEB-002 |
| F-WEB-02·03·05·06 | 작업 실행 기반의 공통 규칙으로 | SPEC-AGENT-001 |
| F-APPR-04 금액 상한 승인 | 결제 버튼은 기본으로 사용자가 누름, 지출 한도 위임은 법률 검토 뒤(소유자 결정 2) | 후속 |
| F-HOME-01 오늘의 브리핑 | 대행 검토의 "하루 브리핑"을 이 ID로 넓힘 | 후속(SPEC 미정) |
| F-ROUT-X1 | 제외 → 조건부 파일럿 | SPEC-ROUTINE-002 |

### 3.4 03에 없고 이 계획이 더하는 플랫폼 기능

03의 기능은 사용자 기능이다. 배포 채널(§5)을 위해 다음 플랫폼 기능을 더한다. 번호는 `F-PLAT-`로 새로 둔다.

| ID | 기능 | 설명 | 우선순위 | 출시 단계 | 앱·패키지 | 서버 모듈 | 상태 |
|---|---|---|---|---|---|---|---|
| F-PLAT-01 | 모듈화된 앱 구조 | Dart 워크스페이스, `kolbi_core`(헤드리스)·`kolbi_ui`(공용 UI) 패키지, 의존 규칙 테스트 | P0 | 이번 계획 | workspace | — | 신규 |
| F-PLAT-02 | 작업 종류 등록부 | `TaskKind` 등록부. 종류마다 해석·상세·결과 화면·상태 문구를 꽂는다 | P0 | 이번 계획 | kolbi_core · kolbi_ui · shell | domain(`kind`) | 신규 |
| F-PLAT-03 | 실행 채널 추상화 | 작업을 전화(KAT) 또는 A2A로 실행. 전화가 기본, A2A는 허브 경로 확인 뒤 | P1 | 이번 계획(포트·가짜 허브) | — | channels | 신규 |
| F-PLAT-04 | 허브 연동 포트 | `HubClient`(경로 조회), `A2AChannel`, 콜비 Agent Card, 허브 인증 | P1 | 이번 계획(포트·계약 테스트) | — | hub · auth | 신규 |
| F-PLAT-05 | 인증 경계 | 앱 `AuthTokenProvider`, 서버 `Principal{tenantId, appId, userId, scopes}` | P0 | 이번 계획(정적 토큰 구현) | kolbi_core | auth | 신규 |
| F-PLAT-06 | 헤드리스 SDK | `KolbiClient` 공개 API, 타입 모델, 이벤트 스트림 | P1 | 이번 계획(sandbox) | kolbi_core | platform | 신규 |
| F-PLAT-07 | 임베디드 UI SDK | `KolbiTaskFlow`, `KolbiApprovalCard` 등과 테마 덮어쓰기 | P1 | 이번 계획(sandbox) | kolbi_ui | — | 신규 |
| F-PLAT-08 | 공개 플랫폼 API | `/platform/v1` 최소 범위, `GET /platform/v1/capabilities` | P1 | 이번 계획(기능 플래그 뒤) | — | platform | 신규 |
| F-PLAT-09 | 호스트 예제 앱 | `examples/host_app`, 비밀 없이 시뮬레이터로 동작 | P1 | 이번 계획 | examples | — | 신규 |
| F-PLAT-10 | 호스티드 애드온 | 콜비가 호스팅하는 위임 화면 + 일회용 실행 티켓 | P2 | 후속 | — | platform | 신규 |
| F-PLAT-11 | 네이티브 SDK | Swift·Kotlin 래퍼 | P2 | 후속(수요 확인 뒤) | — | — | 신규 |
| F-PLAT-12 | 파트너 콘솔 | 앱 등록, 콜백 허용 목록, 사용량 | P2 | 후속 | — | platform | 신규 |

---

## 4. 출시 범위

### 4.1 단계 정의

03 §11의 Phase 0~3을 그대로 쓴다. 이 저장소의 이번 계획은 단계와 겹쳐 놓인 "기반 작업"이다.

| 단계 | 목표(03 §11) | 이 저장소에서 이번에 만드는 것 | 뒤로 미루는 것 |
|---|---|---|---|
| Phase 0 상용 배포 선행 | 계정, 사용자별 인증·데이터 분리, 다중 인스턴스 저장소, 푸시 기반 | 인증 경계(`Principal`, `AuthTokenProvider`)만. 정적 토큰 하나를 principal 하나로 대응시킨다. 2026-12-26 SPEC-AUTH-001로 계정·로그인(F-ACCT-01), 사용자별 저장소(F-ACCT-02, F-INBOX-05), 탈퇴(F-ACCT-05), 번호 확인(F-ACCT-06), 개발용 설정 숨김(F-SET-06)을 만들었다(서버 한 대용 SQLite) | 계정·로그인(F-ACCT-01·06), 사용자별 저장소(F-ACCT-02, F-INBOX-05), 푸시(F-NOTI-01), 법률 고지(F-TRUST-02·03), 개발용 설정 숨김(F-SET-06) |
| Phase 1 완성된 전화 비서 | 한 줄 부탁 → 장소 → 계획 → 통화 → 앱 밖 승인 → 결과 | 5칸 탭과 업무·기록(F-INBOX-01·02, F-HIST-01), Midnight Indigo 토큰, 업무 실행 화면(F-TASK-01), AI 비서와 받아쓰기(F-ASST-01·02, F-REQ-02), 장소 찾기(F-PLACE-01·02·03), 계획 카드 다듬기 일부(F-CALL-01), 반복 알림(F-ROUT-01·02, 기기 로컬 알림). 2026-11-30 계획 추가: 예약 전화·연락처(F-CALL-08, F-INTG-05, SCHED-001), 기기 캘린더·지도(F-INTG-02·04, INTG-001) | 앱 밖 승인 알림(F-NOTI-02·03, 푸시 필요), 금액 상한(F-APPR-04), 수신 거부(F-CALL-09), AI 거절 대응(F-CALL-10) |
| Phase 2 연결된 비서 | 웹 작업, 연동, 기억, 유료화 | 작업 종류 `web`·`integration_action`의 자리만 등록부에 예약. 2026-11-30 계획 추가: 작업 실행 기반(F-AGENT-01), 웹 알아보기(F-WEB-08·09), 문자·메일(F-MSG-01~03), 로그인한 웹 작업(F-WEB-01·04·07·10·11), Google·Outlook 연결(F-INTG-03·06·08), 자동 출석 파일럿(F-ROUT-X1), 문서(F-DOC-01·02) | 기억, 결제(사용자가 결제 버튼을 누르는 것까지만 계획), 구독·요금 정리(F-LIFE-03) |
| Phase 3 확장 | 음성·메일·고객센터·제휴 | 허브 A2A 포트와 계약 테스트, SDK(헤드리스·임베디드 UI) sandbox | 실제 허브 연결, 호스티드 애드온, 네이티브 SDK |

허브와 SDK는 03에서 Phase 3 검토 후보였지만(03 §11 Phase 3), 소유자가 이번 요청에서 확장 대상으로 명시했으므로 **구조(포트·패키지·계약)는 이번에 만들고, 외부 노출은 Phase 0 계정·사용자별 저장소가 끝난 뒤로 둔다**. 구조를 먼저 두어야 이후 기능이 허브·SDK 경로를 다시 뜯지 않는다.

### 4.2 이번 계획에서 만드는 범위

| 순서 | 묶음(SPEC) | 사용자에게 보이는 변화 | 실제로 연결되는 것 | 가짜·시뮬레이션으로 두는 것 |
|---|---|---|---|---|
| 1 | SPEC-MODULE-001 패키지 분리 | 없음(동작 불변) | — | — |
| 2 | SPEC-DESIGN-001 Midnight Indigo 디자인 시스템 | 색·Pretendard·상태 칩 범주·선 카드(글자와 배치는 그대로) | — | — |
| 3 | SPEC-SHELL-001 5칸 셸·작업 종류 등록부(Tier L) | 오늘·업무·기록·내 정보 탭과 가운데 비서 버튼, 업무 묶음과 배지, 업무 실행 단계 화면, 기록 목록, 오늘(작업 기반 브리핑) | 기존 `/v1` | — |
| 4 | SPEC-ASSIST-001 AI 비서와 받아쓰기 | AI 비서 화면(SCR-A01), Orb 상태, 받아쓰기, 통화 중 화면 몰입형 다크(SCR-T08) | 기기 음성 인식 또는 STT(06 Q-3) | 테스트는 가짜 음성 인식기 |
| 5 | SPEC-PLACE-001 장소 찾기 | 장소 선택(SCR-H02), 장소 상세(SCR-H03), 후보에서 계획 확인으로 | 카카오 로컬(키가 있을 때) | 시뮬레이션 장소 검색(기본) |
| 6 | SPEC-ROUTINE-001 반복 알림 | 반복 묶음, 마감 알림과 바로 열기 | 기기 로컬 알림 | 푸시(없음) |
| 7 | SPEC-HUB-001 허브·A2A 포트 | 계획 확인에 실행 경로 표시(허브 경로가 있을 때만) | — | 가짜 허브, 가짜 인바운드 에이전트 |
| 8 | SPEC-SDK-001 SDK 최소 범위 | 예제 호스트 앱에서 콜비 흐름, Theme Override | 시뮬레이터 | 파트너 BFF(가짜 토큰 발급기) |

### 4.3 이번 계획이 지키는 불변 조건

- `/v1` 경로·요청·응답, WebSocket 스냅샷 형식과 `version` 병합 규칙을 바꾸지 않는다. 새 필드는 더하기만 하고, 모르는 값은 예전처럼 읽는다.
- 앱 테스트 80개(2026-11-26 `flutter test` 실행 결과 "+80: All tests passed!")와 서버 테스트가 각 SPEC 끝에서 통과한다. 의도한 문구·배치 변경으로 고치는 테스트는 SPEC의 인수 기준에 이름을 적는다.
- 실제 발신은 지금처럼 환경 설정(`CALL_PROVIDER`, KAT 키)에 따른다. 새 기능의 테스트는 시뮬레이터와 가짜 구현만 쓴다.

---

## 5. 배포 채널과 제품 위치

### 5.1 다섯 가지 채널

| 채널 | 형태 | 누가 화면을 그리나 | 누가 로그인을 맡나 | 이 계획에서 |
|---|---|---|---|---|
| C-1 독립 앱 | 콜비 Flutter 앱(`app/`) | 콜비 | 콜비(지금은 개발용 토큰) | 5칸 탭으로 재구성(06 DR-2) |
| C-2 임베디드 UI SDK | Flutter 패키지 `kolbi_ui` | 콜비 위젯, 호스트 테마 | 호스트 앱 + 파트너 BFF가 짧은 수명 토큰 발급 | 최소 범위(`KolbiTaskFlow`, `KolbiApprovalCard`) sandbox |
| C-3 헤드리스 SDK | Dart 패키지 `kolbi_core` | 호스트가 직접 | 같음 | `KolbiClient` 공개 API sandbox |
| C-4 호스티드 애드온 | 콜비가 호스팅한 위임 화면 + 실행 티켓 | 콜비 웹 화면 | 같음 | 후속(F-PLAT-10) |
| C-5 A2A 에이전트 연결 | 허브를 거친 에이전트 간 채널 | 화면 없음(작업·메시지·산출물) | 허브 인가 서버(Ory Hydra, 소유자 진술) | 포트·Agent Card·가짜 허브·계약 테스트 |

### 5.2 허브와 A2A의 자리

- 콜비 서버는 허브 플랫폼의 **아웃바운드(발신) 에이전트**다(`.moai/project/product.md`). 사용자의 작업을 받아, 상대 기업에 인바운드 에이전트가 있으면 허브를 거쳐 A2A로 맡기고, 없으면 지금처럼 전화로 건다.
- 사용자에게 A2A는 "실행 경로" 하나로만 보인다. 계획 카드에 "AI 상담 창구로 연결" 또는 "전화로 연결"을 표시하고, 승인·만료·결과 규칙은 전화와 같다(P-2).
- 허브와 인바운드 에이전트는 이 저장소에 없다. 이번 계획은 콜비 쪽 포트, 콜비 Agent Card 초안, 가짜 허브, 계약 테스트를 만든다. 실제 연결은 허브가 준비된 뒤 별도 SPEC으로 한다.
- 열린 질문으로 남아 있던 "기업 연결을 전화로 할지, 에이전트 채널로 할지, 둘 다인지"(product.md)는 **둘 다, A2A 우선·전화 대체**를 기본값으로 둔다(OD-K4).

### 5.3 SDK·애드온의 자리

- 첫 소비자는 콜비 앱 자신이다. 앱의 화면과 로직이 `kolbi_core`·`kolbi_ui`를 쓰게 만들면, SDK는 따로 만드는 제품이 아니라 이미 쓰는 코드의 공개 표면이 된다.
- 외부 파트너가 실제 사용자에게 쓰려면 계정·tenant·사용자별 저장소가 먼저 있어야 한다(SDK 제안 §11 S4). 그 전까지 SDK는 sandbox(시뮬레이터, 가짜 토큰 발급기)에서만 동작한다.
- SDK 제안 문서의 패키지 이름(`callmate_dart`, `callmate_flutter`)은 이 계획에서 `kolbi_core`, `kolbi_ui`로 바꾼다. 이유는 `11_ARCHITECTURE.md` §2.2.

---

## 6. 구현을 막는 열린 결정

03 §14의 OD-1~14 가운데 이번 계획의 구현에 닿는 것과, 이 계획이 새로 여는 결정(`OD-K…`)이다. 소유자 결정 전까지 "이 계획의 기본값"으로 진행하며, 바꾸면 영향 열의 SPEC을 고친다.

| ID | 결정 사항 | 이 계획의 기본값 | 막는 것 | 영향 |
|---|---|---|---|---|
| OD-12 | 앱 이름 CallMate → 콜비 | **결정됨(2026-11-26): 콜비**(06 DR-1). 새 패키지는 `kolbi_*`. 화면 안 워드마크 `kolbi.`는 SPEC-SHELL-001에서 그린다. 앱 패키지(`callmate`)와 OS 표시 이름 변경은 별도 SPEC(OD-K1) | SPEC-MODULE-001 패키지 이름 | — |
| OD-5 | 최근 장소와 카카오 로컬 약관 해석 | 사용자가 통화한 상대는 작업 기록으로 보관(지금과 같음), 검색 결과 자체는 저장하지 않음 | SPEC-PLACE-001 | 불가 판정 시 업체명만 보관하고 번호는 다시 조회 |
| OD-2 | 출석 기능 범위 | 마감 알림과 바로 열기만(Phase 1). **2026-11-30 소유자 결정**: 자동 출석(F-ROUT-X1)을 G마켓 파일럿으로 연다(조건은 OD-A6) | SPEC-ROUTINE-001, SPEC-ROUTINE-002 | ROUTINE-002 추가 |
| OD-6 | 승인 제한 시간 | 현재 90초 유지 | SPEC-HUB-001(A2A 입력 대기도 같은 값) | 값만 바뀜 |
| OD-9 | 로그인 수단 | **결정됨(2026-12-16, SPEC-AUTH-001 OD-1 (A))**: 카카오·Apple·Google. iPhone은 셋, Android는 카카오·Google. 계정 하나에 로그인 방법 하나(OD-8). 2026-12-26 구현됨 | 없음(경계는 수단과 무관) | SPEC-AUTH-001 |
| OD-K1 | 앱 패키지 이름 변경 시점 | 이번 계획 밖의 별도 SPEC으로, 저위험 기계적 변경 | 없음 | SPEC-MODULE-001 이후 언제든 |
| OD-K2 | 탭 전환 때 홈에서 "지난 통화" 목록을 빼는가 | 뺀다. 끝난 작업은 **기록 탭**으로(06 DR-6, 2026-11-26 개정) | SPEC-SHELL-001 | 유지하면 홈 배치 기준만 바뀜 |
| OD-K3 | 장소 검색 제공자 키가 없을 때 | 시뮬레이션 장소 검색으로 동작하고 화면에 "연습용 장소" 표시 | SPEC-PLACE-001 | — |
| OD-K4 | 기업 연결 방식 | 허브에 인바운드 에이전트가 있으면 A2A 우선, 없거나 실패하면 전화로 대체. 대체 전에 사용자에게 한 번 묻는다 | SPEC-HUB-001 | "전화만"이면 A2A 경로를 꺼 둔 채 포트만 유지 |
| OD-K5 | 허브 인증 방식 | OAuth 2.1 client credentials + JWT 접근 토큰, 사용자 위임은 토큰 교환(RFC 8693). mTLS는 선택 | SPEC-HUB-001 | 허브 쪽 확정값으로 어댑터만 교체 |
| OD-K6 | SDK 최초 지원 플랫폼 | Flutter(헤드리스 Dart + Flutter UI). 네이티브는 수요 확인 뒤 | SPEC-SDK-001 | 파트너가 네이티브면 REST 계약 우선 |
| OD-K7 | 반복 작업 정의를 어디에 두는가 | 서버(`/v1/routines`)에 두고, 알림 예약은 기기 로컬 알림으로 | SPEC-ROUTINE-001 | 기기 저장으로 바꾸면 서버 모듈이 빠짐 |
| OD-K8 | 받아쓰기 방식 | 기기 음성 인식을 기본으로 하고, 인식 결과 글만 서버(`/v1/intake`)로 보낸다. 음성 자체는 서버로 보내지 않는다(06 Q-3) | SPEC-ASSIST-001 | STT API로 바꾸면 음성 전송 고지와 비용이 생김 |
| OD-K9 | 글꼴 | Pretendard 가변 글꼴 하나를 `kolbi_ui`에 넣는다(06 DR-8, 소유자 결정) | SPEC-SHELL-001 | — |
| OD-A1 | 웹 에이전트 위치 | **결정됨(2026-11-30), 개정(2026-12-08, SPEC-WEB-001 OD-1 (A))**: 공개 페이지는 ~~서버 원격 브라우저~~ 서버의 HTTPS 읽기(브라우저 없음, 새 의존 없음). 브라우저가 필요해지면 `PageFetcher` 포트에 꽂는다. 로그인한 작업은 기기 안 브라우저. 서버가 사용자 계정에 로그인하는 것은 자동 출석뿐이며 자격 증명은 암호화 보관소에 둔다(03 OD-3 개정) | SPEC-WEB-001, SPEC-WEB-002, SPEC-ROUTINE-002 | — |
| OD-A2 | 결제 버튼 | **결정됨(2026-11-30)**: 기본은 사용자가 누른다. 지출 한도 위임은 법률 검토 뒤 | SPEC-WEB-002 | 위임을 열면 F-APPR-04 확장 |
| OD-A3 | 문자 발송 | **결정됨(2026-11-30)**: 기기에서(Android 바로, iOS 작성 화면). 유료 서버 문자 없음 | SPEC-MSG-001 | — |
| OD-A4 | 메일·캘린더 범위 | **결정됨(2026-11-30)**: Google(Gmail·캘린더), Outlook(메일·캘린더), 기기 메일·캘린더를 함께(03 OD-8 개정) | SPEC-INTG-001, SPEC-INTG-002, SPEC-MSG-001 | — |
| OD-A5 | 웹 에이전트 모델과 비용 | **결정됨(2026-12-08, SPEC-WEB-001 OD-5 (A))**: 브라우저를 모는 에이전트가 없으므로 새 모델 경로를 두지 않는다. 계획·결과는 실행 기능의 모델 경로(`AI_ROUTE_AGENT`), 검색은 알아보기 검색 모델을 그대로 쓴다. 비용은 횟수로 묶는다: 실행당 검색 단계 3(제공자 검색 최대 9회), 읽기는 실행 단계 8 안, 서버 전체 하루 웹 횟수 500(`WEB_DAILY_LIMIT`). 사용자 계정이 없어(Phase 0) 사용자당 하루 금액 상한은 셀 수 없어 뒤로 미룸. (옛 추천: Claude Haiku 5.5 기본, 작업당 $0.10, 사용자당 하루 $1.) 자동 출석은 SPEC-ROUTINE-002에서 정함 | SPEC-WEB-001, SPEC-ROUTINE-002 | 횟수 값만 바뀜 |
| OD-A6 | 자동 출석 첫 사이트와 조건 | **추천, 확정 대기**: G마켓 파일럿. SSG닷컴은 웹 참여·약관 확인 뒤, 11번가·CJ ONE은 앱 전용이라 제외. 출시 전 자동화 조항 법률 검토(가능하면 제휴·서면 허락), 사용자·사이트당 하루 한 번 사람과 비슷한 간격, 포인트 회수·계정 제한 가능성을 적은 명시적 동의 | SPEC-ROUTINE-002 | 검토가 "불가"면 파일럿 취소 |
| OD-A7 | 허용 목록과 금지 범주 | **결정됨(2026-12-06, SPEC-AGENT-001 OD-1·OD-6 (A))**: 허용 목록 방식. 금지 범주 8개(송금·대출·카드 신청, 투자·가상자산 거래, 도박·복권, 의료 처방·전문의약품, 인기 공연 예매 개시 선점, 본인 인증·인증서 단계, 계정 만들기·후기·투표, 성인·불법 콘텐츠) 확정. 일곱은 계획 전체를 거절하고, 본인 인증·인증서 단계는 거절이 아니라 그 직전에서 멈추고 사용자에게 넘김. 쇼핑 결제는 금지가 아니라 R3. 허용 목록은 틀만 구현했고(AGENT-001), 실제 사이트 목록은 비어 있고 후보 사이트의 약관을 확인한 뒤 뒤 SPEC에서 채움 | SPEC-AGENT-001, SPEC-WEB-002 | — |
| OD-A8 | 기록·증거 보존 | **결정됨(2026-11-30)**: 대화 기록과 같은 규칙(SPEC-CHAT-004) | SPEC-AGENT-001 | — |
| OD-K10 | 다크 모드 | 기기 설정을 따르고, AI 비서·통화 중·온보딩 첫 장만 늘 다크(06 DR-9, 소유자 결정) | SPEC-SHELL-001, SPEC-ASSIST-001 | — |

---

## 7. 가정 목록

| ID | 가정 | 확인 방법 |
|---|---|---|
| A-1 | Flutter 3.50.1과 Dart 3.14가 pub 워크스페이스(`workspace:`, `resolution: workspace`)를 지원한다 | SPEC-MODULE-001 M1에서 `flutter pub get` 실행 결과로 확인 |
| A-2 | 허브는 A2A 공개 프로토콜의 Agent Card·작업·메시지·산출물·작업 상태 개념을 따른다 | 허브 프로젝트와 계약 문서 교환 |
| A-3 | 허브 인가 서버는 Ory Hydra이며 client credentials 흐름을 지원한다(소유자 진술) | 허브 쪽 설정 확인 |
| A-4 | 기기 로컬 알림 패키지로 일·주·월 반복 알림을 예약할 수 있다. **문서·소스 확인(2026-11-29, SPEC-ROUTINE-001)**: `flutter_local_notifications` 22.3.3(+ `timezone` 0.11.2, 주소 열기는 `url_launcher` 6.3.3)으로 매일(`time`)·매주(`dayOfWeekAndTime`)·매월(`dayOfMonthAndTime`) 반복을 걸 수 있다. 매월 29~31일은 짧은 달 동작을 플랫폼에 맡기지 않고 다음 두 회차를 한 번짜리로 건다. Android는 추가 권한 없는 부정확 알람으로 정했고(OD-2) 정한 시각보다 늦을 수 있다(공식 문서상 대개 1시간 안). iOS는 예약 알림을 64개까지만 기억하므로 반복 10개·알림 60개 이하로 묶었다(OD-11). SPEC-SCHED-001(2026-12-02)에서 예약 전화 알림 8개 자리를 위해 반복 알림 상한을 56개로 줄였다. 웹은 예약·반복이 안 된다. 실기기에서 울림·지연·누름은 아직 확인하지 않았다(SPEC-ROUTINE-001 `device_check: pending`), Android 빌드는 기존 `permission_handler_android`의 `compileSdk` 37 요구로 막혀 있다 | SPEC-ROUTINE-001 착수 시 패키지 문서 확인 |
| A-5 | 카카오 로컬 키워드 검색 응답에 전화번호가 있다(01 §5.2) | 개발 키로 실제 응답 확인(SPEC-PLACE-001) |
| A-6 | Pretendard 가변 글꼴을 넣어도 앱 용량 증가가 약 2MB 안팎이다 | SPEC-SHELL-001에서 빌드 크기 비교(06 Q-2) |
| A-7 | Flutter용 기기 음성 인식 패키지가 한국어 받아쓰기를 iOS·Android 모두 지원한다. **문서 확인(2026-11-28, SPEC-ASSIST-001 M1)**: `speech_to_text` 7.5.0은 iOS·Android 모두 OS 인식기를 쓰며 `locales()`로 한국어 로캘(iOS `ko-KR`, Android `ko_KR`/`ko-KR`)을 고를 수 있고, `onDevice` 옵션으로 기기 안 인식을 요청한다. iOS는 기기 안 인식이 없으면 오류를 내고, Android는 SDK 31 미만이거나 기기 안 서비스가 없으면 알리지 않고 기본(네트워크) 인식기를 쓴다. 실기기 시험은 아직이다(SPEC-ASSIST-001 `device_check: pending`) | SPEC-ASSIST-001 착수 시 패키지 문서와 기기 시험 |
