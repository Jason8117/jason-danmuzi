# SPEC-CHAT-001 인수 기준 (0.1.3)

## 공통 검증 명령

```bash
cd packages/kolbi_core && dart test                       # 규칙표 시험 포함
cd packages/kolbi_ui && flutter --suppress-analytics test  # 대화 위젯 시험 포함
cd app && flutter --suppress-analytics test                # 전체 회귀(D-2)
cd app && flutter --suppress-analytics analyze             # 기준선 대비 새 경고 없음
git diff --stat 5a008d0 -- server/                         # 빈 출력(서버 변경 없음)
git diff --name-only 5a008d0 -- app/pubspec.yaml packages/*/pubspec.yaml  # 빈 출력(새 의존 없음)
git diff --name-only 5a008d0                               # plan.md §B의 33개 파일과 이 SPEC 문서만
```

시험은 모두 가짜 저장소와 가짜 시간(`tester.pump(Duration)`)만 쓴다. 카운트다운 시험에서는 `pumpAndSettle`을 쓰지 않는다. "요청 N개"는 `CountingCallsRepository`(`app/test/support/shell_support.dart:130`)의 만들기 기록 수다(`createRequests`, `app/test/support/fakes.dart:89`). "늦은 응답"은 만들기 응답을 `Completer`로 붙잡아 둔 가짜 저장소다. 아래 "자동 진행 사전 값"은 `callStartMode`를 저장하지 않은 상태(기본 `auto`), "직접 확인 사전 값"은 `callStartMode: confirm`이다. "정해진 초안"은 `autoDialReady`를 지나는 초안(AI 해석, 이름·E.164 번호·출처 `text`, 부탁 5자 이상)이다. "음성으로 보냄"은 `FakeSpeechRecognizer`가 `SpeechFinal(문장)`을 내보내는 것이다.

## AC-001 — 저장소 포트와 저장용 항목 (REQ-001)

- Given 이름이 있는 기기, When 비서에서 부탁 하나를 보내 확인 카드가 열리고 비서를 닫았다 다시 열면, Then 사용자 말과 확인 카드가 그대로 보인다.
- Given 같은 상태, When 앱을 다시 만들면(`ProviderScope` 새로), Then 대화가 비어 지금 SCR-A01이 보인다(이 SPEC의 메모리 어댑터 기준. SPEC-CHAT-004 뒤에는 저장된 저장용 항목만 보이고 대기 카드는 없다).
- Given 저장용 네 종류(`UserSaid`·`AssistantSaid`·`Summary`·`TaskStatus`), When 각 항목을 `toJson` 뒤 `fromJson`하면(`kolbi_core` 시험), Then 같은 값이고 `schemaVersion: 1`·항목 ID·`createdAt`(UTC, `Z`로 끝남)이 있으며, `TaskStatus`에 `taskId`와 `targetName`이 있다. 대기 카드 네 종류와 `Working`은 저장용 JSON 꼴이 없고 포트의 `add`에 넣을 수 없다(형 검사로 컴파일되지 않음을 시험 주석으로 적고, 포트 시그니처가 `StoredChatEntry`만 받음을 단언).
- Given 대화 제어기와 기록을 남기는 메모리 어댑터, When 부탁·장소 후보·취소·시작을 거치면, Then 어댑터의 호출은 항목 하나씩의 `add`/`remove`뿐이고, `add`에 들어간 항목은 모두 저장용 네 종류이며 대기 카드가 들어간 적이 없다.
- Given 시험 시작과 끝의 `SharedPreferences` 키 목록, When 위 흐름을 거치면, Then 끝의 키 목록은 시작과 같다(이름 양식을 저장한 경우의 `requesterName`·`callbackNumber`, 안내 확인의 `trustNoticeAcknowledged`만 예외).
- Given 가짜 저장소의 호출 기록, When 위 흐름을 거치면, Then `/v1/intake`·`/v1/places/search`·`/v1/tasks`·`/v1/config` 밖의 호출이 없다.

## AC-002 — 빈 대화는 지금 화면, 대화가 생기면 대화 배치 (REQ-002)

- Given 빈 대화, When 비서를 열면, Then `assistant-screen`, Orb, 상태 칩, "무엇을 도와드릴까요?", 예시 칩이 지금과 같다(`assistant_test.dart:160` 시험이 수정 없이 통과).
- Given 부탁을 하나 보낸 뒤, When 화면을 보면, Then 대화 기록, 대기 자리, 입력줄(키 `assistant-intake-field`·`assistant-intake-send`)이 보이고 예시 칩은 없다.
- Given 대화가 있는 상태로 비서를 다시 열 때, When 열리면, Then 받아쓰기가 시작되지 않는다(`FakeSpeechRecognizer`의 듣기 호출 0회).

## AC-003 — 대기 카드는 하나, 끝나면 요약 (REQ-003)

- Given 확인 카드가 대기 중, When 새 부탁을 보내면, Then 대기 자리에는 새 카드 하나만 있고 기록에 "앞의 부탁은 걸지 않고 새 부탁으로 넘어갔어요"가 있다.
- Given 확인 카드에서 [취소], When 화면을 보면, Then 대기 자리가 비고 기록에 "취소했어요. 전화는 걸지 않았어요"가 있다.
- Given 장소 후보 3곳에서 "라 파스타"를 고른 뒤 카운트다운에서 [취소], When 저장용 항목의 모든 문자열을 보면, Then "라 파스타"가 없다(요약은 "장소를 골랐어요"·"취소했어요…"). 같은 흐름에서 시작까지 가면 "라 파스타에 전화를 시작했어요"와 `TaskStatus.targetName == '라 파스타'`만 그 이름을 담는다.
- Given 비서 기능 파일, When `architecture_test.dart`를 돌리면, Then 수정 없이 통과한다(기능 간 가져오기 없음).

