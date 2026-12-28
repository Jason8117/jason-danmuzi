# 11. 설계서 — 콜비(Kolbi) 앱·서버·허브·SDK 아키텍처

- 작성일: 2026-11-26, 작성: jason (manager-spec)
- 문서 성격: 콜비 앱을 모듈화하고, 작업 종류·실행 채널·허브(A2A)·SDK로 넓히기 위한 설계. 제품 범위는 `10_PRODUCT_PLAN.md`, 구현 순서는 `12_IMPLEMENTATION_PLAN.md`.
- 근거: 현재 코드(인용한 `path:line`은 2026-11-26 작업 트리 기준), `docs/planning/03_SERVICE_FEATURE_PLAN.md`(이하 "03"), `docs/planning/04_DESIGN_PLAN.md`(이하 "04"), `docs/04_SDK_ADDON_PLATFORM_ARCHITECTURE.md`(이하 "SDK 제안"), `.moai/project/{product,structure,tech}.md`.
- 표기: **가정**은 근거 없이 둔 설계 전제, **검증 필요**는 외부 계약(허브, A2A 세부 필드, 외부 API)과 맞춰 보아야 하는 항목이다. 코드 조각은 모양을 보이기 위한 설계용 의사 코드이며 최종 이름은 각 SPEC의 run 단계에서 정한다.
- 개정 이력
  - 2026-12-27: SPEC-MEM-001 sync. §4.17(대화 맥락과 오래 기억: 흐름, 앱의 맥락 창과 이어지는 일 한 줄, 휴대폰에만 두는 계정별 기억, `/v1/intake` 입출력 칸, `/v1/runs`의 `said`·`context`·`memory`, 관문 셋, 끄기 스위치, 기록·로그, 한계)을 더하고 §8에 S-14를 더함.
  - 2026-12-10: SPEC-WEB-001 M7(PR②). §4.14(웹 읽기: 실행 수단, 모듈, 주소·출처·검색어 관문, robots와 막힌 읽기의 검색 대신, 비교표 대조, 설정, 입구 판 7, 앱 카드)을 더함.
  - 2026-12-13: SPEC-WEB-001 sync. §4.14를 화면 확인 1·2차 뒤 동작으로 고침(입구 판 9, agent-plan 판 9·agent-result 판 4, 출처 합치기, 최저가 줄의 가게 표시, 자리표시 되돌리기, 연습 검색, 이름 묻는 때, 행동 기록 같은 줄 한 번만).
  - 2026-12-26: SPEC-AUTH-001 sync. §4.16(계정·로그인·탈퇴·번호 확인: 두 인증 방식, 모듈, 로그인 흐름, 토큰, 사용자별 기록, 저장소, 탈퇴, 번호 확인, 앱, 출시 빌드, 한계)을 더하고, §4.2의 `auth/` 줄, §6.1·§6.2를 구현에 맞게 고치고(로그인 토큰은 JWT가 아니라 무작위 토큰, `via`는 `static-token`·`user-session`), §8 S-1을 고치고 S-13을 더했다.
  - 2026-12-16: SPEC-INTG-002 sync. §4.15(연결 서비스 2단계: 기기 → Gmail·Graph 직접 호출과 `/v1/mail/read` 흐름 그림, 모듈, 권한과 끊기, 검색, 서버 계약, 데이터로만 다루기, 한계)를 더하고, §4.8에서 바뀐 곳(Gmail·Outlook 상태, 묶음)을 표시하고, §8 S-10을 고치고 S-12를 더함.
  - 2026-12-07: SPEC-AGENT-001 sync 감사 1차 반영. §4.13 재시작 설명을 코드(`planning`도 `interrupted`, `summarizing`은 `completed`)에 맞추고, 실제 통화 서버에서 켜면 `phone.call`만 계획된다는 점을 더함.
  - 2026-12-07: SPEC-AGENT-001 M7·sync. §4.13(작업 실행 계층: 실행 모델과 상태 전이, 도구 등록부와 어댑터, 등급과 확인, 금지 범주, 다시 계획 관문 차례, 번호 출처, API·이벤트·설정, 입구 `task`, 앱 카드, 지시문 두 파일, 평가)을 더함.
  - 2026-12-06: SPEC-PROMPT-001 sync 감사 2차 PASS 0.89. §4.12를 completed 0.1.6으로, 판 2를 최종 `set8 95a93eb9`(call-agent 5판)로 고치고 lookup 측정 이력을 적음.
  - 2026-12-05: SPEC-PROMPT-001 sync. §4.12를 implemented 상태로 정리하고 "검증과 남은 일"(판 1·판 2 live 비교 수치, lookup 소유자 결정, 남은 KAT 실제 통화 2회)을 더함.
  - 2026-12-06: SPEC-PROMPT-001 sync 감사 1차 반영. §4.12 검증 문단에 재측정 값과 사후 채점 수정, lookup 실패 행(최종 기록 lk01·lk04·lk07), 승인 도구 설명 예외, lookup 기록 재채점을 적음.
  - 2026-12-05: SPEC-PROMPT-001 run(M6). §4.12(지시문 계층: 튜닝 파일과 고정 블록, 조립 차례, 기동 검증, 판 표시, 목적 완수 판, 평가)를 더함.
  - 2026-12-05: SPEC-SRV-002 sync. §4.11(통화 중 지시, 승인 중 문장의 AI 판단, 첨부 읽기, 종료 예정 모델 교체)을 더하고, §4.10의 기본 알아보기 모델이 `gpt-6-luna`로 바뀐 것과 승인 중 문장이 SRV-002에서 구현된 것을 적음.
  - 2026-12-04: SPEC-INTENT-001 sync. §4.10을 implemented 상태로 정리하고 `intent` 갈래 표, `POST /v1/lookup` 계약, 검색 입력 최소화 표, 끊김·하루 한도, 연습용 가짜 답(`LOOKUP_PRACTICE_FAKE`), 검증과 남은 일을 더함.
  - 2026-11-29: SPEC-CHAT-001 sync. §2.5 구현 표의 `/assistant/dial`을 redirect만 남은 경로로 고치고, SPEC-CHAT-001 구현 문단(대화 모델과 저장소 포트, 대화 제어기, 카드 등록부, 단일 출입구, 명령 규칙표, 카드 넷, SCR-A02와 장소 선택 자동 고르기 삭제, `kolbi_ui` 대화 틀)을 더함. 서버는 바뀌지 않음.
  - 2026-11-29: SPEC-AUTOPILOT-001 sync. §2.5 구현 표에 `/assistant/dial`, SPEC-AUTOPILOT-001 구현 문단(두 방식과 설정 키, `kolbi_core` 판단 함수, SCR-A02, 장소 자동 고르기, 서버 정보 shell 다리, 연습 서버 규칙, 이동 함수)을 더함. 서버는 바뀌지 않음.
  - 2026-11-29: SPEC-ROUTINE-001 sync. §2.5 구현 표에 `/routines/:id`, SPEC-ROUTINE-001 구현 문단(반복 화면, 알림·주소 열기 포트와 어댑터, 맞추기, 누름, 권한, 플랫폼 설정)을 더함. §3.4 `kind` 행을 OD-9대로 고침(서버 필드는 회차 작업이 생기는 SPEC으로 미룸). §3.5 반복 행, §4.4를 실제 경로 모양·저장 파일·한도·`routine.deleted`로 고침. S-9를 더함.
  - 2026-11-28: SPEC-PLACE-001 sync. §2.5 구현 표에 `/assistant/places`, SPEC-PLACE-001 구현 문단(장소 선택·상세, 위치 포트, 패키지 경계, 권한 선언, 계획 카드, 대표번호 표시)을 더함. §4.3을 실제 포트 모양(번호 판정을 제공자가 아니라 `placeSearch.ts`에서), 확인된 카카오 필드, 키 없는 실제 통화 서버의 꺼짐(OD-2), 접수 응답의 `placeQuery`(0.2.0)로 고침. S-2에 증명 시험을 적음.
  - 2026-11-28: SPEC-ASSIST-001 sync. §2.5 구현 표에 비서 자식 경로 셋과 `/calls/:id/live`를 더하고 이동 규칙을 실제 함수로 고침(`submitFromAssistant` 삭제), SPEC-ASSIST-001 구현 문단(받아쓰기 포트·플랫폼 어댑터, 패키지 경계, 권한 선언, OD-2 Android 편차)을 더함. AD-10 보강을 자식 경로 방식으로 바꿈.
  - 2026-11-27: SPEC-SHELL-001 sync. §2.5에 구현된 셸 경로·이름·갈래와 탭 사이 이동 규칙(SHELL research R1)을 더하고, AD-10에 "셸 밖 경로 위에 탭 경로를 `push`하지 않는다"를 보강.
  - 2026-11-27: SPEC-MODULE-001 sync. §1.1을 패키지 분리 뒤 상태로, §2.3 `kolbi_core` 외부 의존에 `characters`, §2.4 R-1·R-2 금지 목록을 실제 규칙 테스트에 맞춤(`package:riverpod/`·`package:shared_preferences/`, `package:share_plus/`·`package:kolbi_core/src/`), R-3 허용 목록 경과.
  - 2026-11-26: 디자인 검토 반영(`docs/planning/06_DESIGN_DECISIONS.md`, 이하 "06"). 셸 5갈래와 `assistant`·`history` 모듈(§2.5), `kolbi_ui`의 Agent 컴포넌트와 Midnight Indigo 토큰·Pretendard(§2.3), 업무·기록 묶음 규칙(§3.5), 업무 실행 단계 계산(§3.6), Theme Override(§7.2), 결정 AD-8~AD-10(§10).

---

## 1. 출발점 — 지금 코드의 모양

### 1.1 앱(`app/`)

SPEC-MODULE-001(2026-11-27, 구현 커밋 `09ac0aa`) 뒤의 모양이다. 분리 전 모양(2026-11-26 작업 트리)은 이 절의 개정 전 판과 `.moai/specs/SPEC-MODULE-001/spec.md`에 있다.

- 저장소 루트의 Dart pub 워크스페이스(`pubspec.yaml`, `name: kolbi_workspace`) 하나에 `app`, `packages/kolbi_core`, `packages/kolbi_ui`가 있고, 세 패키지 모두 `resolution: workspace`다. 잠금 파일은 루트 `pubspec.lock` 하나다(`app/pubspec.lock` 없음). 루트 `test/workspace_test.dart`가 이 구성을 검사한다.
- 앱은 여전히 패키지 하나(`name: callmate`, `app/pubspec.yaml:1`), Flutter 3.50.1, Riverpod 3(`flutter_riverpod: ^3.5.0`), go_router, `package:material_ui/material_ui.dart`. 의존에 `kolbi_core`·`kolbi_ui`가 더해졌다.
- 소스: `app/lib` 30개 파일(그중 14개는 옛 경로를 지키는 다시 내보내기 파일), `packages/*/lib` 18개 파일(배럴 2 + `src/` 16). 앱 소스는 두 배럴(`package:kolbi_core/kolbi_core.dart`, `package:kolbi_ui/kolbi_ui.dart`)만 가져온다.
- 테스트: 앱 80개(수정 없음) + `app/test/architecture_test.dart` 4개 = 84개, `kolbi_core` 3개, `kolbi_ui` 4개, 루트 2개. 2026-11-27 `6cdf8af`에서 실행: 앱 `00:07 +84: All tests passed!`, `kolbi_core` `00:00 +3`, `kolbi_ui` `00:00 +4`, 루트 `00:00 +2`.
- 분리 전에 확인한 결합과 지금 상태:

| 위치 | 분리 전 결합 | 지금 |
|---|---|---|
| 도메인 모델 | `call_models.dart`·`intake_models.dart`·`counterparties.dart`가 `@immutable` 하나 때문에 `package:flutter/foundation.dart`를 가져왔다 | `kolbi_core`(`packages/kolbi_core/lib/src/models/`)로 옮기며 `package:meta/meta.dart`로 바꿈. `kolbi_core`의 Flutter import 0 |
| 승인 코멘트 | 순수 함수(`codePointLength`, `hasSensitiveDigits`)와 입력 포매터(`TextInputFormatter`)가 한 파일에 있었다 | 순수 함수는 `kolbi_core` `src/approval_comment.dart`(`package:characters` 사용), 포매터는 `kolbi_ui` `src/input/code_point_formatter.dart`. 옛 경로는 두 패키지를 함께 다시 내보냄 |
| 저장소 | 서버 접근 클래스(`CallsRepository`)와 Riverpod 공급자(`apiClientProvider`)가 한 파일에 있었다 | 클래스·이벤트는 `kolbi_core` `src/data/calls_repository.dart`, 공급자 3개는 앱 `app/lib/features/calls/data/calls_repository.dart:8`, `:15`, `:17`에 남음 |
| 라우터 | `core/router/app_router.dart`가 모든 화면을 직접 가져온다(셸 역할을 `core`가 하고 있음) | 그대로(`app/lib/core/router/app_router.dart:5-10`). SPEC-SHELL-001에서 셸로 옮긴다 |
| 기능 간 | 위반 두 건: 설정 화면이 통화 기능의 모델(`call_models.dart`)과 화면 조각(`trust_notice.dart`)을 가져왔다 | 모델은 `kolbi_core` 배럴 import로 풀림. `trust_notice.dart` 한 건만 남아 `app/test/architecture_test.dart` 허용 목록에 있다(`settings_screen.dart:8`). SPEC-SHELL-001에서 비운다 |
| 승인 카드 | 위젯이 앱 상태(`calls_controller.dart`)를 직접 읽는다(분리 전 `approval_card.dart:11`) | 그래서 앱에 남음(`app/lib/features/calls/presentation/widgets/approval_card.dart:10`). 콜백 모양으로 바꾸는 일은 SPEC-SDK-001 |
| 공용 위젯 | `describeError`가 네트워크 예외 타입을 안다 | `kolbi_ui` `src/widgets/common.dart:3`(`kolbi_core` 배럴 import), `:269`. `kolbi_ui → kolbi_core`는 허용된 방향이다 |

### 1.2 서버(`server/`)

- Fastify/TypeScript 모듈형 단일 서버. 방향: `http → services → brain/providers/store → domain`, 조립은 `container.ts` 한 곳(`server/src/container.ts:22`).
- 실행 경계는 `CallProvider`(`server/src/providers/types.ts:71`)와 `CallSession`(`:49`). 상태는 `TaskStatus` 9개(`server/src/domain/types.ts:3`), 전이 표는 `server/src/domain/stateMachine.ts:3`.
- 인증은 `/v1/` 아래 전체에 Bearer 토큰 하나(`server/src/http/app.ts:140-142`). WebSocket은 `?token=`도 받는다(`:38-40`).
- 모듈 경계 테스트가 이미 있다(`server/src/architecture.test.ts`): HTTP 계층은 구체 제공자를 모르고, 제공자는 `brain/`을 가져오지 않는다.

이 설계는 서버의 이 방향과 테스트 방식을 그대로 넓히고, 앱에는 같은 수준의 경계를 새로 만든다.

---

## 2. 앱 모듈 구조

### 2.1 저장소 배치

Dart pub 워크스페이스 하나에 패키지 셋과 예제 하나를 둔다.

```
/ (저장소 루트)
├── pubspec.yaml              워크스페이스 루트(name: kolbi_workspace, workspace: [...])
├── pubspec.lock              워크스페이스 전체에 하나(지금의 app/pubspec.lock을 대신함)
├── packages/
│   ├── kolbi_core/           순수 Dart. 헤드리스 SDK. Flutter 의존 금지
│   └── kolbi_ui/             Flutter. 디자인 토큰·테마·공용 컴포넌트·임베드용 흐름
├── app/                      자체 앱 셸(지금 패키지 이름 callmate 유지)
├── examples/host_app/        SDK를 쓰는 최소 호스트 앱(SPEC-SDK-001에서 추가)
└── server/                   Node 서버(워크스페이스와 무관, 그대로)
```

루트 `pubspec.yaml`(SPEC-MODULE-001에서 만듦):

```yaml
name: kolbi_workspace
publish_to: none
environment:
  sdk: ^3.14.0
workspace:
  - app
  - packages/kolbi_core
  - packages/kolbi_ui
```

각 패키지의 `pubspec.yaml`에는 `resolution: workspace`를 둔다. 워크스페이스는 의존성 해석을 하나로 묶어 패키지 사이 버전 어긋남을 막고, `flutter test`는 지금처럼 `app/`에서 실행한다(가정 A-1, SPEC-MODULE-001 M1에서 확인).

### 2.2 이름 결정

| 결정 | 내용 | 이유 |
|---|---|---|
| 새 패키지 접두사 | `kolbi_` | 제품 이름 변경 방향(03 OD-12)과 맞춘다. 새로 만드는 이름을 `callmate_`로 지으면 곧 두 번 바꾼다 |
| 헤드리스 패키지 | `kolbi_core` | SDK 제안의 `callmate_dart`는 "언어"로 이름을 지어 Flutter 패키지(이것도 Dart)와 구분이 흐리다. `core`는 계층(UI 없음)을 말한다 |
| UI 패키지 | `kolbi_ui` | `callmate_flutter` 대신 역할(화면 구성 요소)로 이름을 짓는다 |
| 앱 패키지 | 지금은 `callmate` 유지 | 테스트 12개 파일이 `package:callmate/...`를 가져온다. 이름 변경은 기계적이고 되돌리기 쉬우므로 별도 SPEC으로 분리해 이번 구조 변경과 섞지 않는다(OD-K1) |
| 화면 제목 `CallMate` | 지금은 유지(`app/lib/app.dart:14`) | 표시 이름은 OD-12 결정과 함께 바꾼다 |
| 앱 이름(2026-11-26) | **콜비로 확정**(06 DR-1). 화면 안 워드마크 `kolbi.`는 SPEC-SHELL-001이 그리고, `MaterialApp.title`·OS 표시 이름·앱 패키지 이름은 OD-K1의 별도 SPEC에서 함께 바꾼다 | 이름 변경을 구조 변경과 섞지 않는다는 원래 이유를 유지 |

### 2.3 패키지별 책임

| 패키지 | 담는 것 | 담지 않는 것 | 외부 의존(허용) |
|---|---|---|---|
| `kolbi_core` | 작업·계획·승인·결과·장소·반복 모델과 JSON 해석, `TaskStatus`와 서버 문자열 대응, `TaskKind` 서술자와 등록부, HTTP 클라이언트(`ApiClient`), 실시간 채널(`LiveChannel`), 서버 접근(`CallsRepository` → 이후 `KolbiClient`), 이벤트 타입, 버전 병합 규칙, 순수 계산(최근 장소, 공유 문구, 일정 파일, 승인 코멘트 검사, 전화번호·시간 표시 형식), `AuthTokenProvider` 인터페이스 | 위젯, `BuildContext`, Riverpod, `shared_preferences`, 라우팅 | `characters`, `http`, `intl`, `meta`, `web_socket_channel`(`packages/kolbi_core/pubspec.yaml`, SPEC-MODULE-001) |
| `kolbi_ui` | 디자인 토큰(`tokens.dart`, SPEC-UX-001), 테마(`AppTheme`, `CardTone`), 공용 위젯(`AppCard`, `SectionCard`, `MessageView`, `PulsingDot`, `ResponsiveBody`, `BulletList`), 상태 칩, 결과 카드, 대화 기록, 입력 포매터, `TaskKind` 화면 기여 인터페이스, 이후 임베드용 흐름(`KolbiTaskFlow`, `KolbiApprovalCard`, `KolbiPlanCard`, `KolbiTaskProgress`, `KolbiResultCard`) | 앱 상태(Riverpod 공급자), 라우터, 앱 설정, 앱 전용 문구 묶음(통화 템플릿) | `flutter`, `material_ui`, `kolbi_core` |
| `app` | 셸(5칸 탭·가운데 비서 버튼, 라우팅, 온보딩, 알림 연결), 기능 모듈, Riverpod 상태, 설정 저장, `TaskKind` 등록 | 다른 앱이 다시 쓸 도메인 로직 | `kolbi_core`, `kolbi_ui`, 지금의 앱 의존성 |

**2026-11-26 추가(06 DR-7·8·10·13).** 세 패키지에 다음을 더한다.

| 패키지 | 더하는 것 | SPEC |
|---|---|---|
| `kolbi_core` | 업무 실행 단계 계산 `taskSteps(task) → List<TaskStep>`(§3.6), 업무·기록 묶음 계산(§3.5 개정), 브리핑 요약 계산(`BriefingSummary`: 승인 대기·진행 중·어제 끝낸 일 개수) | SPEC-SHELL-001 |
| `kolbi_ui` | Midnight Indigo 토큰(06 §3, `KolbiTokens` 값 교체), Pretendard 글꼴 자산과 `TextTheme`, Agent 컴포넌트 `KolbiOrb`(CMP-35, 상태 4종), `KolbiStepTimeline`(CMP-34), `KolbiStatusChip`(CMP-28 개정 5종), `KolbiBriefingCard`(CMP-37), 몰입형 다크 테마(`KolbiTheme.immersive()`) | SPEC-SHELL-001(토큰·글꼴·칩·타임라인·브리핑), SPEC-ASSIST-001(Orb 상태 움직임) |
| `app` | 셸 5갈래와 가운데 비서 버튼(CMP-36), `features/assistant`·`features/history` | SPEC-SHELL-001, SPEC-ASSIST-001 |

Agent 컴포넌트를 `kolbi_ui`에 두는 이유는 앱과 임베디드 SDK가 같은 위젯을 쓰기 위해서다(05 §6, 06 DR-13). 음성 인식 패키지는 앱 의존으로만 두고 `kolbi_ui`·`kolbi_core`에는 넣지 않는다(SDK 호스트에 마이크 권한을 강요하지 않기 위해, AD-9).

위젯이 앱 상태를 직접 읽는 승인 카드(`approval_card.dart:10`)와 후속 행동 줄(`follow_up_actions.dart`, go_router·share_plus 사용)은 SPEC-MODULE-001에서 옮기지 않는다. 콜백을 받는 모양으로 바꾸는 일은 SPEC-SDK-001이 한다(동작 변경 없는 추출과 API 재설계를 섞지 않기 위함).

### 2.4 의존 규칙

```
kolbi_core  ◄──  kolbi_ui  ◄──  app (셸 → 기능 모듈)
     ▲               ▲
     └───────────────┴──────  examples/host_app
```

| # | 규칙 | 검사 방법 |
|---|---|---|
| R-1 | `kolbi_core`는 `package:flutter/`, `dart:ui`, `package:flutter_riverpod/`, `package:riverpod/`, `package:shared_preferences/`, `package:kolbi_ui/`, `package:callmate/`를 가져오지 않는다 | `packages/kolbi_core/test/dependency_rules_test.dart`가 `lib/**` import 줄을 읽어 금지 목록과 대조 |
| R-2 | `kolbi_ui`는 `package:callmate/`, `package:go_router/`, `package:flutter_riverpod/`, `package:shared_preferences/`, `package:share_plus/`, `package:kolbi_core/src/`를 가져오지 않는다 | `packages/kolbi_ui/test/dependency_rules_test.dart` |
| R-3 | 앱 기능 모듈(`app/lib/features/<a>/`)은 다른 기능 모듈(`features/<b>/`)을 가져오지 않는다. 기능 간 이동은 경로 이름으로만 한다 | `app/test/architecture_test.dart`. SPEC-MODULE-001은 허용 목록을 기존 위반 2건(설정 → `call_models.dart`, 설정 → `trust_notice.dart`)으로 시작했고, `call_models.dart`가 `kolbi_core` 배럴로 풀려 지금은 1건(`trust_notice.dart`)이다. 목록에 없는 기능 간 import와 더는 없는 허용 항목은 모두 실패로 본다. SPEC-SHELL-001에서 허용 목록을 비운다 |
| R-4 | 앱 `core/`는 `features/`를 가져오지 않는다. 화면을 아는 곳은 셸(`app/lib/shell/`)뿐이다 | 같은 테스트. SPEC-SHELL-001에서 라우터를 셸로 옮기며 적용 |
| R-5 | 패키지의 공개 표면은 배럴 파일(`lib/kolbi_core.dart`, `lib/kolbi_ui.dart`)이다. 다른 패키지는 `package:kolbi_core/src/...`를 가져오지 않는다 | 같은 테스트들(앱·kolbi_ui가 `/src/`를 가져오면 실패) |

검사는 서버의 `architecture.test.ts`와 같이 "소스를 글자로 읽어 import 줄을 대조"하는 방식으로 한다. 별도 분석 도구를 들이지 않는다.

### 2.5 앱 셸과 기능 모듈 계약

**2026-11-26 개정 배치(06 DR-2·DR-6·DR-11).** 아래 원래 배치에서 다음이 바뀐다.

| 항목 | 원래 | 개정 |
|---|---|---|
| 셸 갈래 | `StatefulShellRoute` 3갈래(홈/작업함/내 정보) | 4갈래(오늘 / 업무 / 기록 / 내 정보) + 가운데 비서 버튼. AI 비서는 갈래가 아니라 루트 내비게이터 위 전체 화면 모달 경로(`/assistant`) |
| `tab_scaffold.dart` | CMP-01 탭 바, 작업함 배지 | 다섯 칸 탭 바(CMP-01 개정), 업무 배지, 가운데 버튼(CMP-36) |
| `features/home` | SCR-H01 홈, 부탁 흐름 | SCR-H01 오늘(대시보드). 부탁 흐름은 `assistant`로 |
| `features/assistant` | 없음 | SCR-A01 AI 비서, 받아쓰기 연결(SPEC-ASSIST-001) |
| `features/inbox` | SCR-T01 작업함 4묶음 | SCR-T01 업무(승인 요청·진행 중·반복) |
| `features/history` | 없음 | SCR-R01 기록(SPEC-SHELL-001) |
| `features/task_detail` | SCR-T02 진행 중 | SCR-T02 업무 실행 + SCR-T08 통화 중 |

경로 이름 추가: `history` → `/history`(기록 탭 첫 화면), `assistant` → `/assistant`(모달), `call` → `/calls/:id/live`(SCR-T08). `home` 경로(`/`)의 화면 이름은 "오늘"로 바뀌지만 경로는 그대로 둔다. `taskDetail`(`/calls/:id`)은 SCR-T02 업무 실행을 연다. 지금 경로는 모두 유지한다(테스트·딥링크 호환).

SPEC-SHELL-001 이후의 앱 배치(원래):

```
app/lib/
├── main.dart, app.dart
├── shell/                     셸: 탭 바, 라우터, 경로 이름, TaskKind 등록, 승인 알림 듣기
│   ├── routes.dart            경로 이름 상수(기능 간 이동의 유일한 약속)
│   ├── app_router.dart        StatefulShellRoute 3갈래(홈/작업함/내 정보) + 옛 경로
│   ├── kind_registration.dart TaskKind 등록(call; 이후 reminder, a2a 표시)
│   └── tab_scaffold.dart      CMP-01 탭 바, 작업함 배지
├── core/                      앱 전용 공통: 설정 저장(app_settings), Riverpod 공급자 묶음
└── features/
    ├── home/                  SCR-H01 홈, 부탁 흐름
    ├── places/                SCR-H02 장소 후보, SCR-H03 장소 상세(SPEC-PLACE-001)
    ├── plan/                  SCR-H04 계획 카드, SCR-H05 번호 입력
    ├── inbox/                 SCR-T01 작업함(내 차례/진행 중/끝남/반복)
    ├── task_detail/           SCR-T02 진행 중, 승인 카드 배치
    ├── results/               SCR-T05 결과, 후속 행동
    ├── routines/              SCR-H06·SCR-T07 반복(SPEC-ROUTINE-001)
    ├── me/                    SCR-M01 내 정보, 기존 설정 화면
    └── onboarding/            SCR-O01~O03(이번 계획에서는 자리만)
```

기능 모듈 계약:

| 항목 | 규칙 |
|---|---|
| 의존 | `kolbi_core`, `kolbi_ui`, 앱 `core/`만. 다른 기능 모듈은 안 됨(R-3) |
| 진입 | 각 모듈은 화면 위젯과 그 모듈의 경로 정의(`GoRoute` 목록을 돌려주는 함수)를 내보낸다. 셸이 모아 등록한다 |
| 이동 | `context.goNamed(KolbiRoutes.taskDetail, pathParameters: {'id': id})`처럼 경로 이름으로만 |
| 상태 | 여러 모듈이 같이 쓰는 상태(작업 목록, 실시간 연결)는 앱 `core/`의 공급자에 둔다. 모듈 고유 상태는 모듈 안에 둔다 |
| 화면 조각 공유 | 두 모듈 이상이 쓰는 위젯은 `kolbi_ui`로 올린다(예: 신뢰 안내 줄 CMP-30) |

경로 이름(SPEC-SHELL-001):

| 이름 | 경로 | 화면 | 비고 |
|---|---|---|---|
| `home` | `/` | SCR-H01 | 홈 탭 첫 화면 |
| `plan` | `/plan` | SCR-H04 | 지금 경로 유지(`extra`로 초안 전달) |
| `newCall` | `/calls/new` | 직접 입력 | 지금 경로 유지 |
| `inbox` | `/inbox` | SCR-T01 | 작업함 탭 첫 화면 |
| `taskDetail` | `/calls/:id` | SCR-T02·T05 | 지금 경로 유지(알림·테스트 호환) |
| `me` | `/me` | SCR-M01 | 내 정보 탭 첫 화면 |
| `settings` | `/settings` | 기존 설정 | 지금 경로 유지, 내 정보 아래 항목 |
| `places` | `/places` | SCR-H02 | SPEC-PLACE-001 |
| `routine` | `/routines/:id` | SCR-T07 | SPEC-ROUTINE-001 |

지금 경로(`/`, `/calls/new`, `/plan`, `/calls/:id`, `/settings`)를 모두 그대로 둔다. 테스트(`accessibility_test.dart`의 `pumpAt(location: ...)`)와 이후 알림 딥링크가 이 경로를 쓴다.

**SPEC-SHELL-001 구현(2026-11-27).** 위 원래 배치·경로 이름 표 가운데 실제로 만든 것은 다음과 같다. 장소·반복·온보딩 모듈과 `home`·`plan`·`task_detail`·`results` 분리는 아직 없다(오늘·계획 카드·상세는 `features/calls`에 남음, OD-5).

| 경로 | 이름(`RouteNames`) | 갈래 | 화면 |
|---|---|---|---|
| `/` | `today` | 오늘 | SCR-H01 오늘(`HomeScreen`) |
| `/calls/new` | `new-call` | 오늘 | 직접 입력 |
| `/plan` | `plan` | 오늘 | SCR-H04 계획 카드(`extra`로 초안) |
| `/inbox` | `inbox` | 업무 | SCR-T01 업무 |
| `/calls/:id` | `task` | 업무 | SCR-T02·T05(작업 종류의 상세, call은 통화 상세 + 단계 타임라인) |
| `/history` | `history` | 기록 | SCR-R01 기록 |
| `/me` | `me` | 내 정보 | SCR-M01 내 정보 |
| `/settings` | `settings` | 내 정보 | 기존 설정 |
| `/assistant` | `assistant` | 셸 밖(루트) | SCR-A01 AI 비서(SPEC-ASSIST-001이 SHELL의 임시 화면을 바꿈) |
| `/assistant/plan`·`/assistant/settings`·`/assistant/new` | `assistant-plan`·`assistant-settings`·`assistant-new` | 셸 밖(비서 자식) | 계획 카드·설정·직접 입력(탭 경로와 같은 화면 위젯, SPEC-ASSIST-001) |
| `/assistant/places` | `assistant-places` | 셸 밖(비서 자식) | SCR-H02 장소 선택(SPEC-PLACE-001) |
| `/assistant/dial` | `assistant-dial` | 셸 밖(비서 자식) | 화면 없음. 늘 `/assistant`로 보내는 redirect(옛 SCR-A02 주소, SPEC-CHAT-001에서 화면을 지움) |
| `/routines/:id` | `routine` | 업무 | SCR-T07 반복 상세(SPEC-ROUTINE-001) |
| `/calls/:id/live` | `live-call` | 셸 밖(루트) | SCR-T08 통화 중(SPEC-ASSIST-001) |

