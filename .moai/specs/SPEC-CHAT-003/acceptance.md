# SPEC-CHAT-003 인수 기준

AC 번호는 REQ 번호와 같다. 모든 시험은 가짜만 쓴다(에픽 D-6). "대화 칸"은 첫 가지의 대화 화면, "띠"는 고정 상태 띠다. 시각은 모두 서울(+09:00)로 적는다.

## 첫 화면과 탭

**AC-001 탭 막대** (REQ-001)
- Given 앱을 새로 연다, When 첫 화면이 그려지면, Then 대화 칸(키 `chat-screen`)이 보이고 탭 막대에 `tab-chat`·`tab-tasks`·`tab-history`·`tab-me` 네 개가 이 순서로 있으며 `assistant-button`은 없다.
- (a) Given 승인 대기 업무 2개, Then `tab-tasks`의 읽기 문장이 "업무, 승인 대기 2개"이다(지금 배지 그대로).
- (c) Given 360×640, 업무 칸에 업무 20개, When 목록 끝까지 스크롤하면, Then 마지막 줄의 아래 끝이 알약의 위 끝보다 위에 있다(`tester.getRect` 비교). 기록·내 정보 칸도 같다.
- (c) Given 업무 칸, When 승인 알림 띠(스낵바)가 뜨면, Then 띠의 아래 끝이 알약의 위 끝보다 위에 있다.
- (d) Given 대화 칸에서 입력칸에 초점을 주어 키보드가 올라오면(`viewInsets.bottom > 0`을 가짜로), Then 탭 막대가 그려지지 않고, 키보드가 내려가면 다시 그려진다.
- (d) Given 360×640, 대화 칸, 가짜 키보드 높이 300, Then 입력 막대의 아래 끝과 키보드의 위 끝 사이가 8 이하이고, 대화 칸에 넘긴 `MediaQuery.padding.bottom`이 기기 값(가짜 0)이다(알약 높이를 넣지 않음). Given 내 정보 → 설정에서 이름 칸에 키보드가 올라오면, Then 탭 막대가 그려지지 않는다(모든 칸에 적용).
- (e) Given 대화 칸이 골라져 있고 목록이 위로 스크롤되어 있다, When `tab-chat`을 누르면, Then 목록이 맨 아래로 간다.
- (b) Given 360×640, 글자 배율 1.5, Then 탭 라벨이 한 줄이고 넘침 오류가 없다.
- (f) Given 1456×839, Then 알약의 폭이 480 이하이고 가로 가운데에 있다.
- (g) 구조 시험(`architecture_test.dart`): `app/lib` 아래 모든 `showModalBottomSheet(` 호출의 인자에 `useRootNavigator: true`가 있고, `showDialog(`·`showDatePicker(`·`showTimePicker(` 호출에 `useRootNavigator: false`가 없으며, `showBottomSheet(` 호출이 없다. 새로 만든 시트(띠 목록, 캘린더 없음)도 포함된다.
- (g) Given 360×640, 글자 배율 1.5, When 대화 칸에서 각각 예약 시각 시트(`schedule_time_sheet`), 연락처 동의 시트, 캘린더 미리 보기 시트(가짜 연결)를 열면, Then [확인]·[허용]·[추가] 단추의 영역이 화면 안이고, 단추 가운데를 누르면 그 단추에 닿고 알약에는 닿지 않으며(`hitTest`), 시트 몸통이 알약을 덮고, 그 단추를 한 번 누르면 시트의 동작이 한 번 일어난다(가짜 기록). 실기기 안전 영역에서의 시트 가장자리는 실기기 확인 목록에 둔다.
- (g) Given 대화 칸에서 메뉴 시트가 열려 있다, When 알약의 `tab-tasks` 자리를 누르면, Then 고른 칸이 그대로 대화이다(그 자리는 시트의 막이므로 시트가 닫히거나 그대로이고, 칸은 바뀌지 않음). 업무 칸에서 업무 상세의 시트를 연 채 같은 동작을 해도 같다.