## AC-004 — 보내기 순서와 입력칸 (REQ-004)

- Given 대기 카드가 없음, When "매일 아침 9시 출석 알림"을 보내면, Then 반복 알림 시트가 열리고 `/v1/intake` 호출이 0회이며, 시트를 닫으면 입력칸에 그 문장이 있다(`routines_test.dart:411` 시험이 수정 없이 통과).
- Given 이름 없는 기기, When 부탁을 보내면, Then 이름 양식이 열리고 `/v1/intake` 호출이 0회이며 입력칸은 비어 있다.
- Given 접수가 늦게 오는 가짜 저장소, When 부탁을 보내면, Then 곧바로 입력칸이 비고, 답이 오기 전 "부탁을 살펴보고 있어요"가 보이며 답이 오면 사라진다.
- Given 음성으로 보낸 부탁, When 확인 카드가 열리면, Then 입력칸이 비어 있다(지금의 `keepAsText(text)`와 다름).
- Given 확인 카드가 대기 중, When "취소하고 다른 데 예약해 줘"를 보내면, Then 명령으로 처리하지 않고 새 부탁으로 접수된다(`intakeCalls`에 그 문장).
- Given 늦은 응답으로 카운트다운이 보내는 중, When "다른 데도 알아봐 줘"를 보내면, Then "전화를 거는 중이에요. 끝나면 다시 말씀해 주세요"가 보이고 입력칸에 그 문장이 되돌아오며 `/v1/intake` 호출이 늘지 않고, 응답이 오면 요청 1개·진행 상태 카드 1개이며 "새 부탁으로 넘어갔어요"가 없다.

## AC-005 — 이름 양식 (REQ-005)

- Given 이름 없는 기기에서 보낸 부탁, When 이름 "김민수"를 적고 [저장하고 계속]을 누르면, Then `requesterName`이 저장되고 `serverUrl`·`apiToken`·`callStartMode`·`trustNoticeAcknowledged`는 그대로이며, 같은 문장으로 `/v1/intake`가 한 번 불린다.
- Given 이름 칸이 비었음, When "저장"을 보내면, Then 저장하지 않고 되묻는다.
- Given 이름 양식, When 화면을 보면, Then 설정 화면(`SettingsScreen`)이 열리지 않는다.

## AC-006 — 갈래 (REQ-006)

- Given 자동 진행 사전 값과 정해진 초안, When 보내면, Then 카운트다운 카드가 열린다.
- Given 직접 확인 사전 값과 정해진 초안, When 보내면, Then 확인 카드가 열린다.
- Given 번호가 빠진 초안(`missing: ['phoneNumber']`), When 보내면, Then 장소 후보 카드가 열린다.
- Given 접수가 404, When 보내면, Then 빈 초안의 확인 카드가 열린다(`plan-target-field`·`plan-phone-field` 칸이 펼쳐짐).
- Given 접수가 `shutting_down`(503), When 보내면, Then 오류 문장이 화면에 정확히 하나(비서 말)이고 스낵바가 없으며 입력칸에 보낸 문장이 있다(`intake_flow_test.dart:182` 시험이 수정 없이 통과).
- Given 휴리스틱 초안과 늦게 오는 서버 정보, When 보내면, Then 2초까지만 기다리고 그 뒤 "연습 서버 아님"으로 판단한다(AUTOPILOT AC-004와 같은 값).

## AC-007 — 확인 카드의 칸 (REQ-007)

- Given 정해진 초안의 확인 카드, When 보면, Then 전화할 곳·번호(표시 형식과 출처)·부탁할 일·조건과 [이대로 시작]·[자세히 보기]·[취소]가 있고 채운 버튼은 [이대로 시작] 하나다.
- Given 번호 없는 초안, When 보면, Then 번호 칸이 맨 위에 펼쳐져 있다.
- Given 부탁을 4자로 고치거나, 조건을 더해 1,001자가 되거나, 번호를 7자리로 고치면, When 보면, Then [이대로 시작]이 비활성이다(계획 카드와 같은 기준).

## AC-008 — 확인 카드에서 시작 (REQ-008)

- Given 안내를 확인한 기기의 확인 카드, When [이대로 시작]을 누르면, Then 요청이 1개이고 그 `toJson()`이 같은 초안으로 계획 카드의 [이대로 시작]을 눌렀을 때와 같으며(`autoStart: true`), 화면은 비서에 머물고(`currentPath == '/assistant'`) 진행 상태 카드가 기록에 있다.
- Given 늦은 응답의 확인 카드, When [이대로 시작] 뒤 응답 전에 비서를 닫고, 응답을 보낸 다음 다시 열면, Then 진행 상태 카드가 보이고 대기 자리가 비었으며 요청은 1개다. 응답 전에 다시 열면 "전화를 걸고 있어요"와 비활성 버튼만 보인다.
- Given 만들기가 `invalid_phone`, When [이대로 시작], Then 번호 칸 아래 오류가 보이고 카드가 그대로다. Given `shutting_down`(503), Then 비서 말로 오류가 보이고 카드가 그대로다.
- Given 확인 카드, When [자세히 보기]를 누르면, Then 지금 칸 값이 담긴 `PlanCardScreen`이 `/assistant/plan`에 열리고 대기 자리가 비며 기록에 "계획 카드에서 이어 가요"가 있다. When [취소], Then 요청 0개.