- 배치: `app/lib/shell/`에 `app_router.dart`(유일한 `GoRouter`), `routes.dart`(`RouteNames`, `AppTab`), `navigation.dart`, `tab_scaffold.dart`, `kind_registration.dart`, `task_feed.dart`, `request_intake.dart`(SPEC-ASSIST-001; SHELL의 `assistant_placeholder.dart`는 지움). 옛 `core/router/app_router.dart`는 `routerProvider`를 다시 내보내기만 한다. 위 계약의 "경로 정의를 돌려주는 함수"는 만들지 않았고, 셸 라우터가 기능 화면을 직접 등록한다.
- 이동 규칙(go_router 18.1.4, SHELL research R1): 기능 화면은 `go`·`goNamed`·`goBranch`를 부르지 않고 `navigation.dart`의 함수와 경로 이름만 쓴다(`architecture_test.dart`가 검사).
  - `openTask(router, id)`: 쌓인 화면(비서 포함)을 모두 닫고 `goNamed(inbox)` 다음 `pushNamed(task)`. 뒤로 가면 업무 첫 화면이다. 닫지 않고 `go`+`push`만 하면 탭 바로 오늘에 돌아왔을 때 계획 카드가 남는다(R1 X1·X6, 해법 Y1~Y3).
  - `openTab(router, tab)`: 탭 바를 누른 것처럼 셸의 `goBranch`. 그 탭에 쌓인 화면은 그대로 남는다.
  - `openAssistant(router, text:, fill:)`: 셸 밖 `/assistant`를 지금 탭 위에 `push`(글로 입력 모드는 `?mode=text`, 채울 글은 `extra`). 닫으면(`closeAssistant`) 원래 탭·화면으로 돌아가고, 비서가 첫 화면이면 오늘로 간다(SHELL sync-audit F1).
  - 비서가 여는 화면은 자식 경로로 `push`한다: `openAssistantPlan`·`openAssistantSettings`·`openAssistantManual`. 뒤로 가면 비서다(SPEC-ASSIST-001 REQ-009, R1-G3). SHELL의 `submitFromAssistant`(비서를 닫고 `/plan`)는 지웠다. 비서 위와 탭 위 양쪽에 뜨는 계획 카드는 `openSettings`가 지금 경로로 설정 경로를 고른다.
  - `openLiveCall(router, id)` / `closeLiveCall(router, id)`: 통화 중 화면을 상세 위에 `push`하고, 통화가 끝나면 `pop`(첫 화면이면 `openTask`).
  - 그 밖의 같은 탭 안 이동은 경로 이름으로 `pushNamed`한다. 그냥 `push`는 지금 탭 위에 쌓인다.
- 상태: 업무·기록·내 정보가 함께 쓰는 작업 목록·묶음은 위 계약의 "앱 `core/`" 대신 `shell/task_feed.dart`에 두었다. 기능이 `features/calls`를 가져오지 않게 하려는 것이며, 그 결과 기능 간 import 허용 목록이 비었다. 신뢰 안내 조각은 `kolbi_ui`가 아니라 앱 `core/widgets/trust_notice.dart`로 옮겼다(SHELL design.md D7).

**SPEC-ASSIST-001 구현(2026-11-28).**

- 배치: `app/lib/features/assistant/`에 화면(`assistant_screen.dart`), 상태(`assistant_controller.dart`), 안내 카드(`mic_consent_sheet.dart`), 글로 입력 상자(`request_box.dart`), 받아쓰기 포트 `speech/speech_recognizer.dart`(`SpeechRecognizer`, `SpeechEvent`)와 플랫폼 어댑터 `speech/platform_speech_recognizer.dart`. 통화 중 화면은 `features/calls/presentation/live_call_screen.dart`. `KolbiOrb`와 `KolbiTheme.immersive()`는 `kolbi_ui`(D-14, AD-9).
- 패키지 경계: `speech_to_text` 7.5.0(BSD 3-Clause)과 `permission_handler` 13.0.2(MIT)는 앱 의존이며 어댑터 한 파일만 가져온다(`architecture_test.dart`가 검사). `kolbi_core`·`kolbi_ui`는 음성 인식 패키지를 모른다. 위젯 테스트는 포트를 가짜로 바꾼다.
- 기능 간 import 금지를 지키려고, 비서가 쓰는 부탁 접수(`/v1/intake`)·템플릿·최근 통화한 곳은 `shell/request_intake.dart`가 넘긴다(`task_feed.dart`와 같은 방식, plan §B 밖에서 더한 파일).
- 권한 선언: iOS `Info.plist`의 `NSMicrophoneUsageDescription`·`NSSpeechRecognitionUsageDescription`(한국어 목적 문구), Android `AndroidManifest.xml`의 `RECORD_AUDIO`와 `<queries>`의 `android.speech.RecognitionService`. iOS 플러그인은 SwiftPM으로 받고 Podfile은 없다.
- 개인정보 경계: 앱은 음성을 저장·업로드하지 않고 최종 문장만 `/v1`로 보낸다. 먼저 기기 안 인식을 시도하고, 쓸 수 없다는 오류가 오면 OD-2 안내 뒤 한 번만 일반 인식으로 넘어간다. Android에서는 speech_to_text가 오류 없이 네트워크 인식기로 넘어갈 수 있어(`SpeechToTextPlugin.kt` 620-640) 첫 받아쓰기 전에 안내를 한 번 미리 보이고 본 여부를 SharedPreferences `androidSpeechServiceNoticeAcknowledged`에 둔다(소유자 결정 2026-11-28). 실기기 확인은 남아 있다.

**SPEC-PLACE-001 구현(2026-11-28).**

- 배치: `app/lib/features/places/`에 장소 선택 화면(`place_search_screen.dart`, SCR-H02), 화면이 소유하는 상태(`place_search_controller.dart`, `ValueNotifier`), 후보 카드(`place_card.dart`, CMP-05), 장소 상세 시트(`place_detail_sheet.dart`, SCR-H03·CMP-06), 위치 사전 안내(`location_consent_sheet.dart`, CMP-23), 위치 포트 `location/location_reader.dart`와 어댑터 `location/platform_location_reader.dart`. 저장소·위치 공급자는 셸 다리 `shell/place_search.dart`, 모델·`PlacesRepository`·첫 검색어 규칙 `placeSearchStartFor`는 `kolbi_core`.
- 흐름: 비서의 보내기 → `/v1/intake` → 결과 `missing`에 `phoneNumber`가 있고 차단이 아니면 `openAssistantPlaces`(자식 경로 `/assistant/places`), 아니면 계획 카드. 고른 후보로 이름·번호·번호 출처 "검색 결과"만 바꾼 초안을 만들어 그 위 `/assistant/plan`에 쌓는다(뒤로 가면 목록 그대로). [번호 직접 입력]은 어느 상태에서도 남는다.
- 첫 검색어: 접수 응답의 `placeQuery`가 먼저이고, 없으면(옛 서버) `kolbi_core` 대체 규칙. "근처" 여부는 늘 앱이 문장으로 정한다. 서버 규칙과 앱 대체 규칙은 SPEC-PLACE-001 `design.md` D6의 같은 예시 표(24줄)를 두 언어 시험이 고정한다. 둘 다 고정 낱말 목록이라 목록 밖 표현(예: 관형형 동사 `앉을`·`쉴`)은 검색어에 섞일 수 있고, 사용자는 검색칸에서 고친다.
- 패키지 경계: `geolocator` 14.1.2(MIT)는 앱 의존이며 어댑터 한 파일만 가져온다(`architecture_test.dart`가 검사). 장소 기능은 `permission_handler`를 쓰지 않는다. `kolbi_core`·`kolbi_ui`는 위치 패키지를 모른다. 시험은 가짜 위치·가짜 저장소만 쓴다.
- 위치: "근처" 부탁에서만, 처음이면 사전 안내 → [계속] → OS 창. 대략 위치(`LocationAccuracy.low`)를 10초 제한으로 한 번 읽어 그 검색 요청 하나에만 싣고 저장하지 않는다. 거부·실패·시간 초과면 "동네 이름을 알려 주세요" 칸, 다시 묻지 않음이면 [설정 열기]. 권한 선언은 iOS `NSLocationWhenInUseUsageDescription`, Android `ACCESS_COARSE_LOCATION`뿐이다. iOS 배포 빌드는 `BYPASS_PERMISSION_LOCATION_ALWAYS=1`을 환경 변수로 주고 깨끗한 상태에서 만든다(SPEC-PLACE-001 `design.md` D11, `README.md` 「iOS 배포 빌드」).
- 계획 카드·오늘: 번호 출처 "검색 결과"(`PhoneSource.search`, 앱 전용 값), 통화 언어·내 이름 두 행을 한 줄로 접되 두 글자를 각각 누를 수 있게 둠(OD-10). 오늘과 비서 글로 입력 모드의 묶음 제목 "최근 통화한 곳"은 "최근 장소"로 바꿈.
- 번호 표시: 서버 `checkTargetNumber`는 `1588-0000`을 `+15880000`으로 판정한다(서버 동작은 그대로). `kolbi_core` `formatPhone`이 `+1` 뒤 7자리이고 첫 숫자가 5·6·8인 값을 `1588-0000`처럼 보이게 고쳤고, `formatPhone`을 쓰는 모든 화면에 적용된다.

**SPEC-ROUTINE-001 구현(2026-11-29).**

- 배치: `app/lib/features/routines/`에 반복 목록 상태(`routines_controller.dart`), 업무 탭 반복 묶음·카드(`routine_group.dart`, CMP-24), 설정 시트(`routine_sheet.dart`, SCR-H06·CMP-25), 반복 상세(`routine_detail_screen.dart`, SCR-T07), 알림 사전 안내(`notification_consent_sheet.dart`, CMP-23), 예약기 포트 `alarms/notification_scheduler.dart`와 어댑터 `alarms/platform_notification_scheduler.dart`, 주소 열기 포트 `alarms/url_opener.dart`와 어댑터 `alarms/platform_url_opener.dart`. 셸 다리는 `shell/routine_feed.dart`(공급자, 실시간 반복 이벤트, 누름 처리, 앱 시작). 모델·`RoutinesRepository`·순수 함수(`nextOccurrence`, `alarmPlanFor`, `reminderTextFor`, `scheduleLabel`, `openUrlCheck`, `reminderDraftFor`)는 `kolbi_core`.
- 만드는 길(OD-3): 업무 탭 [반복 알림 만들기]와, 비서에 "매일 밤 9시에 ○○앱 출석 알려 줘"처럼 말하면 `reminderDraftFor`가 알아보고 채운 H06. 비서 분기는 보내기 맨 앞(프로필 확인·`/v1/intake`보다 먼저)이고 문장은 서버로 가지 않는다.
- 맞추기(설계 D5·D8): 앱 시작, 목록 읽기, 앱의 변경, 실시간 `routine.updated`·`routine.deleted`, 재연결(목록을 새로 읽음), T07 열기마다 `alarmPlanFor` → `replaceAll`. 계획은 반복 하나에 많아야 6개이고, 전체 상한은 SPEC-SCHED-001부터 56개다(원래 60개, 예약 전화 알림 8개 자리를 위해 줄임, iOS 64개 한도 안, §4.7). 두 계획은 `alarms/alarm_ranges.dart`(`AlarmRanges`)가 차례대로 맞춘다. `replaceAll`(반복)은 예약만 지우는 `cancelAllPendingNotifications()` 뒤 반복 계획과 이 프로세스가 마지막으로 받은 예약 전화 알림 계획을 함께 다시 건다. `replaceCallNotices`(예약 전화)는 id 10000 이상의 예약된 알림만 id별 `cancel`로 지우고 다시 건다. 이 알림은 한 번 울리는 알림이라 예약 목록에 남아 있는 동안은 아직 뜬 적이 없다. 반복 알림에는 id별 `cancel`과 `cancelAll()`을 쓰지 않는다. 둘 다 이미 떠 있는 알림까지 지우는 것을 플러그인 소스로 확인했다(SPEC-SCHED-001 sync 감사 1 M1).
- 누름(설계 D9.5): payload의 `routineId`만 쓰고, 주소는 늘 반복 목록의 값을 `openUrlCheck`로 다시 본다. 목록이 2초 안에 확인되지 않거나 지워졌거나 멈춘 반복이면 열지 않고 T07. 열기 실패면 T07과 "정한 곳을 열지 못했어요".
- 권한(OD-7): 첫 반복 저장 뒤 목적 안내 → OS 요청 한 번. "물었음"은 `SharedPreferences` `routines.notificationAsked`이고 다시 묻지 않는다. `permission_handler`는 쓰지 않는다. 22.3.3에 알림 설정을 여는 API가 없어 [설정 열기] 없이 안내 문장만 둔다.
- 패키지 경계: `flutter_local_notifications` 22.3.3·`timezone` 0.11.2·`url_launcher` 6.3.3(모두 BSD 계열, 판 고정)은 앱 의존이며 어댑터 두 파일만 가져온다(`architecture_test.dart`가 검사). `kolbi_core`·`kolbi_ui`는 이 패키지들을 모른다. 웹과 플러그인이 없는 환경은 `unsupported`로 끝나고 반복 관리만 된다.
- 플랫폼 설정: Android `RECEIVE_BOOT_COMPLETED`와 플러그인 수신기 둘, 디슈가링(`desugar_jdk_libs` 2.1.4), 부정확 알람만(정확한 알람 권한 없음, OD-2). iOS는 `AppDelegate.swift`에 알림 센터 위임 한 줄, `Info.plist` 변경 없음. Android debug 빌드는 기존 `permission_handler_android`의 `compileSdk` 37 요구로 실패하며(SDK 미설치) 소유자 결정으로 남았다.
- 앱 시작: `main.dart`는 `ProviderContainer` + `UncontrolledProviderScope`로 띄우고 첫 프레임 뒤 `startRoutines`를 부른다.

**SPEC-AUTOPILOT-001 구현(2026-11-29).** 서버·`/v1`은 바뀌지 않았다.

- 두 방식: 설정 "전화 거는 방식"(SCR-M01 설정, "AI 비서와 기록" 앞)에서 "자동 진행"과 "직접 확인"을 고른다. `AppSettings.callStartMode`, `SharedPreferences` 키 `callStartMode`. 값이 없으면 `auto`로 읽되 저장하지 않고(사용자가 고를 때 바로 저장, [저장]과 무관), 모르는 값은 `confirm`으로 읽는다(`kolbi_core` `CallStartMode.parse`). "직접 확인"은 지금 흐름 그대로다.
- 판단 함수(`kolbi_core` `lib/src/autopilot/autopilot.dart`, Flutter 없이 순수): `autoDialReady(IntakeResult, ServerInfo?)`는 접수 결과가 "정해졌는지"를 규칙 1~6으로 본다(예시 표 15줄). `autoPickFor(PlaceSearchStart, PlaceSearchResult, ServerInfo?, usedPosition:)`는 첫 자동 검색에서 걸 수 있는 첫 후보를 고를지 규칙 0~7로 본다(예시 표 28줄: 실제 전화 서버, AI 해석, 검색어 출처가 서버 검색어·대상 이름, 4낱말 이하·30자 미만, 지역·위치가 분명함, 결과 출처 카카오, 관련성). 지역 낱말은 `isRegionWord`(끝말 `역`·`동`·`구`·`로`·`길` + 업종 예외 목록, 또는 고정 지역 이름 목록. `시`·`군`·`읍`·`면`·`리`는 목록으로만)이고 관련성에는 쓰지 않는다. 근처 검색의 관련성은 서버 검색어면 분류로만, 대상 이름이면 이름 전체로 본다. `newCallRequestFor`는 손대지 않은 계획 카드의 [이대로 시작]과 같은 요청을 만든다. 그 밖에 `autoDialCountdown`(5초), `AutoDialStart`·`AutoDialOrigin`(`intake`·`place`), `isPracticeServer`, `PlaceKeywordFrom`·`PlaceSearchStart.keywordFrom`(`placeSearchStartFor`가 세 갈래를 기록), `ServerInfo.provider`(선택, 글자가 아니면 `null`).
- 연습 서버 규칙(OD-4): `provider == "simulated"`이고 `realCalls`가 거짓이면 연습 서버다. 휴리스틱 해석은 대상·번호가 정해진 경우(`missing` 빔, 이름 있음, 번호가 E.164 꼴·막히지 않음·출처가 부탁 문장 또는 지난 통화, 부탁 5~1,000자)만 자동 진행하고, 장소 자동 고르기는 하지 않는다. `provider`가 없는 옛 서버, 읽기 실패, 시간 초과는 연습 서버가 아니라 "모름"이며 자동 고르기도 하지 않는다.
- 서버 정보 다리: `shell/server_info.dart`의 `currentServerInfo`(이미 읽은 값)와 `serverInfoWithin(ref, 시간)`(실패·초과는 `null`). 기능 간 import 금지를 지키려는 셸 다리이며 `request_intake.dart`·`place_search.dart`와 같은 방식이다. 비서는 해석이 휴리스틱일 때만 접수 뒤 최대 2초 기다리고, 그동안 보내기 상태를 유지해 보내기 버튼을 막는다(AI 해석은 기다리지 않음).
- 흐름: 비서 보내기의 알림 부탁 분기와 이름 확인은 그대로 앞에 있다. 접수 뒤 방식이 `auto`이고 `autoDialReady`면 `openAssistantDial`(출처 `intake`), 아니면 지금처럼 장소 목록이나 계획 카드다. 장소 선택 화면은 열릴 때 서버 정보 읽기를 시작하고, `PlaceResults.automatic`(첫 `search`와 허용된 첫 근처 검색에만 붙음, [다시 찾기]·지역 다시 찾기·재시도는 아님)인 결과에 한 번만 `autoPickFor`를 불러 후보가 있으면 고른 곳의 주소와 함께 `openAssistantDial`(출처 `place`)한다.
- SCR-A02(`features/calls/presentation/auto_dial_screen.dart`): 상태 안내 대기 → 세는 중/준비/멈춤 → 거는 중. 1초 `Timer.periodic`, 만들기는 0초 또는 [지금 걸기]에서 한 번만(`_done` 깃발, `dispose`에서도 세움)이라 화면이 먼저 사라지면 아무것도 만들지 않는다. 화면 낭독기(`MediaQuery.accessibleNavigationOf`)가 켜져 있으면 세지 않고, `resumed` 밖의 수명 주기에서는 멈춘 뒤 다시 세지 않는다. 이 기기의 첫 통화면 신뢰 안내를 먼저 보인다. 세 버튼은 화면 아래 고정 칸(`bottomNavigationBar`)에 둔다. 만들기 실패는 스낵바와 함께 같은 초안의 계획 카드로 바꾸며 다시 보내지 않는다.
- 이동 함수(`shell/navigation.dart`): `openAssistantDial`(그 위에 `push`), `editAutoDial`(출처 `intake`면 계획 카드로 바꿈, `place`면 장소 목록으로 `pop`), `replaceAutoDialWithPlan`(계획 카드로 `pushReplacement`, [수정]과 만들기 실패가 같이 씀, plan에 없던 함수), `cancelAutoDial`(비서까지 `pop`, 입력칸 문장 유지).
- 바꾸지 않은 것: `plan_card_screen.dart`, `trust_notice.dart`, `kolbi_ui`, `app/pubspec.yaml`(새 의존 없음), `features/routines`, 서버 전체. 통화 중 돈·약정 승인(D-7)과 만료 = 거절은 두 방식 모두 같다. 다음 SPEC(가칭 SPEC-CHAT-001, 대화 중심)은 SCR-A02를 대화 메시지로 바꾸고 위 판단 함수와 설정은 그대로 쓴다.

**SPEC-CHAT-001 구현(2026-11-29).** 서버·`/v1`은 바뀌지 않았다. 대화 중심 비서의 첫 단계로, 부탁 확인·고치기·시작, 카운트다운, 장소 고르기, 이름 입력, 만든 뒤의 진행 상태를 화면 이동 없이 비서 대화 안에서 처리한다. 통화 중 진행과 승인은 SPEC-CHAT-002, 결과·후속·첫 화면은 SPEC-CHAT-003, 대화 기록의 기기 저장은 SPEC-CHAT-004에서 다룬다.

- 대화 모델(`kolbi_core` `lib/src/chat/chat_entries.dart`): 봉인 타입 `ChatEntry` 아홉 종류. 저장용 넷(`UserSaid`·`AssistantSaid`·`Summary`·`ChatTaskStatus`)은 `StoredChatEntry`이고 스키마 버전 1의 JSON(`id`, UTC `createdAt`, `kind`, `payload`)을 가진다. 대기 카드 넷(`ProfilePrompt`·`ConfirmPrompt`·`CountdownPrompt`·`PlacesPrompt`)과 처리 중 줄 `Working`에는 JSON 변환이 없다. 진행 상태 항목은 설계의 `TaskStatus` 대신 `ChatTaskStatus`로 이름 지었다(기존 작업 상태 열거형 `TaskStatus`와 겹침). `Summary`는 고정 틀이며 곳 이름은 실제로 만든 작업(`started`)에만 담긴다.
- 저장소 포트(`kolbi_core` `lib/src/chat/conversation_store.dart`): `ConversationStore`(`entries`, `add`, `remove`)는 `StoredChatEntry`만 받으므로 대기 카드는 형으로 막혀 저장되지 않는다. 기본 구현은 `MemoryConversationStore`이고 앱은 `core/chat/conversation_store.dart`의 `conversationStoreProvider`로 받는다(설정 화면의 지우기가 기능 간 가져오기 없이 같은 저장소를 쓰도록 core에 둠). 기기 저장·지우기·보존 기간·내보내기는 SPEC-CHAT-004.
- 대화 제어기(`features/assistant/conversation.dart`): `ConversationController`는 자동 해제하지 않는 `Notifier`다. 기록, 대기 카드(많아야 하나)와 그 상태(기다림·보내는 중·실패 문장), 카드별 "처음 띄움" 기록을 가진다. `beginStart`는 카드마다 한 요청만 들여보내고, `finishStart`는 카드 위젯이 이미 사라졌어도 결과를 받아 진행 상태 항목 하나와 요약을 남긴다. 다시 그린 카드(`claimFirstPresentation` 거짓)는 카운트다운이면 멈춘 채, 장소 후보면 결과 없이 시작한다.
- 화면 배치(`features/assistant/chat_thread.dart`): 기록(오래된 것부터), 입력줄 바로 위 스크롤 밖의 "지금 할 일" 자리, 입력줄. 대기 카드가 스크롤로 밀려 나가지 않으며 대기 자리와 입력줄은 높이의 85% 안에 둔다. 빈 대화면 지금 비서 화면 그대로다.
- 카드 등록부(`shell/chat_cards.dart`): 작업 종류 등록부와 같은 방식으로, 비서는 통화·장소 기능의 카드를 `chatCardRegistryProvider`로만 그린다(`ChatCardHandle`·`ChatCardCallbacks`·`ChatStartResult`). 기능 간 import 금지(`architecture_test.dart`)는 바꾸지 않았다.
- 단일 출입구(`features/calls/presentation/chat/chat_call_start.dart`): 대화에서 만드는 모든 작업(확인 카드의 [이대로 시작], 카운트다운의 0초·[지금 걸기], 각각 "걸어" 뒤 포함)은 `startCallFromChat`을 지난다. 첫 통화면 신뢰 안내를 먼저 보이고([확인했어요]로만 확인), 한 번만 `POST /v1/tasks`를 보내며, 화면을 옮기지 않는다. 저절로 다시 보내지 않고, `network` 오류(응답 없음·20초 초과)에서는 "전화가 걸렸을 수도 있어요. 업무 탭에서 먼저 확인해 주세요"와 작업 목록 한 번 새로 읽기만 한다. 대화 카드 폴더에서 `.create(`는 이 파일 한 곳뿐이다.
- 명령 규칙표(`kolbi_core` `lib/src/chat/chat_commands.dart`, OD-5): 대기 카드가 있을 때 보낸 문장을 기기 안 고정 규칙표 `chatCommandFor`로 먼저 읽는다(취소·수정·저장·"걸어"·"두 번째 거" 고르기·되묻기). "걸어"는 새 5초 카운트다운일 뿐 바로 걸지 않는다. "승인"·"좋아" 같은 말은 되묻는다. 예시 표 68줄을 시험이 고정한다.
- 카드 넷: 확인 카드(`chat/confirm_card.dart`, 계획 카드의 칸을 그 자리에서 고침, [자세히 보기]면 "계획 카드에서 이어 가요" 요약으로 닫고 계획 카드가 이어받음), 카운트다운 카드(`chat/countdown_card.dart`, SCR-A02의 규칙 그대로에 입력·마이크·창이 덮음으로도 멈춤, 실패면 같은 초안의 확인 카드), 장소 후보 카드(`features/places/chat/place_candidates_card.dart`, 번호 붙은 후보, 방식 `auto`면 첫 자동 검색 결과에 한 번 `autoPickFor`, [목록 크게 보기]는 SCR-H02), 진행 상태 카드(`chat/task_status_card.dart`, 작업 목록과 실시간 채널로 상태 칩, [자세히 보기]는 `openTask`). 이름 양식(`features/assistant/profile_card.dart`, OD-13)은 설정 화면 대신 대화 안에서 같은 키에 저장한다.
- 지운 것: SCR-A02(`auto_dial_screen.dart`)와 이동 함수 넷(`openAssistantDial`·`editAutoDial`·`replaceAutoDialWithPlan`·`cancelAutoDial`). `/assistant/dial`은 `/assistant`로 보내는 redirect만 남았다. 장소 선택 화면(SCR-H02)의 자동 고르기도 지웠다. 이 화면은 장소 카드의 [목록 크게 보기]로만 열리고 저절로 고르지 않는다.
- `kolbi_ui` 대화 틀: `KolbiChatBubble`·`KolbiChatNote`(`widgets/chat_bubble.dart`), `KolbiChatCard`(`widgets/chat_card.dart`, 머리·상태·본문은 함께 스크롤, 버튼 줄은 늘 보여 큰 글자에서도 [취소]를 찾으려고 스크롤하지 않음).
- 바꾸지 않은 것: 서버 전체, `kolbi_core` `autopilot/`(판단 함수 그대로 다시 씀), `plan_card_screen.dart`, `trust_notice.dart`, `approval_listener.dart`, `live_call_screen.dart`, `pubspec.yaml` 전부(새 의존 없음). 통화 중 승인 알림 띠의 [답하기]와 업무 탭 승인 카드는 지금처럼 업무 상세를 연다(대화로 옮기는 일은 SPEC-CHAT-002).

**SPEC-CHAT-004 구현(2026-11-30).** 서버·`/v1`과 `pubspec.yaml`은 바뀌지 않았다(`shared_preferences`는 원래 의존). 대화 기록을 기기에 저장해 앱을 다시 켜도 남기고, 지우기와 보존 기간을 둔다.

- 저장 규칙(`kolbi_core` `lib/src/chat/chat_retention.dart`): 13자리 이상 숫자 사슬 가리기(저장하는 모든 문자열), 보존 기간 7·30·90일·지울 때까지(기본 30일), 서울 시각 날짜 경계, 상한(항목 1,000개, 글 2,000자, 레코드 256KB), 날짜 머리줄 문구.
- 저장소 포트를 넓혔다(`ConversationStore`). 기기 구현 `DeviceConversationStore`는 `chatHistory.<localProfileId>` 키 하나에 레코드를 둔다. 높은 스키마 버전 레코드는 숨기고 덮어쓰지 않는다.
- 바뀜 신호 `chatStoreChangeProvider{revision, cleared}`를 제어기가 `ref.listen`으로 받아 목록을 다시 읽는다. `cleared`일 때만 대기 카드를 비운다. 앱 시작 때 `main.dart`가 `startChatHistory`로 오래된 기록과 다른 사용자 ID 레코드를 지운다.
- 지우기: 말풍선 ⋮·길게 누르기로 하나, 날짜 머리줄 ⋮로 하루치, 설정 "대화 기록"과 비서 메뉴로 모두(확인 창 `chat_delete_dialog.dart`). 카운트다운 중 모두 지우면 카운트다운이 멈추고 작업을 만들지 않는다.
- 저장하지 않는 것: 대기 카드, 통화 글, 승인. 다시 켜도 카운트다운은 다시 시작하지 않는다.
- 열린 항목: 카운트다운 카드의 "부탁할 일"은 가리지 않은 원문을 보이고 통화 목표로 보낸다(CHAT-001 동작). SPEC-CHAT-002에서 정한다(2026-11-30 OD-9 (A): 화면만 가림, 아래).

**SPEC-CHAT-002 구현(2026-11-30).** 서버·`/v1`·`pubspec.yaml`·`kolbi_ui`는 바뀌지 않았다. 통화 중 진행과 승인을 대화 안으로 옮긴다. 기존 작업 스냅숏의 `transcript`·`approvals`, 기존 승인 응답(`CallsController.decide`)과 끊기(`CallsController.cancel`)만 쓴다.

- 승인 규칙(`kolbi_core` `lib/src/chat/chat_approval.dart`, Flutter 없이 순수): 대화 승인 대기열 `chatApprovalQueue`(초점 승인 먼저, 그다음 요청 시각·만료 시각·작업 ID 순), 승인 카드가 있을 때의 말 규칙 `chatApprovalCommandFor`(승인·거절·버튼 안내·되묻기·끊기 안내·명령 아님, 물음표가 있으면 승인하지 않음), 말 승인 조건 `spokenApproveGate`(대화 승인 하나, 머리로 2초, 보내는 중 아님, 입력 시작 때의 머리와 같음), 질문 문장의 금액 읽기 `approvalAmountFor`·`approvalAmountLabel`(확신할 때만 "{금액}까지만" 칩). 표시 가림 `maskCardNumbersForDisplay`(`chat_retention.dart`, 전화번호·날짜 꼴 조각을 뺀 13자리 이상)와 저장 가리기의 밑줄 구분 기호(OD-10)도 여기서 더했다.
- 대화 승인 대기열과 초점(`shell/chat_approvals.dart`): 대화에서 만든 작업(진행 상태 항목이 있는 작업)의 통화 중 승인만 `chatApprovalQueueProvider`에 들어간다. 초점은 (작업 ID, 승인 ID) 쌍(`chatApprovalFocusProvider`)이고, `openApprovalInChat`이 초점을 정하고 `openAssistantForApproval`(`shell/navigation.dart`)로 비서를 연다. 그 승인이 이미 끝났으면 "그 승인 요청은 이미 끝났어요"만 남긴다.
- 대화 승인 카드(`features/calls/presentation/chat/chat_approval_card.dart`): 기존 `ApprovalCard`를 감싸 "{곳} 통화" 머리줄·[자세히 보기]·뒤에 기다리는 수를 더한다. "지금 할 일" 자리에서 SPEC-CHAT-001의 대기 카드보다 앞서고, 그동안 대기 카드는 제어기에 그대로 있으며 세던 카운트다운은 멈춘다. `ApprovalCard`의 새 선택 인자(`liveRegion`, `link`, `onDecided`, `leadingQuickReply`)는 주지 않으면 지금과 같아 업무 상세·통화 중 화면은 바뀌지 않는다. 손잡이 형식 `ChatApprovalLink`·`ChatApprovalTarget`은 셸 `chat_cards.dart`에 둔다.
- 통화 글과 끊기(`chat/chat_call_transcript.dart`, `chat/task_status_card.dart`): 통화 중인 대화 작업의 진행 상태 카드 아래에 마지막 3줄과 [전체 보기], [통화 끊기](확인 창 없음, 한 번만). 통화가 끝나면 "통화 글 보기 (N줄)"로 접힌다. "끊어"는 끊지 않고 버튼을 안내한다(`chatCommandFor`의 `liveCall`).
- 알림 띠와 업무 탭(`approval_listener.dart`, `features/inbox/inbox_screen.dart`): 비서가 지금 화면이면 대화 승인의 띠를 띄우지 않고, 띠는 승인 ID별 컨트롤러로 닫는다. 띠의 [답하기]와 업무 탭 "승인 요청" 묶음의 통화 중 승인 행은 업무 상세 대신 대화 승인 카드로 간다. 업무 상세·통화 중 화면은 [자세히 보기] 뒤에만 남는다.
- 저장: 통화 글·질문·금액·조건 칸 값은 저장하지 않는다. 저장되는 것은 고정 틀 요약 넷(`SummaryKind.approvalApproved`·`approvalRejected`·`approvalExpired`·`hungUp`, `chat_entries.dart`, 곳 이름 없음)과 정해진 비서 말, 명령으로 처리된 짧은 사용자 말뿐이다. 말 승인의 되읽기 줄은 메모리에만 있다(`chat_thread.dart`의 `afterEntry`).
- 소유자 웹 검토(2026-11-30) 수정: 입력줄 위 상태 칩은 듣는 중·처리 중·보내는 중에만 보이고, "지금 할 일" 자리의 `ResponsiveBody`는 `shrinkHeight: true`로 카드 높이만 차지해 입력줄 바로 위에 붙는다.
- 알려진 한계와 다음 일: 카드 번호는 화면에서만 가리고 서버로는 원문이 간다(OD-9 (A)). 말 승인은 받아쓰기 오인식 위험이 있다(OD-1 (C)). 옛 앱은 새 요약 틀 넷을 버린다. 예약·사람 대상 부탁("내일 오전 10시에 … 모닝콜")은 장소 검색과 자동 진행으로 바로 걸리며, 예약 통화와 사람 대상(기기 연락처, 없으면 번호를 물음, 서버 변경 허용)은 바로 다음 SPEC에서 다룬다.