**AC-002 비서 경로** (REQ-002)
- Given 업무 탭의 업무 상세가 열려 있다, When `openAssistant(router)`을 부르면, Then 대화 칸이 골라지고, 다시 업무 칸을 누르면 그 상세가 그대로 있다(OD-12 (A)).
- Given 대화 칸 위에 계획 카드가 쌓여 있고 사용자가 업무 칸에 있다, When `openAssistant(router)`을 부르면, Then 대화 칸 첫 화면(대화 목록)이 보이고 계획 카드는 닫혀 있다.
- Given 기록 탭, When `openAssistant(router, fill: '○○에 전화해서')`를 부르면, Then 대화 칸의 입력칸에 그 글이 들어 있고 보내지지 않았다.
- When 라우터를 `/assistant`, `/assistant/dial`, `/assistant/plan`(초안 없음)으로 보내면, Then 모두 대화 칸에 도착하고 오류 화면이 없다.
- Then 대화 칸에 `assistant-close`가 없고 `chat-menu`는 있다.
- 승인 띠(CHAT-002 REQ-011): Given 대화 칸이 보이고(`isChatOnTop` 참) 대화 승인 A가 자리에 있다, Then 승인 띠(키 없는 `SnackBar`, 글 "{곳} 통화: {질문}")가 없고 가짜 진동 기록이 0번이다.
- Given 대화 칸에서 메뉴 시트(`chat-menu`) 또는 띠 목록 시트를 연 채, When 대화 승인 A가 생기면, Then 승인 띠가 없고 가짜 진동 기록이 0번이다(`isChatOnTop`은 시트를 세지 않음, `router.canPop()`을 쓰지 않음).
- `isChatOnTop` 단위 시험: 대화 칸 `/` → 참; 대화 칸 위 `/plan` → 거짓; 업무 칸 `/inbox` → 거짓; 대화 칸에서 루트 시트가 열림 → 참.
- Given 사용자가 업무 칸에 있다, When 대화 승인 A가 생기면, Then 승인 띠가 한 번 뜬다.
- Given 대화 칸 위에 계획 카드가 쌓여 있다, When 대화 승인 A가 생기면, Then 승인 띠가 뜬다. When 띠의 [답하기]를 누르면, Then 계획 카드가 닫히고 대화 칸의 자리에 A가 있다.
- Given 다른 칸에서 띠가 떠 있고 A가 자리의 맨 앞이다, When 대화 칸을 고르면, Then 그 띠가 닫힌다(지금 `_closeHeadBanner` 규칙 그대로).
- Given 대화 칸에서 확인 카드의 [자세히] 등으로 계획 카드를 연다, When 뒤로 가면, Then 대화 칸으로 돌아오고 입력 글이 남아 있다.

**AC-003 빈 대화 첫 모습** (REQ-003)
- Given 대화 기록이 비었고 시계가 2026-12-03 08:30(서울), 이름 "지은", When 대화 칸이 그려지면, Then "12월 3일 수요일"과 "좋은 아침이에요, 지은 님."이 보이고 `today-briefing`·`shortcut-calendar`·`shortcut-mail`이 없다.
- Given 끝난 업무의 상대 "강남치과"가 있다, Then 최근 장소 칩 "강남치과"가 보이고, 누르면 입력칸이 그 곳으로 시작하는 부탁 글로 채워지며 업무 만들기 요청(가짜 저장소 `create`)은 0번이다.
- Given 이름이 비었다, Then 이름 입력 안내가 보인다.
- Given 진행 중 업무 1개와 빈 대화, Then 첫 모습과 띠(AC-006)가 함께 보인다.

**AC-004 연습 서버·연결 표시** (REQ-004)
- Given `/v1/config` `realCalls: false`, Then 대화가 비었을 때와 아닐 때 모두 위 막대에 "연습 서버" 알약이 있고, 누르면 "실제 전화는 걸리지 않고 가상의 상대와 통화해요"가 보인다.
- Given `realCalls: true`, Then 알약이 없다.
- Given 실시간 상태가 `disconnected`, Then "연결이 끊겨 다시 잇는 중이에요"가 보이고, `connected`로 바뀌면 사라진다. `connecting`·`connected`에서는 아무 줄도 없다.

## 고정 상태 띠와 도착 위치

**AC-005 띠 계산** (REQ-005)
- 표 시험(kolbi_core `chatPinnedStatus`): 업무 없음 → 모두 0, `isEmpty` 참; 진행 중 2·승인 1·예정 1(12-04 10:00) → (2, 1, 1, 가장 이른 예정 12-04 10:00); 대화 승인 대기열에 같은 업무가 있어도 승인 대기 1; 끝난 업무만 → 모두 0; 업무가 하나뿐 → `singleTaskId`가 그 ID.
- 같은 입력에서 승인 대기 수 = `groupTasks(...).badgeCount`.