## AC-009 — 카운트다운 카드 (REQ-009)

- Given 자동 진행·정해진 초안·안내 확인됨, When 카드가 열리면, Then 전화할 곳·번호와 출처·부탁할 일·신뢰 줄·"라 파스타에 5초 뒤 전화할게요"·세 버튼이 보이고, 5.0초에 요청이 1개이며 그 `toJson()`이 `newCallRequestFor(초안)`과 같고, 화면은 비서에 머물며 진행 상태 카드가 생긴다.
- Given 세는 중 2초에 [지금 걸기], Then 그때 요청 1개, 그 뒤 10초까지 더 없음. 보내는 중에는 세 버튼이 비활성이다.
- Given 부탁 해석에서 온 카드, When [수정], Then 같은 초안의 확인 카드. Given 장소에서 온 카드, When [수정], Then 같은 검색어로 장소 검색이 한 번 더 불리고(`searchCalls`가 하나 늘고 검색어가 같음) 그 결과가 와도 자동으로 고르지 않는다.
- Given 만들기가 `shutting_down`(503), When 0초가 되면, Then 요청 1개, 오류 문장이 비서 말로 보이고 대기 자리는 같은 초안의 확인 카드이며 10초 뒤에도 요청은 1개다. 그 확인 카드에서 [이대로 시작]을 누르면 그때 두 번째 요청이 나간다(사용자가 다시 누른 경우만). Given `blocked_number`, Then 확인 카드의 번호 칸 아래 오류가 보인다.
- Given 만들기가 `ApiException('network', …)`(시간 초과 포함), When 0초가 되거나 확인 카드에서 [이대로 시작]을 누르면, Then 요청 1개, 비서 말 "전화가 걸렸을 수도 있어요. 업무 탭에서 먼저 확인해 주세요", 작업 목록 다시 읽기 1회(`list` 호출이 하나 늘어남)이고, 그 뒤 30초 동안 저절로 다시 보낸 요청은 0개다.

## AC-010 — 끝나기 전에는 만들지 않음, 한 번만 (REQ-010)

- Given 세는 중, When 0.1초 간격으로 4.9초까지 보면, Then 요청 0개.
- Given 세는 중 2초에 다음 각각을 하면 — [취소], [수정], 새 부탁 보내기, 비서 닫기, 시스템 뒤로 가기(`handlePopRoute`), 비서 위에 `showDialog`·`showModalBottomSheet`로 창 띄우기 — When 그 뒤 10초를 보내면, Then 각각 요청 0개이고 대기 자리에 세는 카드가 없다(창의 경우 카드는 멈춤이고, 창을 닫은 뒤에도 다시 세지 않음).
- Given 세는 중 비서를 닫았다가, When 다시 열면, Then 카운트다운 카드는 "잠시 멈췄어요" 상태이고 10초 뒤에도 요청 0개.
- Given 늦은 응답, When [지금 걸기] 뒤 응답 전에 비서를 닫고, 응답을 보낸 다음 다시 열면, Then 진행 상태 카드 1개가 보이고 [지금 걸기]가 없으며 요청은 1개다. 0초로 보낸 경우도 같다.
- Given 늦은 응답으로 보내는 중, When 응답 전에 비서를 다시 열고 비활성 [지금 걸기] 자리를 눌러도, Then 요청은 1개다.
- Given 대기 자리를 다시 만드는 일(대화 배치 ↔ 빈 화면 전환 없이 키가 바뀌는 다시 그리기), When 보내기 전에 일어나면, Then 새 위젯은 멈춤으로 시작하고(제어기의 첫 띄움 기록), 보낸 뒤 일어나면 요청은 1개 그대로다.

## AC-011 — 입력·마이크·앱 벗어남으로 멈춤 (REQ-011)

- Given 세는 중 2초, When 입력칸에 "아" 한 글자를 적으면, Then "잠시 멈췄어요. 걸려면 [지금 걸기]를 눌러 주세요."가 보이고 10초 뒤에도 요청 0개.
- Given 입력칸에 "아니"가 있는 채로 세는 중(아래 셋째 경우로 들어감), When 한 글자를 더 적으면, Then 멈춤(빈 값이 아닌 데서 바뀌어도 멈춤).
- Given 접수가 늦게 오는 동안 입력칸에 "아니"를 적음, When 정해진 초안이 와서 카운트다운 카드가 열리면, Then 세지 않고 멈춤으로 시작하며 10초 동안 요청 0개.
- Given 장소 자동 고르기의 2초 대기 동안 마이크로 듣는 중, When 카운트다운 카드가 열리면, Then 멈춤으로 시작.
- Given 세는 중 2초, When 마이크 단추를 누르면, Then 멈춤, 10초 뒤에도 요청 0개.
- Given 확인 카드(안내 확인됨), When 음성으로 "걸어"를 보내면(`SpeechFinal('걸어')`), Then 입력칸이 비어 있고 카운트다운이 열려 4.9초까지 요청 0개, 5.0초에 1개.
- Given 세는 중, When 수명 주기가 `inactive`·`hidden`·`paused` 각각이 되었다가 `resumed`로 돌아오면, Then 각각 멈춘 상태이고 다시 세지 않는다.