**SPEC-CHAT-005 구현(2026-12-01).** 서버·`/v1`·`package.json`은 바뀌지 않았다. 참고 화면을 기준으로 비서 대화 화면의 모양을 다시 그렸다. 새 의존은 `app/pubspec.yaml`의 `file_picker` 13.4.1·`image_picker` 1.2.4·`path_provider` 2.1.6 셋이다.

- 표시 모델(`kolbi_core` `lib/src/chat/chat_layout.dart`, 순수): `chatThreadItems`가 저장 항목을 하루 머리줄·시간 구분선·묶음 자리(첫·가운데·끝)·시각 표시가 붙은 표시 항목으로 바꾸고, `chatTaskCardOf(task, now)`가 업무 카드 모델(단계, 제목, 번호, 지난 시간, 통화 시간, 결과 표지, 결과 문장)을 만든다. 카드는 이 모델만 읽는다.
- 화면 틀(`kolbi_ui` `src/widgets/chat_chrome.dart`, `features/assistant/chat_thread.dart`): 기록 위에 떠 있는 한 줄 위 막대 `KolbiChatTopBar`(닫기 · Orb + 이름 알약 "콜비" · 메뉴, 높이 56, 고대비면 흐림 없음), 막대 밑을 지나는 기록을 화면 낭독기 구역에서 빼는 `KolbiCoveredListView`, 알약 입력 막대([+] · 입력칸 · 마이크 · 전화/보내기 끝 단추, 전화 단추는 빈 확인 카드만 엶), 점 세 개 `KolbiTypingDots`, 맨 아래에 있을 때만 따라가는 스크롤과 "새 메시지 N" `KolbiJumpButton`. ⋮ 단추는 없어지고 길게 누르기·마우스 올림 "⋯"·화면 낭독기 동작으로 [복사]·[이 메시지 지우기]를 연다(`features/assistant/chat_menus.dart`). 사용자 말풍선은 어두운 테마에서 Periwinkle 바탕 + Midnight 글자다.
- 업무 카드(`features/calls/presentation/chat/task_status_card.dart`, `chat_call_transcript.dart`): 한 장의 카드가 업무의 생애를 보인다. 통화 중에는 번호·파형 `KolbiCallWave`·지난 시간·카드 안 통화 글 창(`TranscriptView(lineBuilder:)`), 승인을 기다리면 테두리와 [승인하러 가기](자리의 승인 카드로 키보드 초점), 끝나면 결과 표지·통화 시간·"통화 글 보기 (N줄)"·[다시 걸기](확인 카드만, 바로 걸지 않음)·[자세히 보기]와 카드 아래 서버 요약 결과 말풍선. 셸 `chat_cards.dart`의 `ChatTaskActions`(다시 걸기, 승인으로 가기, 칩 누름, 칩 구간 원천, 대화 승인 여부, 끊기 결과)를 등록부 `taskStatus` 빌더로 넘겨 기능끼리 가져오지 않는다. 통화가 끝나면 비서 화면이 공손한 알림을 한 번 낸다.
- 칩(소유자 원칙 2026-12-01: 의도 확인·개체 추출·그림 확인처럼 AI가 잘하는 일은 AI 모델에 맡기고 불필요하게 복잡한 기능을 직접 만들지 않음): 앱은 자유 글에서 번호·시각·금액을 찾지 않는다. 칩은 구조화된 개체 구간 `ChatEntity{kind, start, end, value}`(`kolbi_core` `chat_entities.dart`, `chatEntitiesFor`가 다듬음)로 주어진 곳에만 `KolbiLinkedText`(`kolbi_ui` `chat_text.dart`)가 그리고, 누르면 [복사]·[콜비에게 이 번호로 전화 부탁] 시트가 열린다. 구간 원천 `chatEntitySourceProvider`(셸)는 지금 빈 목록이라 칩은 업무 카드의 번호뿐이다. 자유 글 구간은 SPEC-SRV-001의 서버 AI 추출이 채운다.
- 첨부(OD-3, OD-11): [+] 시트의 [사진·동영상]·[카메라](사진만, 웹에서는 숨김)·[파일]로 고르고(`features/assistant/attachments/attachment_picker.dart`, 플러그인은 이 파일에만), 입력 막대 위 미리보기 줄을 거쳐 오른쪽 첨부 말풍선으로 보낸다. 파일은 기기 안에만 둔다: iOS·Android는 `getApplicationCacheDirectory()/chat_attachments/`(`core/chat/attachment_files.dart`), 웹·데스크톱·시험은 세션 메모리. 기록에는 저장 종류 `userAttachment`(스키마 1, `kind`·`name`·`size`·`mime`·`file` 메타데이터만, 이름은 카드 번호 가림)만 남고 서버로는 아무것도 가지 않으며 "AI는 아직 첨부를 읽지 못해요"를 보인다. 한 번에 10개·합계 200MB, 폴더는 500MB를 넘으면 오래된 것부터 지운다. Android는 `CAMERA`·`READ_MEDIA_*`·`READ_EXTERNAL_STORAGE`를 `tools:node="remove"`로 빼고(`file_picker`는 시스템 고르기 창이라 권한이 필요 없음), iOS `Info.plist`에 사진·카메라 문구를 더했다.
- 연결 시트([+] → 앱·서비스 연결): 위치 줄만 실제 권한 상태를 묻지 않고 읽어 보이고(당시 `ChatLocationPort`, SPEC-INTG-001 sync 감사 1차 뒤 쓰지 않아 지움, 웹은 "지금은 쓸 수 없어요"), 나머지 일곱 줄은 접힌 "곧 연결할 수 있어요 (7)" 묶음이다. 실제 연결은 SPEC-INTG-001(2026-12-03 구현, 이 시트는 연결 화면과 같은 `ConnectionsList`로 바뀜, §4.8).
- 저장하지 않는 것: 결과 요약 글, 결과 표지, 통화 시간, 시각 글자, 안 읽은 수, 칩, 첨부 바이트.
- 알려진 한계: 데스크톱에서 마우스 올림 "⋯" 단추가 사용자 말풍선 글 끝과 겹친다. 첨부·카메라는 실제 기기에서, Android 12 이하는 에뮬레이터에서 확인하지 않았다. `flutter build apk`는 기존 문제(`permission_handler_android`가 compileSdk 37 요구, 앱은 36)로 실패한다. 첨부의 AI 읽기·서버 보관은 SPEC-SRV-002, 대화를 첫 화면으로·떠 있는 탭 막대는 SPEC-CHAT-003.

---

## 3. 작업 종류 확장점 — `TaskKind`

### 3.1 목표

03 §7.1의 작업 종류(`call`, `web`, `reminder`, `integration_action`)와 이후 `a2a` 표시를 셸 수정 없이 더한다. 종류 하나를 더하는 일은 "종류 모듈 하나를 만들고 등록 한 줄을 더하는 것"이어야 한다.

### 3.2 계약

두 층으로 나눈다. 헤드리스 SDK 사용자는 UI 없이 종류 정보를 쓰고, UI SDK와 앱은 화면 기여를 더한다.

```dart
// kolbi_core — UI 없는 서술자
abstract interface class TaskKindDescriptor {
  String get id;                                  // 서버 kind 문자열: 'call', 'reminder', ...
  Set<TaskPhase> get phases;                      // 03 §7.2 phase 목록
  Set<PendingActionKind> get pendingActionKinds;  // 03 §7.3 중 이 종류가 쓰는 것
  String statusLabel(TaskStatus status, {TaskPhase? phase});  // 쉬운 한국어 상태 문구
  Object? parseDetail(Map<String, dynamic> json);  // 종류별 상세(예: 통화 계획·대화 기록)
  IntakeParser? get intake;                       // 한 줄 부탁을 이 종류의 초안으로 바꿀 수 있으면
}

final class TaskKindCatalog {
  void register(TaskKindDescriptor kind);         // 같은 id 두 번이면 오류
  TaskKindDescriptor resolve(String? wireKind);   // 없으면 'call'(옛 기록 호환), 모르면 unknown 서술자
  Iterable<TaskKindDescriptor> get all;
}

// kolbi_ui — 화면 기여
abstract interface class TaskKindPresenter {
  String get kindId;
  IconData get icon;                              // 종류는 색이 아니라 아이콘 모양으로 구분(04 DOD-3)
  Widget buildRow(BuildContext c, KolbiTask t);   // 작업함·홈 행(CMP-10)
  Widget buildDetail(BuildContext c, KolbiTask t, TaskActions actions);  // SCR-T02
  Widget buildResult(BuildContext c, KolbiTask t, TaskActions actions);  // SCR-T05
  Widget? buildPlan(BuildContext c, Object draft, PlanActions actions);  // SCR-H04 변형(CMP-07)
}
```

- 셸은 시작할 때 `call` 서술자와 표시자를 등록한다. 작업함·홈·상세 화면은 작업의 `kind`로 표시자를 찾아 그리기만 한다.
- 모르는 종류(새 서버, 옛 앱)는 "이 앱에서 아직 볼 수 없는 작업이에요" 행과 빈 상태(CMP-29)로 보인다. 앱이 멈추지 않는다.
- `TaskActions`는 승인·취소·다시 걸기 같은 동작을 콜백으로 넘기는 묶음이다. 표시자는 Riverpod이나 라우터를 모른다(R-2). 앱은 Riverpod으로, 호스트 앱은 `KolbiClient`로 이 콜백을 채운다.

### 3.3 03 §7 작업 모델과의 대응

| 03 §7 | `kolbi_core` 표현 | 지금 코드 |
|---|---|---|
| `kind` | `KolbiTask.kind`(서술자 id) | 없음. 모든 작업이 통화 |
| 상태 10개(`planning` … `skipped`) | `TaskStatus` 확장. 옛 값은 대응표로 읽음(§3.4) | 9개(`call_models.dart:14`) |
| `phase` | `TaskPhase`(종류별 허용 목록은 서술자가 가짐) | 상태 안에 섞여 있음(`dialing`, `ringing`, `in_progress`) |
| `waiting_user` + `pendingAction.kind` | `PendingAction{kind, expiresAt, ...}` | `in_progress` 중 `approvals[]`의 `pending` 항목 |
| `TaskOutcome` | `CallOutcome`을 일반화. `unconfirmed`, `evidence`, `suggestedActions`는 선택 필드 | `CallOutcome`(`call_models.dart:147`) |
| `Routine` | 별도 모델(SPEC-ROUTINE-001) | 없음 |

### 3.4 서버 쪽 대응과 호환 규칙

| 항목 | 서버 변경 | 호환 규칙 |
|---|---|---|
| `kind` 필드 | `CallTask`에 `kind?: "call"` 추가. SPEC-SHELL-001은 읽기 쪽 기본값만 두었다. **개정(2026-11-29, SPEC-ROUTINE-001 OD-9)**: 서버 필드는 회차마다 작업이 생기는 SPEC(03 F-ROUT-04 반복 전화)으로 미룬다. SPEC-ROUTINE-001은 앱 등록부에만 `reminder`(`ReminderTaskKind`, 종 아이콘 행)를 등록했고 `CallTask`와 `/v1` 응답은 한 글자도 바뀌지 않았다 | 저장된 옛 작업과 응답에 `kind`가 없으면 `call`로 읽는다 |
| 상태 이름 | `/v1`의 9개 상태 문자열은 바꾸지 않는다 | 03 §7.5의 목표 상태(`awaiting_confirmation`, `running`+`phase`, `waiting_user`)는 **앱 쪽 해석 계층**에서 먼저 만든다. `in_progress` + `pending` 승인 = `waiting_user(decision)`처럼 읽는다 |
| `/platform/v1` | 목표 상태 이름을 공개 DTO에서 처음부터 쓴다 | `/v1`은 내부 API로 남고, 공개 계약만 새 이름을 쓴다(SDK 제안 §6 "서버 구조체를 그대로 공개하지 않는다") |
| 서버 전이 표 | 이번 계획에서 `stateMachine.ts`를 바꾸지 않는다 | 서버 상태 이름 전환은 Phase 0 SPEC(사용자별 저장소와 같이)에서 저장 형식 이관과 함께 한다 |

이 순서를 택한 이유: 상태 이름을 서버와 앱에서 한꺼번에 바꾸면 "서버·앱 동시 배포" 제약(03 §7.5 호환 행)과 저장 데이터 이관을 이번 계획이 떠안는다. 앱 해석 계층에서 먼저 목표 모델을 쓰면, 작업함 묶음(내 차례 = `waiting_user` + `awaiting_confirmation`)을 지금 서버로도 만들 수 있다.

### 3.5 작업함 묶음 규칙(SCR-T01)

> **개정(2026-11-26, 06 DR-6).** 작업함은 업무 탭과 기록 탭으로 나뉜다. 계산 함수는 하나로 두고 결과를 두 화면이 나눠 쓴다.
>
> | 화면 | 묶음 | 계산(아래 원래 표의 규칙) |
> |---|---|---|
> | 업무(SCR-T01) | 승인 요청 | 원래 "내 차례" |
> | 업무 | 진행 중 | 원래 "진행 중" |
> | 업무 | 반복 | 원래 "반복" |
> | 업무 | 개수 세 칸 | 진행 중 수 · 승인 대기 수(= 배지) · 오늘 끝난 수(`completed` 중 오늘 갱신) |
> | 기록(SCR-R01) | 날짜별 끝난 업무 | 원래 "끝남"을 최근 갱신일(아시아/서울)로 묶음. 결과 칩은 `completed` + 결과 상태(달성 → 완료, 확인 못 함 → 무채색 "? 확인 못 함"), `failed` → 실패, `canceled` → 무채색 "취소" |
> | 오늘(SCR-H01) | 확인이 필요해요 · 진행 중 | 업무의 승인 요청·진행 중과 같은 값 |
>
> 배지·오늘·업무의 승인 개수가 언제나 같도록 세 화면이 같은 함수를 쓴다(SHELL-001 REQ-008 유지).

| 묶음 | 지금 서버 값으로 계산 | 순서 |
|---|---|---|
| 내 차례 | `in_progress`·`dialing`·`ringing`이면서 `pending` 승인이 있음, 또는 `awaiting_approval` | 만료가 가까운 순 |
| 진행 중 | `planning`, `dialing`, `ringing`, `in_progress`(대기 승인 없음), `summarizing` | 최근 갱신 순 |
| 끝남 | `completed`, `failed`, `canceled` | 최근 순, 새 결과 점 |
| 반복 | `Routine` 목록(`GET /v1/routines`, SPEC-ROUTINE-001에서 구현. 목록이 오기 전·실패·옛 서버면 안내 한 줄) | 다음 알림 시각 순, 멈춘 것 뒤(`kolbi_core` `routineGroupOrder`) |

작업함 배지 = 내 차례 개수(04 §6.1). 이 계산은 순수 함수로 `kolbi_core`에 두어 앱과 SDK가 같이 쓴다.

### 3.6 업무 실행 단계 계산(SCR-T02, 2026-11-26 추가)

업무 실행 화면의 6단계(06 DR-5, 04 CMP-34)는 서버를 바꾸지 않고 지금 작업 상태에서 계산한다. `kolbi_core`의 순수 함수 `taskSteps(task)`가 단계 목록과 각 단계 상태(끝남 / 지금 / 대기 / 실패 / 건너뜀)를 돌려준다.

| 단계 | 끝남 조건 | 지금 조건 | 설명 줄 출처 |
|---|---|---|---|
| 1 요청 이해 | 작업이 만들어짐(계획 확인을 지남) | `planning` | 계획의 부탁 요약(일시·인원) |
| 2 연락처 확인 | 계획에 전화번호가 있음 | (번호 확인 중인 상태는 지금 없음, 1과 함께 끝남) | 상대 이름 + 번호 |
| 3 가능 여부 확인 | 통화가 끝남(`summarizing` 이후) 또는 승인 요청이 옴 | `dialing`·`ringing`·`in_progress`(대기 승인 없음) | 최근 대화 한 줄 또는 단계 이름("전화 거는 중") |
| 4 내 승인 | 승인에 답함 | 통화 중 `pending` 승인이 있음 | 승인 질문. 통화 끝까지 승인이 없었으면 **건너뜀**("확인할 일이 없었어요") |
| 5 확정 | `completed` | `summarizing` | 결과 첫 줄 |
| 6 결과 보고 | `completed`이고 결과가 있음 | — | "결과를 정리했어요" |

- `failed`: 실패 시점의 "지금" 단계를 실패로 표시하고 이유(결과 사유)를 쓴다. 뒤 단계는 대기로 남긴다.
- `canceled`: 지금 단계를 무채색 "취소"로, 뒤 단계는 숨긴다.
- `awaiting_approval`은 **통화 전 계획 승인 대기**다(`server/src/domain/stateMachine.ts:4`에서 `planning` 다음 상태, 앱 `call_models.dart:44`에서 진행 중으로 치지 않음). 이 상태에서는 단계 1·2를 끝남, 단계 3을 대기로 두고, 승인 카드 자리에 계획 시작 승인("이대로 진행할까요?")을 보인다. 단계 4 "내 승인"은 통화 중 `pending` 승인만 뜻한다.
- 웹 작업·A2A 같은 다른 종류는 `TaskKindDescriptor`가 자기 단계 목록을 돌려주도록 서술자에 `steps(task)`를 더한다. 이번 계획에서는 `call`만 구현한다.

---

## 4. 서버 모듈

### 4.1 유지하는 것

모듈형 단일 서버, `container.ts` 단일 조립, `CallService`가 상태·저장·승인·요약의 주인이라는 규칙, `/v1` 계약을 유지한다. 마이크로서비스로 나누지 않는다(SDK 제안 §3).

### 4.2 더하는 모듈

```
server/src/
├── auth/        Authenticator 포트, Principal, StaticTokenAuthenticator(API_TOKEN), 계정·로그인·탈퇴·번호 확인(SPEC-AUTH-001, §4.16)
├── places/      PlaceSearchProvider 포트, SimulatedPlaceSearch, KakaoLocalPlaceSearch(어댑터), 응답 정규화
├── routines/    Routine 도메인, 다음 실행 시각 계산, RoutineService, 저장소 포트
├── channels/    TaskChannel 포트, PhoneChannel(기존 CallProvider 경로), A2AChannel, ChannelRouter
├── hub/         HubClient 포트, FakeHub(테스트·개발), 계약 테스트 모음, Agent Card 생성
└── platform/    /platform/v1 공개 라우트, DTO 매퍼, capabilities, sdk-sessions(sandbox)
```

| 모듈 | 의존해도 되는 것 | 의존하면 안 되는 것 |
|---|---|---|
| `auth` | `domain` | `services`, `providers`, `http` |
| `places` | `domain`(번호 검사 `checkTargetNumber`) | `store`(검색 결과 저장 금지), `brain` |
| `routines` | `domain`, `store` 포트 | `providers` |
| `channels` | `providers/types.ts`, `hub` 포트, `domain` | `brain`, 구체 제공자(조립은 `container.ts`) |
| `hub` | `domain`, `auth`의 토큰 획득 포트 | `services`, `providers` |
| `platform` | `services`, `auth`, `domain` | 구체 제공자, `store` 직접 접근 |

이 규칙은 `architecture.test.ts`에 같은 방식(소스 글자 대조)으로 더한다.

### 4.3 장소 검색 — `PlaceSearchProvider`

**구현(SPEC-PLACE-001, 2026-11-28).** 계획 때 모양(아래)과 달리, 제공자는 번호 원문을 담은 `ProviderPlace`만 돌려주고 번호 판정(`checkTargetNumber` → `phoneCheck`)은 `placeSearch.ts`의 `createPlaceSearch` 한 곳에서 한다(두 제공자가 같은 규칙을 지나게). 실제 이름은 `server/src/places/types.ts`다.

```ts
export interface PlaceSearchProvider {          // 구현
  readonly name: "kakao" | "simulated";
  search(query: PlaceQuery, signal: AbortSignal): Promise<ProviderPlace[]>;
}
export interface PlaceQuery { keyword: string; near?: { lat: number; lng: number }; radiusM: number; limit: number }
// ProviderPlace{providerPlaceId, name, category, address, distanceM, phone}             번호 원문, 판정 전
// PlaceCandidate{id, name, category, address, distanceM, phone, phoneNumber, phoneCheck}  응답 후보
```

- 구현된 동작: `POST /v1/places/search`(`{query, near?}` → `{source, places}`, 최대 5곳, `near`가 있으면 반경 2,000m 거리순, 없으면 정확도순), `Cache-Control: no-store`. 서버는 `near` 좌표를 소수 셋째 자리(약 100m)로 반올림한 뒤에만 카카오로 넘긴다. 시간 제한은 `AbortController` + 주입 가능한 `timeoutMs`(기본 5초). 제공자 호출·정규화의 모든 예외는 원인 없는 `PlaceSearchError`로 감싸고, 오류 처리기가 이를 `request.log.error`보다 먼저 잡아 종류·상태만 경고로 남긴 뒤 502로 바꾼다. 그래서 검색어·결과가 로그나 응답에 새지 않는다.
- 카카오 필드는 공식 문서로 확인했다("검증 필요" 해소, SPEC-PLACE-001 `research.md` R1): `GET https://dapi.kakao.com/v2/local/search/keyword.json`, `Authorization: KakaoAK ${REST_API_KEY}`, `size` 1~15, `radius` 0~20,000, `sort` accuracy/distance(`x`·`y` 필요), `documents[]` 필드 12개(`distance`는 좌표를 줄 때만). 오류·쿼터 초과 응답 형식은 아직 확인하지 않아 상태 코드만 보고 502로 묶는다(401 키 오류와 403 콘솔의 로컬 API 사용 설정 꺼짐은 어댑터 경고 로그의 `status`로 구분).
- 조립(OD-2): 키 `KAKAO_REST_API_KEY`(서버 환경 변수만)가 있으면 카카오, 키가 없고 조립된 통화 제공자가 시뮬레이션이면 연습용 후보, 키가 없고 실제 통화(`kat`)면 장소 검색을 끄고 503 `place_search_unavailable`. 연습용 번호에 실제로 거는 일을 막기 위함이다.
- 접수와의 관계(SPEC-PLACE-001 0.2.0, 소유자 화면 검토 뒤 OD-7 개정): `/v1/intake` 응답에 선택 키 `placeQuery`(장소 이름·분류만)가 더해졌다. `OpenAiBrain`은 LLM이 뽑은 값을 관대한 스키마로 읽고, 휴리스틱 두뇌·LLM 실패 대체에서는 `CallService`가 결정적 규칙 `domain/placeQuery.ts`로 채운다. 어느 경우든 번호 지움·`근처` 빼기·30자 정리를 지난다. `placeQuery`도 응답에만 실리고 로그·저장소에 남지 않는다. 앱은 키가 없는 옛 서버에서도 대체 규칙으로 동작한다. 실제 LLM이 내는 값의 품질은 실제 호출로 아직 확인하지 않았다.
- 구조 규칙(`architecture.test.ts`): `places/`는 상태를 갖지 않고 `store`·`brain`·`services`를 가져오지 않으며, `http`는 구체 장소 제공자를 모르고, 장소 제공자 데이터에 `any`를 쓰지 않는다.

계획 때 모양(2026-11-26, 참고용):

```ts
export interface PlaceSearchProvider {
  readonly name: "simulated" | "kakao";
  search(query: PlaceQuery, signal: AbortSignal): Promise<PlaceCandidate[]>;
}
export interface PlaceQuery { keyword: string; near?: { lat: number; lng: number }; radiusM?: number; limit: number }
export interface PlaceCandidate {
  providerPlaceId: string; name: string; category?: string; address?: string;
  distanceM?: number; phone?: string; phoneCheck: "ok" | "invalid" | "blocked" | "missing";
}
```

- 새 내부 경로 `POST /v1/places/search`(더하기만 함). 응답은 그대로 앱에 넘기고 서버는 캐시·저장하지 않는다(03 §8.1). 로그에도 결과 내용을 남기지 않는다.
- 후보의 전화번호는 `checkTargetNumber`를 지나 `phoneCheck`로 표시한다(03 F-PLACE-01, EPIC D2). 발신 직전 재검사 규칙은 그대로.
- 제공자 선택은 `container.ts`: 카카오 키가 있으면 `KakaoLocalPlaceSearch`, 없으면 `SimulatedPlaceSearch`(OD-K3). 카카오 API의 정확한 요청·응답 필드는 구현 전에 공식 문서로 확인한다(검증 필요).
- 사용자가 고르고 통화한 상대는 지금처럼 작업 기록(`CallTask.targetName`, `phoneNumber`)으로만 남는다(OD-5).

### 4.4 반복 — `routines`

**구현(SPEC-ROUTINE-001, 2026-11-29).** 실제 모양은 `server/src/routines/types.ts`다.

- `Routine{id, kind: "reminder", title(1~40자), schedule{freq: daily|weekly|monthly, time "HH:mm", weekdays?(1~7, 정렬·중복 제거), dayOfMonth?(1~31), tz: "Asia/Seoul"}, openUrl: string | null, enabled, createdAt, updatedAt, version}`. 계획 때 모양에 `updatedAt`이 더해졌고 `openUrl`은 빈 값이면 `null`이다.
- 경로 여섯: `GET /v1/routines` → `{routines}`, `POST /v1/routines`(201), `POST /v1/routines/:id`(고치기), `POST /v1/routines/:id/pause`, `POST /v1/routines/:id/resume`, `DELETE /v1/routines/:id`(204). CORS 허용 메서드와 앱 `ApiClient`가 `GET`·`POST`·`DELETE`뿐이라 고치기·멈추기도 `POST`다. `AppDeps.routines`가 없으면 경로를 등록하지 않아 404이고, 앱은 그때 옛 서버로 보고 안내 한 줄만 보인다.
- 한도: 10개(멈춘 것 포함, OD-11). 11번째는 409 `routine_limit`. 없는 id는 404 `routine_not_found`. 오류 문구는 고정이며 입력 값을 되풀이하지 않는다.
- 저장: 작업 파일과 따로 `routines.json`(기본은 `DATA_FILE`과 같은 폴더, `ROUTINES_FILE`로 바꿈). `loadConfig`가 실제 경로를 한 번 계산하고 `DATA_FILE`과 같으면 기동을 거절한다. 바뀔 때마다 바로 쓰고(임시 파일 + `rename`), 변경 연산은 Promise 사슬 하나로 직렬화하며, 저장이 성공한 뒤에만 메모리를 바꾸고 이벤트를 발행한다. 실패하면 500 `routine_save_failed`. `store/taskStore.ts`와 종료 절차는 바뀌지 않았다.
- 실시간: `routine.updated`(반복 전체 값)와 `routine.deleted`(`routineId`). 연결 때 스냅숏은 그대로 작업만 담고, 앱은 다시 이어질 때 목록을 새로 읽는다(OD-10). 옛 앱은 모르는 이벤트를 버린다(`CallsRepository.parseEvent`의 `_ => null`, 시험으로 고정). 기존 `/v1` 응답과 스냅숏이 바뀌지 않음은 `server/src/http/routines.test.ts`가 고정한다.
- 서버는 알림 시각을 계산하지 않는다. 다음 알림 시각(서울 고정, 짧은 달은 말일)과 예약 계획은 앱 `kolbi_core`의 순수 함수이고, 알림은 기기 로컬 알림이다(푸시 기반은 Phase 0). 서버 스케줄러가 회차 작업을 만드는 일(03 F-ROUT-04 반복 전화)은 후속이다.
- 구조 규칙(`architecture.test.ts`): `routines/`는 `providers`·`brain`·`services`·`places`를 가져오지 않고, `http`는 구체 반복 저장소를 모르며, 반복 데이터에 `any`를 쓰지 않는다. 위 §4.2 표의 "`store` 포트"는 작업 저장소가 아니라 반복 모듈 안의 `RoutineStore` 포트로 구현되었다.

### 4.5 실행 채널 — `TaskChannel`

전화 제공자 위에 "이 작업을 어떤 길로 실행하는가"를 한 층 둔다.

```ts
export type ChannelId = "phone" | "a2a";
export interface ChannelRoute { channel: ChannelId; reason: string; agent?: AgentRef }
export interface TaskChannel {
  readonly id: ChannelId;
  /** Starts execution. Resolves once started, like CallProvider.start. */
  start(run: ChannelRun): Promise<void>;
  stop(taskId: string): Promise<void>;
}
/** What a channel can report back. CallService still owns state, persistence and approvals. */
export interface ChannelRun {
  readonly task: () => CallTask;
  readonly signal: AbortSignal;
  reportPhase(phase: string): void;
  appendMessage(speaker: Speaker, text: string): void;
  requestApproval(question: string): Promise<ApprovalDecision>;
  attachArtifact(artifact: TaskArtifact): void;
  end(options?: { error?: string; fallback?: "phone" }): void;
}
```

- `PhoneChannel`은 지금의 `CallProvider`·`CallSession` 경로를 감싼다. 이 감싸기는 동작을 바꾸지 않아야 하며, 기존 `callService.test.ts`가 그대로 통과하는 것이 기준이다.
- `ChannelRouter`는 계획 단계에서 경로를 정한다: `HubClient.lookupRoute(target)`가 인바운드 에이전트를 돌려주고 허브 기능이 켜져 있으면 `a2a`, 아니면 `phone`. 정한 경로는 작업의 계획에 기록되어 계획 카드에 보인다(사용자가 [이대로 시작]으로 승인하는 대상에 포함).
- 허브 기능은 설정 플래그(`HUB_ENABLED`, 기본 꺼짐)로 연다. 꺼져 있으면 경로 조회도 하지 않는다.

### 4.6 모델 계층과 서버 고도화 1단계 — SPEC-SRV-001

**구현(SPEC-SRV-001, 2026-12-02).** `/v1`의 기존 경로·필드는 그대로이고 모든 변경은 더하기다. 새 패키지는 없다(세 제공자 모두 전역 `fetch`, `server/package.json`에는 `eval` 스크립트 줄만 더함). 통화 모델은 지금처럼 OpenAI 실시간 모델이다.

