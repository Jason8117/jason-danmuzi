# SPEC-CHAT-001 조사 (0.1.3)

`5a008d0`(AUTOPILOT-001 병합 직후) 작업 트리를 직접 읽어 확인한 내용이다. 시험은 돌리지 않았다(계획 단계). 기존 시험에 미치는 영향은 시험 파일을 읽어 판정했으며 run 첫 작업에서 실행으로 다시 확인한다(`plan.md` §C M1).

## R1. 지금의 부탁 흐름과 화면 이동

- 비서 보내기는 `AssistantScreen._submit` 하나다(`app/lib/features/assistant/assistant_screen.dart:134-180`). 순서: 알림 부탁(`:138-142`, `reminderDraftFor` → `showRoutineSheet`) → 이름 확인(`:143-148`, 없으면 `openAssistantSettings`) → 접수(`:151`, `requestIntake`) → 휴리스틱일 때만 서버 정보 2초 대기(`:155-160`) → 갈래(`:166-179`: `openAssistantDial` / `openAssistantPlaces` / `openAssistantPlan`).
- 비서가 여는 것은 모두 비서의 자식 경로다(`app/lib/shell/app_router.dart:122-167`). 비서는 탭 셸 밖에 있고, 탭 경로를 비서 위에 올리면 go_router 18에서 단언이 깨진다(`app/lib/shell/navigation.dart:67-68`, SHELL-001 research R1-G).
- 작업을 만들면 모든 화면을 닫고 업무 탭 상세로 간다(`openTask`, `navigation.dart:20-27`). 계획 카드(`plan_card_screen.dart:107`)와 SCR-A02(`auto_dial_screen.dart:153`)가 이 길을 탄다. 대화에 머물려면 대화 쪽 출입구는 `openTask`를 부르지 않아야 한다.
- SCR-A02 전용 이동 함수는 `openAssistantDial`(`:80-81`), `editAutoDial`(`:84-91`), `replaceAutoDialWithPlan`(`:94-95`), `cancelAutoDial`(`:98-108`)이고 경로는 `assistant-dial`(`app/lib/shell/routes.dart:24-25`, `app_router.dart:147-155`)이다. 장소 선택 화면도 `openAssistantDial`을 부른다(`app/lib/features/places/place_search_screen.dart:125-132`).

## R2. 다시 쓸 수 있는 것

| 것 | 자리 | 대화에서의 쓰임 |
|---|---|---|
| `autoDialReady`, `autoPickFor`, `newCallRequestFor`, `AutoDialStart`, `isPracticeServer` | `packages/kolbi_core/lib/src/autopilot/autopilot.dart:34-80`, `:153-213` | 갈래 판단과 카운트다운 요청 그대로 |
| `placeSearchStartFor`, `reminderDraftFor` | `kolbi_core` | 갈래 판단 그대로 |
| `taskSteps` | `packages/kolbi_core/lib/src/tasks/task_steps.dart:53` | 진행 상태 카드의 지금 단계 문장 |
| `ensureTrustAcknowledged` | `app/lib/core/widgets/trust_notice.dart:27-38`(core라 어느 기능이든 씀) | 출입구의 안내 검사 |
| `requestIntake` | `app/lib/shell/request_intake.dart:30-49` | 접수(404 → 빈 초안) |
| `serverInfoWithin`, `currentServerInfo` | `app/lib/shell/server_info.dart:10-20` | 휴리스틱 2초 대기, 장소 자동 고르기 |
| `PlaceSearchController`(상태 6종, 세대 번호로 늦은 답 버림) | `app/lib/features/places/place_search_controller.dart:7-80` | 장소 후보 카드 안에서 그대로 |
| `PlaceCard`, `PlaceDetailSheet`, `LocationConsentSheet` | `place_card.dart:38`, `place_detail_sheet.dart:9`, `location_consent_sheet.dart:11` | 후보 카드 안에서 그대로 |
| SCR-A02 상태 기계(안내 → 세기/준비 → 멈춤 → 시작, `_done` 깃발, 수명 주기, 낭독기) | `auto_dial_screen.dart:17-176` | 카운트다운 카드로 옮김 |
| `AssistantController`(받아쓰기 한 세션의 유일한 주인) | `app/lib/features/assistant/assistant_controller.dart:86-299` | 바꾸지 않음. 입력줄의 마이크가 `tapOrb`/`switchToText`/`finishSpeaking`을 그대로 부름 |
| `KolbiOrb`, 상태 칩, 단계 타임라인 | `packages/kolbi_ui/lib/src/widgets/orb.dart`, `status_chip.dart`, `step_timeline.dart` | 빈 대화 화면, 진행 상태 카드 |
| 작업 종류 등록부 방식 | `app/lib/shell/kind_registration.dart:12-36` | 대화 카드 등록부의 본보기 |

## R3. 지켜야 하는 경계