## AC-012 — 화면 낭독기와 움직임 줄이기 (REQ-012)

- Given `accessibleNavigation: true`, When 카드가 열리면, Then "라 파스타에 전화할 준비가 됐어요"와 세 버튼만 보이고 10초 뒤에도 요청 0개, [지금 걸기]를 누르면 1개.
- Given 같은 상태, When 상태 문장 알림 기록을 보면, Then 열릴 때 한 번이고 매초 알림이 없다.
- Given `disableAnimations: true`, When 세면, Then 원형 진행 표시가 없고 숫자만 바뀌며 5.0초에 요청 1개.

## AC-013 — 하나의 출입구와 첫 통화 안내 (REQ-013)

- Given 안내를 확인하지 않은 기기, When 다음 각 길로 시작하면 — 확인 카드 [이대로 시작], 카운트다운 0초, 세는 중 [지금 걸기], 안내를 닫아 멈춘 뒤 [지금 걸기], 확인 카드에서 글 "걸어" 뒤 0초, 확인 카드에서 음성 `SpeechFinal('걸어')` 뒤 0초 — Then 각각 안내 시트가 뜨고 [확인했어요] 전에는 요청 0개, [확인했어요] 뒤에만 요청 1개다.
- Given 카운트다운 카드가 열릴 때 안내 시트가 뜸, When 시트를 닫으면, Then 멈춘 상태이고 10초 뒤에도 요청 0개.
- Given 앱 코드, When `grep -rn "\.create(" app/lib/features/calls/presentation/chat`을 보면, Then `chat_call_start.dart` 한 곳뿐이다.

## AC-014 — 말로는 안내를 확인할 수 없음 (REQ-014)

- Given 안내 미확인·카운트다운 카드, When "확인했어요"를 글로 보내거나 음성(`SpeechFinal('확인했어요')`)으로 보내면, Then 각각 "안내 창의 [확인했어요]를 눌러 주세요"가 비서 말로 보이고 `trustNoticeAcknowledged`는 거짓이며, 그 뒤 [지금 걸기]를 누르면 안내 시트가 뜬다.
- Given 이름 양식을 저장, When 설정 값을 보면, Then `trustNoticeAcknowledged`는 저장 전과 같다.

## AC-015 — 출입구는 이동하지 않음 (REQ-015)

- Given 확인 카드 시작과 카운트다운 시작 각각, When 성공 응답이 오면, Then `currentPath`가 `/assistant`이고 업무 탭이 선택되지 않는다.
- Given 앱 코드, When `grep -rn "openTask" app/lib/features/calls/presentation/chat`을 보면, Then `task_status_card.dart`의 [자세히 보기] 한 곳뿐이다.

## AC-016 — 명령 규칙표 (REQ-016)

- Given `design.md` §4.3 예시 표(run에서 40줄 이상), When `chatCommandFor`를 각 줄에 부르면, Then 모든 줄이 기대값과 같다(`packages/kolbi_core/test/chat_commands_test.dart`). 카드와 맞지 않는 명령, 대기 카드 없을 때의 "2번", 맞장구, 15자(공백 제외) 경계, 긴 후보 이름, 목록 세대가 바뀐 경우, 보내는 중의 줄이 모두 들어 있다.
- Given 장소 후보 3곳, When "두 번째 거"를 보내면, Then 두 번째 후보를 누른 것과 같은 다음 카드가 열린다. When "다섯 번째"를 보내면, Then "후보는 3곳이에요. 몇 번째인지 다시 말해 주세요"가 보이고 대기 카드가 그대로다.
- Given 카운트다운 카드, When "좋아"를 보내면, Then 되묻기 문장이 보이고 대기 카드가 그대로이며 `/v1/intake` 호출이 늘지 않는다.
- Given 세는 중 카운트다운, When 음성으로 "취소"를 보내면(마이크를 누르는 순간 멈추고, `SpeechFinal('취소')`로 취소), Then 요청 0개이고 "취소했어요"가 있다.
- Given 명령 해석, When 가짜 저장소 호출 기록을 보면, Then 명령 문장은 `/v1/intake`로 가지 않는다.

## AC-017 — 명령만으로는 걸지 않음 (REQ-017)

- Given 직접 확인 사전 값의 확인 카드(안내 확인됨), When "걸어 줘"를 보내면, Then 확인 카드가 카운트다운 카드로 바뀌고 4.9초까지 요청 0개, 5.0초에 1개.
- Given 확인 카드에서 번호를 "02-555-1234"로 고친 뒤, When "걸어"를 보내고 5초가 지나면, Then 요청의 `phoneNumber`가 고친 값이다(계획 카드에서 같은 번호로 시작했을 때와 같은 값). 번호를 고치지 않았으면 초안의 E.164 값이다.
- Given 세는 중, When "지금 걸어"를 보내면, Then 세기가 그대로 이어지고 그 시점에 요청 0개.
- Given 화면 낭독기 켜짐·준비 상태, When "걸어"를 보내면, Then 5초를 세고 5.0초에 요청 1개. 세는 동안 비서 위에 아무것도 뜨지 않은 채 다른 의존이 바뀌어도(시험에서 `MediaQuery`의 다른 값을 바꿈) 준비 상태로 되돌아가지 않는다.
- Given 승인 요청이 있는 작업과 대화, When "승인"을 보내면, Then "승인 요청은 업무 화면에서 답할 수 있어요"가 보이고 승인 응답(`decide`, `fakes.dart:81`의 기록) 호출이 0회다.