**AC-006 띠 그리기** (REQ-006)
- Given 업무가 없다, Then 띠(키 `chat-pinned-bar`)가 없다.
- Given 진행 중 1, 승인 대기 0, 예정 1(내일 10:00), Then 띠 글이 "진행 중 1 · 예정 1 · 내일 오전 10:00 예정"이고 "승인 대기"가 없다.
- Given 진행 중 2, 승인 대기 1, 예정 1(오늘 16:30), Then 띠 글이 "승인 대기 1 · 진행 중 2 · 예정 1 · 오늘 오후 4:30 예정"이고 "승인 대기 1"이 강조색이다.
- Given 1456×839, Then 띠(`chat-pinned-bar`)의 폭이 대화 목록과 같고(최대 720) 가로 가운데에 있다. 360 폭에서는 대화 목록 폭과 같다.
- Then 화면 읽기 순서(`tester.semantics` 순회)가 위 막대 → 띠 → 대화 목록 → 입력 막대 → 탭 막대다.
- Given 대화를 끝까지 스크롤한다, Then 띠의 화면 위치가 바뀌지 않는다.
- Given 진행 중 1에서 2로 바뀌면, Then 공손한 알림(`SemanticsService` 가짜 기록)이 한 번 있다.

**AC-007 띠 누르기** (REQ-007)
- Given 업무 하나(진행 중)이고 대화에 그 진행 상태 항목이 있다, When 띠를 누르면, Then 그 카드(`chat-task-{ID}`)가 화면에 들어오고 강조 표시가 생긴다.
- Given 업무 하나(진행 중)이고 대화에 항목이 없다, When 띠를 누르면, Then 그 업무 상세가 열린다.
- Given 업무 하나가 승인 대기, When 띠를 누르면, Then 그 승인 카드가 "지금 할 일" 자리에 있다.
- Given 업무 셋(진행 중 2, 예정 1), When 띠를 누르면, Then 목록 시트에 묶음 "진행 중"·"예정"과 줄 셋이 있고, 줄을 누르면 위 세 규칙대로 간다.

**AC-008 다른 곳에서 만든 업무** (REQ-008)
- Given 대화 기록이 비었다, When 업무 탭의 직접 만들기에서 업무를 만들면, Then 기록에 그 업무의 `taskStatus` 항목 하나와 요약 "{곳}에 전화를 시작했어요"가 생긴다.
- When 같은 업무로 다시 기록하려 하면(계획 카드에서 만들고 대화도 기록), Then 항목은 여전히 하나다.
- Given 가짜 저장소에 기록에 없는 진행 중 업무가 있다, When 앱을 다시 켜면, Then 기록에 새 항목이 생기지 않고 띠에 "진행 중 1"이 보인다.

**AC-009 도착 위치** (REQ-009)
- Given 저장된 대화 30줄, When 앱을 다시 켜면, Then 대화 칸이 골라져 있고 목록이 맨 아래다.
- Given 대화 승인 대기 1, When 앱을 다시 켜면, Then 그 승인 카드가 자리에 있다.
- Given 예약 업무 X(대화에 항목 있음), When 예약 통화 알림 탭(`handleReminderTap`에 업무 ID 꼴 값)을 처리하면, Then 대화 칸에서 X 카드가 화면에 있고 강조된다. 항목이 없으면 X 상세가 열린다.
- Given 앱이 꺼져 있고 예약 업무 X가 기록에 있다, When 앱 시작 알림(`startReminderTaps`의 첫 값)으로 X의 알림이 오고 가짜 업무 저장소가 1초 뒤에 목록을 준다, Then 목록이 온 뒤 대화 칸에서 X 카드가 화면에 있고 강조된다(기록이 비어 보이는 시작 직후에 상세로 가지 않음).
- Given 같은 조건(기록에 X 항목 있음)에서 가짜 저장소가 3초 동안 답하지 않는다, Then 목록을 기다리지 않고 대화 칸에서 X 카드로 스크롤·강조한다(N4). 저장소가 1초 뒤 X를 승인 대기로 주면, Then 그 승인이 자리의 초점 승인이 된다.
- Given 앱이 꺼져 있고 기록에 X 항목이 없다, When X의 알림으로 켜지고 가짜 저장소가 3초 동안 답하지 않으면, Then 2초 뒤 X 상세가 열린다.
- Given 반복 알림 R(열 곳 있음), When 그 알림 탭을 처리하면, Then 지금처럼 가짜 URL 열기가 R의 주소로 한 번 불린다(대화 칸으로 가지 않음).
- When 승인 알림 띠의 [답하기]를 누르면, Then 대화 칸의 자리에 그 승인 카드가 있다(CHAT-002 AC 그대로).