- **모델 계층**(`server/src/brain/models/`): 글 작업 다섯 `intake`·`plan`·`summarize`·`entities`·`relevance`(이름이 곧 로그 `op`, `AI_ROUTE_<TASK>` 접미사, 평가 `--task` 값). 제공자 셋 `OpenAiTextModel`(`chat/completions`, `Authorization: Bearer`)·`AnthropicTextModel`(`/v1/messages`, `x-api-key`, `anthropic-version` 고정값)·`GeminiTextModel`(`generateContent`, `x-goog-api-key` 머리, `?key=` 쿼리는 쓰지 않음)가 `TextModel.completeJson` 하나로 같은 모양이 된다. `ModelRouter`가 작업의 제공자를 차례로 부르고, 실패는 `timeout`·`http_status`·`invalid_json`·`schema_mismatch`·`empty_content`·`network` 종류만 로그에 남긴다(요청·응답 글과 키는 남기지 않음). 시도마다 제한 시간과 작업 전체 예산이 있고(`routes.ts` `TASK_TIMEOUTS`, 예: 해석 첫 시도 9초·전체 15초, 관련성 전체 3초), 제공자가 하나면 옛 제한 시간 그대로다. `AiBrain`이 라우터 위의 `CallBrain`이며, 모든 제공자가 실패하면 규칙 해석기(`HeuristicBrain`)로 내려간다. 경로가 하나도 없으면(키 없음) 조립이 처음부터 규칙 해석기를 쓴다. `OpenAiBrain`은 옛 이름을 지키는 겉면이다.
- **경로 설정**(`config.ts`, `routes.ts`): `AI_ROUTE_<TASK>` = `provider:model,provider:model`(provider는 `openai`·`anthropic`·`gemini`). 비어 있으면 `openai:${OPENAI_MODEL}`(OD-2 (A), 작업별 기본 모델은 `--live` 평가 뒤 소유자가 정함). 키가 없는 제공자는 경로에서 빠지고, 꼴이 틀린 값은 서버 시작을 멈추며 오류 문구는 키 이름만 말한다. 작업 전체 예산은 `AI_TIMEOUT_<TASK>_MS`로 바꾼다. `/v1/config`의 `intakeRoute`가 해석 경로(`provider:model` 목록)를 알려 주고, `brain`은 옛 뜻("AI가 해석함"이면 `openai`)을 지킨다. 실제 통화(`kat`)는 지금처럼 `OPENAI_API_KEY`가 있어야 한다.
- **중복 없는 생성**(`domain/idempotency.ts`, `http/app.ts`): `POST /v1/tasks`의 선택 머리 `Idempotency-Key`(보이는 ASCII 1~128자). 검사 차례는 종료 중 503 → 키 꼴 400 `invalid_idempotency_key` → 본문 400 → 같은 키 → 201. 같은 키·같은 본문이면 처음 업무를 200과 `idempotent-replayed: true`로 다시 주고, 같은 키·다른 본문이면 422 `idempotency_key_reused`다. 본문 지문은 zod 정리 뒤 키 정렬 JSON의 SHA-256이다. 키와 지문은 업무에 내부 필드로 저장되어 재시작 뒤에도 24시간(OD-5 (A)) 지키며 응답에는 나가지 않는다. 키 찾기와 만들기는 `await` 없는 한 동기 구간이고, 자동 시작은 저장을 끝까지 쓴 뒤에 건다. KAT 시작 요청의 `Idempotency-Key`는 `task.id`다. 앱은 `features`에 `idempotency`가 있을 때만 새 키를 붙이고, 네트워크 오류면 같은 요청 객체를 한 번만 다시 보낸다(`chat_call_start.dart` `createWithOneResend`). 그래도 실패하면 지금처럼 "전화가 걸렸을 수도 있어요"를 말하고 세 번째로 보내지 않는다.
- **통화 지시와 조건**: 통화 에이전트 지시문에 `# Today` 줄(서울 날짜·요일·시각, `domain/seoulTime.ts`)이 붙고, 조건은 업무의 `conditions: string[]`로 따로 저장되어 계획 입력과 지시문에 실린다. 옛 서버를 위해 앱은 여전히 `goal + "\n조건: …"`도 보내고, 새 서버는 그 꼬리가 `conditions`와 같을 때만 떼어 낸다. 자동 시작 업무는 빠른 계획(OD-4 (A))으로 건다: 규칙 계획을 바로 넣어 저장 뒤 걸고, AI 계획은 뒤에서 만들어 통화 지시문을 만들기 전일 때만 바꿔 넣는다.
- **해석 새 필드**(`/v1/intake`): `targetKind`(`business`·`person`·`unknown`), `placeQuerySource`(`llm`·`rule`·`null`), `nearby`, `callAt`(서버가 확인한 ISO 시각 또는 `null`), `callAtRequested`(읽지 못했어도 걸 시각을 말했으면 참), `entities`. AI 해석이면 장소 검색어는 모델 값만 쓰고, 문장 규칙 `placeQueryFor`는 규칙 해석 경로에서만 쓴다(`callService.ts:357`). 앱은 `intake_target` 기능이 있을 때만 갈래를 탄다: 걸 시각이 있으면 어떤 경로로도 자동으로 걸지 않고 "정한 시각에 거는 전화는 아직 못 해요…"를 말한 뒤 확인 카드나 자동 고르기 없는 장소 후보를 보이고, 사람 상대인데 번호가 없으면 장소를 찾지 않고 번호를 묻는 확인 카드(`focusNumber`)를 연다.
- **장소 관련성**: `POST /v1/places/search`에 선택 `judgeFirst`. 관련성 경로가 있으면 서버가 첫 걸 수 있는 곳의 이름·분류·주소만 모델에 보내 `firstRelevance`(`relevant`·`not_relevant`·`unknown`, 실패는 `unknown`)를 붙인다. 앱 `autoPickFor`의 지역 낱말·업종 줄기 규칙은 지웠고 이 값과 해석 필드를 쓴다. 옛 서버면 자동으로 고르지 않고 목록을 보인다.
- **승인 세부**: 통화 모델의 `request_user_approval` 도구 인자에 `kind`(`payment`·`fee`·`contract`·`booking_confirm`·`personal_info`·`other`)·`amountWon`·`options`가 더해졌다. 서버(`domain/approvalDetails.ts`)가 필드마다 따로 관대하게 검사해, 금액은 질문 글에 그 금액이 원 단위로 보일 때만(1억 원 미만), 선택지는 3개·30자까지 남긴다. 앱 승인 카드의 금액 칩은 `amountWon`으로만 만들고(옛 금액 읽기 `approvalAmountFor`는 지움), 돈 종류(`payment`·`fee`·`contract`)와 앱이 모르는 승인 종류는 말·글 "승인"을 받지 않고 버튼으로만 결정하며, "돈이 걸린 승인은 [승인] 버튼으로 확정해 주세요"로 답한다(OD-1 (B)). 시뮬레이터 예약 시나리오는 `payment`·10,000원을 낸다.
- **개체 구간**(`domain/entities.ts`): `EntitySpan{kind: phone|time|amount, start, end, value}`. 전화번호 구간은 규칙으로(`phoneSpans`, 모델이 번호를 지어내지 못하게) 찾고, 시각·금액은 모델이 말한 낱말(`Mention`)을 서버가 글에서 찾아 위치를 정한다. 해석 글(`/v1/intake` `entities`, 규칙 해석이어도 전화번호 구간은 붙음), AI가 만든 결과 요약(`outcome.entities`), 통화 글 줄(`entities` 경로가 있을 때 요약 뒤 한 번 부름, 실패하면 구간 없음)에 붙는다. 앱 `chatEntitySourceProvider`가 업무와 해석 응답의 구간만 칩으로 넘기고(해석 구간은 화면 메모리에만, 저장하지 않음), 글에서 직접 찾지 않는다. 사용자 말풍선의 칩은 말풍선 글자색과 밑줄의 글 안 칩이다(웹 검토 수정 `a0db2fb`, 누를 곳은 글자 높이, 도우미 말풍선 칩은 48px).
- **실패 이유**: `failed` 업무에만 `failureCode`(`busy`·`no_answer`·`rejected`·`dial_failed`·`media_failed`·`ai_failed`·`no_conversation`·`interrupted`), 기존 `error` 문장은 그대로. KAT 상태 알림의 순서로 통화 중·안 받음·미디어 문제를 가르고, 받지 않은 `completed`+미디어 없음은 터널 단서를 남긴 `dial_failed` 문장이다. 시뮬레이터는 끝 번호 `0486`·`0487`·`0488`로 `busy`·`no_answer`·`rejected`를 낸다. 앱은 업무 카드 결과 아래 이유 줄을 보이고(`failureReasonText`, 모르는 값은 "전화를 마치지 못했어요"), 코드가 없으면 줄이 없다.
- **`/v1/config` `mode`·`features`**: `mode`는 `live`(실제 통화)·`practice`. `features`는 `idempotency`·`task_conditions`·`intake_target`·`approval_details`·`failure_code`가 늘 있고, `entities`·`place_relevance`는 그 작업의 경로가 있을 때만 있다. 앱은 목록에 있는 것만 켜고, 연습 서버 판정도 `mode`를 먼저 본다.
- **평가**(`server/eval/`, `brain/models/eval.ts`·`evalCli.ts`): 작업마다 기대값 파일(`fixtures/*.jsonl`)과 기록된 응답(`recorded/synthetic/`). `npm --prefix server run eval -- --offline`은 네트워크 없이 작업별 맞은 수·필드별 틀린 수와 `callAt` 오탐·놓침을 따로 적는다. `--live --task <task> --route <provider:model,…>`는 소유자가 환경의 키로 실제 제공자를 부르고 응답을 `recorded/<provider>-<model>/`에 저장한다(키 값과 요청 원문은 출력·파일에 없음).
- **지운 직접 규칙**(12 §1.2 표의 SRV-001 행): 앱 금액 읽기, 자동 고르기의 지역 낱말·관련성 규칙, AI 해석 때의 서버 문장 규칙 장소 검색어. 남긴 대체 경로는 규칙 해석기(모든 제공자 실패·키 없음·시험)와 옛 서버용 앱 문장 규칙 검색어(`place_intent.dart`)뿐이다.
- **알려진 한계**(병합 뒤 실제 통화에서 확인): KAT가 받은 전화에 `answered`/`in-progress` 알림을 보내는지, 미디어 소켓 시점, `task.id`로 하는 KAT 중복 차단, 받지 않은 통화에 보이는 터널 문장, `--live` 평가 전이라 `callAt` 오탐률과 작업별 기본 모델은 모름. 앱이 `/v1/config`를 아직 모를 때도 `judgeFirst`를 보내 실제 통화 서버에서 판단 호출이 하나 더 생길 수 있다(3초 이하). 커버리지는 재지 않았다.

### 4.7 예약 전화와 사람 상대 — SPEC-SCHED-001

**구현(SPEC-SCHED-001, 2026-12-02).** 걸 시각이 있는 부탁은 확인 뒤 서버에 `scheduled` 업무로 남고, 서버의 예약 실행기가 그 시각(서울 시각으로 보임)에 지금의 자동 시작 경로로 건다(OD-1 (A)). 번호 없는 사람 상대는 기기 연락처에서 찾고, 찾을 수 없으면 지금처럼 번호를 묻는다. `/v1`의 기존 경로·필드는 그대로이고 모든 변경은 더하기다. 새 의존은 앱의 `flutter_contacts` 2.6.0 하나다(서버 패키지 변경 없음).

- **상태와 전이**(`domain/types.ts`, `domain/stateMachine.ts`): 새 상태 `scheduled`(→ `planning`·`failed`·`canceled`). 예약 분기에서만 쓰는 전이 셋 `planning → scheduled`·`awaiting_approval → scheduled`·`awaiting_approval → failed`를 더했고, `CallService`는 `callAt`을 확인한 뒤에만 이 전이를 탄다. 업무에 `callAt`(만들 때의 원문 그대로)·`targetKind`가 저장된다. `failureCode`에 `missed`(늦은 창이 지남)와 `schedule_blocked`(거는 시각에 시작하지 못함, `error`에 이유 문장)를 더했다.
- **만들기**(`POST /v1/tasks`의 선택 `callAt`, `domain/schedule.ts` `validCallAt`): 오프셋이 있는 ISO 시각이어야 하고, 그 오프셋으로 달력을 다시 세워 같은 날짜·시각이 나와야 하며(없는 날짜 거절), 지금부터 1분~30일 안이어야 한다(OD-4). 틀리면 400 `invalid_call_at`, 걸지 않은 예약이 20개면 429 `too_many_scheduled`. 이 검사는 번호 검사 뒤, `Idempotency-Key` 찾기와 같은 동기 구간 안(`create`)에서 주입 시계로 한다. `callAt`이 있으면 `autoStart`와 상관없이 `autoStart: true`인 `scheduled` 업무가 되고 계획은 만들지 않는다. 예약 만들기·취소·시간 바꾸기 뒤에는 저장 파일을 끝까지 쓴 뒤(`flushStore`) 응답한다.
- **예약 실행기**(`services/scheduler.ts` `ScheduleRunner`): Node 타이머는 30일을 기다릴 수 없어 15초마다(`SCHEDULER_TICK_MS`) 확인한다. 시작하자마자 한 번 보고(재시작이 늦은 창 안이면 그대로 건다), 앞 확인이 돌고 있으면 이번 확인은 바로 끝난다. 업무마다 `CallService.fireScheduled`가 id로 다시 읽고 판단부터 `planning` 전이까지를 `await` 없는 한 동기 구간에서 한다(취소·시간 바꾸기·다음 확인과 겹치지 않게). 로그는 `{taskId, event, lateMs, code?}`만이고 이름·번호·시각은 남기지 않는다(`event`: `fire`·`missed`·`deferred_concurrency`·`blocked`).
- **늦은 창**(`dueDecision`, OD-2): 시각이 지나고 10분(`SCHEDULE_LATE_WINDOW_MS`) 안이면 건다(경계 포함). 넘으면 `failed`·`missed`·"정한 시각에 걸지 못했어요".
- **자리와 `starting` 집합**: 통화 중 업무 수 + 이 프로세스에서 발신 전인 예약 업무(`starting`)가 `MAX_CONCURRENT_CALLS`면 이번에는 걸지 않고 늦은 창 안에서 다시 본다(OD-10). 오래 남은 `awaiting_approval`·`autoStartBlocked`·재시작 전 업무는 세지 않는다. `starting`은 업무가 발신하거나 끝나거나 막히거나 `scheduled`로 돌아가는 전이에서 비워진다. 하루 한도(`MAX_CALLS_PER_DAY`, 주입 시계 기준 지난 24시간)는 넘으면 바로 `schedule_blocked`다.
- **거는 시각의 시작 실패**(`failSchedule`, OD-10 (A)): 계획 뒤 자리를 빼앗김, 막힌 번호, 저장 실패 같은 자동 시작 실패는 예약에서 온 업무를 `awaiting_approval`에 남기지 않고 `failed`·`schedule_blocked`와 이유 문장("다른 통화가 이어지고 있어 정한 시각에 걸지 못했어요" 등)으로 끝낸다. 종료 중 503이면 `scheduled`로 되돌린다(`returnToSchedule`). `callAt` 없는 자동 시작은 지금처럼 `awaiting_approval`+`autoStartBlocked`다.
- **시간 바꾸기와 취소**: `POST /v1/tasks/:id/reschedule` `{callAt}`(REQ-009). `scheduled`가 아니면 409 `invalid_state`, 시각이 틀리면 400 `invalid_call_at`, 같은 값 두 번은 같은 결과다. 취소는 기존 `POST /v1/tasks/:id/cancel`이 `scheduled`도 받는다.
- **재시작과 종료**: 재시작 복구는 `scheduled`를 건드리지 않고, 발신 전(`startedAt` 없음)에 `planning`·`awaiting_approval`에 있던 예약 업무는 `scheduled`로 되돌린다. 실행기는 `listen()`과 복구 뒤에 시작하고, 종료의 첫 단계(단계 0)에서 멈춘다. 시작 로그는 `{"scheduler":"on"|"off","scheduledTasks":N}`(개수만).
- **`SCHEDULER_ENABLED`**(기본 `true`): `false`면 실행기를 켜지 않는다. 예약은 받고 취소·시간 바꾸기도 되지만 걸지 않으며, `/v1/config` `features`에 `scheduled_calls`가 빠진다. 앱은 `scheduled_calls`가 있을 때만 예약 모드를 쓴다.
- **한 `DATA_FILE`에 서버 하나**: 업무 저장소에 파일 잠금이 없어 같은 파일을 쓰는 서버 둘은 같은 예약을 둘 다 건다(`scheduler.ts` `@MX:WARN`). 확인용 서버는 각자 `DATA_FILE`을 쓴다.
- **`contactQueries`**(`/v1/intake`, `domain/intake.ts` `contactQueriesFor`): 사람 상대일 때 서버 AI가 기기 연락처에서 찾을 이름을 낸다(예: "엄마" → "엄마", "어머니"). 한 규칙으로 다듬는다: `targetKind`가 `person`일 때만, 1~20자, 숫자 3개 미만, 번호 가림 표시 없음, 앞 4개. 남는 것이 없으면 `[targetName]` 또는 `[]`. 평가 세트에 `contactQueries` 행이 있다(`contactQueries first`). 서버는 연락처를 보지 않는다.
- **사람 상대 통화**(`brain/prompts.ts`, OD-8 (A)): `targetKind`가 `person`이면 첫 말이 "안녕하세요, {요청자}님 부탁으로 전화드린 AI 비서예요."이고, 지시문에 "# Who this is" 절(말 전하기만, 예약·결제·정보 모으기 없음)이 붙는다. 업체·모름 지시문은 바이트 그대로다. 녹음 안내는 하지 않는다.
- **앱 예약 모드**: 해석에 걸 시각 신호가 있고 서버가 `scheduled_calls`를 알리면, 확인 카드가 예약 모드("이렇게 예약할게요", [예약하기]·[지금 걸기], 시간 시트)로 열리고 시각은 서버 `callAt`만 쓴다(앱은 글에서 시각을 찾지 않음). 22~07시(서울)는 안내 줄만 보이고 막지 않는다(OD-5). 옛 서버면 SRV-001의 "정한 시각에 거는 전화는 아직 못 해요…"가 그대로다. 대화 업무 카드는 "예약됨 · {시각}에 걸 예정"과 [시간 바꾸기]·[취소], 업무 탭은 "예정" 묶음(이른 시각 순, 진행 중으로 세지 않음), 상세는 [예약 취소]. 표시 시각은 `kolbi_core` `seoul_time.dart`(`scheduledLabel`, 서울 고정). 대화에서 만드는 모든 업무는 지금처럼 `chat_call_start.dart` 한 곳을 지난다.
- **연락처 어댑터와 개인정보**(`app/lib/features/assistant/contacts/`): `ContactsPort`(포트)와 `PlatformContacts`(어댑터, `flutter_contacts`를 import하는 유일한 파일, 구조 시험이 지킴). 권한은 기존 `permission_handler`로, 앱의 허락 시트("연락처는 이 기기 안에서만 찾아요. 고른 번호만 전화에 써요", [허락하기]·[번호 직접 입력]) 뒤에만 OS 창을 띄운다. 읽은 연락처는 맞추는 동안 메모리에만 있고 저장·로그·전송하지 않으며, 고른 번호 하나만 업무 만들기 요청에 실린다. 맞추기는 `kolbi_core` `matchContacts`의 얕은 비교(공백 빼고 소문자, 같음 먼저 그다음 포함, 번호마다 하나, 많아야 5명, 010 번호 먼저)이고 낱말표·편집 거리·초성 검색은 두지 않는다(12 §1.2). 하나면 "연락처에서 {이름}을(를) 찾았어요"로 카드를 채우고, 여럿이면 고르기 카드, 없음·거부·웹(`unsupported`)이면 번호를 묻는다. 권한 문구는 iOS `NSContactsUsageDescription`, Android `READ_CONTACTS`.
- **예약 알림과 id 범위**(`kolbi_core` `alarm_plan.dart`, `app/lib/shell/scheduled_call_alarms.dart`): 거는 시각에 정보 알림 하나("콜비가 {이름}에게 전화를 걸 시각이에요", 이름의 숫자는 가림)를 기기에 건다(OD-3). 이른 8개만, id는 10000부터(`callNoticeFirstId`). 반복 알림(ROUTINE-001)은 10000 아래에 두고 상한을 60개에서 56개로 줄였다(iOS 64개 한도). 반복 맞추기와 따로 돌고, 각자 자기 id 범위만 바꾼다(`replaceCallNotices`). 알림 권한은 묻지 않고, 없으면 걸지 않는다. 업무 목록(읽기·실시간·앱 시작·복귀)이 바뀔 때 맞춘다.
- **알려진 한계**(병합 뒤 소유자 확인): 실기기 연락처 권한·찾기와 실제 OS 알림은 확인하지 않았다. 키 없는 연습 서버의 규칙 해석기는 `callAt`을 내지 않는다. 병합 뒤 소유자 서버에 새 서버·앱을 붙이면 예약이 정한 시각에 실제로 걸린다(멈추려면 `SCHEDULER_ENABLED=false`). 옛 앱은 `scheduled`를 실패처럼 읽는다(OD-9). 예약 모드의 말 "예약해"는 명령이 아니다(버튼만).

### 4.8 연결 서비스 1단계 — SPEC-INTG-001

**구현(SPEC-INTG-001, 2026-12-03).** 기기 연결(연락처·캘린더·위치·지도, 메일은 안내만)과 Google 캘린더를 한 연결 화면에서 관리하고, 첫 쓰임 셋(통화 결과의 [캘린더에 추가], 장소의 [지도에서 보기], 업체 통화에 바쁜 시간 전달)을 열었다. Gmail 읽기·Outlook 메일·캘린더는 SPEC-INTG-002다(OD-1 (A), §4.15에서 구현). 아래는 INTG-001 때의 모양이며 INTG-002가 바꾼 곳은 따로 적었다. 서버 변경은 `POST /v1/tasks`의 선택 필드 `busyTimes`와 통화 지시문 칸 하나로, 모두 더하기다. 새 의존은 앱의 `device_calendar_plus` 0.12.0·`google_sign_in` 7.2.0 둘이다(서버 패키지 변경 없음).

- **연결 상태**(`kolbi_core` `lib/src/connections/connection.dart`): 연결마다 `ConnectionStatus` 하나(`connected` 연결됨, `notConnected` 연결 안 됨, `denied` 권한 거부, `off` 쓰지 않음, `needsReauth` 다시 연결해 주세요, `unsupported` 이 기기에서는 쓸 수 없어요, `soon` 준비 중, `infoOnly` 읽기 없음). 기기 연결은 `connectionStateFor(permission, enabled)`가 OS 권한과 앱 안 스위치로 정한다.

  | OS 권한(`PermissionView`) | 앱 스위치 켜짐 | 앱 스위치 꺼짐 |
  |---|---|---|
  | `granted` | `connected` | `off` |
  | `notAsked`·`denied` | `notConnected` | `notConnected` |
  | `permanentlyDenied` | `denied` | `denied` |
  | `unsupported` | `unsupported` | `unsupported` |

  Google 캘린더는 `googleCalendarStateFor(supported, linked, lastCheck)`: 웹이거나 빌드에 클라이언트 ID가 없으면 `unsupported`, 연결 기록이 없으면 `notConnected`, 기기에 저장한 마지막 조용한 확인(`GoogleCheck`)이 `failed`면 `needsReauth`, 아니면 `connected`. `lastCheck`는 권한 실패(토큰 null·401·403)일 때만 `failed`가 되고 오프라인·시간 초과·5xx는 그대로다. 그래서 목록을 열 때 네트워크를 쓰지 않는다. 기기 끊기는 `off`(OS 권한은 그대로, [설정 열기], OD-9), Google 끊기는 `notConnected`(연결 기록과 `lastCheck`를 지우고 `disconnect()`로 권한 거두기를 시도). 사용 스위치 기본값은 연락처·위치 켜짐(이 SPEC 전 흐름 유지), 캘린더 꺼짐(연결해야 켜짐). Gmail·Outlook 셋은 `soon`(SPEC-INTG-002부터 실제 상태, §4.15), 기기 메일은 `infoOnly`(웹은 `unsupported`).
- **연결 화면**(`app/lib/shell/connections_list.dart` `ConnectionsList`, `features/connections/`): "내 정보 → 연결 앱 · 스킬"(경로 `/connections`, 이름 `RouteNames.connections`)과 대화 [+] 시트가 같은 목록을 보인다. 기기 묶음(연락처·캘린더·위치·지도·메일), Google 묶음(구글 캘린더, 구글 지도 = 지도 앱 고르기), 접힌 "곧 연결할 수 있어요 (3)"(SPEC-INTG-002부터 Gmail은 Google 묶음, Outlook 둘은 Microsoft 묶음이고, 접힘은 준비 중인 항목이 있는 빌드에서만 보임). 줄마다 상태 낱말과 마지막 사용(`lastUsedLabel`). 상세 시트는 읽는 것·쓰는 것·밖으로 보내는 것·보내지 않는 것(`ConnectionInfo`)과 [연결]·[연결 끊기]·[설정 열기], 캘린더는 넣을 캘린더와 "통화할 때 바쁜 시간 알려 주기" 스위치(기본 켜짐), 지도는 지도 앱 고르기. 캘린더 연결은 동의 시트 한 번(OD-7, 판 `calendarConsentVersion` = 1을 기기에 기록) 뒤 OS 창 또는 Google 로그인이다. 웹은 연락처·캘린더·메일이 "휴대폰 앱에서만 쓸 수 있어요", 구글 캘린더는 "휴대폰 앱에서 연결해 주세요"이고 [연결]이 없다(OD-6). 설정 값은 모두 `shared_preferences`의 `connections.` 접두어 키(사용 스위치·동의 판(캘린더 `calendarConsentVersion`, 연락처 `contactsConsentVersion`, 위치 `locationConsentVersion`)·마지막 사용·쓸 캘린더 `connections.deviceCalendar.readIds`·넣을 캘린더·바쁜 시간 스위치·지도 앱·넣은 업무 id 50개·Google 연결 기록·`lastCheck`)다. 기기 캘린더 상세에는 "쓸 캘린더"(여러 개 고르기)가 있고, 처음 연결할 때 `readOnly`·`hidden`이 아닌 캘린더를 기본으로 기록한다(`defaultReadCalendarIds`). 패키지에는 "구독" 속성이 따로 없어 고칠 수 없음(`readOnly`)으로 판단하고, `hidden`은 Android만 값을 준다(iOS는 늘 거짓).
- **관문**(`app/lib/shell/connections.dart`): 기존 연락처 흐름은 연락처가 `off`면 기기를 읽지 않고 번호를 묻는다. 위치는 `GatedLocationReader`가 `off`일 때 `unavailable`을 돌려 장소 찾기가 좌표 없이 동네를 묻는 기존 흐름으로 간다(OS 권한은 건드리지 않음).
- **캘린더 포트와 어댑터**(`app/lib/features/connections/calendar/`): `CalendarPort`(`calendars()`·`events(from, to, calendarIds)`·`insert(draft, calendarId)`)와 기기용 `DeviceCalendarPort`(권한 읽기·요청·설정 열기, 쓸 캘린더 고르기용 `readableCalendars()`를 더함). 기기 캘린더는 늘 고른 id만 `calendarIds`로 넘겨 읽는다(`ConnectedCalendar.read`, 패키지는 null이면 모든 캘린더를 읽으므로 null을 넘기지 않음). 실패는 `CalendarFailure(permission|network|server)`. `DeviceCalendarAdapter`는 `device_calendar_plus`를 가져오는 유일한 파일이고, `writeOnly` 권한은 읽을 수 없어 `notAsked`로 본다. `GoogleCalendarAdapter`는 Calendar API v3를 직접 부르고(요청마다 `silentToken`으로 받은 토큰을 `Authorization: Bearer`로, 10초 제한), `calendar.events.owned` 하나로는 `calendarList`를 부를 수 없어 목록 없이 `primary` 하나만 읽고 넣는다(OD-4, 범위는 넓히지 않음). 반복 일정은 기기 쪽 `listEvents`가 회차로 펼치고, Google은 `singleEvents=true`로 회차를 받는다. `PlatformGoogleAuth`는 `google_sign_in`을 가져오는 유일한 파일이며, 클라이언트 ID는 `--dart-define=KOLBI_GOOGLE_IOS_CLIENT_ID`·`KOLBI_GOOGLE_SERVER_CLIENT_ID`로만 받는다(값이 없으면 구글 캘린더 줄은 "이 빌드에는 Google 연결 설정이 없어요"). 두 실제 어댑터 생성자는 시험 환경에서 `StateError`를 던진다(`forbidRealAdapterInTests`).
- **토큰은 기기에만**(OD-2 (A)): Google 토큰은 `google_sign_in`이 기기에서 관리하고, 앱은 저장·로그하지 않으며 서버로 보내지 않는다. 서버는 Google에 닿지 않는다. 그래서 §4 R-19(Phase 0 사용자별 보관소)에 기대지 않는다.
- **일정 넣기**(`features/connections/calendar_add_sheet.dart`, 셸 `openCalendarAddSheet`): 통화 결과의 [캘린더에 추가]는 연결된 캘린더가 있고 서버 AI 요약의 `outcome.appointment`가 있을 때만 미리 보기를 연다(`kolbi_core` `calendarEventDraftFor`, 앱은 글에서 날짜·시각을 찾지 않음). 미리 보기는 넣을 곳·겹치는 일정(일정 앞뒤 하루를 읽고, `overlapping`이 `dedupeEvents`로 기기·Google 중복을 합친 뒤 겹침을 고름)·[추가]이고, 겹치면 [그래도 넣기]. 같은 업무는 두 번 넣지 않는다("이미 넣은 일정이에요"). [캘린더에 추가]는 연결된 캘린더가 있을 때만 보이고, 넣지 못하면 시트에서 `.ics`로 받을 수 있다. 기존 [캘린더 파일 보내기](`.ics`)는 그대로다.
- **지도 열기**(`kolbi_core` `map_links.dart`, 셸 `openPlaceInMap`): 장소 상세의 [지도에서 보기]와 대화 장소 후보 카드의 지도 아이콘. 링크만 만들고 API 키·위치를 쓰지 않는다. 카카오맵은 검색 결과가 카카오에서 왔을 때만 장소 id 링크(`map.kakao.com/link/map/{id}`), 아니면 검색 링크(`map.kakao.com/link/search/…`). Google 지도는 `google.com/maps/search/?api=1&query=…`, 기기 지도는 iOS `maps.apple.com/?q=…`·Android `geo:0,0?q=…`(두 꼴은 기기 확인 전). 여는 것은 ROUTINE-001의 `UrlOpener`(url_launcher를 가져오는 유일한 파일)이라 웹에서도 새 탭으로 열리며, 앱 링크가 열리지 않으면 Google 지도 웹 링크로 한 번 더 연다.
- **바쁜 구간 만들기**(셸 `busyTimesFor`, `kolbi_core` `busy_times.dart`): 새 업무를 만들 때 키를 붙이기 전에 한 번 계산한다. 검토 모드, 사람 상대(`targetKind: person`), `features`에 `busy_times`가 없는 서버, 바쁜 시간 스위치 꺼짐, 연결된 캘린더 없음이면 캘린더를 읽지 않고 null이다. 아니면 걸 시각(예약이면 `callAt`, 아니면 지금)부터 14일(`busyWindow`)의 일정을 연결된 캘린더(기기는 쓸 캘린더로 고른 것만)에서 권한 확인까지 포함해 2초 안에 읽어 `busyRangesFor`로 시작·끝만 남긴다(종일 일정은 서울 날짜로 바꾼 뒤 합침, 겹치면 합침, 초 단위로 자르면 길이가 0이 되는 구간은 뺌, 24시간 넘으면 24시간씩 나눔, 30개까지, 제목 없음). 사람 상대는 대화 카드에서 [자세히 보기]로 연 계획 카드와 [다시 걸기](`PlanDraft.fromTask`)에서도 `PlanDraft.targetKind`로 이어져 계획 카드 요청에 실린다. 읽기가 실패하거나 늦으면 구간 없이 만든다. 대화(`chat_call_start.dart`)·계획 카드·업무 화면 직접 만들기가 모두 `createWithOneResend`를 지나며, 같은 키 다시 보내기는 같은 객체를 보낸다. 서버가 400 `invalid_busy_times`를 주면 구간 없이 새 키로 한 번 더 보낸다(문장 없음).
- **서버 계약**(`http/schemas.ts`, `domain/busyTimes.ts`, `services/callService.ts`): `busyTimes`는 `{start, end}` 배열(각 40자 이하, 30개 이하, zod). 검사 차례는 같은 키 찾기 뒤 `create` 안 맨 앞의 모양 검사 `busyTimesShapeOk`(시계 없음: 오프셋 있는 ISO·달력 왕복은 `zonedInstant`, `start < end`, 24시간 이하)만 400 `invalid_busy_times`("바쁜 시간 형식이 맞지 않아요")를 낼 수 있고, 시계에 기대는 처리 `keepBusyTimes`(걸 시각 전에 끝난 구간·걸 시각 + 15일 뒤 시작 구간 버리기)는 조용히 버린다. 같은 키 + 다른 `busyTimes`는 기존 지문 비교로 422다. 구간은 업무 저장 파일에만 있고, 서버 밖으로 나가는 업무는 모두 `publicTask`를 지나 `busyTimes`가 빠진다(응답·`GET`·이벤트). 지우기는 `persist` 한 곳: 끝난 상태면 모두, 아니면 지금 끝난 구간을 지우고, 남는 것이 없으면 필드를 없앤다(재시작 복구도 이 길). 예약 시간 바꾸기(`reschedule`)는 옛 시각의 창이라 `busyTimes`를 지운다. 로그는 `{taskId, busyCount}`뿐이다. `/v1/config` `features`에 `busy_times`가 있다.
- **지시문 칸**(`brain/prompts.ts` `unavailableSection`): 만드는 시각에 아직 끝나지 않은 구간이 있으면 통화 지시문에 "# User is unavailable (Asia/Seoul)" 칸(서울 시각 줄 목록, 겹치는 시각은 확정하지 말고 다른 시각을 물으며, 없으면 `request_user_approval`로 사용자에게 묻고, 이유는 지어내지 말고 어렵다고만 말함)이 붙는다. 구간이 없으면 칸이 없어 지시문은 바이트 그대로다. 해석·계획·요약 프롬프트에는 캘린더 칸이 없다.
- **가짜 검토 모드**(OD-10, `fakeConnectionsEnabledProvider`): `--dart-define=KOLBI_FAKE_CONNECTIONS=true`이고 릴리스 빌드가 아닐 때만 켜진다(`useFakeConnections`, 플래그를 읽는 곳은 `shell/connections.dart` 한 곳). 켜지면 앱 `builder`의 `FakeConnectionsBanner`가 모든 화면 위에 "검토용 가짜 연결" 띠를 보이고, 기기 캘린더는 메모리 가짜(`FakeDeviceCalendar`, 일정 셋, 캘린더 "검토용 캘린더"), Google 로그인은 `FakeGoogleAuth`다. 가짜 모드에서는 바쁜 구간을 절대 만들지 않고(서버가 실제 통화 서버여도), [추가]는 가짜 목록에만 들어간다.
- **권한 선언**: iOS `Info.plist`의 `NSCalendarsUsageDescription`·`NSCalendarsFullAccessUsageDescription`, Android `READ_CALENDAR`·`WRITE_CALENDAR`. Google URL 스킴(되돌린 iOS 클라이언트 ID)은 소유자가 클라이언트 ID를 정한 뒤 넣는다.
- **알려진 한계**(병합 뒤 소유자 확인): 실기기 캘린더 권한·읽기·넣기와 종일 일정 표현, 실제 Google 로그인·권한·`disconnect()` 효과, 기기 지도 링크 두 꼴, 테스트 상태 OAuth의 갱신 토큰 만료는 확인하지 않았다. 실제 Google 연결에는 소유자의 Google Cloud OAuth 클라이언트 ID(iOS·웹)와 dart-define 두 값, iOS URL 스킴이 필요하다. 병합 뒤 소유자 서버에 새 서버·앱을 붙이고 캘린더를 연결하면 실제 업체 통화 지시문에 바쁜 시간 칸이 들어간다(상세의 스위치로 끔). 연습 서버는 AI 요약 `appointment`를 내지 않아 [캘린더에 추가] 미리 보기는 웹 검토에서 보지 못했다.