- 기능끼리 가져오기 금지: 허용 목록이 비어 있다(`app/test/architecture_test.dart:8`, 검사 `:75`). 비서가 통화·장소 기능을 직접 가져오면 깨진다. 그래서 카드는 셸 등록부로 받는다(`design.md` §2).
- 이동은 셸에만: `router and tab switching live in the shell`(`architecture_test.dart:163`). 카드의 [자세히 보기]는 `openTask`·`openAssistantPlan`·`openAssistantPlaces` 같은 셸 함수만 부른다.
- 음성·권한 패키지는 비서 기능 안에만(`:190`), 위치 패키지는 장소 기능 안에만(`:227`). 장소 후보 카드는 장소 기능 안에 있으므로 위치 읽기는 지금처럼 셸의 `locationReaderProvider`(`app/lib/shell/place_search.dart:16-18`)를 쓴다.
- 승인 알림 띠는 작업 상세·통화 중 화면이 아니면 어디서든 뜬다(`app/lib/features/calls/presentation/approval_listener.dart:25-44`). 대화 화면에서도 지금처럼 뜨고 [답하기]는 `openTask`다. 이 SPEC은 이것을 바꾸지 않는다(D-7, REQ-021).

## R4. 기존 시험 영향(읽기로 판정)

시험 이름별 판정은 `acceptance.md` AC-023 표에 적는다. 요점:

- 비서 시험(`app/test/assistant_test.dart`, 20개): 빈 대화 화면이 지금과 같으므로(REQ-002) 몰입형 배치, 마이크 사전 안내, 떠나면 받아쓰기 끔, Android 안내, 한국어 없음, 설정으로만 가능한 거부는 바뀌지 않는다. 보낸 뒤 계획 카드·설정 화면을 기대하는 7개(`:206`, `:250`, `:525`, `:588`, `:632`, `:680`, `:994`)와 인식 실패 시험(`:354`, R4.1)까지 8개가 대화 카드를 기대하도록 바뀌고, 12개는 그대로다.
- 자동 진행 시험(`app/test/autopilot_test.dart`, 23개): M2 묶음(`:268-384`, 두 방식·설정 칸)은 그대로다. M3(`:385-1075`), M4(`:1076-1388`), M5의 SCR-A02 부분(`:1389-`)은 SCR-A02를 비서에서 열어 단언하므로 화면이 없어지면 깨진다. 이 단언들을 대화 카운트다운 시험(`app/test/chat_countdown_test.dart`, 새 파일)으로 하나씩 옮긴다(AC-023 이식 표).
- 장소 시험(`app/test/places_test.dart`, 15개): 공통 도우미 `openPlaces`(`:129-150`)가 비서에서 부탁을 보내 장소 선택 화면이 열리기를 기다린다. 장소 선택 화면은 [목록 크게 보기]로 남으므로(OD-2) 도우미만 경로를 직접 여는 꼴로 바꾸면 화면 자체의 시험은 그대로다. 비서가 장소 선택을 여는지 보는 두 시험(`:161` "the assistant opens place selection only when the number is missing", `:235` "the assistant searches with the intake placeQuery")은 대화의 장소 후보 카드를 기대하도록 바뀐다.
- 셸 시험(`app/test/shell_test.dart`): `:310` "centre button opens the assistant over the current tab"의 (2)가 계획 카드가 비서 위에 열리기를 기대한다(`:326-337`). 대화의 확인 카드를 기대하도록 바뀐다. 나머지는 `/plan`을 직접 열어 바뀌지 않는다(`:96`, `:211`, `:272`, `:288`).
- 그 밖: 접근성(`accessibility_test.dart`), 첫 통화 안내(`trust_notice_test.dart:108-136`), 다시 걸기(`follow_up_test.dart:83`)는 계획 카드를 `/plan`으로 직접 열어 바뀌지 않는다. 알림 부탁(`routines_test.dart:411`)은 시트가 그대로라 바뀌지 않을 것으로 보되, 대화 기록에 사용자 말이 남는 점은 단언하지 않으므로 그대로 통과할 것으로 판정한다(실행 확인 필요).

### R4.1 plan-audit 1차 뒤 다시 읽은 것(0.1.2)