## AC-018 — 장소 후보 카드 (REQ-018)

- Given 번호가 빠진 초안과 후보 3곳(하나는 번호 없음), When 카드가 열리면, Then 후보가 1·2·3 번호와 함께 보이고 번호 없는 후보는 고를 수 없다.
- Given 자동 진행 사전 값, When 걸 수 있는 후보를 누르면, Then 주소가 있는 카운트다운 카드가 열리고 기록에 "장소를 골랐어요"가 있다. Given 직접 확인 사전 값, Then 확인 카드가 열린다.
- Given "근처" 부탁, When 카드가 열리면, Then 위치 사전 안내가 카드 안에 보이고 [계속] 전에는 위치를 읽지 않는다(`FakeLocationReader` 호출 0회).
- Given 결과가 보이는 카드, When 비서를 닫았다 다시 열면, Then 후보가 없고 [다시 찾기]만 보인다. [목록 크게 보기]를 누르면 대기 자리가 비고 기록에 "장소 목록 화면에서 이어 가요"가 있으며 `PlaceSearchScreen`이 `/assistant/places`에 열린다.

## AC-019 — 자동 고르기 (REQ-019)

- Given 자동 진행·실제 전화 서버·AI 해석·지역+업종 검색어·카카오 결과, When 첫 자동 검색이 끝나면, Then 첫 걸 수 있는 후보로 주소가 있는 카운트다운 카드가 한 번 열린다(AUTOPILOT 예시 표의 통과 줄 하나를 씀).
- Given 같은 조건에서 [다시 찾기]나 검색어 고침으로 얻은 결과, When 끝나면, Then 고르지 않는다.
- Given 서버 정보가 늦게 오는 동안 대화 입력칸에 한 글자를 적거나 "2번"을 보내거나 후보를 누름(각각), When 서버 정보가 오면, Then 자동으로 고르지 않는다.
- Given `autoPickFor`가 null인 조건(연습 서버, 휴리스틱, 카카오 아님 각각), When 첫 검색이 끝나면, Then 목록이 그대로다.
- Given 장소 선택 화면(`/assistant/places`)을 직접 연 경우, When 첫 자동 검색이 끝나면, Then 자동으로 고르지 않는다.

## AC-020 — 진행 상태 카드 (REQ-020)

- Given 대화에서 만든 작업, When WebSocket으로 `dialing` → `in_progress` 스냅숏이 오면, Then 카드의 상태 칩과 단계 문장이 그에 맞게 바뀐다(아이콘·글자·색).
- Given 두 작업을 차례로 만든 대화, When 한 작업만 바뀌면, Then 그 카드만 바뀐다.
- Given 카드의 [자세히 보기], When 누르면, Then 업무 탭에 그 작업 상세가 열린다(`openTask`).
- Given 작업 목록을 읽는 중 / 목록 읽기 실패 / 읽었는데 그 작업이 없음, When 카드를 보면, Then 각각 "불러오는 중" / "상태를 불러오지 못했어요" / "라 파스타 — 지워진 업무예요".

## AC-021 — 바꾸지 않는 것 (REQ-021)

- Given 공통 검증 명령, When 서버 diff를 보면, Then 빈 출력이다.
- Given `autopilot.dart`, When `git diff 5a008d0 -- packages/kolbi_core/lib/src/autopilot/`를 보면, Then 빈 출력이다.
- Given 비서 화면의 대화에서 승인이 필요한 작업이 생기면, When 화면을 보면, Then 지금처럼 승인 알림 띠가 뜨고 [답하기]가 업무 상세를 연다(`live_call_test.dart:166` 시험이 수정 없이 통과).
- Given `autopilot_test.dart` M2, When 돌리면, Then 첫 시험 "the stored mode is read without saving a default"(`:269`)는 수정 없이 통과하고, "settings switch between the two modes at once"(`:307`)는 끝 단락(`:369-377`)만 카운트다운 카드를 보도록 고친 뒤 통과한다(설정 칸 부분은 그대로).

## AC-022 — 접근성 (REQ-022)

- Given 대화 배치와 카드 4종(이름 양식·확인·카운트다운·장소 후보)과 진행 상태 카드, When 네 가지 지침(`androidTapTargetGuideline`, `iOSTapTargetGuideline`, `labeledTapTargetGuideline`, `textContrastGuideline`)을 보면, Then 모두 통과한다.
- Given 360×640·글자 크기 2.0, When 각 카드를 대기 자리에 띄우면, Then 넘침 예외가 없고 [취소]가 `hitTestable`이다.
- Given 부탁 → 장소 후보 카드 → 고름 → 카운트다운 → [취소]의 흐름, When 알림 기록을 보면, Then 장소 후보 카드 머리 문장 1번, 요약 "장소를 골랐어요" 1번, 카운트다운 첫 상태 문장 1번, 요약 "취소했어요…" 1번이 이 순서로 있고 사용자 말 알림은 없다.
- Given `disableAnimations: true`, When 새 항목이 생기면, Then 그 항목이 그려진 다음 한 번의 `pump()` 뒤 기록의 스크롤 위치가 `maxScrollExtent`와 같다.