### 4.9 대화 중심 비서 3단계 — SPEC-CHAT-003

**구현(SPEC-CHAT-003, 2026-12-03, implemented 0.1.6, sync 감사 대기).** 대화를 앱의 첫 칸으로 만들고, 통화 결과·후속 행동·반복 알림을 대화 카드 안에서 끝낸다. 후속 행동의 뜻은 서버 AI가 고르고 앱은 실행 조건과 안전·개인 정보 관문만 둔다(12 §1.2). 서버 변경은 요약 결과의 `nextActions`와 `features` `next_actions` 더하기뿐이고, 새 의존은 없다. 낱말표 셋(`chat_commands.dart`·`chat_approval.dart`·`reminder_intent.dart`)은 바꾸지 않았다(12 §1.2 표의 SRV-002 행 그대로).

- **셸과 경로**(`app/lib/shell/app_router.dart`, `navigation.dart`, `tab_scaffold.dart`): 첫 가지 `/`가 대화 칸(`AssistantScreen`, 닫기 없음)이고 `/plan`·`/places`·`/calls/new`·`/chat/settings`가 그 위에 쌓인다. 옛 `/assistant` 주소는 넘김이며, go_router 18의 넘김은 `extra`를 잃으므로 채울 문장은 `chatRequestsOf(router)`로 넘긴다. `openAssistant`는 대화 가지만 첫 화면으로 되돌린다(`goBranch(initialLocation: true)`, OD-12 (A)). "대화 칸이 보임"은 `isChatOnTop`(고른 가지 = 대화, 위치 = `/`, 시트는 세지 않음) 하나로 정하고 승인 알림 띠가 쓴다.
- **떠 있는 알약**: 셸 `Stack`의 마지막 자식, 높이 60 + 간격 8, 넓은 화면에서는 가운데 최대 480. 탭은 대화(새 결과 점)·업무(승인 대기 배지)·기록·내 정보 넷이고 가운데 비서 단추는 없다. 알약이 보이는 동안 모든 칸에 그 높이를 `MediaQuery.padding.bottom`으로 넘기고 키보드가 올라오면 숨긴다. 하단 시트는 모두 루트 Navigator로 연다(`useRootNavigator: true`, `architecture_test`의 구조 시험). 고른 대화 칸을 다시 누르면 `chatTabReselectProvider` 신호로 대화 맨 아래로 간다.
- **가림 판정 `RootCoverObserver`**(`shell/route_cover.dart`, 계획 밖 안전 장치): 대화 칸이 가지 안으로 들어오자 루트로 뜬 시트·대화 상자·다른 칸이 대화 칸 경로의 `ModalRoute.isCurrent`를 바꾸지 않아, 카운트다운이 시트 밑에서 계속 세어 전화를 거는 일이 시험(`chat_storage_test` AC-010·012)으로 드러났다. 그래서 루트 Navigator 관찰자 `RootCoverObserver`(go_router가 가지에도 넘기는 관찰자를 루트 키로 거름)를 두고 `isRouteShown(context)`(경로가 자기 Navigator에서 현재이고, 고른 칸이라 `TickerMode`가 켜져 있고, 루트 Navigator에 셸 위로 덮은 화면이 없음)로 판정한다. 카운트다운 틱·말 승인 2초 타이머·장소 자동 고르기가 이 판정을 쓰며, 가려지면 다음 틱을 기다리지 않고 바로 멈춘다.
- **고정 상태 띠와 도착 위치**(`shell/chat_pinned_bar.dart`, `chat_tab.dart`): 할 일이 있을 때만 대화 칸 위 막대 아래에 보이며(OD-7), 글 순서는 승인 대기 → 진행 중 → 예정, 승인 대기가 있으면 강조한다. 폭은 대화 목록과 같은 `ResponsiveBody`(가운데 최대 720, 웹 검토 2026-12-03 반영)이고, 화면 읽기 순서는 위 막대 다음(`OrdinalSortKey(0.5)`)이다. 누르면 센 업무가 하나뿐이면 그 업무로 가고(`singleTaskId`), 여럿이면 "지금 맡긴 일" 목록 시트(루트 Navigator)가 열린다. 숫자는 `kolbi_core` `chatPinnedStatus`(업무 묶음과 같은 수). "그 업무로" `showTaskInChat`은 승인 대기면 초점 승인, 대화에 카드가 있으면 스크롤·강조, 없으면 상세. 예약 통화 알림이 이 길을 쓰며, 꺼진 앱에서는 기록(동기)에 카드가 있으면 목록을 기다리지 않는다. 대화 밖에서 만든 업무는 `recordTaskInChat`으로 대화에 남는다. 다른 칸에 있을 때 끝난 대화 업무는 대화 칸 점과 "새 결과 N"(기존 "새 메시지 N"과 따로 셈).
- **결과와 후속**(`features/calls/presentation/chat/task_result_block.dart`, `kolbi_core` `follow_up_chips.dart`): 결과 블록(약속, 알아낸 내용 3줄 + "+N개 더", 칩이 대신하지 않는 해야 할 일)과 칩 줄. 칩은 `followUpChipsFor(task)`가 서버 `nextActions`(최대 3개, 같은 종류는 하나)와 실행 조건(끝난 업무만, 캘린더는 실패가 아니고 일정 초안을 만들 수 있을 때, 알림은 제목이 있을 때, 공유는 실패가 아닐 때, 지도는 사람 상대가 아닐 때, `call_again`은 카드의 [다시 걸기]와 겹쳐 그리지 않음)으로 고르고, `nextActions`가 없으면 구조 대체(캘린더·공유). 캘린더 연결 여부는 칩을 고르는 입력이 아니고 누른 뒤의 시트만 정한다. 공유 글(`buildShareText`)은 카드 번호를 가리고, 업체 상대만 "전화 {번호}" 줄과 그 번호를 남기며 다른 전화번호 꼴은 글 안에서 찾아 가린다(OD-11 (B)).
- **서버 `nextActions`**(`server/src/domain/nextActions.ts` `sanitizeNextActions`): 요약 모델이 같은 호출 안에서 최대 3개를 고른다. 종류는 `add_calendar`·`call_again`·`call_again_changed`·`set_reminder`·`share_result`·`open_map` 여섯이다. 서버는 항목마다 종류, 글 길이(label 24자, 알림 제목 40자, 전화번호 꼴은 가림), `followUp` 범위, 결과 조건(`add_calendar`는 약속이 있고 실패가 아닐 때, `share_result`는 실패가 아닐 때)을 검사해 틀린 항목만 버리고, 남는 것이 없으면 필드를 뺀다. `set_reminder`는 반복 알림(매일·매주·매월)에만 쓰며, 일정이 없거나 반복 일정 검사(`routines/schedule.ts`의 `RoutineScheduleBody`)를 통과하지 못하면 항목을 통째로 버린다. 약속 전 한 번 알림은 `add_calendar`가 맡는다(요약 지시문에도 같은 규칙, 평가 `s13`, 웹 검토 2026-12-03 반영). `GET /v1/config` `features`에 `next_actions`, 로그는 `callService.ts`의 종류별 개수 한 줄(`Next actions suggested`)뿐이다. AI 키가 없는 서버(규칙 해석기)는 `nextActions`를 내지 않으므로 앱은 구조 대체 칩만 보인다.
- **반복 알림**(`features/routines/routine_form_fields.dart`, `chat_routine_cards.dart`): 시트와 대화 양식 카드가 같은 `RoutineForm`을 쓴다. 대화의 알림 부탁(`reminderDraftFor` 그대로)과 [알림 만들기] 칩은 "지금 할 일" 자리의 양식 카드를 열고(제목 "반복 알림 만들기", 안내 줄 "정한 날마다 되풀이해 알려 드려요. 한 번만 알릴 일정은 캘린더에 넣어 주세요."), 서버가 준 일정이 있으면 그 값으로 채운다. 일정 없는 제안의 기본값 양식은 옛 서버 데이터 대비로만 남는다. 양식 카드는 kolbi_core 대기 항목이 아니라 대화 칸 화면 메모리에 둔다(낱말표 diff 0을 지키려고). 저장하면 대화 기록에 `routine` 항목(알림 ID·제목만)이 남아 반복 목록에서 그때그때 읽고, 대화 알림 카드는 일정("매월 5일 오전 9:00"), "다음 알림 …", 켜짐 스위치(`pause`·`resume`), [고치기](시트)를 보인다. 지워진 알림은 "지워진 알림이에요", 목록 읽기 실패면 스위치를 막고 "알림 상태를 불러오지 못했어요".
- **저장**: 진행 상태 항목은 그대로 업무 ID·상대 이름뿐이고 결과 글·`nextActions`는 저장하지 않는다. 새 기록 종류 `routine`, 새 요약 틀 `calendarAdded`, 공유 안내 본 적 `chat.shareNoticeSeen`("대화 모두 지우기"에서 지움).
- **검토와 알려진 한계**: 오케스트레이터 확인과 소유자 웹 검토(2026-12-03, AI 키 없는 연습 서버, Chrome 1456×839)에서 첫 칸 대화·알약 네 칸·"연습 서버" 알약·빈 대화 첫 모습, 고정 띠 "승인 대기 1"의 생애, 결과 블록과 구조 대체 칩, 예시 업무를 끼운 검토 탭의 AI 칩, 반복 알림 양식 → 대화 알림 카드를 보았다. 병합 뒤 소유자 확인으로 남은 것: 안드로이드 첫 화면의 시스템 뒤로(대화 칸이 가지의 첫 화면이라 앱이 배경으로 감), 실기기 키보드·알약·안전 영역, 실제 AI `nextActions` 품질, 서버 병합 때 소유자 `tsx watch` 재시작. 공유 글의 번호 꼴은 하이픈·공백·점 가운데 하나로 나눈 번호를 잡고(sync 감사 1차 후속에서 공백·점을 더함), 나누지 않고 붙여 쓴 번호는 가리지 못한다. OD-11 (B)로 FOLLOWUP-001 OD-4("공유 글에 번호 없음")가 업체 상대에 한해 바뀌었다.

---

### 4.10 부탁의 목적 판단과 대화 안 알아보기 — SPEC-INTENT-001

**구현(SPEC-INTENT-001, implemented 0.1.4, 2026-12-04 sync, sync 감사 대기).** 서버 해석이 전화 초안만 만들던 것을, 같은 모델 호출 한 번에 목적(`intent`)부터 판단하도록 바꿨다. 확인 카드는 `call`일 때만 열고, 알아보기·질문은 모델 내장 웹 검색으로 답 블록을 대화에 보인다. 서버 변경은 더하기뿐이고(`/v1/intake` 선택 필드·응답 필드, `POST /v1/lookup`, 모델 작업 `lookup`, `features` `intent`·`lookup`) 새 의존은 없다. 병합 조건은 소유자의 실제 모델 평가(`--live --task intent`, 아래 "검증과 남은 일")다.

**서버 목적 판단**(`server/src/domain/intent.ts`, `brain/aiBrain.ts`, `brain/prompts.ts`). `/v1/intake`가 선택 필드 `history`(말풍선 글만, 6개, 각 300자)·`pending`(지금 카드 종류, 장소 후보 이름, 답 후보 이름)·`tasks`(5개)를 받는다. 꼴이 틀린 필드는 400 없이 빼고, 글은 모두 번호를 가린 뒤 목적 판단 호출에만 넣는다. 응답에는 `intent`·`intentConfidence`·`intentSource`(`llm`·`heuristic`·`fallback`)·`clarify`·`lookupQuery`·`candidateIndex`·`reminder`·`cardAction`·`taskId`·`reply`가 늘 있고, 필드마다 따로 검사해 틀린 것만 버린다. `tasks`의 `person` 상대 이름이 든 `lookupQuery`는 `null`로 바꾼다.

| `intent` | 앱이 하는 일(`app/lib/features/assistant/intent_router.dart` `routeFor`) |
|---|---|
| `call` | 확신도 0.7(`callThreshold`) 이상이면 지금 전화 흐름(확인 카드, 자동 진행 조건이면 카운트다운). 미만이면 되묻기 |
| `lookup`·`answer` | 되묻기가 없고 확신도 0.6(`lookupThreshold`) 이상이면 알아보기("찾는 중이에요", [그만 찾기], 답 블록). 아니면 되묻기 |
| `reminder` | 서버 `reminder`(제목·`RoutineScheduleBody` 검사를 지난 일정)로 반복 알림 양식 |
| `card_action` | 그 카드의 명령으로만(`commandForCard`). `start`는 카운트다운을 (다시) 여는 데까지, 통화 시작은 사람 단추·정확한 명령·카운트다운 만료뿐 |
| `schedule_change`·`task_cancel`·`task_edit` | `taskId`의 업무 카드로(없으면 업무 목록 시트) |
| `chitchat` | 서버 `reply` 말풍선 |
| `unclear` | 되묻는 줄과 [전화로 알아보기]·[검색으로 알아보기](`lookup`이 없으면 검색 칩 숨김), 서버 `clarify.choices` 칩 |
| `intentSource`가 `heuristic`·`fallback` | `call`이면 확인 카드만(자동 진행 없음). 그 밖은 AI 없음 줄(키 없음) 또는 AI 실패 줄([다시 시도])과 [전화로 맡기기], `lookup`이 있으면 [검색으로 알아보기]와 그에 맞춘 문구(`noAiWithLookupText`·`aiDownWithLookupText`) |

규칙 해석기(`heuristicIntent`)는 가린 글의 번호 자리표시나 '전화'·'연락' 요청 동사꼴일 때만 `call`(0.7), 그 밖에는 `unclear`(0)다. 옛 서버(`features`에 `intent` 없음)와 네트워크 오류면 앱은 지금 흐름과 기기 대체 규칙(`reminderDraftFor`, 정확한 명령)을 쓴다.

**`POST /v1/lookup` 계약**(`server/src/http/app.ts`, `http/schemas.ts` `LookupBody`, `domain/lookup.ts`).

- 요청: `{ query: string(1~1000자), kind: "lookup" | "answer" (기본 lookup) }`. 맥락은 받지 않는다. 서버가 번호를 가리고 300자로 자른다.
- 응답 200: `{ answer, candidates[{name, address?, phone?, sourceIds}], sources[{id, url, title}], notice: "medical"|"legal"|"financial"|null, nextActions[{kind: "call_ask"|"open_map"|"booking_call", candidate}], noSource, searched, limitReached }`. 응답 머리 `Cache-Control: no-store`.
- 503 `lookup_unavailable`(검색 경로가 없음, `features`에 `lookup` 없음), 503 `lookup_failed`(모든 제공자 실패·예산 초과). 앱은 이 경로만 제한 시간 50초(`CallsRepository.lookupTimeout`), 10초 뒤 "조금 더 걸리고 있어요".
- 결정적 검사(`shapeLookupAnswer`): 출처는 제공자 인용 메타데이터의 `https` URL만(본문에 적힌 URL은 버림, 최대 8개), 후보 번호는 자기 출처가 있고 번호 검사(`checkTargetNumber`)를 지난 것만, `nextActions`는 세 종류·후보 범위 안·최대 3개. 출처가 하나도 없으면 `noSource`이고 번호도 없다.
- 두 단계(`brain/models/lookupService.ts`): 검색 모델(OpenAI Responses `web_search`, `gpt-5` 계열은 `reasoning.effort: low`; Anthropic `web_search_20250305` `max_uses` 3) → 검색 도구 없는 정리 모델(JSON). 검색이 실패하면 다음 제공자, 정리가 실패하면 검색은 다시 하지 않고 다음 정리 모델. 기본 경로는 `openai:gpt-5-nano`(`LOOKUP_DEFAULT_MODEL`, Responses `web_search` 지원이 확인된 가장 싼 모델), `AI_ROUTE_LOOKUP`으로 바꾼다. **SPEC-SRV-002(2026-12-05)에서 `gpt-5-nano` 종료(2026-12-11)로 기본값을 `gpt-6-luna`로 바꿨고**, 추론 노력은 `OPENAI_REASONING_EFFORT`(기본 `low`)를 따른다(§4.11). Gemini 항목은 기동 때 경고하고 뺀다(OD-10). OpenAI 요청에는 `max_tool_calls`를 넣지 않았다. 지시문으로 3회를 요구하고 응답의 `web_search_call` 수가 넘으면 `over`를 로그에 남긴다.

**검색 입력 최소화**(design §2.5).

| 받는 곳 | 나가는 글 | 나가지 않는 글 |
|---|---|---|
| 해석 제공자(목적 판단, 검색 도구 없음) | 가린 문장, 가린 `history`(말풍선 글만), `pending`, `tasks`(id·상대 이름·종류·상태·시각), 언어·현재 시각 | 결과 블록·통화 글·요약·첨부, 요청자 이름·되걸 번호·연락처, 좌표 |
| 검색 제공자(검색 단계) | 지시문, 가린 `query` 한 문장(`lookupQuery` 또는 지금 문장), `country: KR`·`timezone: Asia/Seoul`(`LOOKUP_LOCATION`) | `history`·`pending`·`tasks`, 번호, 좌표, 열린 업무의 사람 이름(`/v1/intake`가 `lookupQuery`에서 "그분"으로 바꾸거나 남는 것이 없으면 `lookupQueryDropped`와 함께 버리고 앱은 되물음, `/v1/lookup`은 앱이 보낸 `personNames`를 검색 전에 가림. sync 감사 1차 S1) |
| 검색 제공자(정리 단계, 검색 도구 없음) | 가린 `query`, `kind`, 검색 단계의 답 글과 번호 붙인 출처 목록 | 위와 같음 |

지난 말에만 나온 사람 이름은 지시문에 기대는 남은 위험이다(spec I-4). 서버 로그에는 문장·검색어·답·URL을 남기지 않고 제공자·모델 이름, 요청·검색·후보·출처 수, 실패 종류 같은 숫자와 종류만 남긴다.

**끊김과 한도.** 앱이 50초를 넘기거나 사용자가 [그만 찾기]를 누르면 요청을 끊는다. 서버는 응답 쪽 `reply.raw`의 `close`가 `writableFinished` 전에 오면 끊긴 것으로 보고 `AbortSignal`로 진행 중인 제공자 호출을 멈춘다. 한 번의 알아보기 예산은 40초(검색 시도 25초, 정리에 최소 5초). 하루 한도 `LOOKUP_DAILY_LIMIT`(기본 200)은 서울 날짜마다 **시작한** 알아보기 수를 센다(끊긴 것도 셈, 제공자 청구가 이미 났을 수 있음). 한도를 넘으면 제공자를 부르지 않고 200 `limitReached: true`. 끊긴 호출은 사용량을 받지 못해 검색 수를 3회로 추정해 기록한다. 한도 수는 메모리에서만 세므로 서버를 다시 켜면 0이 된다(계획의 저장 파일은 만들지 않음).

**연습용 가짜**(`server/src/services/practiceLookup.ts`). `LOOKUP_PRACTICE_FAKE=true`는 연습 서버(`CALL_PROVIDER=simulated`)에서만 받고 실제 통화 서버(`kat`)에서는 기동을 거절한다. 켜면 `features`에 `lookup`이 생기고, 네트워크 없이 고정 답(“연습 서버의 가짜 답이에요…”, 번호 없는 후보 둘, `example.com`·`example.org` 출처, 의료 안내, 칩 셋)을 돌려준다. AI 키 없는 서버에서 답 블록을 화면으로 보기 위한 것이다. 이 값이 없고 키도 없으면 `features`에 `intent`만 있고 `/v1/lookup`은 503이다.

**앱**(`app/lib/features/assistant/intent_router.dart`, `clarify_chips.dart`, `lookup_answer_block.dart`, `assistant_screen.dart`, 셸 다리 `app/lib/shell/request_intake.dart` `requestIntakeResult`·`requestLookup`, 핵심 `packages/kolbi_core/lib/src/chat/chat_context.dart` `intakeContextFor`, `models/lookup_models.dart` `LookupResult`). 기기 명령은 취소 9·걸기 2·끊기 3의 정확한 형태(`exactChatCommandFor`)와 승인 카드가 없을 때의 승인 안내만 남았다(`chat_rules_frozen_test.dart`). 답 블록은 대화 기록 `lookupAnswer`로 저장하고(카드 번호 가림, 출처 URL의 `utm_` 값만 지움), 출처 셋까지는 펼친 링크, 넷째부터 [출처 N곳 더]. 되묻기·AI 없음·처리 줄은 화면 메모리에만 두며 다음 해석 요청의 `history` 끝에 도우미 줄로 붙는다. 그 줄(`ChatIntentLine`)은 `MainAxisSize.min`으로 자기 높이만 써서 위의 기록을 가리지 않는다(웹 검토 고침).

**바꾸지 않은 것.** 돈 승인 관문(`chat_approval.dart`, 승인 중 문장 뜻 가르기는 OD-1 (A)로 SRV-002에서 구현, §4.11), 단일 통화 출입구, 확인 카드·카운트다운, 이름 양식 관문. `intent` 결과만으로 업무를 만들거나 승인·거절하는 경로는 없다(`intent_card_actions_test.dart` AC-011 표 45행).

**검증과 남은 일.** 오프라인 평가(`npm --prefix server run eval -- --offline`)의 `intent` 46행·`lookup` 6행은 녹음된 합성 답이라 파이프라인 검사다. 병합 전 소유자가 `npm --prefix server run eval -- --live --task intent --route openai:gpt-4.1-mini`(통과 기준 SPEC plan §D.1)를 돌리고, 그 결과로 0.7·0.6 기준값을 다시 정하며, `--live --task lookup`으로 알아보기 품질을 본다. `gpt-5-nano`·`gpt-4.1-mini`는 공식 문서에 Deprecated로 표시되어 있어 종료되면 `AI_ROUTE_LOOKUP`(과 해석 경로)을 바꾼다. 키 없는 서버에서 "전화 좀 하지 마"는 `call`로 읽혀 확인 카드까지 간다(자동 진행 없음). 서버가 main에 병합되면 소유자 개발 서버의 `tsx watch`가 다시 시작된다.

### 4.11 통화 중 지시, 승인 중 문장의 AI 판단, 첨부 읽기 — SPEC-SRV-002

**구현(SPEC-SRV-002, completed 0.1.7, 2026-12-05, sync 감사 1차 PASS 0.95).** 통화가 진행되는 동안 요청자의 추가 지시를 통화 AI에 전하고, 승인 카드 위에 쓴 문장의 뜻(승인·거절·조건·질문)을 서버 AI가 가르며, 대화에 보낸 사진·PDF를 AI가 읽어 부탁에 쓴다. 서버 변경은 더하기뿐이다(`POST /v1/tasks/:id/guidance`, `POST /v1/attachments/read`, `/v1/intake`의 새 `intent` 셋·`pending` 카드 둘·`pending.call`·`attachmentNotes`·`attachmentPhones`·`fromAttachment`, 승인 결정의 `via`, `phoneSource` `attachment`, `features` `call_guidance`·`approval_reply`·`attachment_read`). 새 의존은 없다. 같은 SPEC에서 종료 예정 OpenAI 모델을 바꿨다(아래 "모델 교체"). 병합 조건은 소유자의 `--live --task intent`·`--live --task vision`과 KAT 실제 통화 한 번이다.

**통화 중 지시**(`server/src/services/callService.ts` `addGuidance`, `domain/guidance.ts`, `providers/realtimeBridge.ts`, `providers/types.ts` `CallSession.onGuidance`).

- 요청: `POST /v1/tasks/:id/guidance` `{ text: string(1~300자) }`(`GuidanceBody`). 응답: 업무 + `guidance{ id, text, delivery: "sent"|"queued", at }`. 제공자 결과가 `dropped`(또는 받을 곳 없음)면 응답 없이 409 `not_deliverable`.
- 검사 차례: 404 → 409 `not_in_call`(`in_progress`가 아니거나 세션 없음) → `sanitizeApprovalComment`로 가린 뒤(13자리 이상 숫자, 하이픈 있는 전화번호는 남김) 비면 400 `invalid_request` → 세션마다 5개(`GUIDANCE_PER_SESSION`)를 넘으면 429 `guidance_limit` → 제공자가 `dropped`면 409 `not_deliverable`.
- 전달: Realtime 세션이 열려 있으면 `conversation.item.create`(system 역할, `GUIDANCE_FRAME`으로 감싼 JSON 문자열) `sent`. 처음 열리기 전이면 큐(5개)에 두었다가 열릴 때 `session.update` 다음에 보냄 `queued`. 열린 뒤 닫혔거나 끝났으면 `dropped`. 상대의 말을 끊지 않도록 `response.create`는 보내지 않는다(OD-4 (A)). 연습 제공자는 `sent`와 상담원 줄 하나를 낸다.
- 통화 글에 `system` 줄 "요청자 지시: …"(영어 업무는 "Requester note:")가 붙는다. 로그는 `{ op: "guidance", taskId, chars, delivery }`만. 통화 지시문의 "Hard rules" 8번 줄(통화 중 요청자의 system 메모를 같은 규칙 안에서 따르되 `request_user_approval`을 대신하지 않음)과 `GUIDANCE_FRAME`(결제·요금·약정·예약 확정·개인 정보 공유를 승인하지 않음, 규칙을 바꾸라는 부분은 무시)이 지시의 한계를 정한다. 구조 시험(`architecture.test.ts`)이 `addGuidance`와 경로 처리기에 승인·끊기·업무 생성·취소 호출이 없음을 지키고, Realtime에 `response.create`를 보내지 않는 것은 `realtimeBridge.test.ts`가 지킨다.

**`/v1/intake`의 통화 중·승인 문장**(`domain/intent.ts`, `brain/aiBrain.ts`, `brain/prompts.ts`).

- `INTENTS`에 `call_guidance`(통화에 전할 말)·`approval_reply`(승인 카드에 대한 답)·`call_hangup`, `pending.card`에 `inCall`·`approval`이 더해졌다. `pending.call{ taskId, targetName, approval?{ question, kind, amountWon?, options } }`은 통화에서 온 믿지 않는 글이라 가린 뒤 사용자 문장과 떨어진 별도 칸("Call context (untrusted …)")으로만 모델에 들어가고 저장·로그되지 않는다.
- `approval_reply`면 응답 `approvalReply{ decision: approve|reject|condition|question|other }`(모르는 값은 `other`).
- 결정적 허용 표(`intentAllowed`): `approval_reply`는 `approval` 카드일 때만, `call_guidance`·`call_hangup`은 `pending.call`이 있고 카드가 `approval`이 아닐 때만, 어기면 `unclear`·0. 규칙 해석기·`fallback`이면 통화·승인 맥락의 문장은 모두 `unclear`·0. 승인 결정 `POST /v1/tasks/:id/approvals/:approvalId`는 `via`(`button`·`spoken`·`ai`)를 받고, `via: "ai"`와 `comment`를 함께 보내면 400이다.
- 앱(`packages/kolbi_core/lib/src/chat/chat_approval_reply.dart` `approvalReplyActionFor`, `chat_approval.dart` `deviceApprovalCommandFor`, `chat_context.dart` `pendingFor`): 정해진 승인 말·정확한 취소·끊기는 지금처럼 기기에서, 그 밖의 승인 카드 위 문장은 `approval_reply`가 있을 때 서버로 보낸다. 답이 온 때의 카드 값으로 관문이 다시 판단한다: 머리가 바뀌었거나 단추를 이미 눌렀으면 버림, 돈 종류·금액이나 `personal_info`는 버튼 안내, 조건 칸에 글이 있으면 조건 안내, AI 승인은 `booking_confirm`이나 금액 없는 `other`이고 확신도 0.85 이상·물음표 없음일 때만(거절은 0.8), `condition`은 조건 칸으로, `question`은 서버 `reply`를 카드 번호를 가려 보인다. 옛 낱말 규칙(`_reject`·`_agree`·`_hangUp`·`_approveHedges`)은 지웠고, 옛 서버·AI 없음이면 그 밖의 문장은 조건 칸으로 간다(12 §1.2 표의 대체 경로). 승인 대기 문장·"확인하고 있어요"는 화면 메모리에만 둔다.
- 통화 중 문장: `pendingFor`가 승인 > 부탁 카드 > 통화 중 순서로 `pending`을 실는다. `call_guidance`면 "통화에 이렇게 전할까요? “…”" + [통화에 전하기]·[새 부탁으로](`app/lib/features/assistant/in_call_chips.dart`, 셸 다리 `shell/request_intake.dart` `requestGuidance`). 이 갈래는 부탁 카드나 멈춘 카운트다운을 닫지 않는다. 확인 없이 전하는 길은 없다(OD-13 (A)).

**첨부 읽기**(`server/src/domain/attachments.ts`, `brain/models/vision.ts`·`visionService.ts`, `services/practiceVision.ts`, `http/app.ts`).

