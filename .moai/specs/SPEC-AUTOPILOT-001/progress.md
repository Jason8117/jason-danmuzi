# SPEC-AUTOPILOT-001 진행 기록

## §E.1 Plan-phase Audit-Ready Signal

- plan_status: audit-ready
- plan_complete_at: 2026-11-29
- spec_version: 0.1.3 (draft, 2026-11-29 소유자 OD 결정과 plan-audit 1차·2차 반영)
- base_sha: 559af37 (SPEC-ROUTINE-001 병합 직후 `main`. 계획 문서는 아직 커밋 전. run_start_sha는 run에서 기록)
- tier: M (서버 변경 없음. `kolbi_core` 순수 함수 셋·값 타입·`ServerInfo.provider` + 앱 새 화면 하나·경로 하나·설정 칸 하나·서버 정보 shell 다리와 비서·장소 선택 분기, 18개 파일, 600~900줄 예상. 파일 수가 M 안내(5~15개)를 셋 넘지만 그 셋은 한 줄 더하기 둘(`ServerInfo.provider`, `assistant_test.dart` 사전 값)과 얇은 shell 다리 하나(`server_info.dart`)이고 줄 수·REQ·AC가 M 범위라 M 유지, plan-audit 1차도 M 유지를 인정함, `plan.md` §E. 에픽 개요 §4.5는 Tier를 정하지 않았음), harness: standard (권장, 발신 시점이 바뀌는 안전 경계라 thorough도 고려), methodology: tdd, mode: serial
- artifacts: spec.md, plan.md, acceptance.md, progress.md (Tier M이라 design.md·research.md 없음. 판단 규칙과 예시 표는 `plan.md` §A.2·§A.3, 화면 상태는 §A.4)
- counts: 16 REQ / 16 AC (Tier M 상한 16 / 16, 0.1.1~0.1.3에서 바뀌지 않음. 감사 지적은 기존 REQ·AC에 넣음). 고정 예시 표: `autoDialReady` 15줄, `autoPickFor` 28줄
- depends_on: SPEC-PLACE-001 (`completed`), SPEC-ASSIST-001 (`completed`) — 두 spec frontmatter 기준. 순서상 SPEC-HUB-001보다 앞(에픽 §2 표의 AUTOPILOT 행은 sync에서 갱신)
- owner decisions folded in (2026-11-29, 다시 묻지 않음): 계획 카드 확인 → 카운트다운, 장소 선택 → 걸 수 있는 첫 후보 자동 고르기, 안전망은 [취소]/[수정]과 손대지 않으면 진행, 통화 중 돈·약정 승인(D-7) 유지, 이름 단계 유지, 연습 모드 문구 유지, 옛 흐름은 되돌리는 설정이 아니라 사용자가 고르는 두 방식("자동 진행"/"직접 확인")이며 둘 다 시험으로 지킴
- open_decisions: OD-1~OD-13 모두 **결정(2026-11-29 소유자)** — `spec.md` §5. OD-4(연습 서버에서는 대상·번호가 정해진 부탁만 자동 진행, 장소 자동 고르기는 끔)와 OD-8(모든 사용자 기본값 "자동 진행")은 권장안과 다르게 정함, 나머지는 권장값 그대로(OD-1 5초 포함)
- auto-pick guard chosen: 실제 전화 서버로 확인됐을 때만(`realCalls == true`, 연습 서버·모름이면 끔), AI 해석일 때만, 검색어 출처가 서버 검색어·대상 이름일 때만(문장 규칙이면 안 함), 검색어 4낱말 이하·30자 미만, 어디서 찾았는지 분명할 때만(근처 검색이면 위치를 썼을 때, 근처가 아니면 서버 검색어에 지역 낱말과 업종 낱말이 함께 있을 때. 이름 출처는 근처 검색만), 결과 출처가 카카오, 서버 순서의 첫 걸 수 있는 후보, 관련성(근처 검색은 서버 검색어면 분류로만, 대상 이름이면 이름 전체로; 근처가 아니면 이름·분류에 업종 낱말. 지역 낱말은 관련성에 안 씀). 지역 낱말 = `역`·`동`·`구`·`로`·`길` 끝말(업종 예외 목록 제외) 또는 지역 이름 목록(`시`·`군`·`읍`·`면`·`리`는 목록으로만). SCR-A02는 고른 곳의 주소를 보임. 하나라도 어기면 장소 목록(`plan.md` §A.3). 서버에 검색어 출처 칸을 더하는 안은 기존 시험 `server/src/http/app.test.ts:698-699` 수정이 필요해 고르지 않음
- practice-server rule (OD-4): 연습 서버 = `/v1/config`의 `provider == "simulated"`이고 `realCalls == false`(앱 `ServerInfo`에 `provider` 칸을 더해 읽음. `realCalls`만으로는 칸 없는 옛 서버도 거짓으로 읽혀 위험, `call_models.dart:355`). 연습 서버에서 휴리스틱 해석이 "정해졌다"는 조건: `missing` 빔, 이름 있음, 번호 E.164 꼴·막힌 번호 아님·출처가 부탁 문장 또는 지난 통화, 부탁 5~1,000자. 서버 정보는 해석이 휴리스틱일 때만 접수 뒤 최대 2초 기다리고(shell 다리 `app/lib/shell/server_info.dart`, AI 해석은 기다리지 않음) 실패·시간 초과·`provider` 없음은 연습 서버 아님
- intended test changes: `app/test/assistant_test.dart`의 공통 사전 값 `profile`(`:40-44`)에 `'callStartMode': 'confirm'` 한 줄(`acceptance.md` AC-016 표). 이유: OD-8로 기본값이 모두 "자동 진행"이 되어 AI 해석 `draftFor`(`:103-114`)를 넣는 세 시험(`:205-247`, `:631-677`, `:993-1015`)이 SCR-A02로 감. 그 밖의 기존 시험은 시험 파일을 읽어 확인한 결과 닿지 않음: 접수 대역 기본값이 빈 초안(`support/fakes.dart:118`), `places_test.dart`의 초안은 휴리스틱이고 대역 서버 정보(`support/fakes.dart:146`)에 `provider`가 없어 연습 서버 아님, 그 밖은 `/plan` 직접 열기. 기본값을 저장하지 않으므로 `places_test.dart:530-533`·`:701-704`의 저장 키 검사도 그대로. 이 판단은 코드 변경 전이라 실행으로 확인하지 못했고 M2 첫 작업에서 전체 시험으로 확인한다
- plan-audit: review-1(`.moai/reports/plan-audit/SPEC-AUTOPILOT-001-review-1.md`) PASS-with-debt 0.86(Tier M 기준 0.80). 0.1.2에서 must-fix M1~M4와 should-fix S1~S7을 모두 반영함: M1 서버 정보 shell 다리 `server_info.dart`(plan §A.2·§B.2, 파일 18개), M2 지역·위치 검사와 관련성에서 지역 낱말 빼기·이름 출처는 근처 검색만(spec REQ-007, plan §A.3 규칙 4·7과 표 17~21줄, AC-006 (7)(8), AC-007), M3 화면이 어떤 이유로든 사라지면 세기를 멈춤(spec REQ-009, plan §A.4 상태 표, AC-009 (5)(6)), M4 L2·OD-7·F-SET-01·SCR-M06·P17과의 관계와 "L1의 변형" 분류(spec §6, plan §G), S1 법적 성격(spec §4), S2 분류는 마지막 마디(plan §A.3 규칙 7·표), S3 AC-014 (2)(3)과 `autoStartBlocked` 엣지 케이스, S4 서버 정보 기다림은 휴리스틱만(REQ-004, AC-004 (4)(5)), S5 설정 화면 시험 목록(AC-016), S6 인용 `app.test.ts:698-699`와 `/v1/config` 고정 시험(`app.test.ts:463`·`:471`·`:486`, `places.test.ts:285`, plan §A.2), S7 지난 통화 번호 잔여 위험. 감사 권고대로 규칙이 바뀐 M2 때문에 2차 감사 대상
- plan-audit: review-2(`.moai/reports/plan-audit/SPEC-AUTOPILOT-001-review-2.md`) PASS-with-debt 0.91. 0.1.3에서 must-fix N1과 should-fix N2·N3을 모두 반영함: N1 지역 낱말 판정을 끝말 `역`·`동`·`구`·`로`·`길` + 업종 예외 목록, `시`·`군`·`읍`·`면`·`리`는 이름 목록으로만 바꾸고 남는 오판의 범위를 적음, SCR-A02에 고른 곳의 주소(REQ-007·REQ-008, plan §A.3·§A.4·§D, 표 22~26줄, AC-006 (1), AC-007, acceptance 잔여 위험), N2 근처 검색의 관련성은 분류로만·이름 출처는 이름 전체(규칙 7, 표 27·28줄, AC-006 (4)를 분류가 맞는 "치과" 결과로 바꿈), N3 03 `:60` 옆 P17 단계 수 재결정 sync 항목(plan §G). 감사 의견대로 변경이 규칙 문단과 표에 국한되어 3차 감사 대신 오케스트레이터 diff 확인 대상
- verified at plan time (코드, `559af37`): 계획 카드가 `autoStart: true`로 만들기(`app/lib/features/calls/presentation/plan_card_screen.dart:94-103`), 시작 조건(`:55-60`), 첫 통화 안내(`:83`), 휴리스틱 안내 문장(`:286-292`); 서버 자동 시작은 계획 뒤 `approvePlan` + 고정 첫인사(`server/src/services/callService.ts:391-433`, `:421`), 만들기 전 번호 검사(`:239-263`, `:444-449`), 접수의 `missing`·`placeQuery`(`:297-303`); 비서 보내기 순서 알림 부탁 → 이름 → 접수 → 장소/계획(`app/lib/features/assistant/assistant_screen.dart:126-156`); 장소 선택은 고른 뒤 계획 카드(`place_search_screen.dart:94-97`), 첫 검색(`place_search_controller.dart:73-91`), 초안 바꾸기(`:164-177`); 검색어 세 갈래(`packages/kolbi_core/lib/src/places/place_intent.dart:230-234`)와 30자 자르기(`:88`, `:212-217`); 걸 수 있는 후보 정의(`place_models.dart:68`); 해석 출처 기본값 heuristic(`intake_models.dart:39`); 연습용 장소 검색은 연습 통화 서버에만 조립(`server/src/container.ts:79-88`), 이름은 "연습용 {검색어} {가~마}"(`server/src/places/simulatedPlaceSearch.ts:29`); 근처 검색은 거리순(`kakaoLocalPlaceSearch.ts:53-58`); 비서 자식 경로(`app/lib/shell/app_router.dart:121-157`); 기능 간 import 허용 목록 빔(`app/test/architecture_test.dart:8`); 접수 대역 기본 빈 초안(`app/test/support/fakes.dart:118`); 시험 사전 값(`assistant_test.dart:40-48`, `places_test.dart:35-39`, `today_test.dart:26`); `/v1/intake` 키 고정 시험(`server/src/http/app.test.ts:698-699`)
- baseline (이 계획 작업에서 실행, `559af37`): `cd app && flutter --suppress-analytics test` → `00:20 +179: All tests passed!`; `cd packages/kolbi_core && dart test` → `00:00 +46: All tests passed!`; `npm --prefix server test` → `Test Files  23 passed (23)` / `Tests  469 passed (469)`
- not verified: 위 "기존 시험 영향" 판단의 실행 확인(코드가 없어 계획 단계에서는 읽기로만 확인), `FakeAccessibilityFeatures(accessibleNavigation: true)`가 `MediaQuery.accessibleNavigationOf`에 그대로 닿는지(같은 방식의 `disableAnimations`는 `accessibility_test.dart:101`에서 쓰임 — M3 첫 시험에서 확인), 설정 화면에 칸을 더했을 때 기존 설정 화면 시험(접근성·글자 크기)이 그대로인지(M2 첫 작업에서 확인), 실기기 수명 주기 전환의 종류, 실제 카카오 결과에서 관련성 검사가 맞는 곳을 놓치는 비율
- run preconditions: SPEC-PLACE-001·SPEC-ASSIST-001 `completed`(충족), 소유자 OD 결정(충족, 2026-11-29), plan-audit PASS(대기, Tier M 기준 0.80), Implementation Kickoff Approval(대기). D-11 협의는 서버를 바꾸지 않으므로 필요 없음(그래도 run은 개발 서버를 건드리지 않고 `server/.env`를 읽지 않음)
- note (계획 작업 범위): 이 작업(0.1.0 작성과 0.1.1 반영)은 `.moai/specs/SPEC-AUTOPILOT-001/` 아래 네 파일만 만들고 고쳤으며 커밋하지 않았다. 패키지를 내려받지 않았고 개발 서버를 띄우거나 건드리지 않았다. 시험 세 가지(앱·`kolbi_core`·서버)는 기준선을 재려고 실행했다