## AC-023 — SCR-A02 삭제와 기존 시험 (REQ-023)

- Given 앱 코드, When `grep -rn "AutoDialScreen\|openAssistantDial\|editAutoDial\|cancelAutoDial\|replaceAutoDialWithPlan" app/lib`을 보면, Then 빈 출력이다. `/assistant/dial`을 직접 열면 `/assistant`로 간다(`autopilot_test.dart:1065` 시험은 `dialScreen`(`:225`) 대신 카운트다운 카드 키를 보도록 고친 뒤 통과).
- Given 전체 회귀, When `cd app && flutter --suppress-analytics test`를 돌리면, Then 모두 통과하고, 아래 표의 "바뀜" 밖의 시험 파일은 `git diff`가 비어 있다.

### AC-023 표 1 — 바뀌는 기존 시험

| 파일 | 시험(줄) | 바뀌는 점 |
|---|---|---|
| `app/test/assistant_test.dart` | "dictation fills the request and opens the plan card"(`:206`) | 계획 카드 대신 대화의 확인 카드를 기대, 입력칸은 빈 값 |
| 같은 파일 | "an older server keeps the blank-plan fallback"(`:250`) | 빈 초안의 확인 카드 |
| 같은 파일 | "recognition failures never loop or send an empty request"(`:354`) | 접수 뒤의 `systemBack` "plan card -> assistant"(`:397`)를 확인 카드 [취소]로, 닫았다 다시 열 때 저절로 듣기(`:401`, 듣기 호출 3)와 Orb 누르기(`:404`)는 대화 배치의 마이크 단추로(REQ-002) |
| 같은 파일 | "text mode carries the whole request box"(`:525`) | 보낸 뒤 확인 카드(입력칸 상자 자체 단언은 그대로) |
| 같은 파일 | "missing profile and intake errors keep the request"(`:588`) | 설정 화면 대신 이름 양식, 접수 오류는 비서 말 하나 + 입력칸 문장(스낵바 없음) |
| 같은 파일 | "the assistant opened as the first route never pops into nothing"(`:632`) | 보낸 뒤의 계획 카드·[이대로 시작] 부분을 확인 카드로 |
| 같은 파일 | "orb state is shown in words and announced"(`:680`) | 보낸 뒤 화면 기대를 확인 카드로, 확인 카드 머리 문장 알림 한 번 추가 단언 |
| 같은 파일 | "[말하기 끝] sends the words heard so far"(`:994`) | 확인 카드, 입력칸은 빈 값 |
| `app/test/intake_flow_test.dart` | "home sends one line to intake"(`:73`) | 계획 카드 제목 '이렇게 걸어 볼게요' 대신 확인 카드 머리 문장 |
| 같은 파일 | "home sends one line to intake: without a name it opens settings first"(`:96`) | 설정 화면·`BackButton` 대신 이름 양식 카드, 입력칸 대신 대화의 사용자 말에 문장 |
| 같은 파일 | "falls back to a blank plan card on older servers"(`:166`) | 제목 대신 확인 카드 머리 문장, `plan-phone-field`·`plan-target-field` 키는 확인 카드가 같은 키를 쓰므로 그대로, "AI 없이 간단히 정리했어요" 문장은 확인 카드에도 보임. `find.text('라 파스타 7시 예약')`은 사용자 말 말풍선과 확인 카드의 부탁 칸 때문에 둘이 되므로 확인 카드 안으로 좁혀 찾음 |
| `app/test/places_test.dart` | 도우미 `openPlaces`(`:129-150`) | 비서에서 보내는 대신 `/assistant/places`를 시작값과 함께 직접 엶 |
| 같은 파일 | "the assistant opens place selection only when the number is missing"(`:161`) | 장소 선택 화면 대신 대화의 장소 후보 카드 |
| 같은 파일 | "the assistant searches with the intake placeQuery"(`:235`) | 장소 후보 카드의 검색어 |
| 같은 파일 | "choosing a place fills the plan card"(`:500`)의 두 번째 단락(`:521-528`) | 비서에서 다시 보내기(`:524`) 대신 경로를 직접 다시 엶. 그 뒤의 저장 값 검사(`:530-545`)는 그대로 |
| `app/test/shell_test.dart` | "centre button opens the assistant over the current tab"(`:310`)의 (2)(`:326-337`) | 계획 카드 대신 확인 카드, 뒤로 가기 대신 [취소] 후 닫기 |
| `app/test/autopilot_test.dart` | M3(`:1065` 제외)·M4 전부, M5 "autopilot screens meet the accessibility guidelines"(`:1406`)의 SCR-A02 부분, `:307`의 끝 단락(`:369-377`), `:1065`의 `dialScreen`, 도우미(`:190-226`: `dialNow`·`dialEdit`·`dialCancel` `:193-195`, `tapNow` `:217`, `dialScreen` `:225`), import `:11` | 표 2대로 `chat_countdown_test.dart`로 옮김. 공통 도우미(`:30-267`)는 새 파일 안에 복사하고 `autopilot_test.dart`의 남는 시험이 쓰는 것은 그대로 둠, SCR-A02 전용 도우미는 지움. M2 `:269`와 `:1406`의 설정 칸 부분은 그대로 |