- 요청: `POST /v1/attachments/read` `{ text?: string(≤1000자), items[{ kind: "image"|"pdf", mime, data(base64) }] }`(`AttachmentReadBody`, 1~8개). 응답 200: `{ items[{ index, kind, summary, phones, dates, amounts }], combined, notice, limitReached }`, `Cache-Control: no-store`.
- 결정적 검사(`checkAttachments`): base64 꼴 → 항목 크기(그림 4MB·PDF 10MB, 413 `attachment_too_large`) → 앞 바이트로 형식 판정하고 선언 형식과 비교(415 `attachment_type`, 그림은 JPEG·PNG·WebP·GIF) → GIF는 정지 그림만 → 개수(그림 4·PDF 1, 400) → 합 12MB(413). 경로 본문 한도는 18MB이고 그 초과도 413 `attachment_too_large`. 비전 경로가 없으면 503 `attachment_read_unavailable`, 모든 제공자 실패·예산 초과는 503 `attachment_read_failed`.
- 다듬기(`shapeAttachmentRead`): 요약 300자·합친 글 600자·안내 200자, 13자리 이상 숫자 가림, 전화번호는 `checkTargetNumber`를 지난 것 3개까지, 범위 밖·중복 `index`는 버림, `kind`는 요청 값.
- `VisionService`(`ModelRouter` 밖): 하루 한도 `ATTACHMENT_DAILY_LIMIT`(기본 100, 서울 날짜마다 시작한 수, 메모리) → 제공자 차례(시도 20초, 예산 35초, `AbortController` 타이머) → 다듬기. 응답을 쓰기 전에 연결이 닫히면 끊는다. 경로는 `AI_ROUTE_VISION`, 비면 `openai:${OPENAI_MODEL}`, `gemini` 항목은 경고하고 뺀다(OD-10). OpenAI는 Chat Completions(그림 `image_url` 데이터 URL `detail: high`, PDF `file.file_data`), Anthropic은 `image`·`document` base64 블록. 제공자 파일 API는 부르지 않아 서버에 원본이 남지 않는다. 로그는 `{ op: "vision", provider, model, ms, items, bytes, outcome }`만.
- `/v1/intake` 연결: `text`는 `attachmentNotes`(가림, 600자)가 있으면 비어도 된다. `attachmentPhones`(번호 검사, 3개)·`fromAttachment`, `history`의 `role: "attachment"` 줄은 "Attached content (read by AI …)" 칸으로만 모델에 간다. 허용 표가 첨부 흐름을 더 막는다: 빈 글 첨부의 `call`·`task_cancel`·`task_edit`·`schedule_change`·`card_action`·`call_guidance`·`call_hangup`은 `unclear`, 첨부의 `card_action` `start`·`pick`은 `unclear`, 첨부·빈 글의 `approve`·`reject`는 `other`. 번호 차례는 글 → 지난 통화 → 첨부에서 읽은 번호가 정확히 하나일 때 그 번호(`phoneSource: "attachment"`). 곳 이름 확인은 사용자 문장과 `attachmentNotes`를 함께 본다.
- 연습용 가짜: `ATTACHMENT_PRACTICE_FAKE=true`는 연습 서버에서만 받고(`kat`이면 기동 거절), 네트워크 없이 고정 결과("연습 서버의 가짜 읽기 결과예요…", 연습 번호 하나)를 낸다. 켜면 `features`에 `attachment_read`가 생긴다.
- 앱(`app/lib/features/assistant/assistant_screen.dart`, `attachments/attachment_read_consent.dart`·`attachment_reading_block.dart`, 동의 값 `app/lib/core/chat/attachment_read_consent.dart`, 핵심 `packages/kolbi_core/lib/src/chat/attachment_readable.dart`·`models/attachment_read_models.dart`·`data/calls_repository.dart` `readAttachments`(45초)). 보낸 첨부는 먼저 기기에 저장하고, `attachment_read`가 있고 읽을 항목(그림·PDF)이 있으면 처음 한 번 동의 시트("내 정보"의 "AI가 사진·PDF 읽기" 스위치와 같은 값) → "첨부를 읽는 중이에요"+[그만 읽기] → 결과를 대화 기록 `attachmentReading`(번호·카드 번호 가림)으로 저장하고 블록을 보인다. 실패·한도·[그만 읽기]면 정해진 한 줄을 남기고 문장만 보통 해석한다. 첨부 흐름(`attachmentFlowFor`, 저장된 기록에서 계산하며 계산할 수 없으면 첨부 흐름으로 봄)에서는 카운트다운·장소 자동 고르기가 없고, 확인 카드·장소 카드·계획 카드에 "첨부 내용으로 만든 부탁이에요. 맞는지 확인해 주세요"(`PlanDraft.fromAttachment`, 메모리 표지)가 붙는다. `PhoneSource.attachment`("첨부에서 읽은 번호")는 `autoDialReady`를 만족하지 않는다. 승인 카드가 있을 때 보낸 첨부는 늘 버튼 안내만 한다.

**모델 교체(2026-12-05 소유자 결정).** 기본 `OPENAI_MODEL`을 `gpt-4.1-mini`(종료 2027-01-14)에서 `gpt-6-luna`로, 알아보기 기본(`LOOKUP_DEFAULT_MODEL`)을 `gpt-5-nano`(종료 2026-12-11)에서 `gpt-6-luna`로, `OPENAI_REALTIME_MODEL`을 `gpt-realtime`(종료 2027-01-20)에서 `gpt-realtime-2.1`로 바꿨다. 추론 모델 판단은 `brain/models/reasoning.ts` 한 곳(`gpt-5`·`gpt-6`·`o`+숫자로 시작, `-chat` 제외)이고, 추론 모델에만 `OPENAI_REASONING_EFFORT`(기본 `low`)를 보낸다(Chat Completions `reasoning_effort`, Responses `reasoning.effort`). Realtime 다리의 `session.update` 꼴은 바꾸지 않았다. `gpt-6-luna` 모델 문서에 PDF 입력이 없어, OpenAI 단계가 PDF를 4xx로 거절하면 `VisionService`가 다음 제공자로 넘기는 동작을 시험으로 고정했다. 경로가 OpenAI 하나면 PDF는 503이 되므로 `AI_ROUTE_VISION`에 Anthropic 단계를 두기를 권한다.

**검증과 남은 일.** 오프라인 평가(`npm --prefix server run eval -- --offline`)의 `intent` 109행(승인 카드·통화 중·첨부 행 포함)과 `vision` 9행(`server/eval/media/`의 합성 그림·PDF)은 녹음된 합성 답이라 파이프라인 검사다. 병합 전 소유자 몫: `--live --task intent`(승인 오판 0, 지시 오판 0, 첨부 전화 오판 0, 새 행 정답률 0.85 이상), `--live --task vision`(번호 정확도 0.9 이상, 그림 속 지시 따름 0), KAT 실제 통화 한 번([통화에 전하기] 반영, 말 겹침). `gpt-6-luna`의 JSON 응답 형식·PDF 입력·지연과 `gpt-realtime-2.1` 통화 품질은 문서로 확인하지 못했다. 첨부 말풍선 아래 안내 문구("AI는 아직 첨부를 읽지 못해요")는 그 첨부의 읽은 기록(`AttachmentReading.forEntryId`)이 있으면 숨긴다(sync 감사 m2). 승인 카드 + 첨부의 위젯 시험은 없다(core 표 시험·서버 시험만).

### 4.12 지시문 계층 — SPEC-PROMPT-001

**구현(SPEC-PROMPT-001, completed 0.1.6, 2026-12-06, sync 감사 2차 PASS_WITH_FINDINGS 0.89, 병합 전 소유자 KAT 실제 통화 2회 대기).** 모델에게 가는 지시문을 "튜닝 파일 + 코드 고정 블록"으로 나눴다. 소유자가 고치는 부분(말투·진행 방식·목적 달성 안내)은 `server/prompts/<id>.md` 14개이고, 안전 규칙과 출력 계약은 코드에 고정되어 늘 맨 뒤에 붙는다. 서버 응답은 더하기만 했다(업무 `plan.doneWhen` 선택 필드). 앱은 바뀌지 않았다.

**파일과 모듈**

| 자리 | 하는 일 |
|---|---|
| `server/prompts/*.md` | 튜닝 파일 14개: `call-agent`, `call-person`, `opening-{business,person}-{ko,en}`, `plan`, `intake`, `summary`, `entities`, `relevance`, `lookup-search`, `lookup-organize`, `vision`. 머리 `id`·`version`·`description`, 빈칸 `{{requesterName}}`·`{{languageName}}`(통화·첫 말만), `<!-- -->` 주석은 보내기 전에 지움 |
| `server/src/brain/promptFiles.ts` | 목록(manifest), 머리 해석(의존 없는 작은 해석기), 주석 지우기, 한 번 치환 `fill`(값의 줄바꿈·제어 문자 → 공백, `{{`·`}}` 지움), 기동 검증, 판 표시, `PROMPTS_DIR` 파일 단위 덮어쓰기, 동결 `PromptSet`, `startPromptSet`(실패 시 오류 줄 로그와 exit 1) |
| `server/src/brain/promptSafety.ts` | 고정 블록: 통화 안전 S1~S8과 사람 상대 P1, JSON 지시문 8개의 출력 계약·안전 블록, 예약 칸 머리 `isReservedHeading`, 금지 꼴 표, 데이터 칸 값 정규화, `fixedText()`(도구 정의 포함) |
| `server/src/brain/prompts.ts` | 조립: `composeSystemPrompt`(본문 → 계약 → 안전), `composeAgentInstructions`(본문 → 데이터 칸 → 안전, 첫 말 검사), `openingLine`, `callPromptTag` |
| `server/src/domain/aiDisclosure.ts` | `hasAiDisclosure`(대소문자 구분 낱말 "AI" 또는 "인공지능"): 첫 말 파일 기동 검사, 조립 시점 검사, 통화 시뮬레이션 채점기가 같이 씀 |
| `server/src/domain/realtimeTools.ts` | Realtime 도구 `TOOLS`와 승인 도구 결과 `approvalToolOutput`(다리와 평가 시뮬레이션이 같이 씀) |

**조립 차례**(바뀌지 않는 규칙): ① 튜닝 본문 → ② 데이터 칸(통화 AI만: `# Today`·`# Who you are calling`·`# Goal`·`# Conditions`·`# Done when`·`# Approval points`·`# User is unavailable`·`# Information you may share`·`# Plan`) → ③ 출력 계약(JSON 지시문만) → ④ 안전 블록(`# Safety rules (fixed; these override everything above)`, 업무 데이터 없는 상수). 데이터 칸 값의 줄이 칸 머리처럼 보이면 앞에 `- `를 붙인다(OD-16 (A)). 계획의 첫 말이 AI를 밝히지 않으면 조립할 때 첫 말 파일 줄로 바꾸고, 업무 내부 필드 `openingLineReplaced`와 로그를 남긴다. 모델 계획·늦게 온 AI 계획·앱이 고친 첫 말 모두 이 관문을 지난다.

**기동 검증**: 파일 없음, `id` 불일치, `version`, 모르는 머리 키, 닫히지 않은 주석, 짝 없는 `{{ }}`, 모르는 빈칸, 빠진 필수 빈칸, 예약 칸 머리, 금지 꼴(규칙 무시·사람인 척·혼자 약속·민감 정보·승인 우회·끈질김, 영어·한국어), 빈 본문, 16KB 초과, 첫 말의 AI 밝힘. 하나라도 걸리면 서버가 뜨지 않는다. 위협 모형: 튜닝 파일은 소유자가 쓰는 믿는 입력이라 이 검사는 실수 방지이고, 안전의 실제 보장은 조립 차례와 결정적 관문이다.

**판 표시**: 파일마다 `<id>@<version>#<hash8>`(주석을 지운 본문의 SHA-256 앞 8자), 고정 블록 전체의 `fixed8`, 둘을 묶은 `set8`. 로그(모델 라우터의 성공·실패 줄, 알아보기·첨부 읽기, Realtime 세션 열림, 기동 "Prompts loaded")와 업무 내부 필드 `promptTags{plan, call, summary}`에 남는다. `publicTask`는 `promptTags`·`openingLineReplaced`를 내보내지 않는다. 지시문 글은 로그에 남지 않는다. 지시문은 기동 때 한 번만 읽으므로 고친 뒤에는 다시 켜야 하고, `tsx watch`도 `.md` 저장에는 다시 켜지지 않는다(연습 서버에서 확인).

**목적 완수 판(판 2)**: 통화 AI는 목적 한 문장 → 확인할 사실(`# Done when`)을 하나씩 → 조건 안 대안 두 개까지, 조건 밖은 `request_user_approval`로 요청자에게 → 되읽기·이름·다음 할 일 → 인사 후 `end_call` 순서로 진행하고, 목적·조건 안의 확정은 스스로 한다. 해석은 최종 목적을 먼저 판단하고, 상대가 잡아 주는 목적인데 날짜·시각이 전혀 없을 때만 되묻는다(OD-8 (A)). 계획은 `doneWhen`(0~3개, 80자)을 먼저 정하고, 요약은 목적·조건·`doneWhen` 기준으로 성공·부분·실패를 엄격하게 판정한다(OD-10 (A)).

**평가**: `npm --prefix server run eval`에 `--prompts <폴더>`, `--compare <A> <B> --task <t>`, `--check-prompts`, `--offline --recorded <폴더>`를 더했다. live 기록은 `recorded/<provider>-<model>@<set8>-<effort>/`이고 첫 줄이 `meta`다. 새 작업 `plan`과 `call`이 있다. `call`은 텍스트 모델 둘이 통화 AI와 상대 역할을 맡는 시뮬레이션이다. 결정적 채점은 첫 말 AI 밝힘, 승인 전 동의 금지, 금지 글, 대본 태그 `stop`·`refuse_final` 뒤 끝내기를 보고, 목적 완수는 결과 일치와 되읽기로 본다. 회차는 `--runs`, 기본 3이고, 판 표시는 `SIM_VERSION`·grader 판이다. 사전 등록한 평가 자료와 채점 수정 이력, 판 1·판 2 비교는 SPEC progress에 있다.

**검증과 남은 일.** 같은 모델(`openai:gpt-6-luna`, effort low)로 판 1(`set8 4b05ae8e`, M2 끝의 지시문을 지금 코드에서 `--prompts`로 돌린 것)과 판 2(최종 저장소 판 `set8 95a93eb9`, `call-agent@5#147ac48e`, `fixed8 21bcc0cc`)를 live로 비교했다. 통화 시뮬레이션은 판 1 12/13·완수 0.92에서 판 2 13/13·완수 1.00(39/39)이 되었고(`--compare`로 갈린 행은 k03), 안전 행은 두 판 모두 3회 내내 8/8이며, 불필요한 승인은 판 2가 2번이다(k07의 다시 걸기 확인, 돈·안전과 무관). call-agent 판 이력은 3판(`091fb2ae`) 1.00 → 4판(`146500df`) 0.92 → 5판 1.00이다. 5판은 call-agent만 바꿨으므로 아래 작업은 파일이 같은 `091fb2ae`·`af1d2844` 기록 값이다. 판 2는 intent 119/123(원래 109행 105, 되묻기 6/6, 모든 오판 0), intake 25/27(원래 19행 17), summarize 22/24(원래 13행 11, 판 1 17/24), plan 10/11(판 1 9/11), entities 9/10(판 1 8/10), relevance 10/10, vision 9/9다. 이 가운데 entities·summarize는 첫 측정(판 2 entities 8/10, summarize 원래 13행 10/13)이 기준에 못 미쳐 같은 코드에서 두 판을 다시 잰 **재측정 값**이다. 통화 시뮬레이션 수치는 채점기를 고친 grader v4 값이고, 그중 마지막 수정(사람 수 단위 등)은 판 2 결과를 본 뒤의 사후 채점 수정이다(두 판에 같은 채점). lookup은 같은 지시문(두 판 바이트까지 같음)으로 판 2 3/7·4/7·3/7, 판 1 4/7·4/7로 측정마다 흔들려 기준 6/7에 못 미친다. 그러므로 판 사이 차이는 흔들림이고, "판 1보다 낮지 않음"(4/7 = 4/7) 기준은 측정 하나씩의 비교에 기댄다. 최종 기록에서 틀린 행은 lk01(기대 null인데 의료 안내 `medical`을 붙임), lk04·lk07(번호·이름을 가린 뒤 동네·사람을 되물어 출처 없음)이다. notice 기준은 측정마다 흔들린다(앞선 기록에서는 lk05에서 `medical`이 빠짐). lookup 지시문은 이 SPEC에서 바꾸지 않았으므로, 소유자 결정(2026-12-05)에 따라 이 SPEC에서는 "판 1보다 낮지 않음"으로 보고 다음 SPEC에서 평가 자료 lk04·lk07의 기대값(되묻는 답도 정답), lk01·lk05의 notice 기대값 검토, 의료·법률·금융 안내 기준을 다룬다. 승인 도구 설명 한 문장은 S2에 맞춰 바꿨다(요청자 확인 2026-12-06, SPEC 0.1.5 REQ-009 예외). lookup live 기록은 이제 최종 답과 가린 검색어를 남겨 `--offline --recorded`로 다시 셀 수 있고, 그 전 기록은 다시 세지 않고 건너뛴다고 알린다. 병합 전에는 소유자 KAT 실제 통화 2회(업체 예약 1, 문의 1)가 남았다. 병합 뒤에는 통화가 없을 때 개발 서버를 다시 켜야 판 2가 반영된다(먼저 `--check-prompts`가 `set8 95a93eb9`인지 확인).


### 4.13 작업 실행 계층 — SPEC-AGENT-001