**AC-010 새 결과 점** (REQ-010)
- Given 대화에 항목이 있는 업무 X가 진행 중이고 사용자가 기록 탭에 있다, When X가 `completed`가 되면, Then `tab-chat`의 읽기 문장이 "대화, 새 결과 있음"이고 점이 보인다.
- When `tab-chat`을 누르면, Then 점이 사라지고, X 카드가 화면 밖이면 "새 결과 1" 단추가 보이며 누르면 X 카드로 간다.
- Given 대화에 항목이 없는 업무가 끝나면, Then 점이 생기지 않는다. Given 사용자가 대화 칸(`isChatOnTop` 참)에 있을 때 끝나면, Then 점이 생기지 않는다.
- Given 대화 칸 위에 계획 카드가 쌓인 동안 X가 끝났다, Then 점이 생기고, 계획 카드를 닫으면 점이 사라진다.
- Given 점이 있다, When X를 저장소에서 지우거나 "대화 모두 지우기"를 하면, Then 점이 사라진다.
- 대화 목록에 새 항목이 더해지지 않아도(X 카드만 바뀜) "새 결과 1" 단추가 보이며, 기존 "새 메시지 N" 셈(`_unread`)은 0 그대로다.

## 결과를 대화 안에서

**AC-011 결과 블록** (REQ-011)
- Given 끝난 업무: `result: success`, `appointment` 12-05 15:00, `keyFacts` 5개, `followUps` ["서류 챙기기", "예약 하루 전 확인 전화"], `nextActions`에 `call_again_changed`(label "확인 전화 다시 걸기", `followUp: 1`)만, Then 카드 아래에 "약속 · 12월 5일 (금) 오후 3:00", 알아낸 내용 앞 3줄과 "+2개 더", 해야 할 일 "서류 챙기기" 한 줄만 보인다("예약 하루 전 확인 전화"는 칩이 대신함).
- Given 같은 업무에서 `followUp`이 없다, Then 해야 할 일 두 줄이 모두 보인다(앱은 칩 글과 해야 할 일 글을 비교하지 않음, REQ-023).
- Given `result: unverified`, Then "자동 요약이라 목표를 이뤘는지 확인하지 못했어요" 줄이 있다.
- Given `keyFacts`의 한 줄에 "1234 5678 9012 3456", Then 화면에는 가린 꼴이다.
- Given 결과가 없는 실패(`outcome` 없음), Then 결과 블록이 없고 지금 실패 문장(CHAT-005·SRV-001) 그대로다.

**AC-012 결과는 저장하지 않음** (REQ-012)
- Given AC-011의 업무가 대화에 있다, When 저장소 JSON(가짜 `shared_preferences`)을 읽으면, Then 그 업무 항목은 `{"kind":"taskStatus","taskId":…,"targetName":…}`뿐이고 요약·알아낸 내용·`label` 글이 어디에도 없다.
- Given 업무를 저장소에서 지우면, Then 카드가 "{곳} — 지워진 업무예요"이고 결과 블록·칩이 없다.
- When [자세히 보기]를 누르면, Then 업무 상세가 열린다(키 `chat-task-detail-{ID}` 그대로).

## 후속 행동

**AC-013 칩 고르기** (REQ-013)
- 표 시험(kolbi_core `followUpChipsFor`):
  - `nextActions` [`add_calendar`, `share_result`, `set_reminder`, `open_map`] + 약속 있음 + `llm` + 업체 → 앞 셋, 순서 그대로.
  - `nextActions` [`add_calendar`] + 약속 없음 → 없음(조건 불만족).
  - `nextActions` [`open_map`] + `targetKind: person` → 없음.
  - `nextActions` 없음 + 약속 있음 + `offersCalendarDraft` → [`add_calendar`, `share_result`]; 결과 없음 → [].
  - `result: failed` + `nextActions` [`share_result`] → []; `result: failed` + `nextActions` 없음 → [](구조 대체도 실패 결과에는 공유 없음).
  - 함수 인자는 업무 하나뿐이다(캘린더 연결 여부를 받지 않음). 연결이 없어도 `add_calendar` 칩은 생기고 누른 뒤 시트가 갈린다(AC-014).
  - `nextActions`에 모르는 종류 `send_sms` → 버려짐(읽기 단계).
  - `call_again`이 서버 목록에 있어도 칩 줄에 두 번 생기지 않는다([다시 걸기]는 줄 끝 고정 단추).
- 위젯: Given AC-011의 업무, Then 칩 줄에 "확인 전화 다시 걸기"(서버 글, 조건 바꿔 다시)와 끝의 [다시 걸기]·[자세히 보기]가 있다.