## §E.2 Run-phase Evidence

증거 파일(gitignore, 감사용으로 보관): `.moai/state/verify/SPEC-AUTOPILOT-001/{preflight,red,final}/`.

### 사전 점검 (run 시작 시점, 어떤 변경보다 먼저 기록, 2026-11-29)

- 작업 위치: worktree `/Users/jason/Documents/Jason-Danmuzi/wt-autopilot-001`, 브랜치 `feat/SPEC-AUTOPILOT-001`
- `git rev-parse HEAD` → `bf0f8f18d4b79a501a402baa71f75db4a250329b` (run_start_sha, 계획 커밋. 코드 기준선은 부모 `559af37`이며 `bf0f8f1`은 `.moai/specs/SPEC-AUTOPILOT-001/`만 더함)
- `git status --short` → (빈 출력)
- 서버 `npm --prefix server test` → `Test Files  23 passed (23)` / `Tests  469 passed (469)`
- 앱 `flutter --suppress-analytics test` → `00:20 +179: All tests passed!`, `flutter --suppress-analytics analyze` → `1 issue found.` (기존 info `test/support/fakes.dart:54:5 • use_null_aware_elements`)
- kolbi_core `dart test` → `00:00 +46: All tests passed!`, `dart analyze` → `No issues found!`
- kolbi_ui `flutter --suppress-analytics test` → `00:01 +72: All tests passed!`
- `flutter --version` → `Flutter 3.50.1 • channel stable`
- D-11: 이 run은 `server/.env`를 읽지 않고 서버를 띄우거나 멈추지 않는다(`npm run dev`·`npm start` 쓰지 않음). 서버 시험은 서버를 띄우지 않는 vitest만 돌린다.
- 원문: `.moai/state/verify/SPEC-AUTOPILOT-001/preflight/{server,app_test}.txt`