- `app/test/intake_flow_test.dart`: `:73`(보낸 뒤 '이렇게 걸어 볼게요'), `:96`(설정 화면과 `BackButton`), `:166`(빈 초안의 `plan-phone-field`·`plan-target-field`)이 비서에서 보내 계획 카드·설정 화면을 기대하므로 바뀐다. `:182`는 오류 문장을 `findsOneWidget`으로 찾고 입력칸 문장을 본다. 대화에서 접수 오류를 비서 말로만 보이고(스낵바 없음, `request_intake.dart`에 `requestIntakeResult`를 더함) 문장을 되돌리므로 그대로 통과한다고 판정.
- `app/test/assistant_test.dart:354`: 접수 뒤 `systemBack`(`:397`)이 계획 카드를 닫는 것을 전제하고, 다시 열 때 저절로 듣기(`:401`)와 Orb(`:404`)를 쓴다. 대화 배치에서는 바뀐다. 비서 시험은 모두 20개(`:138`의 `test` 포함)이고 8개가 바뀌며 12개가 그대로다(plan-audit 2차 N4로 바로잡음).
- `app/test/autopilot_test.dart`: M2 `:307`의 끝 단락(`:369-377`)이 `dialScreen`(`:225`, `find.byType(AutoDialScreen)`)과 `dialCancel`을 쓴다. `:1065`도 `dialScreen`을 쓴다. 도우미는 `:190-226`(`dialNow`·`dialEdit`·`dialCancel` `:193-195`, `tapNow` `:217`). 키 목록 단언 `storedKeys`(`:265`)는 `:1082`, `:1104`, `:1201`에서 쓰인다.
- `app/test/places_test.dart:500` "choosing a place fills the plan card": 두 번째 단락이 비서로 돌아가 [보내기](`:524`)를 다시 누른다. 도우미를 경로 직접 열기로 바꾸면 입력칸이 비어 있어 이 단락이 깨지므로 바뀐다. 저장 값 검사(`:530-545`)는 대화를 거치지 않게 되므로 그대로.
- `app/test/routines_test.dart:411`: 시트를 닫은 뒤 입력칸에 문장이 남는다는 단언(`:444`). 알림 시트 닫힘에서는 문장을 되돌리는 규칙(REQ-004)으로 그대로.
- 지금 비서는 보낸 뒤 입력칸을 비우지 않는다(`_sendTyped` `assistant_screen.dart:182-185`, 음성은 `keepAsText` `:139`·`:145`·`:164`, `assistant_controller.dart:277`). 그래서 "보내면 비운다"를 새로 정했다(REQ-004).
- SCR-A02의 "한 번만"은 위젯의 `_done`(`auto_dial_screen.dart:37`)과 `if (mounted)`(`:152-155`)에 기댄다. 대화에서는 대기 항목이 제어기에 남으므로 이 방식이 통하지 않아 제어기로 옮겼다(REQ-010).
- 장소 선택 화면의 자동 고르기 가드: `_userActs`(`place_search_screen.dart:47-49`, 늘림 `:139`·`:145`·`:151`·`:280`, 비교 `:103`·`:112`), `ModalRoute.isCurrent`(`:114`).

## R5. 검토한 다른 안

| 안 | 장점 | 버린 이유 |
|---|---|---|
| 대화를 새 기능 `features/chat`으로 따로 둠 | 비서와 분리 | 받아쓰기 제어기·마이크 안내·음성 패키지가 비서 기능 안에 묶여 있다(`architecture_test.dart:190`). 따로 두면 그 검사를 고치거나 받아쓰기를 옮겨야 한다. 비서 화면을 대화로 바꾸는 편이 바뀌는 곳이 적다 |
| 옛 비서 화면을 남기고 설정으로 고르게 함(AUTOPILOT의 두 방식처럼) | 기존 시험이 덜 바뀜 | 소유자 결정이 "대화가 기본"이다. 두 화면을 계속 지키는 비용이 세 SPEC 내내 든다. 대신 빈 대화일 때 지금 화면을 그대로 보여 시험 변경을 줄였다(REQ-002) |
| 카드를 대화 기록 안에 그대로 쌓음(메신저처럼) | 구현이 단순 | 카운트다운 카드가 스크롤로 화면 밖에 나가도 세는 문제, 지금 답할 카드가 기록에 묻히는 문제(03 §5.1의 약점)가 생긴다. 고정 대기 자리로 둘 다 막는다 |
| 대화 기록을 이 SPEC에서 바로 기기에 저장 | 한 번에 끝남 | 0.1.1에서 소유자가 기기 저장을 정했으나(OD-3), 저장·보존 기간·지우기·개인 정보 요구가 더해지면 REQ 상한 25를 넘는다. 이 SPEC은 포트와 메모리 어댑터로 자리만 만들고 기기 어댑터는 SPEC-CHAT-004에서 붙인다 |
| 명령을 서버 AI로 해석 | 자유로운 말 | 서버 변경(D-1 더하기)과 개발 서버 협의(D-11)가 필요하고, 오해석이 곧 발신으로 이어질 수 있다. 규칙표로 시작하고 시작 명령은 늘 카운트다운을 거치게 했다(REQ-017) |
| 첫 통화 안내를 대화 카드로 | 화면 이동이 더 적음 | 이미 감사를 거친 시트(`ensureTrustAcknowledged`)를 버리고 새 길을 만들면 AUTOPILOT sync-audit M1 같은 틈이 다시 생길 수 있다. 시트는 화면 이동이 아니라 대화 위에 뜨는 창이다(OD-12) |

## R6. 확인하지 못한 것

- go_router에서 대화 위로 `/assistant/plan`을 열었다 돌아올 때 대기 카드 위젯이 해제되지 않는지(비서 경로는 스택에 남으므로 해제되지 않을 것으로 보지만 실행으로 확인해야 함). 해제된다면 카운트다운은 "멈춤"으로 그려지는데, 이는 REQ-010의 안전한 방향이다.
- 대기 카드에서 `PlaceSearchController`를 쓸 때 첫 자동 검색 표시(`automatic`)가 지금처럼 동작하는지(제어기를 바꾸지 않으므로 같을 것으로 봄).
- 기존 시험 변경 범위의 실제 실행 결과. 위 판정은 읽기로 한 것이다.