**AC-014 캘린더에 넣기** (REQ-014)
- Given 연결된 가짜 캘린더, When [캘린더에 넣기]를 누르면, Then INTG-001 미리 보기 시트가 열리고 [추가] 전에는 가짜 캘린더 `insert` 0번이다. When [추가]를 누르면, Then `insert` 1번, 대화에 요약 "캘린더에 일정을 넣었어요"(캘린더 이름·제목 없음), 칩이 "캘린더에 넣음"이 된다.
- Given 연결된 캘린더가 없다, When 칩을 누르면, Then 시트에 [캘린더 연결하기]·[일정 파일 받기]가 있고, [일정 파일 받기]는 가짜 공유의 `shareFile`을 `text/calendar`로 1번 부른다.
- Given 이미 넣은 업무, When "캘린더에 넣음"을 누르면, Then INTG-001의 "이미 넣은 일정이에요" 물음이 보인다.

**AC-015 다시 걸기·조건 바꿔 다시** (REQ-015)
- When [다시 걸기]를 누르면, Then 자리에 확인 카드가 있고 상대·번호·부탁할 일이 그 업무 값이며 가짜 저장소 `create`는 0번이다.
- When [조건 바꿔 다시]를 누르면, Then 확인 카드의 "부탁할 일" 칸이 고치는 상태로 열려 있고 커서가 글 끝이다.
- Given 승인 카드가 자리에 있다, When [다시 걸기]를 누르면, Then 확인 카드는 그려지지 않고 승인 카드가 남으며, 승인 카드가 사라진 뒤 확인 카드가 그려진다.
- Given 사람 상대 업무(`targetKind: person`), Then 다시 만든 초안의 `targetKind`가 `person`이다.

**AC-016 결과 공유** (REQ-016)
- Given 기기 기록에 공유 안내를 본 적 없음, When [결과 공유]를 누르면, Then 칩 아래에 "공유 시트에서 받는 사람을 골라 보내요. 콜비가 직접 보내지 않아요"가 보이고 가짜 공유 `shareText`가 1번 불린다. When 두 번째로 누르면, Then 안내 줄 없이 `shareText`만 불린다.
- Given `keyFacts`에 "카드 1234 5678 9012 3456로 결제", When 공유하면, Then 넘긴 글에 "1234 5678 9012 3456"이 없고 대화 화면과 같은 가린 꼴(`maskCardNumbersForDisplay` 결과)이 있다. 업무 상세의 [공유]도 같은 글을 넘긴다.
- (OD-11 (B)) Given 업체 상대 "강남치과"(`targetKind: business`), 번호 "02-555-1234", `summary`에 "02-555-1234로 다시 연락 주세요", `followUps`에 "010-9876-5432 김 실장에게 확인", When 공유하면, Then 글에 "전화 02-555-1234" 한 줄이 있고 요약의 "02-555-1234"는 남으며 "010-9876-5432"는 가린 꼴이다.
- (OD-11 (B)) Given 업체 상대(`targetKind: business`, 번호 "02-555-1234"), `summary`에 "(02-555-1234) 번호로 예약했어요", `followUps`에 "010-9876-5432로 확인", When 공유하면, Then "(02-555-1234)"는 그대로 남고 "010-9876-5432로"는 "[전화번호]로"가 된다(조사·괄호가 붙어도 글 안에서 찾음).
- Given 같은 업무, When 업무 상세의 [요약 복사]를 누르면, Then 클립보드(가짜 `copyText`)에 넘긴 글이 [공유] 글과 같고 같은 가림이 걸려 있다.
- (OD-11 (B)) Given 사람 상대(`targetKind: person`, 번호 "010-1111-2222"), `summary`에 같은 번호, When 공유하면, Then "전화" 줄이 없고 글 속 "010-1111-2222"가 가린 꼴이다.
- (OD-11 (B)) Given `targetKind`가 없거나 `unknown`인 업무(번호 "02-555-1234"), `summary`에 같은 번호, When 공유하면, Then "전화" 줄이 없고 글 속 "02-555-1234"가 가린 꼴이다(업체 판정은 `business`일 때만).
- Given 공유 안내를 본 뒤 "대화 모두 지우기"를 하면, Then 다음 [결과 공유]에서 안내 줄이 다시 보인다(`chat.shareNoticeSeen` 지워짐).
- 통화 글·승인 의견·요청자 이름은 넘긴 글에 없다(`buildShareText` 기존 단언 그대로).