### M1 — 판단 함수와 예시 표 (`kolbi_core`)

- RED(시험 먼저): `packages/kolbi_core/test/autopilot_test.dart`(§A.2 표 15줄 + "모름" 두 모양(`null`, `provider` 없음), §A.3 표 28줄 + 16줄 두 모양, 지역 낱말 판정, `ServerInfo.fromJson`의 `provider`, `CallStartMode.parse`, `placeSearchStartFor`의 `keywordFrom` 세 갈래, `newCallRequestFor` 값, `AutoDialStart`)를 먼저 쓰고 `dart test test/autopilot_test.dart` → 컴파일 실패 `Error: Type 'PlaceKeywordFrom' not found.`, `Error: No named parameter with the name 'provider'.`, `Error: Method not found: 'autoDialReady'.` 등. 원문 `red/m1_core_red.txt`. 새 이름이라 RED는 단언 실패가 아니라 이름 없음으로 나타났다.
- GREEN: `lib/src/autopilot/autopilot.dart`(`CallStartMode`(없음 → `auto`, 모르는 값 → `confirm`), `autoDialCountdown` 5초, `AutoDialOrigin`, `AutoDialStart`, `isPracticeServer`(`provider == 'simulated' && !realCalls`), `autoDialReady`(규칙 1~6), `isRegionWord`, `autoPickFor`(규칙 0~7), `newCallRequestFor`), `call_models.dart`의 `ServerInfo.provider`(선택 인자, 글자가 아니면 `null`), `place_models.dart`의 `PlaceKeywordFrom`·`PlaceSearchStart.keywordFrom`(기본 `sentence`), `place_intent.dart`가 세 갈래를 기록, `kolbi_core.dart` 내보내기.
- 결과: `dart test` → `00:00 +54: All tests passed!`(기준 +46 + 새 8, 기존 `places_test.dart` 수정 없음), `dart analyze` → `No issues found!`.
- 서식: 새 파일 둘(`autopilot.dart`, `test/autopilot_test.dart`)에만 `dart format`. 고친 기존 파일 셋은 주변 서식에 맞춰 손으로 고침(파일 전체 서식은 하지 않음).

### M2 — 방식 값과 설정 칸

#### M2 첫 작업 기록 (plan §C M2, acceptance AC-016 표)

- `app/test/assistant_test.dart`의 공통 사전 값 `profile`에 `'callStartMode': 'confirm',` 한 줄만 더함(`git diff --stat` → `app/test/assistant_test.dart | 1 +`).
- 비서 분기를 넣기 전, 이 한 줄만 더한 상태의 앱 전체 시험: `flutter --suppress-analytics test` → `00:19 +179: All tests passed!`(원문 `preflight/m2_first_before_branch.txt`). 비서 분기를 넣은 직후의 실행은 M3에 기록한다.
- 설정 화면에 칸을 더한 뒤의 앱 전체 시험: `00:19 +181: All tests passed!`(+179 + 새 2, 원문 `preflight/m2_after_settings.txt`). 실패한 시험 0개. 설정 화면이 나오는 기존 시험(`shell_test.dart:215`·`:290`·`:450`, `trust_notice_test.dart:168`, `assistant_test.dart:601`·`:654`, `accessibility_test.dart`의 설정 화면 블록, `font_overflow_test.dart`)이 모두 수정 없이 통과했다. AC-016 표 밖에서 깨진 시험은 없다.

#### M2 본 작업

- RED(시험 먼저): `app/test/autopilot_test.dart`의 공통 도우미(`AutopilotCallsRepository`: `serverInfo` 답·예외·붙잡기, `pumpAutopilotApp`, 사전 값 `autoProfile`·`confirmProfile`·`defaultProfile`, 서버 정보 `realServer`·`practiceServer`·`unknownServer`)와 "two modes (M2)" 블록 두 시험을 먼저 쓰고 실행 → 컴파일 실패 `Error: The getter 'callStartMode' isn't defined for the type 'AppSettings'.`, `Error: The method 'setCallStartMode' isn't defined for the type 'SettingsController'.`. 원문 `red/m2_app_red.txt`.
- GREEN: `app_settings.dart`(`AppSettings.callStartMode`, 키 `callStartMode`, `CallStartMode.parse`로 읽음(없음 → `auto`, 모르는 값 → `confirm`), 기본값은 쓰지 않음, `setCallStartMode`는 바로 저장, `save()`는 지금 값을 보존), `settings_screen.dart`("AI 비서와 기록" 앞에 `SectionCard(title: '전화 거는 방식')`, `RadioGroup` + `RadioListTile` 둘, 아래 한 줄).
- 시험 쪽 발견: `RadioListTile`의 라디오는 자기 의미 노드를 만들어 타일 노드로 "merged up"된다. 그래서 `isChecked`·`isInMutuallyExclusiveGroup`은 `getSemantics(...).flagsCollection`(노드 자기 값)이 아니라 `getSemanticsData().flagsCollection`(합친 값)에서 읽는다. `isSelected`는 타일의 `selected`로 준다.
- 계획과 다른 점: AC-001·AC-002의 "부탁을 보내면 SCR-A02/계획 카드가 열린다" 부분은 SCR-A02가 생기는 M3에서 같은 시험 파일에 더한다(M2 커밋은 초록 상태로 둔다).
- 서식: 새 시험 파일에만 `dart format`. 기존 파일 둘은 한 번 `dart format`이 주변 줄까지 다시 감싸는 것을 보고 되돌린 뒤 손으로 고쳐 더하기만 남김(`git diff --stat` → `app_settings.dart | 17 +`, `settings_screen.dart | 50 +`). `flutter analyze` → 기준과 같은 info 1건.