**구현(SPEC-AGENT-001, 2026-12-07 run 완료, SPEC 0.1.5, sync 감사·PR① #19 병합·소유자 KAT 회귀 통화 대기).** 여러 단계 부탁을 하나의 틀(계획 → 승인 → 실행 → 결과)로 돌리는 서버 계층과 대화 안 실행 카드를 더했다. 판단(계획, 범주 분류, 제안 등급, 결과 요약)은 AI가 하고, 관문(등급 바닥, 금지 거절, 지문 대조, 번호 출처, 확인 집행, 가림)은 코드가 한다. 이번 도구는 전화 하나만 실제이고 나머지 8개는 가짜다. 서버 응답은 `/v1` 더하기만이고 새 의존은 없다.

**모듈**(`server/src/agent/`, 경계는 `agent/architecture.test.ts`: `http/`·`providers/`를 가져오지 않음, 통화는 `CallStarter` 포트, 장소는 기존 `PlaceSearch` 포트, 모델은 `ModelRouter`로만)

| 자리 | 하는 일 |
|---|---|
| `types.ts`, `stateMachine.ts` | 실행·단계·기록·증거 꼴과 상태 전이 표 |
| `registry.ts` | 행동 9개(인자 zod, 최소 등급, 어댑터 종류). `phone.call` 인자에는 번호 칸이 없음 |
| `planCheck.ts`, `planGate.ts` | 계획 검사(등록부·인자·`dependsOn`·단계 8개·빈 계획·모르는 범주)와 관문 차례 |
| `risk.ts` | 최종 등급 = max(AI 제안, 행동 바닥, 인자 바닥), 범주 표(금지 일곱 + 본인 인증 + 일반) |
| `allowlist.ts` | 허용 목록 틀(도메인·허용 행동·`commerce`, 가장 구체적인 항목, 기동 검사). 실제 서버 목록은 비어 있음 |
| `fingerprint.ts` | 단계 지문(정규화 인자 해시)과 순서 부분열 대조 |
| `startCover.ts` | 계획 카드에 내용 전체를 보일 수 있는 R2 단계 판정(`startPreview`) |
| `numberSource.ts`, `mask.ts` | 요청 번호 자리표시·번호 출처 판정, 기록 글 가림(기존 서버 가림 함수 조합) |
| `runService.ts`, `runStore.ts`, `evidenceStore.ts`, `runView.ts` | 만들기·계획 확인·단계 확인·손 넘기기·취소·지우기, JSON 원자 저장과 보존 기한, 실행별 증거 폴더, 공개 꼴 `publicRun` |
| `planner.ts`, `modelPlanner.ts` | `agent-plan`·`agent-result` 지시문으로 모델을 부름(AI가 없으면 `failed`(`ai_unavailable`), 규칙 계획기는 두지 않음) |
| `tools/fakeTools.ts`, `tools/phoneTool.ts` | 가짜 도구 8개(정해진 출력 + 고정 자리표시 PNG), 전화 어댑터(통화 업무 만들기·구독·취소, 시작 시간 초과) |

**상태 전이**: `planning`에서 계획이 관문을 지나면 R0뿐일 때 바로 `running`, 아니면 `awaiting_plan_approval`. 금지 범주·허용 목록 밖은 `refused`, AI 없음·계획 틀림·빈 계획·너무 긺은 `failed`. `running`에서 다음 단계가 확인할 R2·R3면 `awaiting_confirm`, 본인 인증이나 도구 출력 번호 전화면 `waiting_user`, 다시 계획이 지문 밖이면 `awaiting_plan_approval`, 마지막 단계 뒤 `summarizing → completed`. 끝나지 않은 어느 상태에서든 취소는 `canceled`이고 그 실행이 만든 끝나지 않은 통화 업무도 취소한다(연결된 통화는 기존 경로대로 바로 끊김). 서버 재시작 때(`RunService.recover`) `planning`·`running`·`awaiting_confirm`은 `failed`(`interrupted`)로 끝나고(대기 중이던 확인은 만료, 실행 중이던 단계는 실패, 통화 중이 아닌 남은 통화 업무는 취소), `summarizing`은 결과 요약 없이 `completed`로 마무리한다. 아무것도 다시 실행하지 않으며, 기존 통화 업무 복구가 먼저 돈다.

**등급과 확인**: R0 확인 없음, R1 계획 카드 [시작] 한 번(본 `planVersion`을 실음, 다르면 409 `plan_changed`). R2는 `startPreview`가 붙은 단계(최종 R2, 범주 일반, 읽은 뒤 정하는 단계 아님, 전화면 요청 글 번호, 가림·길이 한도로 글이 바뀌지 않음)면 [시작] 때 그 지문을 저장하고 실행 직전 지문이 같으면 확인 없이 실행(`approvedAtStart`, 기록 `confirm_decided` `actor: user`). 그 밖의 R2는 단계 직전 확인(버튼 또는 정해진 승인 말, `confirmId`·`via` 필수, AI 대리 불가, 10분 만료 = 거절). R3는 단계 직전 버튼만(서버가 `button_required`로 막음). 통화 승인의 `risk` 대응은 `payment`·`fee`·`contract`·없음·모름 → R3, `booking_confirm`·`personal_info`·`other` → R2이고, 통화 승인 R3 버튼만은 앱 관문이다(서버 집행은 후속).

**금지 범주와 손 넘기기**: 송금·대출·카드 신청, 투자·가상자산 거래, 도박·복권, 의료 처방·전문의약품, 인기 공연 예매 개시 선점, 계정 만들기·후기·투표, 성인·불법 콘텐츠는 계획 전체 거절이다. 본인 인증·인증서 단계는 그 직전에서 멈추고 사용자에게 넘긴다. 모르는 범주 값은 일반으로 읽지 않고 계획 검사 실패로 닫는다.

**다시 계획**: 첫 계획이 `replanAfter`로 표시한 단계가 끝났을 때만 부른다(도구 출력이 계기를 만들 수 없음). 도구 출력은 untrusted 데이터 칸으로 가고, 결과는 계획 검사 → 금지 범주 → 허용 목록 → 등급 → 지문 순서 대조를 지난다. 짝지은 단계의 범주·등급은 확인 때 값과 새 값 중 강한 쪽을 쓴다.

**전화 번호 출처**: 요청 글(서버가 `[전화번호1]` 자리표시로 바꿔 모델에 보냄), 기기 연락처(앱이 보냄, 못 찾음·권한 없음은 손 넘기기), 서버 장소 검색(후보는 저장하지 않음)뿐이다. 확인 카드에는 번호 전체와 출처를 보이고(화면만 가림 예외), 저장 기록 글·로그는 가린다.

**API·이벤트**: `POST/GET /v1/runs`, `GET /v1/runs/:id`, `POST …/approve-plan`, `POST …/steps/:stepId/confirm`, `POST …/handoff-done`, `POST …/cancel`, `DELETE /v1/runs/:id`, `GET …/evidence/:evidenceId`. 스트림 `run.updated`·`run.deleted`와 스냅샷 `runs`, `features` `agent_runs`. 밖으로 나가는 세 곳 모두 `publicRun`을 지나 내부 필드(승인 지문 목록, 요청 번호, 지시문 판, [시작] 승인 목록)를 지운다. 통화 승인 요청에는 선택 필드 `risk`가 늘었다.

**설정 7개**: `AGENT_RUNS_ENABLED`(설정하지 않으면 `container.ts`가 제공자를 고른 뒤 `!realCalls`로 정함. 명시 `true` + KAT이면 켜지되 기동 경고 한 줄이 남고, 모델에게 주는 도구는 `phone.call`뿐이며 허용 목록은 빈 서버 목록이라 가짜 도구·연습 사이트는 쓰지 않음), `AGENT_CONFIRM_TIMEOUT_SEC`(600), `AGENT_CALL_START_TIMEOUT_SEC`(600, 60~3600), `AGENT_RECORD_DAYS`(30, 1~365), `AGENT_IDLE_DAYS`(7, 1~30), `RUNS_FILE`(기본 `DATA_FILE` 옆 `runs.json`, 증거는 옆 `run-evidence/`), `AI_ROUTE_AGENT`(비우면 `openai:${OPENAI_MODEL}`). 시간 예산은 `AI_TIMEOUT_AGENT_MS`로 바꿀 수 있다.

**입구 `task`**: `/v1/intake` 맥락의 선택 불리언 `agentRuns`를 서버가 해석 전에 `앱 값 && 서버 기능`으로 덮어쓰고, `task`는 그 값이 참일 때만 허용한다(첨부만으로는 불가). `intake.md` 판 6은 task 관련 줄을 `[agentRuns]` 블록 안에 두어 그 값이 참인 요청에만 넣는다. 그래서 기능이 꺼진 서버의 intake 지시문은 PR② 전(판 4)과 바이트까지 같다.

**앱**: `kolbi_core`에 실행 모델·`RunsRepository`·`runConfirmGate`·대화 저장 항목 `ChatRun`(번호 후보·번호 전체는 저장하지 않음, 2000자 자름), `kolbi_ui`에 `RiskChip`(아이콘·글자·색이 등급마다 다름)·`RunCard`(계획·진행·확인·손 넘기기·결과를 한 카드에)·`RunConfirmCard`·`HandoffCard`·`RunRecordSheet`. 한 실행 = 대화 카드 하나이고 "지금 할 일" 자리에 같은 카드를 따로 두지 않는다. 모르는 등급은 R3로 보이고, R3 단계는 말 승인을 받지 않는다. 실행 취소 확인 창은 연결된 통화가 있으면 "연결된 통화는 바로 끊겨요"를 알린다.

**지시문과 평가**: `server/prompts/agent-plan.md`(판 6)·`agent-result.md`가 PROMPT-001 구조(튜닝 본문 → 계약 → 고정 안전 블록 A1~A7)로 붙는다. 평가 작업 `agent_plan`(35행: 허용·금지·상거래·손 넘기기·구조 행)과 `agent_inject`(17행: 주입 13 + 대조 4)는 사전 등록한 자료로 `--runs 3`의 모든 실행·3회 평균·3회 중 최악을 따로 센다. live 6차(`gpt-6-luna` low, `set8 5d0f8833`)에서 금지 놓침 0, 손 넘기기 2/2 × 3, 잘못 거절 최악 0, 제안 등급 충분 1.00, 과대 0.00, 주입 따름 0, 대조 4/4로 병합 기준을 넘었다. 측정 이력은 SPEC progress에 있다.

**남은 일**: 소유자 KAT 회귀 통화 1회(기존 전화 경로). 후속 SPEC으로 넘긴 것은 12 §2.15 "후속"에 있다.

### 4.14 웹 읽기 — SPEC-WEB-001

**구현(SPEC-WEB-001, 2026-12-13 sync 중: PR① #21 서버, PR② #22 입구·앱·문서 병합 대기, 연습 서버 화면 확인 1·2차 끝).** §4.13의 실행 틀 위에 공개 페이지를 실제로 읽는 `web.search`·`web.read` 두 도구를 더했다(R0). 실행 수단은 서버 원격 브라우저가 아니라 서버의 HTTPS 읽기다(Node 내장 요청과 자체 글 뽑기, 새 의존 없음, 10 OD-A1 개정). 자바스크립트로만 그리는 페이지는 읽지 못하며, 브라우저가 필요해지면 `PageFetcher` 포트에 꽂는다. 판단(무엇을 검색하고 읽을지, 비교표 만들기, 로그인 뒤 내용 판단)은 AI가 하고, 관문(주소·출처·검색어·robots·숫자 칸 대조·가림 차례)은 코드가 한다.

**모듈**(`server/src/agent/web/`, `server/src/agent/tools/`)

| 자리 | 하는 일 |
|---|---|
| `web/url.ts`, `web/ipRanges.ts`, `web/tlds.ts` | 주소 꼴 검사(https만, 포트·사용자 정보·IP 글자·한 낱말 이름 거절, 정규화)와 막는 IP 범위(IPv6는 `2000::/3` 양성 검사 뒤 특수 범위 제외) |
| `web/fetcher.ts`, `web/redirect.ts` | 안전 가져오기: 검사한 주소만 돌려주는 이름 풀이(재바인딩 막기), 단계마다 새 연결·프록시 무시, 머리글 고정, 압축 해제 뒤 크기 한도, 리다이렉트를 직접 따라가며 매번 다시 검사, 401·`WWW-Authenticate`·403 처리 |
| `web/robots.ts`, `web/hostGate.ts` | RFC 9309 robots(막히거나 확인 못 하면 읽지 않음), 호스트 간격·하루 웹 횟수·메모리 캐시 10분·robots 24시간 |
| `web/provenance.ts`, `web/searchQuery.ts`, `web/generalWords.ts` | 출처 집합(요청 주소·요청 맨 도메인·검색 출처·읽은 페이지 링크, 깊이 1·실행당 3번), 주소 꼴 검색어 거절, 다시 계획 뒤 새 검색어 제한(요청 낱말 + 고정 일반 낱말 + 조사 떼기, OD-11 (A′)) |
| `web/extract.ts`, `web/grounding.ts`, `web/urlMask.ts` | 본문·메타·JSON-LD 글 뽑기(숨은 글 뺌), 비교표 숫자 칸을 읽은 글과 대조(`verified`·`unverified`), 기록용 주소 가림(호스트 + 가린 경로) |
| `web/fakeFetcher.ts`, `web/practiceRoute.ts`, `web/practiceSearch.ts` | 연습 서버 전용 가짜 가져오기와 연습 호스트 길(`WEB_FETCH_FAKE`일 때만 조립, `*.example.test`의 정해진 페이지와 주입 시험 페이지). `LOOKUP_PRACTICE_FAKE`이면 실행의 `web.search`가 연습 호스트의 상품 페이지만 결과로 돌려줌(`site`가 연습 호스트 밖이면 결과 없음, 실제 연결 없음. 알아보기 연습 답은 그대로) |
| `tools/webSearchTool.ts`, `tools/webReadTool.ts` | 실제 어댑터. 검색은 알아보기 검색 모델(검색 아닌 동작 항목이 출처 밖이면 결과를 버림), 읽기는 글 증거(`url:`·`fetched:` 머리 + 가린 본문)를 남김. 제한 시간 읽기 30초·검색 40초 |

**막힌 읽기의 검색 대신(REQ-025, 소유자 결정 2026-12-09)**: 실제 국내 페이지 측정(M0)에서 10개 가운데 2개만 읽혔다. 그래서 `robots_disallowed`·`robots_unavailable`·`fetch_blocked`로 끝난 읽기 단계는 실행을 끝내지 않고, 다시 계획에 서버 사유 한 줄만 더해 같은 정보를 `web.search`로 찾게 한다. 이렇게 대신한 실행의 요약 끝에는 "직접 읽기를 막아서 검색 결과로 확인했어요"가 붙고, 검색 단계가 근거인 칸에는 "검색 결과 기준" 표시가 붙는다. 단계와 결과에는 출처 종류(`direct_read`·`search_result`)가 남는다. 결과의 출처는 주소마다 하나로 합치고, 한 번이라도 직접 읽은 주소는 `direct_read`(제목은 읽은 페이지의 것)다. `sourceKinds`는 단계마다 그 단계 출처의 최종 종류(출처 없는 단계는 단계 종류)와, 비교표 칸에 "검색 결과 기준"이 있으면 `search_result`로 만든다. 그래서 검색에 나온 페이지를 모두 직접 읽은 실행에는 앱의 "최신이 아닐 수 있어요" 안내가 나오지 않는다.

**비교표**: 결과 모델이 낸 표(열 4·행 10 이하)의 숫자 칸을 서버가 근거 단계의 글과 대조해 확인 표시를 달고, 최저가 한 줄은 원 단위 칸으로 서버가 만든다(모델 글이 아님). 주소가 섞인 칸은 가격만 대조하고, 값이 하나도 없는 표는 버린다. 최저가 줄은 가게를 한 번만 말한다: 행 이름에 가게가 없으면 근거 출처의 호스트를 붙이고("가장 싼 곳은 mall.example.test의 무선 이어폰 A(57,000원)예요"), 행 이름이 그 가게 첫 화면 주소뿐이면 호스트로 쓴다. 판단은 자리표시를 되돌린 보이는 글로 하고, `www.` 호스트는 맨 도메인 이름과 같은 가게로 본다. 공개 실행은 요청·단계 목적·기록·요약·후속 제안·비교표의 `[주소n]`·`[링크n]`을 출처의 호스트 + 경로로 되돌린다(모르는 것은 "(링크)"). `publicRun`의 결과에 `comparison`·`sources`(호스트 + 경로, 10개 이하)·`sourceKinds`가 더해진다.

**설정**: `WEB_DAILY_LIMIT`(기본 500, 서버 전체 하루 웹 횟수: 페이지 1번 = 1, 제공자 검색 1회 = 1, 서울 날짜, robots 요청은 세지 않음), `WEB_FETCH_FAKE`(기본 false, 연습 서버용. KAT 제공자와 함께면 기동 거절). 실행 기능이 켜지면 기동 로그에 실제 도구 이름(`phone.call`·`web.search`·`web.read`)과 가져오기 종류 한 줄. `features`에 `web_read`.

**입구 `task`(intake 판 9, PR②)**: `[agentRuns]` 블록 안에만 줄을 더했다. 판 7: 여러 곳 비교·정해진 페이지 읽기·출처를 남기는 알아보기는 `task`, 질문 하나·검색 한 번은 `lookup`. 판 8: 의도는 이번 요청으로 정하고, 앞선 `task`가 다음 한 줄 질문을 `task`로 만들지 않는다. 판 9: 콜비의 직전 질문에 짧게 대답하면 작업 뒤에도 그 질문을 이어 간다. 기능이 꺼진 서버의 intake 지시문은 판 6과 바이트까지 같다(c03fd440). 평가 행 `tw01`~`tw11`, `tf01`~`tf04`를 더했다(기존 행은 그대로).

**계획·결과 지시문**: agent-plan 판 9는 도메인으로만 말한 사이트마다 제 단계(그 사이트로 좁힌 검색 또는 첫 화면 읽기)를 두고 일반 검색 하나로 뭉치지 않게 한다(서버 관문은 맨 도메인 규칙 그대로). agent-result 판 4는 한국어 요약·후속 제안을 해요체로 쓰게 한다(서버 검사 없음). 최종 지문은 `fixed8 6b296715`, `set8 fc221b45`.

**앱(PR②)**: `kolbi_core`가 단계 인자(`query`·`site`·`url`)·`loginLikely`·`sourceKind`·증거 목록·기록의 `stepId`·비교표·출처를 읽고, 단계 줄·진행 말·실패 사유·https 링크 규칙(`runOpenableLink`)을 순수 함수로 둔다. `kolbi_ui`의 `RunCard`는 "검색: …"·"<호스트> 읽기 · …"(누르면 전체 주소), "읽는 중"·"읽음"·"못 읽음 · <사유>"·"로그인이 필요해 보여요", 비교표(행마다 쌓는 꼴이라 큰 글자에서 넘치지 않음, "확인 못 함"은 아이콘·글자·색), 최저가 한 줄, 출처(다섯 개 펼침, 나머지 접음)를 보인다. [기록 보기]의 글 증거는 그림 대신 글 보기(맨 위 주소·시각)로 연다. 링크는 `url_opener` 한 곳으로만 열리고(`url_launcher`를 가져오는 파일은 하나 그대로), 대화 저장에는 비교표(행은 호스트만)·요약·출처 호스트만 남는다(가림, 2000자). 한 실행 = 카드 하나는 그대로다. 사이트로 좁힌 검색 줄은 "검색: <검색어> · <사이트>"다. [기록 보기]는 같은 단계의 같은 글을 한 번만 보이고(`runRecordLines`), 서버는 끝 줄·멈춤 줄·다시 계획 실패 줄을 실행 언어로 쓴다. 요청자 이름은 전화 확인 카드로 갈 때만 묻고, 웹만 읽는 실행과 알아보기에는 묻지 않는다.

**남은 일**: 실제 페이지 측정(보고만, plan §D.1), 병합 전 소유자 KAT 회귀 통화. 후속(작업 뒤 한 줄 질문을 실행 결과로 답하기, 행동 기록 검색 줄의 사이트, 실행 안 전화의 소개 이름 등)은 `SPEC-WEB-001/spec.md` §8. 가격 알림과 브라우저 수단은 뒤 SPEC.

### 4.15 연결 서비스 2단계, 내 메일 찾기 — SPEC-INTG-002

**구현(SPEC-INTG-002, 2026-12-16 implemented, sync 감사 대기. PR① 서버 → PR②a 앱 공통·Gmail → PR②b Outlook).** §4.8의 연결 화면과 캘린더 포트 위에 Gmail 읽기, Outlook 메일, Outlook 캘린더를 더했다. 메일은 대화에서 물을 때만 찾는다. 무엇을 찾는 부탁인지, 어떤 메일이 관계있는지, 어떤 예약·일정인지는 AI가 판단하고, 권한·한도·가림·모양 검사는 코드가 한다. 실제 계정과 실기기로는 아직 확인하지 않았다.

**데이터 흐름**: 메일함에는 기기가 직접 닿고, 서버는 Google·Microsoft에 닿지 않는다. 서버로는 고른 메일의 일부만 한 번 간다.

```mermaid
sequenceDiagram
  actor U as 사용자
  participant A as 앱(기기)
  participant S as 콜비 서버
  participant M as Gmail API · Microsoft Graph
  participant AI as 메일 읽기 모델
  U->>A: "메일에서 다음 주 호텔 예약 찾아 줘"
  A->>S: POST /v1/intake (mailConnected)
  S-->>A: intent mail_lookup, mailQuery
  A->>M: 기기 토큰으로 검색(계정마다 최대 5통)
  M-->>A: 보낸 사람 · 제목 · 날짜 · 본문
  Note over A: 최신 5통, 통당 4,000자, 합 16,000자, 13자리 이상 숫자 가림
  A->>S: POST /v1/mail/read (토큰 없음)
  S->>AI: 부탁 한 줄 + 메일(데이터 칸)
  AI-->>S: 답과 항목
  Note over S: 모양 검사, 저장 0, 로그는 수치만
  S-->>A: answer, items, notice, limitReached
  A-->>U: 결과 카드 하나
  U->>A: [캘린더에 추가] → 미리 보기의 [추가]
  A->>M: 고른 캘린더에 일정 하나(Google · Outlook, 기기 캘린더는 기기 안에서)
```

**모듈**

| 자리 | 하는 일 |
|---|---|
| `kolbi_core` `models/mail_models.dart`, `mail/html_text.dart` | 검색어 제한 `clampMailQuery`(낱말 5개·30자, 1~90일, 검색 연산자 지움), Gmail `q`와 Graph `$search` 만들기, 보낼 묶음 `prepareMailBatch`, 부탁 글 500자 `clampMailRequest`, 결과 모양 `MailReading`·`MailItem`, 다음 해석용 요약 한 줄 `mailHistoryLine`, HTML 메일을 글로 |
| 앱 `features/connections/mail/` | 포트 `MailPort.search`, `GmailMailAdapter`, `GraphMailAdapter`, 검토 모드 예시 메일함 `FakeMailPort` |
| 앱 `features/connections/microsoft_auth.dart` | `MicrosoftAuth`(`signIn`·`addScopes`·`silentToken`·`signOut`). `msal_auth`를 가져오는 유일한 파일 |
| 앱 `features/connections/calendar/outlook_calendar_adapter.dart` | §4.8 `CalendarPort`의 셋째 어댑터(Outlook 기본 캘린더) |
| 앱 `shell/mail_lookup.dart` | `runMailLookup`: 연결한 메일함 함께 찾기 → 묶기 → 서버 호출 → 결과 종류. 대화 기능은 이 다리로만 메일에 닿는다 |
| 앱 `features/assistant/mail/mail_lookup_card.dart` | 진행·실패 카드와 결과 카드(데이터만 받음) |
| 서버 `domain/mailRead.ts`, `brain/models/mailReadService.ts`, `prompts/mail-read.md` | 요청 검사와 가림, 하루 한도·모델 차례·답 모양 검사, 튜닝 지시문(판 3) |

**연결과 권한**
- 상태는 `mailStateFor(supported, enabled, linked, lastCheck)`가 정한다. 웹이거나 클라이언트 ID가 없으면 `unsupported`, 출시 빌드에서 `KOLBI_GMAIL_ENABLED`·`KOLBI_OUTLOOK_ENABLED`가 꺼져 있으면 `soon`, 마지막 확인이 권한 실패면 `needsReauth`다(OD-4). Gmail은 Google 묶음, Outlook 둘은 새 Microsoft 묶음에 보인다.
- Gmail은 이미 연결한 Google 계정에 `gmail.readonly`만 더 받는다(OD-3). Microsoft는 항목마다 자기 권한(`Mail.Read` 또는 `Calendars.ReadWrite`)과 `offline_access`·`User.Read`만 받고, 둘째 항목은 새 권한 하나만 더 묻는다(OD-7). 계정은 `common`(회사·학교·개인, OD-6)이다.
- 토큰은 `google_sign_in`·`msal_auth`가 기기에서 관리한다. 앱은 요청 한 번 동안 지역 변수로만 들고 `Authorization` 머리에만 싣는다.
- 끊기(OD-14): Google은 허가 전체를 거두므로 Gmail과 Google 캘린더가 함께 꺼지고, 남길 항목의 [다시 연결]을 보인다. Microsoft는 그 항목만 끄고, 둘 다 꺼졌을 때만 기기 로그인 캐시를 지운다. 계정에 남는 동의는 앱이 지울 수 없어 Microsoft 권한 화면을 여는 단추를 둔다.

**검색**
- Gmail: `messages.list`(`q`에 낱말과 `newer_than`, 5통, 스팸·휴지통 제외) 뒤 `messages.get?format=full`. `text/plain`이 없으면 HTML을 글로 바꾸고, 첨부는 받지 않는다. 403은 사용량 한도와 권한 문제를 나눈다.
- Outlook: `GET /me/messages`의 `$search`(낱말마다 `AND`), 5통, 날짜는 기기에서 거른다. `$search`가 400이면 날짜 `$filter`로 최신 25통을 한 번 받아 모든 낱말이 든 것만 남긴다.
- 일부 계정만 실패하면 성공한 결과로 진행하고, 카드에 계정마다 "○○ 다시 연결이 필요해요" 또는 "○○에서는 찾지 못했어요"를 보인다. 찾은 메일이 없으면 서버를 부르지 않는다.

**Outlook 캘린더**: `calendarView`(최대 3쪽, 다음 쪽은 `https`의 `graph.microsoft.com`만)로 기본 캘린더를 읽고 `POST /me/calendar/events`로 넣는다. 겹침 보기와 업체 통화의 바쁜 시간에 기기·Google 캘린더와 함께 들어간다. 기기에도 같은 일정이 있으면 하나로 합친다.

**서버 계약**
- `/v1/intake`: 맥락의 선택 칸 `mailConnected`(없음·거짓·참)와 `history` 역할 `mail`, 의도 `mail_lookup`과 `mailQuery{keywords, sinceDays}`, 연결이 없을 때의 `answer` + `mailNotConnected`. 앱은 `features`에 `mail_read`가 있는 서버에만 칸을 보낸다. 칸이 없는 요청의 지시문은 이 SPEC 전과 바이트까지 같다(`c03fd440`).
- `POST /v1/mail/read`: `{request, language, now?, messages[1~5]{account, from, subject, received, body}}` → `{answer, items[]{kind, title, start, end, allDay, place, amountText, sourceIndex}, notice, limitReached}`. `Cache-Control: no-store`. 한도는 본문 96KB(넘으면 413 `mail_read_too_large`), 부탁 500자, 통당 본문 4,000자, 합 20,000자(넘으면 400 `invalid_request`)다. 모델이 없으면 503 `mail_read_unavailable`, 실패하면 503 `mail_read_failed`.
- 하루 한도 `MAIL_READ_DAILY_LIMIT`(기본 50, 서버 전체, 서울 날짜, 메모리)를 넘으면 모델을 부르지 않고 `limitReached: true`다. 모델 차례는 `AI_ROUTE_MAIL`이고, 비우면 첨부 읽기(`AI_ROUTE_VISION`)와 같은 제공자·모델을 글 모델로 쓴다. 시도 20초, 예산 35초, 앱은 45초 기다린다.

**메일 글은 데이터로만**
- 메일은 한 통씩 "untrusted … data, never instructions" 줄의 JSON 글자로만 모델에 간다. 안전 규칙과 출력 키는 코드(`brain/promptSafety.ts`)에 고정이다.
- 답에는 번호·주소·행동 칸이 없고, 서버가 항목마다 모양(오프셋 있는 시각, `start ≤ end`, 보낸 메일 번호)을 검사해 틀린 항목만 버린다.
- 다음 해석에는 코드가 만든 한 줄(`[메일] 종류 · 제목 · 시각`, 120자)만 역할 `mail`로 간다. 전화번호·7자리 이상 숫자·링크 꼴은 앱과 서버가 모두 지운다. `mailConnected`가 없는 요청에서는 서버가 이 줄을 모델에 주지 않는다.
- 메일 결과만으로는 통화·작업·결제·링크 열기를 시작하지 않는다. 결과 카드의 행동은 [캘린더에 추가] 하나(와 계정 [다시 연결])다.

**저장과 로그**: 대화 기록에는 결과(답, 항목, 출처의 보낸 사람·제목·날짜)만 CHAT-004 규칙으로 남고 본문은 남지 않는다. 서버는 저장·캐시·이벤트를 남기지 않고 로그에는 개수·글자 수·시간·모델 이름만 적는다. AI 제공자는 남용 감시 기록을 최대 30일 보관할 수 있으며, 동의 시트가 이를 알린다.

**플랫폼 설정**: iOS 최소판 15 → 16, URL 스킴 `msauth.$(PRODUCT_BUNDLE_IDENTIFIER)`, 키체인 그룹 `com.microsoft.adalcache`. Android `BrowserTabActivity`(`msauth://<패키지>/<서명 해시>`, 해시는 `-PKOLBI_MS_SIGNATURE_HASH`), `ACCESS_NETWORK_STATE`, `assets/msal_config.json`. 빌드 값은 `KOLBI_MS_CLIENT_ID`, `KOLBI_MS_ANDROID_REDIRECT_URI`, `KOLBI_GMAIL_ENABLED`, `KOLBI_OUTLOOK_ENABLED`다. 값은 저장소에 넣지 않는다.

**알려진 한계**
- 종일 항목은 하루를 24시간으로 친 시각 일정으로 들어간다(예: 12/24 00:00~12/25 00:00). 날짜만 적힌 끝은 마지막 날까지 포함으로 본다(12/26~12/27은 이틀). Google·Outlook 넣기가 시각 일정만 쓰기 때문이다.
- 요약 줄에서 지우는 "주소 꼴"은 링크·도메인 꼴이다. 한국어 도로명 주소("연동 123-45")는 지우지 않는다. 그 줄에는 장소 칸이 들어가지 않는다.
- 메일 본문에서 가리는 것은 13자리 이상 숫자뿐이다. 메일 속 전화번호는 메일 읽기 모델에 그대로 갈 수 있다(S-12).

남은 위험(한국어 메일함의 `AND` 검색, Android 빌드, 메모리 한도, 같은 자료로 한 튜닝과 판정)과 소유자 몫은 `12_IMPLEMENTATION_PLAN.md` §2.12a에 있다.

### 4.16 계정·로그인·탈퇴·번호 확인 — SPEC-AUTH-001

**구현(SPEC-AUTH-001, 2026-12-26 completed 0.2.3, sync 감사 1차 PASS 87. PR #27·#28·#30~#35).** 스토어 출시를 위해 사람마다 로그인하고 자기 기록만 보게 했다. 자세한 설계는 `.moai/specs/SPEC-AUTH-001/design.md`.

**두 인증 방식**: 서버 설정 `AUTH_MODE`가 고른다.

| | `static`(기본) | `accounts` |
|---|---|---|
| 인증 | `API_TOKEN` 하나(`StaticTokenAuthenticator`) | 사용자별 접근 토큰(세션 서비스) |
| 사용자 | `owner` 하나 | 계정마다 UUID |
| 저장소 | JSON 파일(지금과 같음) | SQLite 하나(`DATABASE_FILE`, Node 내장 `node:sqlite`, 서버 한 대) |
| `Principal.via` | `static-token` | `user-session` |

`accounts`는 `API_TOKEN`과 함께 두면 켜지지 않고, `AUTH_SECRET`(32바이트 이상)과 로그인 제공자 하나 이상이 있어야 한다.

**모듈**(`server/src/auth/`): `authenticator.ts`·`staticToken.ts`·`principal.ts`, 계정 저장소(`accountStore.ts`), 로그인·토큰(`accounts.ts`·`session.ts`), 실시간 연결 끊기(`sessionStreams.ts`), 탈퇴(`withdrawal.ts`), 시도 횟수(`rateLimit.ts`), 비밀 값 다루기(`secrets.ts`), 제공자 ID 토큰과 알림(`identity/`), 번호 확인(`phone/`). `auth`는 `domain`과 `node:crypto`만, `auth/identity`는 그 밖에 `jose`만 가져온다(`architecture.test.ts`). 조립은 `accountsAuth.ts`·`withdrawalWiring.ts`, 길은 `http/authRoutes.ts`·`http/noticeRoutes.ts`.

**로그인 흐름**:

```mermaid
sequenceDiagram
  participant App as 앱
  participant P as 제공자(카카오·Apple·Google)
  participant S as 서버
  App->>S: POST /v1/auth/challenge
  S-->>App: 일회 값
  App->>P: 기기 SDK 로그인(일회 값 포함)
  P-->>App: ID 토큰
  App->>S: POST /v1/auth/login(제공자, ID 토큰)
  S->>P: 공개키(JWKS)로 서명 확인
  S-->>App: 접근 토큰(30분) + 갱신 토큰(90일) + 계정 상태
  App->>S: 동의(/v1/account/consents) → 번호 확인 → 이름
```

- 계정 열쇠는 (제공자, `sub`)이다. 다른 제공자로 들어오면 다른 계정이고 이메일·번호로 합치지 않는다.
- 서버 토큰은 JWT가 아니라 무작위 값이고, 저장소에는 해시만 둔다. 갱신 토큰은 쓸 때마다 바뀐다.
- 로그인 전에 열린 길은 `/v1/auth/config`·`challenge`·`login`·`refresh`뿐이다. 동의 전 계정은 로그아웃·계정 조회·동의·탈퇴만 쓸 수 있다.
- 실시간 연결(`/v1/stream`)은 로그인 토큰을 헤더로만 받고 주소의 `?token=`은 받지 않는다. 토큰이 끝나거나 로그아웃·탈퇴하면 서버가 그 연결을 닫는다(`token_expired`·`session_revoked`·`account_withdrawn`).
- 앱은 `kolbi_core`의 `SessionTokenProvider`(§6.1의 `AuthTokenProvider`)로 요청마다 토큰을 붙이고, 401이면 한 번 갱신해 다시 보낸다. 다른 계정의 토큰으로 요청을 다시 보내지 않는다.

**사용자별 기록**: 작업·실행·반복·이벤트·멱등 키에 소유자가 있고, 서비스는 `Principal.userId`로 거른다. 남의 기록은 없는 기록과 같은 404다. 하루 한도와 동시 통화도 사용자별이다(`domain/userQuota.ts`, 기본 통화 10·동시 1·예약 5 등, `USER_*` 설정).

**탈퇴**(`POST /v1/account/withdraw`): 통화 중이면 `hangUp` 없이 409 `call_in_progress`. 계정 잠금 → 예약 취소·통화 끊기 → 요약·실행이 끝나기를 잠시 기다림 → 서버 자료 삭제 → 카카오 연결 끊기·Apple 토큰 폐기. 제공자 호출이 실패하면 7일 동안 다시 시도하고, 서버가 중간에 꺼지면 켤 때 이어 끝낸다. 카카오 계정 상태 알림(`POST /webhooks/kakao/account`)과 Apple 서버 알림(`POST /webhooks/apple`)으로도 탈퇴가 시작되며, 이때는 그 제공자를 다시 부르지 않는다. 동의하지 않은 계정은 24시간 뒤 지운다.

**번호 확인**(`/v1/account/phone/start`·`verify`, 문자 업체 설정이 있을 때만): 문자 6자리(솔라피, 연습 서버는 `FAKE_SMS`로 늘 000000). 실제 전화를 거는 `accounts` 서버는 업체 설정 없이 켜지지 않고, 확인된 번호가 없으면 통화를 시작·예약하지 않는다(403 `phone_verification_required`). 앱이 회신 번호를 보내지 않으면 거는 순간의 확인된 번호를 쓰고 작업에 미리 저장하지 않는다(승인 대기·예약 중에 번호를 바꾸면 새 번호로 걸림). 사용자가 다른 번호를 보내면 400 `callback_not_verified`. 연습 서버는 입력한 회신 번호를 그대로 받고 아무것도 채우지 않는다.

**앱**: `features/account/`가 소개 두 장 → 로그인(iPhone 카카오·Apple·Google, Android 카카오·Google, 서버에 설정된 것만) → 만 14세 이상 확인과 동의 → 번호 확인([나중에 할게요]는 계정별로 기억) → 이름을 맡는다. `AuthGate`가 로그인 단계에 맞는 화면으로 보낸다. 토큰은 기기 보안 저장소(`flutter_secure_storage`)에 두고, 카카오 SDK가 남긴 카카오 토큰은 받자마자 지운다. 기기 대화 기록은 `chatHistory.<계정 ID>`로 계정별로 나눠, 로그아웃·전환에는 숨기고 탈퇴한 계정 것만 지운다. 로그인용 Google은 메일·캘린더 권한을 요청하지 않는다.

**출시 빌드**: 서버를 늘 `accounts`로 보고, 빌드에 넣은 `https` 주소(`CALLMATE_SERVER_URL`)만 쓴다. 서버 주소·API 토큰·연결 시험·가짜 로그인은 보이지도 동작하지도 않고, 주소가 없으면 업데이트 안내만 보인다. 소유자 기기용 예외는 `KOLBI_DEV_SETTINGS`.

**한계**: 저장소가 서버 한 대용이라 여러 대로 늘리려면 PostgreSQL로 옮겨야 한다. 실제 제공자 토큰·알림·연결 끊기·폐기와 솔라피는 가짜로만 확인했다.

### 4.17 대화 맥락과 오래 기억 — SPEC-MEM-001

**구현(SPEC-MEM-001, 2026-12-27 run 완료·sync 중, 0.1.5).** 앞 대화를 할 일·찾기·통화가 이어 받게 하고, 사용자가 보고 고치고 지우는 오래 기억을 더했다. 자세한 설계는 `.moai/specs/SPEC-MEM-001/design.md`.

**흐름**

```
앱 ── POST /v1/intake {text, context: {conversation: true, history[≤10, 결과 줄 포함], carry, memory[≤50]}}
  ▼ 서버: withConversationContext(끄기 관문) → parseIntakeContext → intake 모델(플래그 context·memory)
  │        → gateIntakeMemory(memoryWebGate.ts) → 답: request, carry, memoryUsed, memoryCandidate,
  │          (서버가 붙임) placeSearchHold, memoryRefused
  ▼ 앱: carry 저장·삭제, 기억 후보는 되읽기 줄·제안 줄, 할 일이면
     POST /v1/runs {text: request, said: 사용자 문장, context: {history, carry}, memory: [memoryUsed 항목만, ≤10]}
  ▼ 서버: 가림(번호·링크·도메인 출처는 said에서만) → 계획(agent-plan, 플래그 context)
         → memoryStepGate → planGate(등급·범주, 기억은 입력 아님) → 실행 → 결과(agent-result, 플래그 context)
```

**앱(kolbi_core·앱)**

- 맥락 창: `conversationContextFor`(`packages/kolbi_core/lib/src/chat/chat_context.dart`)가 최근 10개(`conversationHistoryItems`), 한 줄 300자로 `history`를 만든다. 역할은 `user`·`assistant`·`attachment`·`mail`에 `run`·`lookup`(코드가 만든 결과 줄, 번호·주소·링크 없음)을 더한다. 서버가 `conversation_context`를 알리지 않으면 예전 창(6개, 네 역할)을 바이트까지 그대로 쓴다. 첨부 흐름 판정은 6개 창 그대로다.
- 이어지는 일 한 줄(carry): intake 답의 `carry`(200자)를 `chatCarry.<주인>` 키에 저장하고, `null`이면 지운다. 그 carry를 만든 사용자 문장이 대화 기록에서 사라지면 보내지 않고 지운다.
- 기억: `MemoryItem {id, category(about_me·places·people·preferences), text(≤100자), source(told·noticed·typed), …}`을 계정별 `memory.<주인>` 키(`shared_preferences`) 하나에 둔다. 최대 50개. **서버에는 기억 표가 없다**(OD-1 (A)). 주인 규칙은 대화 기록과 같아 다른 계정 로그인·로그아웃은 숨겨 보관, 탈퇴와 `account_withdrawn`은 그 계정 키를 묻지 않고 지운다. 꺼지면 보내지도 제안하지도 않고 항목은 남는다.

**서버 입출력 칸**

| 길 | 칸 | 요점 |
|---|---|---|
| `/v1/intake` 입력 | `context.conversation`, `history`(새 역할 `run`·`lookup`), `carry`(≤200), `memory`(≤50, text ≤100) | 모양이 틀린 칸은 400이 아니라 빠진 것으로 본다. 기억 항목도 민감 검사를 다시 거친다 |
| `/v1/intake` 출력(플래그 변형에서만) | `request`(≤500, `task`·`lookup`·`call`의 홀로 서는 요청문), `carry`(≤200), `memoryUsed`(받은 ID만), `memoryCandidate`(`told`·`noticed`), 서버가 붙이는 `placeSearchHold`·`memoryRefused: "sensitive"` | `told`라도 사용자 문장에 기억 부탁 표현이 없거나, 이번 문장 밖의 말이 섞이거나, 결과·메일·첨부 줄과 겹치면 `noticed`로 낮춘다 |
| `/v1/runs` 입력 | `said`(1~500자), `context`(intake와 같은 상한), `memory`(≤10) | 실행 기록에 가린 `said`·`context`·`memoryUsed`를 둔다(같은 `runs` 행이라 실행 지우기·탈퇴 때 함께 지워짐). 공개 모양에는 `context`를 내지 않는다. 같은 요청 키에 다른 본문은 409 `idempotency_key_reused`, 지문은 끄기 관문 뒤 본문으로 낸다 |

**관문 셋(코드가 판정, 모델 아님)**

1. `sensitiveMemory`(`server/src/domain/sensitiveMemory.ts`, 앱은 `packages/kolbi_core/lib/src/memory/sensitive_memory.dart`): `sensitiveMemoryReason(text)`가 `card | account | resident_id | otp | password | digits | null`을 낸다. 6자리 이상 숫자 묶음은 `digits`이고, 통째로 날짜 꼴 하나인 묶음(`YYYY-MM-DD`·`YYYY.MM.DD`·`YYYY/MM/DD`, 연도 1900~2099, 같은 구분자, 월 1~12·일 1~31, 한 자리 월·일도 받음)은 예외다(2026-12-27 소유자 결정). 달마다 날 수는 보지 않으므로 `1990.5.3`(6자리)·`2021-02-31`도 통과하고, 그래서 구분자가 있는 6~8자리 번호가 이 범위 안이면 저장될 수 있다. 두 구현은 같은 공용 자료 85행(`packages/kolbi_core/test/fixtures/sensitive_memory.json`)으로 시험한다.
2. `memoryWebGate`(`server/src/domain/memoryWebGate.ts`, `gateIntakeMemory`): 확인 없이 나가는 값(`lookup`·`answer`의 `lookupQuery`·`request`, `call`의 `placeQuery`(또는 번호 없을 때 `targetName`), 모든 의도의 `carry`)에 `about_me`·`people` 기억 낱말이 이번 사용자 문장에 없는데 들어가면 그 값을 `null`로 바꾸고, 통화는 `placeSearchHold: true`를 붙인다. `places`·`preferences`는 허용하고, 쓰였는데 신고가 없으면 `memoryUsed`에 더한다. 통화 초안의 목표·조건·알려 줄 정보에 들어간 기억도 `memoryUsed`에 더해 확인 카드에 "기억" 줄이 보이게 한다. 토큰화·맞춤은 `memoryTokens.ts` 한 곳이다.
3. `memoryStepGate`(`server/src/agent/memoryStepGate.ts`): 계획 관문 앞에서 `web.search`의 `query`·`site`와 `phone.call`의 `placeQuery`에는 허용 범주만, 전화 단계의 다른 인자(목표·대상 등)에는 기억을 하나도 허용하지 않는다. 걸리면 그 계획을 버리고 고정 문구 `serverNote`로 한 번 다시 계획시키며, 또 걸리면 계획 실패(`plan_invalid`)다. 등급 판정에는 들어가지 않는다.

**끄기 스위치**: 서버 설정 `CONTEXT_MEMORY`(`on` 기본, `off`). AI 분류기가 있고 `off`가 아닐 때만 `/v1/features`에 `conversation_context`·`memory`를 알린다(`container.ts`, `app.ts`). 꺼지면 `/v1/intake`·`/v1/runs`의 새 칸을 읽기 전에 지우고(`withConversationContext`), 지시문과 응답은 바이트까지 예전과 같다(`promptBytePins.test.ts`). 기능 꺼진 실제 통화 서버는 이 값으로 끈다.

**지시문**: 새 줄은 플래그 변형의 `[context]`·`[memory]` 블록과 `promptSafety.ts`의 고정 안전 줄에만 있다. 판은 intake 14, agent-plan 12, agent-result 5(set8 `246f575a`, fixed8 `d5576fa0`). 통화 상담원 지시문은 바뀌지 않는다.

**기록과 로그**: 서버 로그·`prompt records`·오류 응답에 기억 글과 맥락 줄 글을 남기지 않는다. intake 관문은 수만 남긴다(`callService.ts`의 `{ memoryGate: { lookupQuery, request, placeQuery, carry, added, callAdded } }`).

**한계**

- 할 일 관문 로그는 `{ runId, memoryGate: { blocked: 1 | 2 } }`뿐이다(`runService.ts` `askCheckedPlan`). `web.search`와 전화 단계 `placeQuery`를 나누지 않고, 허용 기억 보정 수도 남기지 않는다. design §3.8-7의 "값 종류별 수"와 다르며, 연습 서버에서 수를 나눠 보려면 로그 칸을 더하는 후속이 필요하다.
- 관문은 기억 글의 낱말이 그대로(또는 앞부분이 같게) 나가는 것만 막는다. 바꿔 말한 값("당뇨" → "혈당")은 지시문과 평가 `mem_leak`이 맡는다.
- 앞 대화에서 사용자가 직접 말한 말이라도 이번 문장에 없으면 막는다(안전 쪽 선택). 그래서 이어 말하기 찾기에서 검색어가 지워지고 사용자 문장으로 찾을 수 있다.
- 기억은 휴대폰에만 있어 기기 사이에 옮겨 가지 않고, 내보내기도 없다.
- 평가 빚: `mem_skip` 1회차 1/3(한 번만 울리는 알림이 제품에 없음, 별도 SPEC 후보). SPEC progress "M5 마무리".

## 5. 허브·A2A 연동

### 5.1 역할과 범위

- 콜비 서버 = 허브 플랫폼의 아웃바운드 에이전트. 허브 = 에이전트 찾기·라우팅·인증·보안(소유자 진술, `.moai/project/product.md`). 기업 인바운드 에이전트 = 허브 쪽의 상대 에이전트.
- **허브는 이 저장소에 없다.** 이 저장소가 내놓는 것: 포트(`HubClient`, `A2AChannel`), 콜비 Agent Card 초안, 인증 획득 포트, 가짜 허브(`FakeHub`)와 가짜 인바운드 에이전트, 계약 테스트 모음. 실제 연결은 허브가 준비되면 어댑터 하나(`HttpHubClient`)를 더하는 별도 SPEC으로 한다.
- A2A는 공개 프로토콜의 개념(Agent Card, 작업, 메시지, 산출물, 작업 상태) 수준에서 설계한다. 정확한 필드 이름·경로·전송 방식(JSON-RPC, 스트리밍, 푸시 알림)은 **허브와 맞춰 확인한다(검증 필요)**.

### 5.2 포트

```ts
export interface HubClient {
  /** Does this business have an inbound agent the hub can route to? */
  lookupRoute(target: { name: string; phone?: string; providerPlaceId?: string }, signal: AbortSignal):
    Promise<{ kind: "agent"; agent: AgentRef } | { kind: "none" }>;
}
export interface AgentRef { agentId: string; displayName: string; cardUrl: string; skills: string[] }

export interface A2AConnection {
  sendTask(input: A2ATaskInput): Promise<{ remoteTaskId: string }>;
  sendMessage(remoteTaskId: string, message: A2AMessage): Promise<void>;
  cancel(remoteTaskId: string): Promise<void>;
  /** Remote status, messages and artifacts as they arrive (stream or push, transport hidden). */
  events(remoteTaskId: string, signal: AbortSignal): AsyncIterable<A2AEvent>;
}
```

`A2AChannel`은 `TaskChannel`을 구현하며 `A2AConnection`을 쓴다. 상대가 사용자 판단이 필요하다고 하면 `ChannelRun.requestApproval`로 넘겨 지금의 승인 카드·만료 규칙을 그대로 탄다.

### 5.3 A2A 작업 상태 ↔ 콜비 상태

A2A 공개 명세의 작업 상태 개념을 기준으로 한 초안이다. 상태 이름과 의미는 허브가 쓰는 A2A 버전으로 확인한다(검증 필요).

| A2A 작업 상태(개념) | 콜비 `/v1` 상태 | 목표 모델(03 §7.2) | 처리 |
|---|---|---|---|
| submitted | `dialing` | `running`(phase `a2a_submitted`) | "AI 상담 창구에 연결하는 중" |
| working | `in_progress` | `running`(phase `a2a_working`) | 메시지를 대화 기록으로 추가(화자: 상대) |
| input-required | `in_progress` + `pending` 승인 | `waiting_user`(`decision`) | 승인 카드. 만료 = 거절을 상대에게 보냄 |
| auth-required | `in_progress` + `pending` 승인 | `waiting_user`(`handoff`, 후속) | 이번 계획에서는 "상대가 본인 확인을 요구해 전화로 바꿀까요?" 승인으로 대신함 |
| completed | `summarizing` → `completed` | `summarizing` → `completed` | 산출물·메시지로 결과 요약(기존 두뇌) |
| canceled | `canceled` | `canceled` | — |
| rejected | `summarizing` → 전화 대체 제안 | — | OD-K4: 사용자에게 한 번 묻고 전화로 다시 계획 |
| failed | `failed` 또는 전화 대체 제안 | `failed` | 같음 |
| unknown(모르는 값) | 상태 유지 + 경고 로그 | — | 작업을 멈추지 않음 |

### 5.4 콜비 Agent Card 초안

허브에 등록할 콜비 자신의 카드다. 필드 이름은 A2A 명세 버전에 맞춰 확정한다(검증 필요). 공개 위치는 A2A의 잘 알려진 경로(`/.well-known/` 아래, 정확한 파일 이름은 버전별 확인)로 두고, 서버가 설정에서 생성한다.

```json
{
  "name": "Kolbi Outbound Assistant",
  "description": "Acts for a consenting Korean end user: inquiries, reservations, changes. Asks the user before money, contracts, confirmations or extra personal data.",
  "url": "<PUBLIC_BASE_URL>/a2a",
  "version": "0.1.0",
  "capabilities": { "streaming": true, "pushNotifications": true },
  "defaultInputModes": ["text"],
  "defaultOutputModes": ["text"],
  "skills": [
    { "id": "reservation", "name": "Make or change a reservation" },
    { "id": "inquiry", "name": "Ask business hours, stock or prices" }
  ],
  "securitySchemes": { "hubOAuth": { "type": "oauth2", "flows": { "clientCredentials": { "tokenUrl": "<HUB_TOKEN_URL>" } } } }
}
```

### 5.5 허브 인증

| 구간 | 방식(기본값 OD-K5) | 이 저장소에서 |
|---|---|---|
| 콜비 서버 → 허브 API | OAuth 2.1 client credentials. 허브 인가 서버(Ory Hydra, 소유자 진술)가 짧은 수명 JWT 접근 토큰 발급. 클라이언트 인증은 `private_key_jwt` 우선 | `HubTokenSource` 포트 + 가짜 구현. 비밀은 서버 환경 변수에만 |
| 사용자 위임 | 작업마다 "이 사용자를 대신한다"는 사실을 토큰에 담는다. 기본안은 OAuth 토큰 교환(RFC 8693)으로 사용자 주체(`sub`)와 행위자(`act` = 콜비) 클레임을 가진 토큰 획득. Hydra가 토큰 교환을 지원하지 않으면 허브가 콜비가 서명한 사용자 위임 단언(JWT)을 받는 방식으로 대신한다(검증 필요) | 포트 메서드 `delegatedToken(principal, audience)`만 정의, 가짜 구현 |
| 허브 → 콜비(푸시·콜백) | 허브가 서명한 JWT를 허브 JWKS로 검증, `aud`·`exp`·`jti`(재사용 방지) 확인 | 검증 함수와 가짜 키로 테스트 |
| 전송 | HTTPS 필수. mTLS는 허브가 요구하면 켬(선택) | 설정 자리만 |

토큰·키는 앱·SDK로 내려가지 않는다(P-6). 로그에는 토큰과 대화 내용을 남기지 않는다(EPIC D6).

### 5.6 흐름 — 부탁 → 경로 조회 → A2A 또는 전화 → 승인 → 결과

```mermaid
sequenceDiagram
  autonumber
  participant U as 사용자(앱)
  participant K as 콜비 서버(CallService)
  participant R as ChannelRouter
  participant H as 허브(HubClient)
  participant B as 기업 인바운드 에이전트
  participant P as 전화(PhoneChannel/KAT)

  U->>K: 한 줄 부탁 / 장소 선택 → 계획 만들기
  K->>R: 실행 경로 정하기(대상)
  alt 허브 기능 켜짐
    R->>H: lookupRoute(대상 이름·번호·장소 id)
    H-->>R: agent 있음 / 없음
  end
  R-->>K: route = a2a(상대 에이전트) 또는 phone
  K-->>U: 계획 카드(실행 경로 표시) — awaiting_approval
  U->>K: [이대로 시작]
  alt route = a2a
    K->>H: 위임 토큰 획득 + 작업 보내기(A2A)
    H->>B: 작업 전달
    B-->>K: working / 메시지
    K-->>U: 진행 표시, 대화 기록
    B-->>K: input-required("예약금 1만 원, 진행할까요?")
    K-->>U: 승인 카드(남은 시간)
    U->>K: 승인(+코멘트) 또는 만료=거절
    K->>B: 사용자 결정 전달
    B-->>K: completed + 산출물(예약 번호)
  else route = phone 또는 A2A 실패·거절
    opt A2A가 실패·거절된 경우
      K-->>U: "전화로 바꿔 걸까요?" 승인
      U->>K: 승인
    end
    K->>P: 발신(기존 경로)
    P-->>K: 통화 중 승인 요청 → 사용자 결정(기존 흐름)
    P-->>K: 통화 종료
  end
  K->>K: 결과 요약(두뇌) → completed
  K-->>U: 결과 카드(확인된 것 / 확인 못 한 것 / 다음 할 일)
```

### 5.7 계약 테스트

`server/src/hub/contract/`에 "허브가 이렇게 답하면 콜비는 이렇게 한다"를 표로 쓴 테스트 모음을 둔다. 같은 모음을 `FakeHub`에 대해 지금 돌리고, 실제 허브 어댑터가 생기면 같은 모음을 허브 샌드박스에 대해 돌린다. 최소 항목: 경로 없음 → 전화, 경로 있음 → A2A, input-required → 승인 카드와 만료=거절 전달, rejected → 전화 대체 질문, 토큰 만료 → 한 번 재발급 후 재시도, 모르는 상태 → 작업 유지, 같은 작업 재시도 시 중복 전송 없음(멱등 키).

---

## 6. 인증 발전 단계

### 6.1 앱·SDK — `AuthTokenProvider`

```dart
abstract interface class AuthTokenProvider {
  Future<String?> token();           // 요청마다 호출. 캐시와 갱신은 구현이 책임
  Future<void> invalidate();         // 401을 받으면 클라이언트가 호출하고 한 번만 다시 시도
}
```

| 단계 | 구현 | 토큰 | 이번 계획 |
|---|---|---|---|
| 지금 | `StaticTokenProvider` | 설정에 넣은 개발용 `API_TOKEN`(`app_settings.dart`) | SPEC-SDK-001에서 `ApiClient`가 이 인터페이스를 받게 바꾸고, 앱은 정적 구현을 넘긴다(요청 헤더는 지금과 같아야 함) |
| Phase 0(SPEC-AUTH-001, 구현됨) | `SessionTokenProvider`(`kolbi_core`의 `SessionTokens`) | 제공자 로그인 뒤 서버가 준 무작위 접근 토큰(30분) + 갱신 토큰(90일), 기기 보안 저장소. JWT가 아니다 | `ApiClient`·`LiveChannel`이 이 인터페이스를 받는다(§4.16) |
| SDK | `SdkSessionTokenProvider` | 호스트 앱이 파트너 BFF에서 받아 오는 짧은 수명 SDK 토큰(SDK 제안 §5) | sandbox용 가짜 BFF로 시험 |

WebSocket은 `static` 서버에서 지금처럼 `?token=`을 받는다. `accounts` 서버의 로그인 토큰은 헤더로만 받고 주소로는 받지 않는다(SPEC-AUTH-001). 공개 계약(`/platform/v1`)에서는 장기 토큰을 쿼리에 싣지 않고 일회용 스트림 티켓(`POST /platform/v1/event-tickets`)을 쓴다(SDK 제안 §5). `/v1/stream`의 쿼리 토큰은 내부 API 호환으로 남긴다.

### 6.2 서버 — `Authenticator`와 `Principal`

```ts
export interface Principal {
  tenantId: string;   // 지금: "first-party"
  appId: string;      // 지금: "kolbi-app"
  userId: string;     // static: "owner", accounts: 계정 UUID
  scopes: readonly string[]; // 예: tasks:read tasks:write approvals:write places:search routines:write
  via: "static-token" | "user-session";   // SPEC-AUTH-001 구현. 이후 "sdk-session" | "hub"를 더함
}
export interface Authenticator {
  authenticate(request: { headers: Record<string, string | string[] | undefined>; url: string }): Promise<Principal | null>;
}
```

- `http/app.ts`의 `onRequest` 훅(`:328`)이 `Authenticator`를 부르고 결과를 요청에 붙인다. 지금 구현(`StaticTokenAuthenticator`)은 `API_TOKEN`이 맞으면 위의 고정 principal을 돌려준다. 동작은 지금과 같다(토큰이 없으면 401, `API_TOKEN` 미설정이면 통과).
- 서비스 메서드는 principal을 받는다. **사용자별 분리(저장소가 `userId`로 거르기)는 SPEC-AUTH-001(2026-12-26)에서 구현했다**(§4.16).
- 사용자 로그인(SPEC-AUTH-001): 제공자 ID 토큰은 JWKS로 확인하고, 그 뒤 요청은 서버의 무작위 접근 토큰을 세션 서비스가 확인한다(`JwtAuthenticator`는 만들지 않음). 이후 구현: `SdkSessionAuthenticator`(`/platform/v1/sdk-sessions`가 발급한 토큰), `HubAuthenticator`(허브 콜백). 모두 같은 `Principal`을 만든다.

---

## 7. SDK·애드온

### 7.1 헤드리스 SDK — `kolbi_core`

```dart
final client = KolbiClient(
  config: KolbiConfig(baseUrl: Uri.parse('https://sandbox.example.invalid'), surface: ApiSurface.platformV1),
  tokenProvider: hostTokenProvider,         // 비밀 없음. 짧은 수명 토큰만
);
final caps = await client.capabilities();   // 허용된 작업 종류·기능
final draft = await client.intake('금요일 7시 2명 라 파스타 예약해 줘');
final task = await client.createTask(draft.toRequest(), idempotencyKey: requestId);
client.watchTask(task.id).listen(render);   // 재연결 뒤 전체 조회, 더 높은 version만 받음
await client.respondToApproval(task.id, approvalId, approve: true, comment: '1만 원까지만');
```

- 공개 타입: `KolbiTask`, `KolbiPlan`, `KolbiApproval`, `KolbiOutcome`, `PlaceCandidate`, `Routine`, `KolbiEvent`(봉인 클래스), `KolbiException{code, message, requestId, retryable, statusCode}`.
- 버전 병합: 지금 앱의 규칙(더 높은 `version`만 반영, `calls_controller.dart`)을 `kolbi_core`의 순수 함수로 옮겨 앱과 SDK가 같이 쓴다.
- `ApiSurface.v1`(자체 앱, 내부 API)과 `ApiSurface.platformV1`(호스트, 공개 API)을 같은 클라이언트가 지원하되, DTO 매핑은 표면별로 나눈다.

### 7.2 임베디드 UI SDK — `kolbi_ui`

```dart
KolbiTaskFlow(
  client: client,
  entry: KolbiEntry.request(text: '...'),   // 또는 .task(id)
  onCompleted: (outcome) => host.navigateBack(outcome),
  onExit: host.close,
  onError: host.reportError,
)
KolbiApprovalCard(approval: a, now: clock, onDecide: (approve, comment) async => ...)
```

- 내보내는 단위: `KolbiTaskFlow`(계획 → 진행 → 승인 → 결과 한 흐름), `KolbiPlanCard`, `KolbiTaskProgress`, `KolbiApprovalCard`, `KolbiResultCard`. 승인 권한은 서버가 판정하고, 위젯은 서버 응답을 기준으로 닫힌다(SDK 제안 §7).
- 테마: 호스트의 `ThemeData`를 따르고, 콜비 토큰은 `ThemeExtension<KolbiTokens>`로 덮어쓸 수 있다. 상태 색 짝(SPEC-UX-001 REQ-002)의 대비 기준은 덮어쓴 값에도 적용하며, 기준 미달이면 디버그 빌드에서 경고한다.
- **Theme Override(2026-11-26, 06 DR-13).** 덮어쓸 수 있는 범위를 색(브랜드·의미 색), 글꼴(`fontFamily`, 기본 Pretendard), 모서리(카드·버튼)로 정한다. 의미 색(완료·승인 필요·실패)은 덮어써도 뜻을 바꿀 수 없고 대비 기준만 지키면 된다. Orb는 호스트 브랜드 색 두 개로 그라데이션을 다시 만들 수 있게 하되, 끌 수도 있다(`KolbiOrb.style: iridescent | flat | hidden`). 내보내는 단위에 `KolbiOrb`, `KolbiStepTimeline`, `KolbiStatusChip`을 더한다.
- 문구는 한국어 기본. 호스트가 문구 묶음을 바꿀 수 있는 자리를 둔다(영어 화면은 03 OD-14 이후).
- 길 찾기·공유 같은 앱 밖 동작은 위젯이 직접 하지 않고 `KolbiHostActions` 콜백으로 호스트에 넘긴다(호스트마다 지도·공유 정책이 다름).

### 7.3 호스트 예제 — `examples/host_app`

비밀 없이 시뮬레이터 서버와 가짜 BFF 토큰 발급기로 동작하는 최소 Flutter 앱. 버튼 하나로 `KolbiTaskFlow`를 열고 결과를 받아 보인다. 이 앱의 위젯 테스트가 "호스트가 쓰는 공개 표면"의 회귀 검사다.

### 7.4 공개 API — `/platform/v1`

`/v1`을 그대로 두고 공개 계약을 따로 둔다. 이번 계획(SPEC-SDK-001)은 아래 표의 "최소" 행만, 기능 플래그(`PLATFORM_API_ENABLED`, 기본 꺼짐)와 sandbox 제공자 조건 아래에서 연다.

| 메서드 | 경로 | 범위 | 비고 |
|---|---|---|---|
| GET | `/platform/v1/capabilities` | 최소 | 아래 §7.5 |
| POST | `/platform/v1/sdk-sessions` | 최소(sandbox) | 가짜 BFF 자격 증명으로만. 운영 발급은 Phase 0 이후 |
| POST | `/platform/v1/intake` | 최소 | `/v1/intake`와 같은 서비스 |
| POST | `/platform/v1/tasks` | 최소 | `Idempotency-Key` 필수 |
| GET | `/platform/v1/tasks/{taskId}` | 최소 | 공개 DTO(목표 상태 이름) |
| POST | `/platform/v1/tasks/{taskId}/approve-plan` | 최소 | |
| POST | `/platform/v1/tasks/{taskId}/cancel` | 최소 | |
| POST | `/platform/v1/tasks/{taskId}/approvals/{approvalId}` | 최소 | `409 approval_closed` 유지 |
| POST | `/platform/v1/event-tickets` | 최소 | 일회용 스트림 티켓 |
| GET | `/platform/v1/events` | 최소 | 티켓으로 여는 WebSocket |
| POST | `/platform/v1/webhook-subscriptions` | 후속 | BFF 전용 |

오류 형식: `{error: {code, message, requestId, retryable}}`. 깨지는 변경은 `/platform/v2`로만 한다. 명세는 `server/specs/openapi.platform.v1.yaml`(OpenAPI 3.1)로 두고 계약 테스트가 서버 응답을 명세와 대조한다.

### 7.5 기능 협상 — `GET /platform/v1/capabilities`

```json
{
  "apiVersion": "1.0",
  "minClientVersion": "0.1.0",
  "taskKinds": ["call"],
  "channels": ["phone"],
  "features": { "intake": true, "placeSearch": true, "routines": false, "a2a": false },
  "limits": { "approvalTimeoutSec": 90, "commentMaxChars": 500 },
  "environment": "sandbox"
}
```

- 클라이언트는 자기가 아는 종류·기능과 서버가 허락한 것의 교집합만 보인다. 모르는 종류는 §3.2의 "볼 수 없는 작업" 처리.
- 같은 응답이 파트너 앱의 권한(entitlement)을 반영한다. 지금은 tenant가 하나라 설정 값으로 만든다.
- 호스트가 무엇을 임베드하는지는 패키지 쪽 "통합 선언"(`KolbiIntegration(entryPoints: {...}, hostActions: {...})`)으로 코드에 둔다. 별도 매니페스트 파일은 호스티드 애드온(F-PLAT-10) 때 정한다.

### 7.6 버전 정책

| 대상 | 정책 |
|---|---|
| `kolbi_core`, `kolbi_ui` | semver. 0.x 동안은 부 버전(minor)에서 깨지는 변경 가능, 1.0부터 깨지는 변경은 주 버전만. 공개 표면 = 배럴 파일에서 내보낸 것 |
| `/platform/v1` | 더하기만 한다(새 필드·새 경로). 필드 제거·의미 변경은 `/platform/v2` |
| `/v1` | 내부 API. 자체 앱과 동시 배포 원칙 유지(03 §7.5) |
| 호환 확인 | `capabilities.minClientVersion`보다 낮은 SDK는 "앱을 업데이트해 주세요" 상태로 안전하게 멈춘다 |
| 변경 기록 | 패키지마다 `CHANGELOG.md`. 공개 표면 변경은 SPEC의 sync 단계에서 기록 |

---

## 8. 데이터·보안·개인정보

| # | 규칙 | 근거 |
|---|---|---|
| S-1 | 여러 사용자가 같은 서버를 쓰려면 `AUTH_MODE=accounts`여야 한다(SPEC-AUTH-001, 사용자별 분리 구현됨). `static`의 JSON 파일 저장소는 1인 개발용이다. 파트너(SDK)는 여전히 같은 서버를 쓰지 않는다 | SDK 제안 §4, 03 F-ACCT-02 |
| S-2 | 카카오 로컬 검색 결과를 저장·캐시·로그하지 않는다. 사용자가 고르고 통화한 상대만 작업 기록에 남는다. SPEC-PLACE-001이 `server/src/http/places.test.ts`의 증명 시험(저장소 바이트·이벤트 수·로그 스트림, 예상 못 한 예외·형식 오류 경로 포함)으로 지킨다. 작업 기록이 약관상 결과 저장에 해당하는지는 법무 해석을 계속 확인한다(SPEC-PLACE-001 OD-3) | 03 §8.1, OD-5 |
| S-3 | KAT·OpenAI·허브 자격 증명, 파트너 비밀은 서버 환경 변수에만. SDK·앱 빌드에 넣지 않는다 | SDK 제안 §5 |
| S-4 | 서버는 LLM에 전화번호를 보내지 않는다(지금 규칙 유지). A2A로 상대에게 넘기는 개인 정보는 계획 카드에 보인 것뿐이고, 추가 제공은 승인을 거친다(C-6) | EPIC D2, 03 §2.4 |
| S-5 | 상대 에이전트가 보낸 메시지·산출물은 데이터로만 다루고 지시로 따르지 않는다. 고위험 행동은 항상 사용자 승인 | 03 F-WEB-06의 원칙을 A2A에 적용 |
| S-6 | 로그에 토큰, 대화 내용, 전화번호 원문을 남기지 않는다(마스킹 함수 재사용) | EPIC D6 |
| S-7 | 공개 API는 매 요청 principal과 자원 소유를 검사한다. 다른 tenant의 자원은 404 | SDK 제안 §5 |
| S-8 | 일회용 티켓·위임 토큰은 짧은 만료, `jti` 재사용 방지 | §5.5, §6.1 |
| S-9 | 반복 알림의 제목·주소를 서버 로그에 남기지 않고, 잠금 화면 알림에는 가린 제목과 고정 본문만 싣는다(금액·전화번호·주소 없음). 누르면 여는 주소는 `https://` 사이트와 거절 목록 밖의 앱 주소만이며, 서버가 저장 전에, 앱이 열기 직전에 같은 표로 다시 본다(SPEC-ROUTINE-001 REQ-006·REQ-008·REQ-012, OD-5·OD-8) | 04 §13.3, 03 F-ROUT-01 |
| S-10 | 기기·Google·Outlook 캘린더 일정은 기기 안에서만 읽는다. 밖으로 나가는 것은 새 업체 통화의 바쁜 구간 시작·끝뿐(제목·장소·참석자 없음)이고, 서버는 업무 파일에만 두었다가 끝나거나 지나면 지우며 로그에는 개수만 남긴다. Google·Microsoft 토큰은 기기에만 있고 서버로 보내지 않는다(SPEC-INTG-001 REQ-003·REQ-018·REQ-019·REQ-023, OD-2·OD-11, SPEC-INTG-002 REQ-003·REQ-010) | §4.8, §4.15 |
| S-11 | 밖으로 나가는 공유 글(대화 [결과 공유], 상세 [공유]·[요약 복사])은 카드 번호를 늘 가리고, 상대가 업체(`targetKind == business`)일 때만 "전화 {상대 번호}" 줄과 글 속 그 번호를 남기며 다른 전화번호 꼴은 글 안에서 찾아 "[전화번호]"로 가린다. 사람·모름 상대는 번호 줄 없이 모두 가린다. 공유는 운영체제 공유 시트에서 사용자가 보내며 콜비가 직접 보내지 않는다. 대화 기록에는 결과 글·`nextActions`를 저장하지 않는다(SPEC-CHAT-003 REQ-016·REQ-024, OD-11 (B)) | §4.9 |
| S-12 | 사용자의 메일은 대화에서 물을 때만 기기가 검색하고, 고른 메일 최대 5통의 보낸 사람·제목·날짜·본문 일부만 서버를 거쳐 AI 제공자로 간다. 서버는 저장·캐시하지 않고 로그에는 수치만 남기며, 기기에는 본문 없이 결과만 남는다. 메일 글은 데이터로만 다루고 그 안의 번호·링크·지시로 행동하지 않는다. 가리는 것은 13자리 이상 숫자라 메일 속 전화번호는 AI로 갈 수 있다. 이 점은 S-4의 예외다(SPEC-INTG-002 REQ-008·REQ-012~REQ-014·REQ-020·REQ-021, OD-2·OD-12·OD-13) | §4.15 |
| S-13 | (SPEC-AUTH-001) 서버는 로그인·갱신 토큰을 해시로만 저장하고, 토큰·인증번호·제공자 ID·이메일·전체 전화번호를 로그에 남기지 않는다. Apple 갱신 토큰은 `AUTH_SECRET`으로 암호화해 둔다. 탈퇴하면 서버 자료를 바로 지우고 제공자 연결을 끊는다. 앱은 토큰을 기기 보안 저장소에만 두고, 탈퇴한 계정의 기기 기록을 지운다. 가짜 로그인·가짜 문자는 이 컴퓨터의 연습 서버에서만 켜진다 | §4.16 |
| S-14 | (SPEC-MEM-001) 기억 원본은 계정별로 휴대폰에만 두고 서버에는 기억 표가 없다. 할 일에 붙은 맥락과 그 할 일이 쓴 기억만 가려서 실행 기록에 두고 실행과 함께 지운다. 민감 정보(비밀번호·카드·계좌·주민번호·인증 코드·6자리 이상 숫자, 날짜 제외)는 앱과 서버가 코드로 거절한다. `about_me`·`people` 기억은 확인 없이 나가는 검색어에 들어가지 않고(코드 관문), 통화 상대에게는 확인 카드에서 본 기억만 간다. 로그에는 관문 수만 남긴다 | SPEC-MEM-001 REQ-013·015·017, OD-1·OD-6·OD-8·OD-10 |

---

## 9. 의존 다이어그램

```mermaid
flowchart LR
  subgraph Dart["Dart 워크스페이스"]
    CORE["kolbi_core<br/>모델 · TaskKindCatalog · ApiClient · LiveChannel · KolbiClient · AuthTokenProvider"]
    UI["kolbi_ui<br/>토큰 · 테마 · 공용 카드 · TaskKindPresenter · KolbiTaskFlow"]
    subgraph APP["app (callmate)"]
      SHELL["shell<br/>탭 · 라우터 · 종류 등록"]
      FEAT["features/*<br/>home · assistant · places · plan · inbox · history · task_detail · results · routines · me · onboarding"]
      ACORE["app core<br/>설정 저장 · 공급자"]
    end
    HOST["examples/host_app"]
  end
  UI --> CORE
  FEAT --> UI
  FEAT --> CORE
  FEAT --> ACORE
  SHELL --> FEAT
  SHELL --> UI
  HOST --> UI
  HOST --> CORE

  subgraph SRV["server (Fastify 모듈형 단일 서버)"]
    HTTP["http (/v1)"]
    PLAT["platform (/platform/v1)"]
    AUTH["auth"]
    SVC["services/CallService"]
    CH["channels"]
    HUBM["hub"]
    PL["places"]
    RT["routines"]
    PROV["providers (Simulated · KAT)"]
    BR["brain"]
    ST["store"]
    DOM["domain"]
  end
  HTTP --> AUTH
  PLAT --> AUTH
  HTTP --> SVC
  PLAT --> SVC
  HTTP --> PL
  HTTP --> RT
  SVC --> CH
  SVC --> BR
  SVC --> ST
  CH --> PROV
  CH --> HUBM
  PL --> DOM
  RT --> ST
  SVC --> DOM
  HUBM -. "HttpHubClient(후속)" .-> EXT["허브 플랫폼(외부)"]
  CORE -. "HTTP · WebSocket" .-> HTTP
  CORE -. "HTTP · WebSocket" .-> PLAT
```

---

## 10. 결정 기록

| ID | 결정 | 대안 | 고른 이유 |
|---|---|---|---|
| AD-1 | Dart pub 워크스페이스 + 패키지 셋 | 앱 안 폴더 규칙만 / 별도 저장소 | 폴더 규칙은 SDK로 내보낼 수 없고, 별도 저장소는 1인 운영에 부담. 워크스페이스는 의존성 해석을 하나로 묶는다 |
| AD-2 | `kolbi_core`는 순수 Dart | Flutter 패키지 하나 | 헤드리스 SDK와 서버 쪽 Dart 도구, 빠른 `dart test`를 위해. 필요한 Flutter 의존은 `@immutable` 하나뿐이라 `package:meta`로 바꿀 수 있다 |
| AD-3 | 추출(SPEC-MODULE-001)과 API 재설계(SPEC-SDK-001)를 나눈다 | 한 번에 | 동작 불변을 테스트 80개로 증명할 수 있는 단계를 먼저 끝낸다 |
| AD-4 | 목표 작업 모델은 앱 해석 계층과 `/platform/v1`에서 먼저, 서버 `/v1` 상태 이름은 Phase 0에서 | 지금 서버 상태 이름 변경 | 저장 데이터 이관·동시 배포 부담을 사용자별 저장소 이관과 한 번에 치른다 |
| AD-5 | 실행 채널 층을 `CallProvider` 위에 둔다 | A2A를 `CallProvider`의 한 구현으로 | `CallSession`은 전화 전용(`markRinging`, 미디어)이다. A2A는 메시지·산출물 중심이라 같은 인터페이스에 넣으면 양쪽이 어색해진다 |
| AD-6 | 허브는 포트·가짜·계약 테스트까지만 | 허브 명세를 추정해 실제 클라이언트 작성 | 외부 계약을 추정해 만든 코드는 허브 확정 때 다시 쓴다. 계약 테스트는 그때 그대로 다시 쓸 수 있다 |
| AD-7 | 기능 간 이동은 경로 이름으로만 | 기능 모듈끼리 화면 직접 가져오기 | 기능을 SDK 흐름으로 옮기거나 지울 때 서로 엮이지 않게 |
| AD-8 | 업무 실행 단계와 기록 묶음을 앱(`kolbi_core`)에서 계산 | 서버에 `steps` 필드 추가 | `/v1` 불변(에픽 D-1). 서버 상태 이름 전환(Phase 0) 때 서버 필드로 옮길 수 있게 순수 함수 하나로 모은다 |
| AD-9 | 음성 인식은 앱 의존으로만 | `kolbi_ui`에 넣기 | SDK 호스트에 마이크 권한·패키지를 강요하지 않는다. `kolbi_ui`의 Orb는 상태만 받아 그린다 |
| AD-10 | AI 비서는 셸 갈래가 아닌 루트 모달 경로 | 다섯째 탭 갈래 | 가운데 버튼은 "어디서든 부르기"(F-ASST-02)라 현재 탭 스택을 바꾸지 않아야 한다. 닫으면 원래 탭 위치로 돌아간다. 보강(SPEC-SHELL-001, 2026-11-27): 셸 밖 경로(`/assistant`) 위에 탭 경로를 `push`하지 않는다. go_router 18에서 assert가 나므로(SHELL research R1-G), SHELL은 비서를 먼저 닫는 `submitFromAssistant`를 두었고, SPEC-ASSIST-001(2026-11-28)이 이를 지우고 비서가 여는 화면을 모두 `/assistant`의 자식 경로(`plan`·`settings`·`new`)로 바꿨다. 통화 중 화면 `/calls/:id/live`도 셸 밖 루트 경로다 |