그 밖의 시험 파일(`accessibility_test`, `trust_notice_test`, `plan_card_test`, `follow_up_test`, `routines_test`, `today_test`, `inbox_test`, `live_call_test`, `approval_*`, `history_test`, `font_overflow_test`, `architecture_test`, `platform_speech_recognizer_test`, `unit_test`, `theme_test`, `design_contrast_test`, `calls_controller_test`, `outcome_card_test`, `kolbi_core`·`kolbi_ui`의 기존 시험)은 수정하지 않는다. `assistant_test.dart`의 나머지 12개 시험(`:138`, `:160`, `:283`, `:307`, `:444`, `:747`, `:829`, `:886`, `:938`, `:951`, `:1018`, `:1030`, 모두 20개 가운데)과 `intake_flow_test.dart`의 나머지 5개 시험(`:182` 포함)도 수정하지 않는다. `routines_test.dart:411`은 알림 시트를 닫으면 문장을 입력칸에 되돌리는 규칙(REQ-004)으로 그대로 통과한다. run M1에서 이 판정을 실행으로 확인하고, 다르면 blocker로 보고한다.

### AC-023 표 2 — `autopilot_test.dart` → `chat_countdown_test.dart` 이식

| 원래 시험(줄) | 대화판 시험의 단언 |
|---|---|
| "everyone starts in auto mode until they choose"(`:386`) | 값 저장 없이 카운트다운 카드가 열림 |
| "confirm mode keeps the plan card and the place list"(`:444`) | 직접 확인이면 확인 카드·장소 후보 카드, 카운트다운·자동 고르기 없음 |
| "a settled request counts down instead of opening the plan card"(`:479`) | 정해진 초안 → 카운트다운 카드 |
| "unsettled requests open the same screens as before"(`:533`) | 정해지지 않은 초안 각각 → 확인 카드 또는 장소 후보 카드 |
| "the countdown starts the same call as the plan card"(`:649`) | 요청 `toJson()` 같음, 단 이동 대신 진행 상태 카드 |
| "nothing is created before the countdown ends, and cancel creates nothing"(`:735`) | AC-010 전부 |
| "edit and cancel leave no countdown text behind"(`:805`) | 대기 자리에 세는 문장이 남지 않음 |
| "edit goes back to the plan card or the place list"(`:831`) | 확인 카드 또는 같은 검색어의 장소 후보 카드 |
| "screen readers wait for a tap; reduced motion still counts"(`:852`) | AC-012 |
| "leaving the app stops the countdown for good"(`:932`) | AC-011의 수명 주기 |
| "the first call waits for the trust notice"(`:959`) | AC-013 전부 |
| "a failed start falls back to the plan card"(`:1008`) | AC-009 넷째(확인 카드로) |
| "reminders and the name step come first; the server is untouched"(`:1045`) | AC-004·AC-005(이름 양식) |
| "the first search result is picked once, only from the automatic search"(`:1077`) | AC-019 첫째·둘째. 이 시험의 키 목록 단언(`:1082`, `:1104`)은 그대로 옮긴다(이 SPEC에서는 대화 키가 없음, SPEC-CHAT-004가 "대화 키 밖의 키 목록"으로 고침) |
| "a late server answer is waited for, at most 2 s and once"(`:1206`) | 장소 후보 카드에서 같은 2초 |
| "touching the list during the wait keeps it, even after coming back"(`:1252`) | 카드의 후보를 건드리면 자동 고르기 안 함(AC-019 셋째) |
| "guarded results keep the place list"(`:1289`) | AC-019 넷째. 키 목록 단언(`:1201`)은 위와 같이 옮김 |
| "cancel and back from an auto-picked place"(`:1341`) | [취소] → 요약·요청 0, 시스템 뒤로 가기 → 비서 닫힘·요청 0 |
| "edit from an auto-picked place keeps the confirm flow"(`:1369`) | [수정] → 같은 검색어의 장소 후보 카드(자동 고르기 끔), 다시 고르면 OD-11대로 |
| "autopilot screens meet the accessibility guidelines"(`:1406`)의 SCR-A02 부분 | AC-022의 카운트다운 카드 |

`:1065` "a direct /assistant/dial link without a start goes to the assistant"는 옮기지 않고 `autopilot_test.dart`에 남긴다(표 1).

## 엣지 케이스

- 세는 중 승인 알림 띠의 [답하기]를 누름: 비서가 닫히므로 REQ-010대로 멈추고 요청 0개. 다시 열면 멈춘 카운트다운.
- 같은 문장을 두 번 빨리 보냄: 두 번째 보내기는 첫 접수가 끝날 때까지 막힌다(지금 `_sending`, `assistant_screen.dart:48-50`). 입력칸이 비므로 같은 문장이 남아 있지도 않다.
- 장소 후보 카드가 위치 안내를 보이는 중 새 부탁: 카드가 닫히고 위치를 읽지 않는다.
- 확인 카드에서 [자세히 보기]: 확인 카드는 그 자리에서 "계획 카드에서 이어 가요" 요약으로 닫히고 계획 카드가 이어받는다. 그래서 같은 초안으로 대화와 계획 카드가 작업을 두 번 만들 수 없다. 계획 카드에서 시작하면 지금처럼 업무 탭으로 가고(대화 기록은 남음), 뒤로 오면 대화에 요약만 있다.
- 서버 정보가 2초 안에 오지 않는 휴리스틱 초안: 확인 카드(AUTOPILOT REQ-004와 같음).
- 다시 찾기로 목록이 바뀐 뒤의 "두 번째": 말하기·쓰기를 시작한 때의 목록 세대와 지금이 다르면 되묻기. 같으면 고르고, 다음 카드(카운트다운·확인)에 이름·번호가 보여 바로잡을 수 있다.