### M3 — 카운트다운 화면과 이동

- RED(시험 먼저): `app/test/autopilot_test.dart`에 "intake path (M3)" 블록 열세 시험(AC-001, AC-003, AC-004, AC-005, AC-008, AC-009 (1)(2)(3)(5)(6), AC-010 (1), AC-011, AC-012, AC-013, AC-014, AC-015 (1)(2), `extra` 없는 `/assistant/dial`)과 AC-002 시험 끝의 "자동 진행을 고른 뒤 부탁 → SCR-A02" 부분을 먼저 쓰고 실행 → 컴파일 실패 `Error: Error when reading 'lib/features/calls/presentation/auto_dial_screen.dart': No such file or directory`, `Error: Undefined name 'AutoDialScreen'.`. 원문 `red/m3_app_red.txt`.
- GREEN: `auto_dial_screen.dart`(SCR-A02. 상태 `notice`(첫 통화 안내 대기) → `counting`/`ready`/`paused` → `starting`. 1초 `Timer.periodic`, `_done` 깃발은 요청을 보내는 순간과 `dispose`에서 세워 그 뒤 만들기가 없음, `mounted`가 아니면 `openTask`·스낵바·계획 카드 이동 없음, `resumed` 밖의 수명 주기는 `counting`을 `paused`로(돌아와도 그대로), 안내 중 앱을 벗어나면 확인 뒤에도 `paused`, `MediaQuery.accessibleNavigationOf`면 `ready`(세는 중 켜지면 바로 `ready`), 움직임 줄이기면 원 없이 숫자만, 상태 문장은 상태가 바뀔 때 한 번 공손하게 알림, 남은 초 숫자는 `ExcludeSemantics`, 고른 곳의 주소 행, [지금 걸기] 채움·[수정] 선·[취소] 글자, `starting` 중 셋 모두 비활성), `routes.dart`(`assistantDial`), `app_router.dart`(`/assistant/dial`, `extra`가 `AutoDialStart`가 아니면 `/assistant`), `navigation.dart`(`openAssistantDial`·`editAutoDial`·`cancelAutoDial`·`replaceAutoDialWithPlan`), `shell/server_info.dart`(`currentServerInfo`·`serverInfoWithin`), `assistant_screen.dart`(접수 뒤 갈래만: 방식이 `auto`이고 휴리스틱이면 `serverInfoWithin(ref, 2초)`, `autoDialReady`면 SCR-A02, 아니면 지금 갈래. 알림 부탁 분기·이름 확인은 그대로).
- 첫 실행에서 실패한 둘과 처리: (a) 세는 중 화면 낭독기가 켜질 때 다음 프레임에야 `ready`가 되던 것을 `didChangeDependencies`에서 바로 바꾸도록 고침(구현 쪽). (b) 움직임 줄이기 검사에서 `AnimatedBuilder`가 하나 잡혔는데, 따라가 보니 `ListView`의 넘침 표시(`StretchingOverscrollIndicator`)였다. 시험의 범위를 카운트다운 줄(`Key('auto-dial-countdown')`)로 좁힘(시험 쪽). 카운트다운 줄에는 움직이는 것이 없다.
- 첫 작업 확인(E7): `FakeAccessibilityFeatures(accessibleNavigation: true)`를 화면을 열기 전에 두면 SCR-A02가 `ready`로 열린다(시험 "screen readers wait for a tap; reduced motion still counts"의 (1)). 값이 `MediaQuery.accessibleNavigationOf`에 그대로 닿는다.
- M2 첫 작업의 "비서 분기를 넣은 직후" 실행: `flutter --suppress-analytics test` → `00:23 +194: All tests passed!`(원문 `preflight/m3_after_branch.txt`). 기존 시험 실패 0개, AC-016 표 밖의 기존 시험은 수정 없이 통과.
- 계획과 다른 점: (1) `navigation.dart`에 계획의 함수 셋 말고 `replaceAutoDialWithPlan` 하나를 더함. [수정](부탁 해석 출처)과 만들기 실패(REQ-014, 출처와 관계없이 계획 카드)가 같은 "SCR-A02 자리에 계획 카드" 이동을 쓰기 때문이다. (2) 휴리스틱 해석에서 서버 정보를 기다리는 2초 동안 입력의 보내기 상태(`_sending`)를 유지함(두 번 보내기 방지, 화면 변화 없음).
- 서식: 새 파일 셋과, 기준 커밋에서 이미 `dart format` 상태였던 고친 파일 넷(`assistant_screen.dart`, `navigation.dart`, `routes.dart`, `app_router.dart`)에만 적용(기준 파일을 따로 서식 검사해 바뀌는 곳이 없음을 확인). `flutter analyze` → 기준과 같은 info 1건.

### M4 — 장소 자동 고르기

- RED(시험 먼저): "place path (M4)" 블록 네 시험(AC-006 (1)~(8), AC-007 앱 부분 (a)(b)(c)(d), AC-009 (4)·(5)의 장소 출처, AC-010 (2))을 먼저 쓰고 실행 → `+16 -3`: "the first search result is picked once, only from the automatic search", "cancel and back from an auto-picked place", "edit from an auto-picked place keeps the confirm flow"가 실패(자동 고르기가 없어 SCR-A02가 열리지 않음). 원문 `red/m4_app_red.txt`. 정직하게 밝힘: "guarded results keep the place list"는 "목록이 그대로 있다"만 단언하므로 기능이 없는 RED에서도 통과했다(GREEN 뒤에 회귀를 막는 시험).
- GREEN: `place_search_controller.dart`(`PlaceResults.automatic`·`usedPosition`. `begin()`의 첫 `search`와 `acceptLocation()`/허용된 근처 시작의 첫 `_searchNearby`만 `automatic: true`, `searchArea`·`retry`·[다시 찾기]는 붙이지 않음), `place_search_screen.dart`(화면이 열릴 때 `currentServerInfo(ref)`로 서버 정보 읽기를 시작, `PlaceResults`가 오면 `_maybeAutoPick`: 방식 `auto`·`automatic`·아직 안 고름일 때 `autoPickFor`(서버 정보는 이미 읽은 값, 없으면 모름), 후보가 있으면 `draftFor` 초안과 주소로 `openAssistantDial`(출처 `place`). 한 화면에서 한 번만).
- M3 시험 하나를 고침(시험 쪽): AC-005 (9)는 "장소 목록이 열린다"만 요구하는데, 실제 서버·AI 해석의 `needsPlace`는 AC-006대로 목록 위에서 자동 고르기가 되므로 (9)는 장소 검색을 붙잡아 둔 채 "접수 뒤 SCR-A02가 아니라 장소 목록이 열린다"를 보도록 바꿈. 목록 아래 화면은 `skipOffstage: false`로 찾음.
- 결과: `flutter --suppress-analytics test test/autopilot_test.dart` → `00:13 +19: All tests passed!`, 앱 전체 `00:25 +198: All tests passed!`(원문 `preflight/m4_full.txt`), `flutter analyze` → 기준과 같은 info 1건.
- 서식: 고친 두 파일은 기준 커밋에서 서식 상태였으므로 `dart format` 적용, 시험 파일도.