**AC-017 지도에서 보기** (REQ-017)
- Given 업체 상대 "강남치과", 지도 앱 카카오맵, When [지도에서 보기]를 누르면, Then 가짜 URL 열기가 `https://map.kakao.com/link/search/강남치과`(퍼센트 인코딩)로 1번 불린다. 열기 실패면 웹 지도 링크로 한 번 더.
- Given `targetKind: person`, Then 서버가 `open_map`을 주어도 칩이 없다.

**AC-018 알림 만들기** (REQ-018)
- Given `nextActions`의 `set_reminder` {label "매달 갱신 알림", reminder {title "보험 갱신 확인", schedule {freq monthly, dayOfMonth 25, time "09:00"}}}, When 칩을 누르면, Then 자리에 양식 카드가 제목 "보험 갱신 확인"·매달·25일·오전 9:00로 열리고 가짜 반복 저장소 `create`는 0번이다. [저장]을 누르면 1번.
- Then 대화의 양식 카드에 "정한 날마다 되풀이해 알려 드려요. 한 번만 알릴 일정은 캘린더에 넣어 주세요." 줄(키 `chat-routine-repeat-note`)이 있다. 업무 탭 시트에는 이 줄이 없다.
- (옛 서버 데이터 대비) Given 이 규칙 전에 저장된 업무의 `set_reminder`에 `schedule`이 없다, Then 앱은 칩을 그대로 보이고(`followUpChipsFor` 바뀌지 않음) 양식 카드는 제목만 채우고 나머지는 양식 기본값이다. 새 서버는 이런 항목을 보내지 않는다(AC-019).

## 서버

**AC-019 요약의 nextActions** (REQ-019)
- 표 시험(`sanitizeNextActions`): 4개 → 앞 3개; 모르는 `kind` → 그 항목만 빠짐; `label` 25자 → 빠짐; `label` "010-1234-5678로 다시" → 번호가 `[전화번호]`로 가려짐; `set_reminder`에 `reminder` 없음 → 빠짐; `set_reminder`에 `reminder.schedule` 없음 → 항목 통째로 빠짐; `reminder.schedule`이 `RoutineScheduleBody`를 통과하지 못함 → 항목 통째로 빠짐(제목만 남기지 않음); `add_calendar` + 약속 없음 → 빠짐; `result: failed` → `add_calendar`·`share_result` 빠짐; `followUp`이 `followUps` 범위 밖 → `followUp`만 빠짐; 배열이 아님 → 필드 없음.
- 가짜 `TextModel`이 `nextActions` 꼴이 틀린 값을 준다, When 요약하면, Then 요약은 성공(`source: llm`)이고 `nextActions`만 없다.
- 규칙 해석기(`HeuristicBrain`) 결과에는 `nextActions`가 없다.

**AC-020 기능 표시와 로그** (REQ-020)
- `GET /v1/config`의 `features`에 `next_actions`가 있다(`app.inject`).
- `nextActions`가 있는 끝난 업무의 `GET /v1/tasks/:id`에 `outcome.nextActions`가 있다.
- `callService`에 가짜 로거를 주고 가짜 모델이 `nextActions` 둘(`add_calendar`, `share_result`)을 준 요약을 저장하면, 로그에 "Next actions suggested" 한 줄과 `{add_calendar: 1, share_result: 1}`이 있고 `label` 글이 로그 어디에도 없다. `nextActions`가 없으면 그 줄이 없다.
- `SUMMARY_SYSTEM_PROMPT`에 `nextActions`와 여섯 종류 이름이 있다(문자열 단언).
- `npm run eval -- --offline`이 통과한다.
- 평가 세트 `server/eval/fixtures/summarize.jsonl`의 `s13`(약속 전날 한 번 알림을 말한 통화)은 `nextActions` `["add_calendar"]`를 기대하고 `set_reminder`를 기대하지 않는다(`eval.test.ts` 단언). `SUMMARY_SYSTEM_PROMPT`에 "set_reminder is only for a REPEATING reminder"와 `schedule` 필수 문장이 있다.

## 반복 알림을 대화에서