## 잔여 위험

- 규칙표에 없는 자연스러운 말("그거 말고 옆에 거")은 새 부탁으로 접수된다. 되묻기로 바로잡을 수 있지만 접수 한 번이 더 든다(OD-5).
- 실기기에서 마이크로 "취소"를 말할 때: 마이크를 누르는 순간 카운트다운이 멈추므로(REQ-011) 늦게 알아들어도 걸리지 않는다. 다만 실기기 받아쓰기 지연은 확인하지 못했다.
- 가려짐 판정은 틱마다 하므로, 창이 뜬 뒤 다음 틱까지(1초 안) 화면의 숫자는 그대로 보인다. 초를 줄이기 전에 보므로 발신으로 이어지지는 않는다.
- 이 SPEC만 끝난 시점에는 대화가 메모리에만 있어 앱이 백그라운드에서 종료되면 대화가 사라진다(SPEC-CHAT-004에서 저장). 업무는 업무 탭에 남는다.
- 승인 알림 띠의 [답하기]가 대화를 닫는 어색함은 CHAT-002 전까지 남는다.
- 응답이 없거나 시간이 초과된 실패(`network`)는 서버가 이미 작업을 만들었을 수 있다. 앱은 안내 문장과 목록 새로 읽기만 하고, 사용자가 업무 탭을 보지 않고 다시 누르면 같은 곳에 두 번 걸릴 수 있다(AUTOPILOT의 계획 카드 대체에도 있던 위험). 작업 목록에서 방금 만든 작업을 찾아 잇는 일은 하지 않았다.

- (sync 주석 2026-11-29) 위 잔여 위험은 run 뒤에도 그대로다. 대화는 앱 메모리에만 있고(SPEC-CHAT-004 전까지), `network` 실패 뒤 같은 곳에 두 번 걸 수 있는 위험도 안내 문장과 목록 새로 읽기로만 줄였다.
- (sync 주석 2026-11-29) run에서 더 드러난 것: 장소 카드의 "목록 바뀜" 판정은 검색 중(불러오는 중 → 결과)도 바뀜으로 센다. 결과가 오기 전에 입력을 시작하면 "두 번째"가 되묻기가 된다(안전한 쪽). 이름으로 고르기는 후보 이름 전체가 같을 때만 고른다.
- (sync 주석 2026-11-29) 소유자 웹 검토(연습 서버): 통화 중 승인 알림 띠가 대화 입력줄을 덮고, 누르면 업무 상세로 간다. 업무 탭 승인 카드도 업무 상세로 간다. 위 "승인 알림 띠의 [답하기]가 대화를 닫는 어색함"과 같은 갈래이며, 소유자 결정으로 SPEC-CHAT-002가 대화 안 승인 카드로 모은다.
- (sync 주석 2026-11-29) "입력하면 카운트다운이 멈춤"(AC-011)은 웹 화면에서는 확인하지 못했다(보낸 뒤 입력칸 초점이 빠지고 알림 띠가 입력칸을 덮음). 위젯 시험만 근거다. 실기기 받아쓰기 지연도 여전히 확인하지 않았다.

## 완료 정의 (Definition of Done)

- AC-001~AC-023이 시험으로 통과하고, 각 AC의 시험 이름이 `progress.md` §E.2에 대응 표로 있다.
- 공통 검증 명령이 모두 기대대로이고 그 출력이 `progress.md` §E.2에 있다.
- AC-023 표 1·표 2의 모든 줄이 처리되었다(이식 표의 빠진 줄 0).
- 새 경고 없음(`flutter analyze` 기준선 대비), 새로 만들거나 고친 파일만 서식 적용(D-5).
- `plan.md` §G 문서 항목은 sync 단계에서 처리한다.

sync 주석(2026-11-29, 본문 기준은 바꾸지 않음):

- AC-001~AC-023 23/23 PASS. 시험 이름 대응 표와 명령 출력은 `progress.md` §E.2(출력 전문 `.moai/state/verify/SPEC-CHAT-001/final/`). RED 원문은 `.moai/state/verify/SPEC-CHAT-001/red/`.
- 구현 뒤에 쓴 시험이 있다: M2 카운트다운 카드 시험(돌연변이 확인 4건으로 시험이 규칙을 잡는지 확인), M3·M4 이식 시험, M4 장소 카드 시험 8개. `progress.md` §E.2에 정직하게 적었다.
- AC-022 둘째 줄(360×640·2.0)은 넘침 없음과 [취소] `hitTestable`만 확인한다. 네 지침은 800×2400·1.0에서 확인한다.
- 소유자 화면 확인(웹, 연습 서버): 카운트다운 카드와 진행 상태 카드는 확인함. 입력으로 멈춤은 웹에서 확인하지 못함(자동 시험 AC-011). 실기기 화면은 아직이다.
- `plan.md` §G 문서 항목은 이 sync에서 처리했다(`progress.md` §E.4 `docs_updated`).