### M5 — 접근성·회귀·범위

- 시험: "accessibility and scope (M5)" 블록 "autopilot screens meet the accessibility guidelines"(800×2400·글자 1.0과 360×640·글자 2.0 두 크기에서 SCR-A02 세는 중·멈춤·준비와 설정의 "전화 거는 방식" 칸에 지침 넷(`androidTapTargetGuideline`, `iOSTapTargetGuideline`, `labeledTapTargetGuideline`, `textContrastGuideline`)과 넘침 없음(`takeException() == null`), SCR-A02의 `FilledButton`은 [지금 걸기] 하나, 세 버튼을 보이게 한 뒤 누름).
- 정직하게 밝힘(시험 뒤 구현 변경): 이 블록은 시험 먼저 썼고, 첫 실행(원문 `red/m5_app_first_run.txt`)에서 360×640·글자 2.0일 때 SCR-A02의 버튼이 목록 아래로 밀려 아예 만들어지지 않았다(`Bad state: No element`). 5초 안에 [취소]를 찾으려고 화면을 내려야 하는 것은 안전 문제라고 보아, 세 버튼을 계획 카드의 [이대로 시작]처럼 화면 아래 고정 칸(`bottomNavigationBar`)으로 옮겼다. 계획 문서의 상태·문구·버튼 구성은 그대로다. 설정 화면은 `ListView`가 화면 밖 칸을 만들지 않으므로 시험에서 `scrollUntilVisible`로 칸을 끌어온다(시험 쪽).
- 결과: `flutter --suppress-analytics test test/autopilot_test.dart` → `00:14 +20: All tests passed!`.

### 최종 확인 (2026-11-29, M5 커밋 직전 작업 트리. M1~M4 커밋 `44c7e2b`·`1ebdfa4`·`b7c8eb3`·`73a8190` 위)

원문: `.moai/state/verify/SPEC-AUTOPILOT-001/final/`.

- 서버 `npm --prefix server test` → `Test Files  23 passed (23)` / `Tests  469 passed (469)`(기준선과 같음, `final/server.txt`)
- 앱 `flutter --suppress-analytics test --coverage` → `00:31 +199: All tests passed!`(기준 +179 + 새 20, `final/app_test.txt`)
- 앱 `flutter --suppress-analytics analyze` → `1 issue found.`, 기준과 같은 info `test/support/fakes.dart:54:5 • use_null_aware_elements` 하나(새 문제 0, `final/app_analyze.txt`)
- kolbi_core `dart test --coverage-path=…` → `00:00 +54: All tests passed!`(기준 +46 + 새 8), `dart analyze` → `No issues found!`
- kolbi_ui `flutter --suppress-analytics test` → `00:01 +72: All tests passed!`(기준과 같음)
- `flutter --suppress-analytics build ios --simulator --debug` → `✓ Built build/ios/iphonesimulator/Runner.app`(`final/ios_build.txt`)
- 구조 시험 `flutter test test/architecture_test.dart` → `00:00 +13: All tests passed!`("features do not import each other", "router and tab switching live in the shell", "core does not import features" 포함, `final/architecture.txt`). `kolbi_core`의 "lib/ imports no Flutter, state management, UI or app code"도 통과(`final/core_test.txt`)

#### AC 표 (모두 위 실행에 포함)

| AC | 결과 | 시험 |
|---|---|---|
| AC-001 | PASS | 앱 "everyone starts in auto mode until they choose", "the stored mode is read without saving a default" |
| AC-002 | PASS | 앱 "settings switch between the two modes at once" |
| AC-003 | PASS | 앱 "confirm mode keeps the plan card and the place list" |
| AC-004 | PASS | 앱 "a settled request counts down instead of opening the plan card"; core "autoDialReady follows the example table", "ServerInfo reads the provider" |
| AC-005 | PASS | 앱 "unsettled requests open the same screens as before"; core "autoDialReady follows the example table" |
| AC-006 | PASS | 앱 "the first search result is picked once, only from the automatic search" |
| AC-007 | PASS | core "autoPickFor follows the example table", "placeSearchStartFor records where the keyword came from", "region words are suffixes or the fixed list, minus business words"; 앱 "guarded results keep the place list" |
| AC-008 | PASS | 앱 "the countdown starts the same call as the plan card"; core "newCallRequestFor matches an untouched plan card" |
| AC-009 | PASS | 앱 "nothing is created before the countdown ends, and cancel creates nothing"((1)(2)(3)(5)(6)), "cancel and back from an auto-picked place"((4), (5) 장소 출처) |
| AC-010 | PASS | 앱 "edit goes back to the plan card or the place list"((1)), "edit from an auto-picked place keeps the confirm flow"((2)) |
| AC-011 | PASS | 앱 "screen readers wait for a tap; reduced motion still counts" |
| AC-012 | PASS | 앱 "leaving the app stops the countdown for good" |
| AC-013 | PASS | 앱 "the first call waits for the trust notice" |
| AC-014 | PASS | 앱 "a failed start falls back to the plan card" |
| AC-015 | PASS | 앱 "reminders and the name step come first; the server is untouched" + 아래 변경 범위 명령 + 서버 469, 승인 시험(`approval_card_test.dart`, `approval_flow_test.dart`)은 수정 없이 앱 전체 실행에서 통과 |
| AC-016 | PASS | 앱 "autopilot screens meet the accessibility guidelines" + 전체 회귀 + 아래 기존 시험 변경 확인 |

#### 변경 범위·경계 (원문 `final/boundary.txt`)

- `git diff --stat 559af37 -- server/` → (빈 출력)
- `git diff --stat bf0f8f1 -- server packages/kolbi_ui app/pubspec.yaml app/lib/features/calls/presentation/plan_card_screen.dart app/lib/core/widgets/trust_notice.dart app/lib/features/routines app/test/support` → (빈 출력)
- `git diff --stat bf0f8f1 -- app/test packages/kolbi_core/test` → `app/test/assistant_test.dart | 1 +`, `app/test/autopilot_test.dart | 1413 +`, `packages/kolbi_core/test/autopilot_test.dart | 524 +`
- `git diff bf0f8f1 -- app/test/assistant_test.dart` → `+  'callStartMode': 'confirm',` 한 줄뿐
- 코드 파일 18개(`kolbi_core` 6 + 앱 12), plan §B 목록과 같음. `server/.env`를 읽지 않았고 서버를 띄우거나 멈추지 않았다