**AC-021 양식 카드** (REQ-021)
- Given "매일 아침 7시에 약 먹으라고 알려 줘"(`reminderDraftFor`가 초안을 줌), When 보내면, Then 시트(`routine-sheet`)가 열리지 않고 자리에 양식 카드가 매일·오전 7:00·제목으로 열리며 서버 요청은 0번이다.
- Given 매주에 요일 없음, When [저장], Then "요일을 하나 이상 골라 주세요"이고 `create` 0번.
- Given 열 곳 "javascript:…", When [저장], Then "이 주소는 열 수 없어요".
- Given 가짜 저장소가 409, When [저장], Then 지금 시트와 같은 한도 문장.
- When [취소], Then 카드가 닫히고 요약 "취소했어요"가 남으며 `create` 0번.
- Given 양식 카드가 자리에 있다, When 승인이 오면, Then 승인 카드가 자리를 차지하고 양식 카드는 사라진 뒤 돌아온다.
- When [저장] 성공, Then 알림 권한 사전 안내(지금 `afterRoutineCreated`)가 한 번 열린다.
- Given 360×640, 글자 배율 1.5, 진행 중 업무 1개(띠 보임), 열 곳 칸까지 펼친 양식 카드, 제목 칸 입력 중(가짜 키보드 높이 300), Then 넘침 오류가 없고 카드 몸통이 스크롤되며 [저장]이 스크롤 끝에서 화면 안에 들어온다.
- Given 같은 배치에서 반복을 "매달"로 두고 날짜 고르기를 열면, Then 고르기 목록(또는 그 시트)의 모든 항목 영역이 알약과 겹치지 않거나 알약 위에 그려진다(`getRect`, 알약을 눌러도 칸이 바뀌지 않음).
- 업무 탭의 [반복 알림 만들기]는 지금처럼 시트를 연다(`routines_test.dart` 기존 시험 그대로).

**AC-022 알림 카드** (REQ-022)
- Given 대화에서 알림 "약 먹기"(매일 07:00)를 저장했고 시계 12-03 08:30, Then 기록에 `{"kind":"routine","routineId":…,"title":"약 먹기"}` 항목이 생기고 카드에 "매일 오전 7:00"과 "다음 알림 12월 4일 (목) 오전 7:00", 켜짐 스위치, [고치기]가 있다.
- When 스위치를 끄면, Then 가짜 저장소 `pause` 1번, 카드에 꺼짐이 보인다. 다시 켜면 `resume` 1번.
- When [고치기], Then 지금 시트가 그 알림 값으로 열린다.
- Given 알림이 저장소에서 지워졌다, Then 카드가 "지워진 알림이에요"이다. Given 반복 목록 읽기 실패, Then 스위치가 막히고 "알림 상태를 불러오지 못했어요"가 보인다.

## AI 우선, 저장, 접근성

**AC-023 AI 우선** (REQ-023)
- `git diff 664015d -- packages/kolbi_core/lib/src/chat/chat_commands.dart packages/kolbi_core/lib/src/chat/chat_approval.dart packages/kolbi_core/lib/src/routines/reminder_intent.dart`가 빈 출력이다.
- kolbi_core 고정 시험이 세 함수의 지금 예시 표(기존 `chat_commands_test.dart`·`chat_approval_rules_test.dart`·반복 의도 시험)를 그대로 통과하고, 새 문장("다시 걸어 줘", "알림 꺼 줘")이 지금과 같은 결과(새 명령 아님)를 낸다.
- `follow_up_chips.dart`와 `task_result_block.dart`에 `RegExp`와 요약·알아낸 내용·해야 할 일 글에 대한 `contains`가 없다(구조 시험이 파일 글을 읽음). 밖으로 나가는 글의 가림을 하는 `follow_up.dart`(전화번호·카드 번호 꼴)는 이 검사 대상이 아니다(REQ-023 예외).

**AC-024 저장** (REQ-024)
- `ChatRoutine`과 `Summary(calendarAdded)`가 JSON 왕복에서 같다. `routine` 항목이 든 기록을 이 판 이전의 읽기(모르는 종류 건너뜀, `conversation_store.dart:113`)로 읽으면 그 항목만 빠지고 나머지는 그대로다.
- 알림 카드 항목은 보존 기간 기본값(30일, `ChatRetention.days30`, `chat_retention.dart:11`·`:24`)을 넘으면 지워지고, 보존 기간을 7일로 바꾸면 7일을 넘은 항목이 지워진다. 날짜별 지우기·모두 지우기에서 함께 지워진다.
- `taskStatus` 항목의 저장 필드가 `taskId`·`targetName` 둘뿐이다(이 SPEC 전과 같음).

**AC-025 접근성** (REQ-025)
- 탭 막대·띠·칩·양식·알림 카드가 있는 화면에서 `androidTapTargetGuideline`·`iOSTapTargetGuideline`·`textContrastGuideline`(짙은 대화 테마)를 통과한다.
- 360 폭·배율 1.5에서 칩 줄이 줄 바꿈되고 넘침 오류가 없다.
- 칩의 읽기 문장이 "{label}, 단추"이다. 결과 블록에 머리줄 "알아낸 내용"·"해야 할 일"이 머리줄 의미로 있다.
- 기존 승인 카드 높이 시험(SPEC-UX-001 REQ-011)이 대화 칸에서 승인 대기 1(띠 보임)·탭 막대 있음·360×640 배치로 그대로 통과한다.