#### 커버리지 (원문 `final/coverage.txt`, lcov 줄 기준)

- 새 파일: `autopilot.dart` 60/60 = 100.0%, `auto_dial_screen.dart` 162/164 = 98.8%, `server_info.dart` 4/4 = 100.0%
- 고친 파일: `assistant_screen.dart` 98.4%, `place_search_controller.dart` 98.7%, `place_search_screen.dart` 98.1%, `app_settings.dart` 97.8%, `settings_screen.dart` 95.7%, `navigation.dart` 94.8%, `place_models.dart` 100.0%, `place_intent.dart` 100.0%, `call_models.dart` 79.4%(기존 파일 전체 값, 이번에 더한 `provider` 줄은 시험됨)

#### 서식

`dart format`을 적용한 파일: 새 파일 전부(`autopilot.dart`, `auto_dial_screen.dart`, `server_info.dart`, 시험 둘)와 기준 커밋에서 이미 서식 상태였던 고친 파일(`assistant_screen.dart`, `navigation.dart`, `routes.dart`, `app_router.dart`, `place_search_controller.dart`, `place_search_screen.dart`). 서식 상태가 아니던 기존 파일(`app_settings.dart`, `settings_screen.dart`, `call_models.dart`, `place_models.dart`, `place_intent.dart`, `kolbi_core.dart`)은 손으로 더하기만 했다.

#### 남은 확인과 잔여 위험

- 소유자 화면 확인 1건(완료 정의): 연습 서버 웹 화면 검토는 아직(이 run은 서버를 띄우지 않음).
  - (sync 감사 1차 후속 주석, 2026-11-29) 오케스트레이터가 소유자 브라우저에서 확인함: "라파스타에 전화해서 금요일 7시 2명 예약해 줘 02-123-4567"이 카운트다운에 닿아 "라파스타에 5초 뒤 전화할게요"와 출처 "말씀하신 번호"가 보였고, [취소]는 문장이 남은 채 비서로 돌아감. 연습 서버의 휴리스틱은 "<이름>에/에게/한테/께 전화·연락" 꼴에서만 대상 이름을 읽으므로(`server/src/brain/heuristicBrain.ts:8`), "라 파스타 02-123-4567 …"은 계획 카드로 가는 것이 맞음. 카운트다운을 끝까지 기다려 작업이 열리는 흐름은 아직 소유자가 보지 않음
- 실제 카카오 결과에서 관련성 검사가 맞는 곳을 놓치는 비율, 실기기 수명 주기 전환의 종류는 위젯 시험으로 볼 수 없다(acceptance 잔여 위험 그대로).
- 시험 하나("guarded results keep the place list")는 기능이 없던 RED에서도 통과했다(목록이 그대로 있다는 단언이라). 회귀 방지 시험으로 둔다.

## §E.3 Run-phase Audit-Ready Signal

- run_status: audit-ready
- run_complete_at: 2026-11-29
- run_start_sha: bf0f8f18d4b79a501a402baa71f75db4a250329b
- commits: M1 `44c7e2b`, M2 `1ebdfa4`, M3 `b7c8eb3`, M4 `73a8190`, M5 = 이 기록을 담은 커밋(자기 SHA는 커밋 안에 적을 수 없음, 보고서에 적음)
- AC: 16/16 PASS(§E.2 AC 표)
- tests: 앱 +199(기준 +179), kolbi_core +54(기준 +46), kolbi_ui +72, 서버 469(그대로)
- analyze: 앱 기준과 같은 info 1건, kolbi_core 문제 없음
- deviations: (1) `navigation.dart`에 `replaceAutoDialWithPlan` 하나 더함 (2) 휴리스틱 해석의 서버 정보 대기 2초 동안 보내기 상태 유지 (3) SCR-A02의 세 버튼을 화면 아래 고정 칸에 둠(큰 글자에서도 [취소]가 늘 보이게) (4) AC-005 (9)의 시험은 장소 검색을 붙잡아 "접수 뒤 장소 목록"을 봄
- blockers: 없음
- sync 인계: `plan.md` §G 문서 항목 전부(manager-docs)

## §E.4 Sync-phase Audit-Ready Signal

```yaml
sync_complete_at: 2026-11-29
sync_commit_sha: f46eef1   # 감사 1차 후속 문서 커밋에서 채움
sync_status: completed   # 2026-11-29 sync 감사 2차 PASS-with-debt 89.0와 R1·R2 후속 수정 뒤 오케스트레이터가 올림(소유자 규칙)
sync_audit: "1차 FAIL 83.6 → 2차 PASS-with-debt 89.0, R1·R2 후속 수정"   # .moai/reports/sync-audit/SPEC-AUTOPILOT-001-audit-{1,2}.md. 1차 후속 32c226c(코드)·d267c63(문서), 2차 후속 ea8a843(R1·R2 코드·시험, spec·plan·acceptance 주석) + 이 문서 커밋
spec_version: 0.1.5   # 감사 1차 후속(REQ-013 한 문장 추가, 오케스트레이터 승인)
run_start_sha: bf0f8f1   # bf0f8f18d4b79a501a402baa71f75db4a250329b, 계획 커밋. 코드 기준선은 부모 559af37
run_commit_sha: 6aa880d   # M5(접근성·회귀·run 증거). 이 sync 커밋 직전 HEAD
milestone_commits: [44c7e2b (M1), 1ebdfa4 (M2), b7c8eb3 (M3), 73a8190 (M4), 6aa880d (M5 + run 증거)]
route: B   # 작업 폴더 /Users/jason/Documents/Jason-Danmuzi/wt-autopilot-001의 feat/SPEC-AUTOPILOT-001, PR은 아직(병합은 소유자)
pushed_state: not-pushed
measured_by: "run 단계 기록에서 옮김(§E.2 최종 확인, M5 커밋 직전 트리). manager-docs는 시험을 다시 돌리지 않음. sync는 문서만 바꿈"
server_tests_at_sync: "npm --prefix server test -> Test Files 23 passed (23) / Tests 469 passed (469) (기준선과 같음)"
app_tests_at_sync: "flutter --suppress-analytics test --coverage -> 00:31 +199: All tests passed! (기준 +179)"
app_analyze_at_sync: "flutter analyze -> 1 issue found. (기존 info test/support/fakes.dart:54:5, 새 문제 0)"
kolbi_core_tests_at_sync: "dart test -> +54: All tests passed! (기준 +46)"
kolbi_core_analyze_at_sync: "dart analyze -> No issues found!"
kolbi_ui_tests_at_sync: "flutter test -> +72 (변경 없음)"
ios_simulator_build_at_sync: "flutter build ios --simulator --debug -> ✓ Built Runner.app"
architecture_tests_at_sync: "flutter test test/architecture_test.dart -> +13: All tests passed!"
acceptance_distinct_ac_ids: 16   # grep -oE 'AC-[0-9]+' .moai/specs/SPEC-AUTOPILOT-001/acceptance.md | sort -u | wc -l -> 16. REQ/AC 16/16
ac_result: "16 / 16 PASS (§E.2 AC 표)"
coverage: "autopilot.dart 100.0% (60/60), auto_dial_screen.dart 98.8% (162/164), server_info.dart 100.0% (4/4); 고친 파일 94.8~100%, call_models.dart는 파일 전체 79.4%(더한 provider 줄은 시험됨)"
frontmatter_status_transitions:
  spec.md: in-progress -> implemented   # version 0.1.3 -> 0.1.4, updated 2026-11-29, HISTORY 0.1.4 행
spec_body_annotation:   # 본문 요구사항·인수 기준은 바꾸지 않음
  spec.md: "HISTORY 0.1.4 행만(sync 기록, AC 결과, 계획과 다른 점 넷, 소유자 웹 검토와 CHAT-001 방향)"
  acceptance.md: "잔여 위험에 sync 주석 2줄(잔여 위험 그대로·법률 검토 표시 불변, 웹 검토 시연 문장이 자동 진행 조건을 못 채움); 완료 정의 뒤 sync 주석 4줄"
changelog_entry_position: not-applicable   # 저장소에 CHANGELOG.md 없음. 사용자에게 보이는 변화는 README「전화 거는 방식」에 적음
mx_scan: skipped   # 문서만 바꾼 sync. run이 단 @MX:ANCHOR(auto_dial_screen.dart 만들기 한 곳)는 그대로
divergence:
  planned_vs_changed_files: "git diff --name-only bf0f8f1..6aa880d (.moai/specs 제외) -> 18개 = plan §B와 같음(kolbi_core 6, 앱 12). 계획 밖 파일 0"
  protected_paths: "git diff --stat 559af37..6aa880d -- server -> 출력 없음(서버 변경 0). plan_card_screen.dart, trust_notice.dart, kolbi_ui, app/pubspec.yaml, features/routines, app/test/support도 변경 0(§E.2 변경 범위)"
  plan_deviations:
    - "SCR-A02의 [지금 걸기]·[수정]·[취소]를 화면 아래 고정 칸(bottomNavigationBar)에 둠. 360×640·글자 2.0에서 버튼이 목록 밖으로 밀려 5초 안에 [취소]를 찾으려면 화면을 내려야 했기 때문(M5 첫 실행 원문 red/m5_app_first_run.txt). 상태·문구·버튼 구성은 계획 그대로"
    - "navigation.dart에 replaceAutoDialWithPlan 하나를 더함([수정](부탁 해석 출처)과 만들기 실패가 같은 'SCR-A02 자리에 계획 카드' 이동을 씀)"
    - "휴리스틱 해석에서 서버 정보를 기다리는 2초 이하 동안 보내기 상태(_sending)를 유지해 보내기 버튼을 막음(두 번 보내기 방지, 화면 변화 없음)"
    - "AC-005 (9) 시험은 장소 검색을 붙잡아 둔 채 '접수 뒤 SCR-A02가 아니라 장소 목록'을 봄(실제 서버·AI 해석의 needsPlace는 AC-006대로 목록 위에서 자동 고르기가 되므로)"
  test_notes:
    - "'guarded results keep the place list'는 기능이 없던 RED에서도 통과함(목록이 그대로 있다는 단언). 회귀 방지 시험으로 둠"
owner_decisions:
  - "OD-1~OD-13 모두 결정(2026-11-29 소유자). OD-4(연습 서버는 대상·번호가 정해진 부탁만 자동 진행, 장소 자동 고르기는 끔)와 OD-8(모든 사용자 기본값 자동 진행)은 권장안과 다름, 나머지는 권장값(OD-1 5초 포함)"
  - "plan-audit: review-1 PASS-with-debt 0.86 -> 0.1.2 반영 -> review-2 PASS-with-debt 0.91 -> 0.1.3 반영(오케스트레이터 diff 확인)"
  - "D-11: run·sync는 server/.env를 읽지 않고 개발 서버를 띄우거나 멈추지 않음. 소유자가 검토용으로 띄운 서버(8797)와 웹 서버(8790)는 sync가 건드리지 않음. 서버 코드 변경 0이라 D-11 협의는 필요 없었음"
owner_screen_review:   # 2026-11-29, 소유자가 웹 빌드와 연습 서버로 봄
  - note: "'라 파스타 02-123-4567 금요일 7시 2명 예약해 줘'에서 연습 서버의 휴리스틱 해석이 대상 이름을 뽑지 못해 계획 카드가 열림"
    decision: "의도한 안전한 대체 동작(REQ-005, autoDialReady 규칙 2). 다만 run 보고서의 시연 문장은 자동 진행 조건을 채우지 못했음을 기록함. 코드 변경 없음"
  - note: "(2026-11-29, 오케스트레이터가 소유자 브라우저에서 확인) '라파스타에 전화해서 금요일 7시 2명 예약해 줘 02-123-4567'"
    decision: "카운트다운에 닿음: '라파스타에 5초 뒤 전화할게요', 출처 '말씀하신 번호'. [취소]는 입력칸에 문장이 남은 채 비서로 돌아감. 연습 서버 휴리스틱은 '<이름>에/에게/한테/께 전화·연락' 꼴에서만 이름을 읽음을 README에 적음(감사 1차 S1)"
  - note: "부탁에서 통화까지 화면을 넘기는 방식 자체를 대화 안에서 끝내고 싶음"
    decision: "다음 SPEC으로 대화 중심 방향을 정함(가칭 SPEC-CHAT-001, 아직 쓰지 않음). 확인·수정·시작, 장소 고르기, 통화 중 진행과 승인, 결과·후속·알림을 모두 비서 대화 안에서 글·음성·대화 속 입력 양식으로 처리하고 화면 이동을 없앰. 대화가 앱의 첫 화면이 되고 탭은 보조가 됨. 03 §5.1에서 고르지 않았던 'B. 대화 홈'을 다시 보는 결정이라 03에 개정 메모를 둠. 이 SPEC의 autoDialReady·autoPickFor·newCallRequestFor와 callStartMode 설정은 그대로 다시 쓰고, 별도 화면인 SCR-A02는 대화 메시지로 바뀜. 에픽 개요 §2 예정 행과 §4.6"
known_limits:
  - "기존 사용자도 업데이트 뒤 예고 없이 자동 진행을 만남(OD-8). SCR-A02 문장과 [취소]·[수정]이 안내 역할, 설정에서 '직접 확인'을 고를 수 있음"
  - "연습 서버에서는 장소 자동 고르기를 볼 수 없음(OD-4)"
  - "지난 통화에서 온 번호는 그 사이 바뀌었을 수 있음(SCR-A02에 '지난번 통화한 번호' 출처 라벨)"
  - "지역 낱말 오판은 끝말·예외 목록·지역 이름 목록의 범위 안에 머묾(acceptance 잔여 위험). SCR-A02가 고른 곳의 주소를 보임"
  - "통화 첫마디 AI 고지·통화 중 승인(D-7)의 법률 검토 표시는 바뀌지 않음"
  - "실제 카카오 결과에서 관련성 검사가 맞는 곳을 놓치는 비율과 실기기 수명 주기 전환의 종류는 위젯 시험으로 볼 수 없음"
debt_carried:
  - "실제 전화 서버에서의 장소 자동 고르기 미확인(연습 서버에서는 꺼짐)"
  - "카운트다운을 끝까지 기다려 작업이 열리는 흐름의 소유자 화면 확인 미완(카운트다운 도달과 [취소]는 2026-11-29 소유자 브라우저에서 확인됨)"
owner_checks_pending: ["연습 서버에서 카운트다운을 끝까지 기다려 작업이 열리는지 확인(카운트다운 도달·[취소]는 확인됨)", "실제 전화 서버에서 장소 자동 고르기 확인", "실기기에서 앱 벗어남(전화 수신·알림 센터) 멈춤 확인"]
sync_audit_1_followup:   # 2026-11-29, manager-develop(tdd). RED 원문은 .moai/state/verify/SPEC-AUTOPILOT-001/red/audit1_*.txt(저장소 밖 보관, gitignore)
  fix_commit: 32c226c
  M1: "auto_dial_screen.dart _startCall: 안내 미확인이면 ensureTrustAcknowledged를 먼저 부름. RED audit1_m1_red.txt('전화하기 전에 알려 드려요' 0개, [지금 걸기]가 바로 보냄) -> GREEN"
  S1: "README 연습 서버 항목에 되는 시연 문장과 휴리스틱 꼴, progress 소유자 확인 갱신(이 문서 커밋)"
  S2: "isRegionWord: 로/길 + 음식·가게 낱말(_businessStems)은 지역 아님. 표 28 -> 30줄(29 '스시로 초밥' 없음, 30 '을지로 파스타로' 고름), plan §A.3과 시험이 같은 표. RED audit1_s2_red.txt(row 29 'OO초밥 부산점') -> GREEN"
  S3: "place_search_screen.dart _maybeAutoPick: 서버 정보가 없으면 serverInfoWithin(2초) 뒤 한 번만 판단, 그 사이 다시 검색·다른 화면이면 건너뜀. REQ-007(모름이면 고르지 않음)과 충돌 없어 구현을 택함(plan §A.3 화면 연결에 주석). RED audit1_s3_red.txt(/assistant/places) -> GREEN"
  S4: "[수정]·[취소]가 _leave()로 paused 문장으로 바꿈(_done 유지라 이동이 실패해도 만들지 않음). RED audit1_s4_red.txt('라 파스타에 3초 뒤 전화할게요' 남음) -> GREEN"
  server_tests: "npm --prefix server test -> Test Files 23 passed (23) / Tests 469 passed (469)"
  server_diff: "git diff --stat 559af37 -- server/ -> 출력 없음"
  app_tests: "flutter test -> 00:22 +201: All tests passed! (+2 새 시험, AC-013 시험은 단언 추가)"
  app_analyze: "flutter analyze -> 1 issue found. (기준선 info test/support/fakes.dart:54:5)"
  kolbi_core: "dart test -> +54: All tests passed! / dart analyze -> No issues found!"
  existing_tests_changed: "없음(app/test/support·assistant_test.dart 그대로. autopilot_test.dart 두 파일은 이 SPEC의 새 시험)"
  residual: "S4: 이동이 실패한 드문 경우 화면은 멈춘 문장을 보이지만 [지금 걸기]는 동작하지 않음(_done, 걸지 않는 안전한 쪽). [수정]·[취소]로 다시 나갈 수 있음. S2: 닫힌 낱말 목록이라 목록 밖 음식·가게 낱말(예: 마카롱길, 쭈꾸미로)은 같은 범위의 잔여 위험(2차 감사가 농협중앙로는 실제 길 이름이라 예로 맞지 않다고 지적해 바꿈)"
sync_audit_2_followup:   # 2026-11-29, manager-develop(tdd). RED 원문 .moai/state/verify/SPEC-AUTOPILOT-001/red/audit2_*.txt
  fix_commit: ea8a843
  R1: "place_search_screen.dart: _userActs(화면 누름 Listener, 후보·상세·다시 찾기에서 증가)를 기다리기 전에 기억하고, 기다린 뒤 달라졌으면 고르지 않음. 시험 'touching the list during the wait keeps it, even after coming back'(상세 시트, 계획 카드). RED audit2_r1_red.txt: 열었다 닫고 돌아온 뒤 자동 고르기가 열려 카운트다운 끝에 /calls/task-9로 감(가설이 실행으로 확인됨) -> GREEN"
  R2: "_businessStems에 돈까스·회전초밥·샤브샤브·짬뽕·순대국·삼겹살 등 29개 더함. 표 30 -> 32줄(31 '돈까스길 돈까스', 32 '회전초밥로 초밥' 모두 고르지 않음), plan §A.3과 시험이 같은 표. RED audit2_r2_red.txt(row 31 'OO돈까스 부산점') -> GREEN"
  server_tests: "npm --prefix server test -> Test Files 23 passed (23) / Tests 469 passed (469)"
  server_diff: "git diff --stat 559af37 -- server/ -> 출력 없음"
  app_tests: "flutter test -> 00:23 +202: All tests passed!"
  app_analyze: "flutter analyze -> 1 issue found. (기준선 info test/support/fakes.dart:54:5)"
  kolbi_core: "dart test -> +54: All tests passed! / dart analyze -> No issues found!"
docs_updated: [".moai/project/structure.md", ".moai/project/tech.md", ".moai/project/codemaps/{modules,entry-points,dependencies,data-flow}.md", "docs/product/{10_PRODUCT_PLAN,11_ARCHITECTURE,12_IMPLEMENTATION_PLAN}.md", "docs/planning/{03_SERVICE_FEATURE_PLAN,04_DESIGN_PLAN,06_DESIGN_DECISIONS}.md", ".moai/specs/EPIC-KOLBI-APP/overview.md", ".moai/specs/EPIC-ASSISTANT-UX/overview.md", "README.md"]
```