sync 주석(2026-12-03, 본문 기준은 바꾸지 않음):

- AC-001~AC-025 25/25 PASS. 시험 이름 대응 표와 명령 출력은 `progress.md` §E.2(출력 전문 `.moai/state/verify/SPEC-CHAT-003/final/`, 웹 검토 고침 뒤 `review-fix/`, RED 원문 `red/`).
- 시험으로 확인하지 못한 행:
  - AC-001 (e): 고른 대화 칸을 다시 누르면 오는 신호(`chatTabReselectProvider`)만 시험했고, 대화 목록이 맨 아래로 가는 것은 `ChatThreadScroller.toBottom` 연결을 코드로만 확인했다.
  - AC-001 (g): 메뉴 시트 한 곳(360×640·1.5배)만 시험했다. 예약 시각·연락처 동의·캘린더 미리 보기 시트 각각의 단추 위치 행은 구조 시험("모든 하단 시트가 루트 Navigator로 열림")으로만 확인했다.
  - AC-006: 화면 읽기 순서 순회 행은 시험하지 않았다(띠는 `OrdinalSortKey(0.5)`로 위 막대 다음에 읽히도록 둠).
  - AC-009: 알림 탭·꺼진 앱 행은 새 시험으로, 30줄 다시 켜기 맨 아래·승인 카드 자리·반복 알림 URL 행은 기존 시험(`chat_storage_test`, `chat_approval_test`, `routines_test`)으로만 확인했다.
  - AC-010: 계획 카드 위에서 끝난 경우와 지우면 점이 사라지는 행은 코드(`trackChatResults`)로만 확인했다.
- AC-018·AC-019: 0.1.5에서 웹 검토 고침(`2f6d577`)에 맞춘 행(반복 안내 줄, 일정 없거나 틀린 `set_reminder`를 통째로 버림)은 `chat_routine_test`와 `nextActions.test.ts`·평가 `s13`으로 확인했다.
- 계획과 다르게 한 점 19개는 `progress.md` §E.2 "계획과 다른 점"에 있다. 판정 기준을 바꾼 것은 없다. 계획에 없던 `RootCoverObserver`·`isRouteShown`은 AC-001 (g)·REQ-001의 안전 쪽 보강이다(루트 시트·대화 상자·다른 칸이 대화 칸을 가리면 카운트다운·말 승인 타이머·장소 자동 고르기가 바로 멈춤, `chat_storage_test` AC-010·012가 잡음).
- 오케스트레이터 확인과 소유자 웹 검토(2026-12-03, AI 키 없는 연습 서버, Chrome 1456×839, 예시 업무 데이터 파일): 화면으로 본 AC는 AC-001(첫 칸 대화, 알약 네 칸), AC-003·AC-004(빈 대화 첫 모습의 날짜·인사·최근 장소·예문, 위 막대 "연습 서버" 알약), AC-005·AC-006·AC-007(새 통화의 고정 띠 "승인 대기 1" → 승인 → 끝나면 띠가 사라짐), AC-011·AC-013(결과 블록의 약속 줄·알아낸 내용 3줄 + "+2개 더"·해야 할 일, AI 칩과 키 없는 서버의 구조 대체 칩 [결과 공유]), AC-018·AC-022([매달 검진 알림] → 매월 5일 오전 9:00 양식과 반복 안내 줄 → [저장] → 대화 알림 카드 "매월 5일 오전 9:00"·"다음 알림 12월 5일(토) 오전 9:00"·켜짐 스위치·[고치기]). AI 칩은 검토 탭에서만 대화 기록에 예시 업무 둘을 끼워 보았고 제품 코드는 바꾸지 않았다. 소유자는 "이어서 진행"으로 답했고 고칠 것을 요청하지 않았다.
- 알려진 한계(병합 뒤 소유자 확인): 안드로이드 첫 화면의 시스템 뒤로, 실기기 키보드·알약·안전 영역(안전 영역에서의 하단 시트 가장자리 포함), 실제 AI `nextActions` 품질, 키 없는 연습 서버에서는 AI 칩이 보이지 않음, 서버 병합 때 소유자 `tsx watch` 재시작, 구분자 없이 붙여 쓴 번호는 공유 글에서 가리지 못함(AC-016), OD-11로 FOLLOWUP-001 OD-4 일부가 바뀜.
