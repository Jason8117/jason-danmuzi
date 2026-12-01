# SPEC-CHAT-005 인수 기준 (0.1.3)

## 공통 검증 명령

```bash
cd packages/kolbi_core && dart test                       # 표시 항목·업무 카드 모델·칩 구간 다듬기, CHAT-002 금액 표 그대로
cd packages/kolbi_ui && flutter --suppress-analytics test  # 새 부품 + 기존 chat_widgets_test 그대로
cd app && flutter --suppress-analytics test                # 전체 회귀(D-2)
cd app && flutter --suppress-analytics analyze             # 기준선 대비 새 경고 없음
git diff --stat a5f3e15 -- server/                         # 빈 출력(서버 변경 없음)
git diff --name-only a5f3e15 -- packages/kolbi_core/pubspec.yaml packages/kolbi_ui/pubspec.yaml pubspec.yaml  # 빈 출력
git diff a5f3e15 -- app/pubspec.yaml                      # 더한 줄이 image_picker·file_picker·path_provider 셋뿐(정확한 버전)
git diff --name-only a5f3e15                               # plan.md §B의 파일, 이 SPEC 문서, 에픽 개요만
```

시험은 가짜 저장소와 가짜 실시간 채널(`app.calls.live.emit`), `tester.pump(Duration)`만 쓴다. 지난 시간·파형·점 세 개가 있는 화면에서는 `pumpAndSettle`을 쓰지 않는다. "요청 N개"는 `FakeCallsRepository.createRequests`(`app/test/support/fakes.dart:89`), "접수 문장"은 `intakeCalls`(`:104`)다. "대화 업무"는 대화에서 시작해 업무 카드가 생긴 업무다. "저장 값"은 모든 `chatHistory.*` 값을 이은 문자열이다(SPEC-CHAT-004 시험과 같음). OD는 2026-11-30 결정값이다(`spec.md` §5). "가짜 고르기"는 새 시험의 `FakeAttachmentPicker`(고를 목록·거절·취소·`canUseCamera`를 정함), "파일 저장소"는 메모리 어댑터(`MemoryAttachmentFileStore`, 들어 있는 파일 이름을 셀 수 있음), "가짜 위치 포트"는 `access()`·`request()`·`openSettings()` 부른 수를 세는 `LocationReader`다. "배치 단언"은 그림 비교가 아닌 `tester.getRect`·`tester.takeException()`·지침 검사다(OD-10 (A)). "흐르는 시계"는 `clockProvider`에 `pump`마다 앞으로 가는 값을 돌려주는 함수를 넘긴 것이다(셸 시험의 고정 시계 `shell_support.dart:183`로는 지난 시간이 바뀌지 않음). base `a5f3e15`는 CHAT-002 후속을 병합한 커밋이다.

## AC-001 — 위 막대 (REQ-001, OD-2)

- **Given** 기록이 화면보다 긴 비서 화면(390×844)
- **When** 화면이 그려지면
- **Then** (1) `assistant-close`·`assistant-orb`·`chat-menu`가 각각 하나이고 모두 위 막대 안(`getRect`의 위쪽이 화면 위 120 안)에 있으며, 앱 막대 제목 "AI 비서"는 없다. (2) 이름 알약은 "콜비"이고 `assistant-status-chip`은 없다. (3) 부탁을 보내 접수가 걸려 있는 동안 알약 자리에 `assistant-status-chip` "처리하고 있어요", 듣는 중 "듣고 있어요"가 보이고 끝나면 다시 "콜비"다. (4) 기록 목록의 첫 항목 위쪽이 위 막대 아래쪽보다 위로 스크롤될 수 있다(막대가 목록 위에 겹침). (5) `chat-menu`를 누르면 [비서 설정]과 [대화 모두 지우기]가 보이고, [비서 설정]은 설정 화면을 연다. (6) 고대비(`highContrast: true`)에서 위 막대에 `BackdropFilter`가 없다. (7) 기록이 없는 첫 화면(음성 모드)에는 지금처럼 "AI 비서" 앱 막대가 있다. (8) 위 막대 높이가 56이고, `assistant-orb`와 이름 알약의 세로 가운데 차가 4 미만(한 줄)이며, 글자 2배에서도 막대 높이가 56, 이름 알약 높이가 32이고 알약 글자의 실제 배율(`MediaQuery.textScalerOf(…).scale(15) / 15`)이 1.3 이하다(`accessibility_test.dart:718`과 같은 꼴). 상태 칩(`assistant-status-chip`)이 보일 때도 높이가 32다. (9) 막대 바탕(단추 둘 밖)에서 아래로 끌면 기록 목록의 스크롤 위치가 바뀐다(막대가 끌기를 가로채지 않음). (10) 막대 가운데(Orb·이름 알약 자리)의 히트 테스트 경로(`tester.hitTestOnBinding`)에 기록 목록(`find.byType(Scrollable).first` 아래의 렌더 객체)이 있고 `assistant-orb`·이름 알약의 렌더 객체는 없다(짧은 누름이 기록으로 지나감). 기록 항목 하나가 막대 밑에 오게 스크롤한 뒤 막대 가운데를 길게 누르면 메뉴가 열리지 않는다(`chat-entry-delete` 없음). `assistant-close`·`chat-menu`는 지금처럼 눌린다.

## AC-002 — 입력 막대와 끝 단추 (REQ-002, OD-8)

- **Given** 대화 모드
- **When** 입력칸이 비어 있으면
- **Then** (1) `chat-plus`, `assistant-intake-field`, `chat-mic`, `chat-call`(툴팁 "전화 부탁하기")이 한 줄에 있고 `home-intake-send`는 없다. (2) 입력칸 안내 글은 "콜비에게 부탁하기"다. (3) 두 글자를 넣으면 `chat-call`이 사라지고 `home-intake-send`(툴팁 "보내기", 켜짐)가 그 자리에 보이며, 한 글자면 보내기는 꺼져 있다. (4) 보내서 접수가 걸려 있는 동안(입력칸 빔) 끝 단추는 회전 표시의 `home-intake-send`다(`chat_test.dart:283` 그대로). (5) 입력 막대 위쪽에 Orb·상태 칩 줄이 없다.

## AC-003 — 전화 단추는 확인 카드만 (REQ-003)

- **Given** 대화 모드, 대기 카드 없음
- **When** `chat-call`을 누르면
- **Then** (1) 자리에 확인 카드(`chat-confirm`)가 열리고 곳 입력칸(`plan-target-field`), 번호를 묻는 칸, 부탁할 일 입력칸(`plan-goal-field`)이 모두 비어 있는 입력칸으로 보이며(줄을 누르지 않아도 됨) [이대로 시작]은 꺼져 있다. (2) 요청 0개, 접수 문장 0개, 기록에 사용자 말이 더해지지 않는다. (3) 곳 → 번호 → 부탁할 일 순서로 세 칸에 바로 써 넣고 [이대로 시작]을 누르면 요청이 정확히 1개다(하나뿐인 출입구). (4) 접수에서 온 확인 카드(부탁할 일이 있음)는 지금처럼 부탁할 일이 읽기 글이고 줄을 눌러야 편집된다. (5) 다른 확인 카드가 보내는 중일 때 누르면 카드가 바뀌지 않고 "지금은 다른 전화를 거는 중이에요" 비서 말이 한 번 더해진다. (6) 세던 카운트다운 카드가 있을 때 누르면 그 카드는 "앞의 부탁은 걸지 않고 새 부탁으로 넘어갔어요"로 닫히고 요청 0개다.

## AC-004 — [+] 시트 (REQ-004, OD-3)

- **Given** 대화 모드(390×844), 가짜 고르기(`canUseCamera` 참)
- **When** `chat-plus`를 누르면
- **Then** (1) `chat-plus-sheet`에 [사진·동영상]·[카메라]·[파일]·[앱·서비스 연결] 네 항목만 이 순서로(위쪽 좌표가 커지는 순) 있다. (2) `canUseCamera`가 거짓이면 `chat-attach-camera`가 없고 나머지 셋은 그대로다. (3) 시트 안에 `chat-plus-examples`·`chat-plus-routine`과 "부탁 예시"·"반복 알림 만들기" 글이 없다. (4) [앱·서비스 연결]은 `chat-connections-sheet`를 연다. (5) 기록을 모두 지운 첫 화면에는 지금처럼 예시 칩(`ActionChip`)이 있고, 하나를 누르면 그 목표가 입력칸에 들어가며 접수 문장 0개다. (6) 카운트다운이 세는 중에 [+]를 열면 카운트다운이 "잠시 멈췄어요" 상태로 바뀌고 요청 0개다.

## AC-005 — 말풍선 색과 묶음 (REQ-005, OD-5)

- **Given** `kolbi_core` 표시 항목 예시 표(`design.md` §3.4, 10줄)와 그 기록을 미리 저장한 비서 화면
- **When** 함수를 돌리고 화면을 그리면
- **Then** (1) 표 10줄이 모두 기대와 같다. (2) 화면에서 60초 안의 사용자 말 둘은 시각 글자가 하나("오후 2:23" 꼴)이고, 61초 떨어진 둘은 둘이다. (3) 같은 날 1시간 이상 벌어진 곳에 시간 구분선이 하나 있다. (4) 어두운 테마 사용자 말풍선 바탕이 `#A6ACFF`, 글자가 `#171B2E`이고 `textContrastGuideline`을 통과한다. (5) 밝은 테마 `KolbiChatBubble.user`의 바탕은 지금 값(`primaryContainer`)이다. (6) 1456×839에서 긴 비서 말풍선의 너비가 560 이하다.

## AC-006 — 시작 요약은 비서 말로, 카드 위에 (REQ-006)

- **Given** 대화에서 "라 파스타" 업무를 만들었다
- **When** 업무 카드가 생기면
- **Then** (1) "라 파스타에 전화를 시작했어요"가 하나 있고 비서 말풍선(왼쪽) 안에 있다. (2) 그 말풍선의 아래쪽이 `chat-task-task-9` 위쪽보다 위다. (3) 저장 값에서 `taskStatus`가 `summary(started)`보다 앞이다(저장 순서 그대로). (4) 다른 곳 이름의 시작 요약은 자리를 바꾸지 않는다(예시 표 6줄).

## AC-007 — 점 세 개 (REQ-007)

- **Given** 접수가 걸려 있다
- **When** 부탁을 보내면
- **Then** (1) `chat-typing`이 하나 있고 화면 낭독기 이름이 "부탁을 살펴보고 있어요"다. (2) `CircularProgressIndicator`가 그 안에 없다. (3) 접수가 끝나면 `chat-typing`이 없다. (4) 동작 줄이기에서 `chat-typing` 안의 `AnimatedBuilder`가 움직이지 않는다(값이 펌프 전후 같음).

## AC-008 — ⋮ 없는 메뉴 (REQ-008)

- **Given** 비서 말 하나, 요약 하나, 업무 카드 하나가 있는 기록
- **When** 화면을 그리고 메뉴를 열면
- **Then** (1) 터치 환경에서 기록 항목·하루 머리줄 안에 `Icons.more_vert`·`Icons.more_horiz` 아이콘이 없고 `chat-entry-menu-…`·`chat-day-menu-…`도 없다. 위 막대의 `chat-menu`는 `Icons.more_horiz` 하나다. (2) 비서 말을 길게 누르면 [복사]와 [이 메시지 지우기]가 보이고, [복사]는 그 말을 클립보드에 넣고 "복사했어요"를 보인다(가짜 클립보드 채널로 확인). (3) [이 메시지 지우기]는 지금처럼 그 항목만 지운다. (4) 업무 카드를 길게 누르면 [이 메시지 지우기]만 보인다. (5) 하루 머리줄을 길게 누르면 [이 날짜 지우기]가 보이고 지금처럼 확인 창을 연다. (6) 마우스를 항목 위에 올리면(`TestPointer(kind: mouse)` 이동) `chat-entry-menu-{ID}`가 보이고 누르면 같은 메뉴가 열린다. 마우스를 치우면 사라진다. (7) 화면 낭독기 사용자 동작에 "복사", "이 메시지 지우기", 머리줄에 "이 날짜 지우기"가 있다. (8) 짧은 사용자 말 하나("둘째 말")의 항목에서 말풍선이 없는 왼쪽 빈 곳(행 왼쪽 끝 + 24)을 길게 눌러도 같은 메뉴가 열리고, `chat-entry-{ID}`의 가운데를 길게 눌러도 열린다(행 전체가 누를 곳, `HitTestBehavior.opaque`).

## AC-009 — 똑똑한 스크롤 (REQ-009)

- **Given** 400×700, 기록이 화면보다 길고 통화 중인 대화 업무가 있다
- **When** (a) 맨 아래에서 새 비서 말이 오거나 통화 글이 늘면, (b) 위로 스크롤한 뒤 새 비서 말 둘이 오거나 통화 글이 늘면, (c) 위에 있을 때 사용자가 문장을 보내면, (d) 위에 있을 때 글 없이 첨부만 보내면
- **Then** (a) 목록이 맨 아래(`pixels == maxScrollExtent`)다. (b) 스크롤 위치가 바뀌지 않는다. (c) 목록이 맨 아래다(`chat_test.dart:742-761` 그대로). (d) 목록이 맨 아래이고 안 읽은 수가 0이다(첨부 말풍선은 세지 않음). 동작 줄이기에서는 한 프레임 안에 옮겨진다.

## AC-010 — 맨 아래 단추 (REQ-010)

- **Given** AC-009 (b) 상태
- **When** 화면을 보면
- **Then** (1) `chat-jump`가 "새 메시지 2" 글과 이름 "새 메시지 2개 보기"로 보이고 입력 막대 위, 대화 열 오른쪽 끝에 있다. (2) 누르면 맨 아래로 가고 단추가 사라진다. (3) 새 항목 없이 화면 반 이상 위로 올라가면 이름 "맨 아래로"인 꺾쇠 단추가 보인다. (4) 맨 아래에서는 없다.

## AC-011 — 업무 카드 머리줄과 지난 시간 (REQ-011)

- **Given** 대화 업무 "라 파스타", 번호 `+8221234567`
- **When** 상태가 `planning` → `in_progress`(`connectedAt` = 지금 − 106초)로 바뀌면
- **Then** (1) 카드 안에 "라 파스타 통화", "02-123-4567", 상태 글자(`TaskStatus.label`)가 정확히 하나씩 있다. (2) 흐르는 시계로 통화 중에는 파형(`KolbiCallWave`)과 "1:46"이 보이고 `tester.pump(Duration(seconds: 1))` 뒤 "1:47"이 된다(카드는 1초마다 `clockProvider`를 다시 읽음). (3) `connectedAt`이 없으면 파형만 있고 시간이 없다. (4) 지난 시간 노드는 `liveRegion`이 아니고, 1초가 지나도 알림이 없다. (5) 업무가 목록에 없으면 "라 파스타 — 지워진 업무예요"가 그대로다. (6) `kolbi_core` 모델 시험이 단계 넷·지난 시간(음수면 0)·통화 시간 규칙을 고정한다.

## AC-012 — 카드 안 통화 글 창 (REQ-012, OD-4)

- **Given** 대화 업무가 통화 중이고 통화 글이 6줄
- **When** 화면을 보면
- **Then** (1) `chat-live-task-1`이 `chat-task-task-1`의 자손이다. (2) 마지막 3줄만 보이고, [전체 보기]로 6줄, [접기]로 3줄이다(`chat_call_test.dart`의 기존 시험 그대로 통과). (3) 창 위쪽에 흐림(`ShaderMask`)이 있고 3줄 이하면 없다. (4) `chat-hangup-task-1`이 카드 안 단추 줄에 있다. (5) 통화가 끝나면 "통화 글 보기 (6줄)"이고 0줄이면 접힌 줄이 없다.

## AC-013 — 승인과 카드를 잇기 (REQ-013)

- **Given** 대화 업무 둘(task-1, task-2)에 승인이 하나씩 와서 task-1 승인이 자리의 머리다
- **When** task-2 카드의 `chat-task-approval-task-2`를 누르면
- **Then** (1) 두 카드 모두 attention 색 테두리이고 [승인하러 가기]가 있다. (2) 누른 뒤 자리의 승인 카드 키가 `chat-approval-{task-2의 승인 ID}`이고 "다른 승인 요청 1개가 기다려요"가 보인다. (3) `FocusManager.instance.primaryFocus`가 자리의 `chat-approval-focus` 노드다(`ApprovalCard` 안의 단추가 아님). (4) task-2 승인은 머리가 아니어서 아직 알리지 않았으므로 단호 알림 "승인 요청: {곳} — {질문}"이 정확히 한 번 나오고, 같은 단추를 다시 눌러도 더 나오지 않는다. (5) 기록이 화면 세 배 길이이고 task-2 카드가 화면 밖(아직 만들어지지 않음)일 때 자리 승인 카드 머리줄(`chat-approval-task`)을 누르면 기록이 움직여 `chat-task-task-2`가 화면 안(`hitTestable`)에 온다. (6) 대화 기록에 없는 업무의 승인(다른 업무)은 머리줄을 눌러도 아무 일이 없다. (7) 승인이 끝나면 테두리와 단추가 사라진다. (8) 말 승인 규칙은 CHAT-002 그대로다(`spokenApproveGate`, `packages/kolbi_core/lib/src/chat/chat_approval.dart:180-191`: 대기열 길이 → 입력 시작 때 본 머리 → 2초 → 보내는 중 순, 호출부 `assistant_screen.dart:283-288`). (a) 승인이 둘인 이 전제에서 [승인하러 가기]를 누르고 1초 뒤, 누른 때부터 2.1초 뒤에 각각 `sendText('승인')`이면 둘 다 결정 0개이고, 매번 비서 말 "승인 요청이 여러 개예요. 카드의 [승인]을 눌러 주세요"(`SpokenApproveGate.tooMany`)가 하나씩 더해진다(새 진입로가 여러 승인 거절을 우회하지 않음). (b) 대기열이 하나가 된 경우: 두 승인이 온 뒤 3초를 기다려 task-2의 [승인하러 가기]를 누르고, 0.5초 뒤 task-1 승인을 `status: 'expired'` 스냅숏으로 끝내 대기열을 task-2 하나로 만든다. 누른 때부터 1초에 `sendText('승인')`이면 결정 0개이고 비서 말 "방금 온 승인 요청이에요. 카드를 확인하고 다시 말해 주세요"(`SpokenApproveGate.tooSoon`)가 더해지며, 누른 때부터 2.1초에 다시 `sendText('승인')`이면 결정 1개이고 그 승인 ID가 task-2의 것이다. 2초는 task-2가 머리가 된 때(누른 때, `_syncSettle`, `assistant_screen.dart:162-179`)부터 세고, 대기열이 줄어도 머리가 그대로라 다시 시작하지 않는다. 두 `sendText` 모두 누른 뒤에 입력을 시작하므로 입력 시작 때 본 머리(`_markSeenApproval`, `:229-236`)가 task-2라 `changed`가 아니다.

## AC-014 — 끝난 카드 (REQ-014)

- **Given** 대화 업무가 `completed`, 결과 `success`, `connectedAt`과 `endedAt`이 106초 차이, 통화 글 14줄
- **When** 화면을 보면
- **Then** (1) "목표 달성"과 "통화 1분 46초"가 카드 안에 있다. (2) "통화 글 보기 (14줄)"이 있다. (3) `chat-task-redial-task-1`과 `chat-task-detail-task-1`이 있고, [자세히 보기]는 지금처럼 업무 상세를 연다. (4) 결과 `failed`·`partial`·`unverified`이면 표지 글자가 각각 "달성 못 함"·"일부 달성"·"결과 미확인"이다. (5) `endedAt`이 없으면 통화 시간이 없다. (6) 통화 중이거나 준비 중인 카드에는 [다시 걸기]가 없다.

## AC-015 — 다시 걸기는 확인 카드로 (REQ-015, OD-6)

- **Given** AC-014의 끝난 카드
- **When** [다시 걸기]를 누르면
- **Then** (1) 자리에 확인 카드가 열리고 곳 "라 파스타", 번호, 부탁할 일이 그 업무 값이다. (2) 요청 0개, 화면 이동 없음(비서가 지금 화면). (3) [이대로 시작]을 누르면 요청 1개. (4) 자동 진행 설정이어도 카운트다운이 아니라 확인 카드다. (5) 다른 카드가 보내는 중이면 "지금은 다른 전화를 거는 중이에요"이고 카드가 바뀌지 않는다.

## AC-016 — 결과 요약 말풍선 (REQ-016, OD-6)

- **Given** (a) `outcome.summary` = "금요일 7시 2명으로 예약했어요. 예약금 1만 원은 현장 결제예요", (b) 결과 없이 `failed`, (c) `canceled` 결과 없음
- **When** 화면을 보면
- **Then** (a) `chat-task-result-task-1`이 카드 바로 아래 비서 쪽에 그 글로 있다. (b) "라 파스타 통화를 마치지 못했어요. [다시 걸기]로 다시 해 볼 수 있어요"다. (c) 결과 말풍선이 없다. (d) 결과 말풍선을 길게 눌러도 지우기 메뉴가 없다. (e) 업무 카드 항목을 지우면 결과 말풍선도 사라진다. (f) 결과 요약에 "카드 4111111111111111"이 있으면 말풍선에는 가린 글자(`••••`)로 보이고 그 자리에 칩이 없다.

## AC-017 — 통화 끝 알림 (REQ-017)

- **Given** 비서 화면이 열려 있고 대화 업무가 `in_progress`
- **When** `completed`(결과 `success`)로 바뀌고, 같은 업무 스냅숏이 다시 오면
- **Then** (1) 공손한 알림 "라 파스타 통화가 끝났어요. 목표 달성"이 정확히 한 번 있다. (2) 결과가 없으면 "라 파스타 통화가 끝났어요"다. (3) 화면을 열 때 이미 `completed`였던 업무는 알리지 않는다. (4) 통화 글 새 줄은 지금처럼 알리지 않는다.

## AC-018 — 칩은 주어진 구간에서만 (REQ-018)

- **Given** 구조화된 개체 구간을 주입한 화면: 시험이 `chatEntitySourceProvider`를 덮어써 결과 요약 "070-4413-9566"에 전화번호 구간, 카드 안 통화 글 줄 "오후 7시 반"에 시각 구간을 준다. 업무 카드의 번호는 앱이 가진 필드라 그 자체가 구간이다. 그리고 구간 원천이 기본값(빈 목록)인 같은 화면
- **When** `chatEntitiesFor`를 돌리고 화면을 그리면
- **Then** (1) `chatEntitiesFor`는 올바른 구간을 시작 순으로 남기고, 글 밖·빈 구간·앞 구간과 겹치는 구간·가린 카드 번호(`••••`)를 덮는 구간을 버리며, 구간이 없으면 빈 목록이다(`chat_entities_test.dart`). (2) CHAT-002 금액 예시 표(`chat_approval_rules_test.dart`)가 그대로 통과하고 `chat_approval.dart`는 기준(`a5f3e15`)과 같다. (3) 주입한 구간만 칩(이름 "전화번호 070-4413-9566, 누르면 메뉴", "시각 오후 7시 반, 누르면 메뉴")이고, 업무 카드의 번호도 칩이다. (4) 사용자 말풍선 안의 같은 번호는 칩이 아니다. (5) 업무 상세 화면(`/calls/task-1`)의 통화 글에는 칩이 없다. (6) 칩의 누를 곳이 48×48 이상이다. (7) 구간 원천이 기본값이면 자유 글(비서 말·결과 요약·통화 글 줄)에 칩이 하나도 없다. 앱은 자유 글에서 개체를 찾지 않는다(소유자 원칙 2026-12-01, 자유 글 구간은 SPEC-SRV-001).

## AC-019 — 칩 누름 (REQ-019, OD-7)

- **Given** AC-018의 구간을 주입한 화면
- **When** 번호 칩을 누르면
- **Then** (1) `chat-token-sheet`에 [복사]와 [콜비에게 이 번호로 전화 부탁]이 있다. (2) [복사]는 구간의 값 "070-4413-9566"을 클립보드에 넣고 "복사했어요"를 보인다. (3) [콜비에게 이 번호로 전화 부탁]은 번호 칸이 "070-4413-9566"이고 곳·부탁할 일이 빈 확인 카드를 열며 요청 0개다. (4) 시각·금액 칩의 시트에는 [복사]만 있다.

## AC-020 — 저장하지 않는 것과 첨부 저장 (REQ-020, OD-11)

- **Given** AC-014·AC-016·AC-018·AC-024를 거친 대화
- **When** 저장 값을 읽으면
- **Then** (1) 결과 요약 글, "목표 달성", "통화 1분 46초", 시각 글자("오후 2:23"), "새 메시지", 통화 글 줄, "AI는 아직 첨부를 읽지 못해요", 연결 상태 글이 저장 값에 없다. (2) 저장 항목의 `kind`는 `userSaid`·`assistantSaid`·`summary`·`taskStatus`·`userAttachment`뿐이고 모두 `schemaVersion` 1이다. (3) `userAttachment` 항목의 `payload.items`마다 키가 `kind`·`name`·`size`·`mime`·`file` 다섯뿐이고, 저장 값에 그림 바이트·base64(가짜 그림의 첫 16바이트를 base64로 바꾼 글)가 없다. (4) 이름 "카드 4111111111111111.pdf"는 저장 값에서 `••••`로 가려져 있고 화면 말풍선에서도 같다. (5) 전화 단추·[다시 걸기]·칩으로 연 확인 카드는 저장 값에 사용자 말을 남기지 않는다. (6) 앱을 다시 그리면(같은 저장 값, 같은 업무 목록, 같은 파일 저장소) 결과 말풍선이 스냅숏에서, 첨부 말풍선이 저장 항목과 파일에서 다시 보인다. (7) 파일 저장소를 비우고 다시 그리면 첨부 말풍선은 이름·크기와 "파일이 이 기기에 없어요"이고 넘침이 없다. (8) `kolbi_core` 시험: `UserAttachment` 왕복이 같고, 모르는 종류(`voiceNote`)를 건너뛰는 기존 시험(`chat_store_test.dart:165`)이 그대로 통과하며, `file`이 `../x.jpg`·`a/b.jpg`·빈 글이거나 `kind`가 `audio`이거나 `size`가 -1인 첨부 항목은 읽을 때 그 저장 항목 전체가 버려진다(design §11.4 16·17줄).

## AC-021 — 접근성과 화면 크기 (REQ-021)

- **Given** 통화 중 대화 업무 하나, 승인 하나, 끝난 업무 하나(결과 요약 있음), 첨부 말풍선 하나(그림 둘·파일 하나), 미리보기 줄에 고른 첨부 셋이 있는 대화. 따로 [+] 시트와 연결 시트를 연 화면
- **When** 1456×839, 390×844(글자 1배), 360×640(글자 2배)에서 각각 그리면
- **Then** (1) `tester.takeException()`이 `null`(넘침 없음). (2) 세 크기 모두 `androidTapTargetGuideline`, `iOSTapTargetGuideline`, `labeledTapTargetGuideline`, `textContrastGuideline`을 통과한다(고대비 경우 포함). [+] 시트·연결 시트·미리보기 줄도 390×844와 360×640(글자 2배)에서 넘침 없이 같은 지침을 통과한다. (3) 입력 막대 아래쪽이 화면 아래(안전 영역 제외)에 붙고, 자리 카드 아래쪽과 입력 막대 위쪽의 틈이 1 미만이며, 자리와 입력의 높이 합이 화면의 85% 이하다. (4) 위 막대 위쪽이 0이다. (5) 화면 낭독기 순회 순서에서 닫기 < 기록 첫 항목 < 맨 아래 단추 < 자리 카드 < 입력칸이다. (6) 동작 줄이기에서 파형·점이 멈추고 강조 움직임이 없다. (7) 360×640(글자 2배)에서 승인 카드가 자리에 있을 때(기존 `chat_approval_test.dart:1918` 근처 경우와 같음): `assistant-close`가 `hitTestable`이고, 위 막대 사각형이 기록 영역(`Expanded`) 안에 다 들어가며 높이가 56 이하이고, `assistant-orb`가 없으며(좁은 꼴), 기록 영역 높이 − 막대 높이가 40 이상이다. 같은 화면 글자 1배·390×844에서는 `assistant-orb`가 있다. 같은 360×640(글자 2배)에서 입력칸에 초점을 주고 키보드 높이 280(`tester.view.viewInsets`)을 준 경우에도 넘침이 없고, 기록 영역 높이가 96 이상이며(자리·입력 상한 = `min(0.85 × 몸통 높이, 몸통 높이 − 96)`, 몸통 360이면 264), 위 막대가 기록 영역 안에 다 들어가고 `assistant-close`가 `hitTestable`이며, 입력 막대 아래쪽이 키보드 위쪽(360) 이하다. 이때 입력칸은 2줄 이하이고, 승인 카드의 [승인] 단추가 `hitTestable`이다(감사 3차 S-A). (8) 미리보기 줄에 첨부 10개를 고른 360×640(글자 2배)에서 미리보기 줄은 한 줄(가로 스크롤)이고 넘침이 없으며 자리와 입력의 높이 합이 85% 이하다.

## AC-022 — 넓은 화면 (REQ-022)

- **Given** 1456×839
- **When** 그리면
- **Then** (1) 위 막대 너비가 1456이다. (2) 기록 목록·자리·입력 막대의 너비가 720 이하이고 가운데(좌우 여백 차 1 미만)다. (3) `chat-jump`의 오른쪽 끝이 대화 열 오른쪽 끝 안쪽 `AppSpace.lg` ± 1이다.

## AC-023 — 바꾸지 않는 것과 기존 시험 (REQ-023)

- **Given** 이 SPEC의 변경
- **When** 공통 검증 명령을 돌리면
- **Then** (1) 앱·`kolbi_ui`·`kolbi_core` 시험이 모두 통과하고, 기존 시험은 아래 표의 변경 밖에서 고치지 않았다. (2) `chat_test.dart:806-825`(출입구·`openTask` 위치)가 통과한다. (3) 서버·`packages/*/pubspec.yaml`·뿌리 `pubspec.yaml` diff가 빈 출력이고, `app/pubspec.yaml`에 더한 의존은 `image_picker`·`file_picker`·`path_provider` 셋뿐이다. `architecture_test.dart`의 새 시험 셋(고르기 패키지는 `lib/features/assistant/attachments/`에만, `path_provider`는 `lib/core/chat/attachment_files.dart`에만, `Info.plist`의 `NSPhotoLibraryUsageDescription`·`NSCameraUsageDescription`이 있고, 매니페스트의 `<uses-permission` 요소 가운데 이름에 `CAMERA`·`READ_MEDIA_`가 든 것은 모두 `tools:node="remove"`가 있고 세 이름 `CAMERA`·`READ_MEDIA_IMAGES`·`READ_MEDIA_VIDEO`의 빼는 줄이 각각 있으며, `READ_EXTERNAL_STORAGE`는 M5가 정한 꼴과 정확히 같음: 꼴 A면 `tools:node="remove"` 줄 하나만 있고, 꼴 B면 `android:maxSdkVersion="32"`가 붙은 줄 하나만 있고 빼는 줄은 없음. 시험은 정한 꼴 하나만 단언하고 꼴 이름을 시험 이름에 적는다)이 통과한다. 병합 매니페스트(`build/app/intermediates/merged_manifest/…/AndroidManifest.xml`)에 `CAMERA`·`READ_MEDIA_IMAGES`·`READ_MEDIA_VIDEO`가 없고 `READ_EXTERNAL_STORAGE`가 꼴 A면 없음, 꼴 B면 `maxSdkVersion="32"`로만 있음은 M5에서 빌드 뒤 확인해 그 줄을 `progress.md`에 원문으로 남긴다. (4) `flutter analyze`에 기준선 대비 새 경고가 없다. (5) `chat_approval_test.dart`의 말 승인·만료·끊기·띠 시험, `chat_countdown_test.dart`의 멈춤 시험, `chat_storage_test.dart`의 저장·보존·가리기 시험, `places_test.dart`의 위치 목적 안내·권한 시험이 그대로 통과한다.

### AC-023 표 — 바뀌는 기존 시험

| 파일:줄 | 지금 | 바뀐 뒤 | 까닭 |
|---|---|---|---|
| `app/test/chat_storage_test.dart:319-322` (`deleteEntry` 도우미) | `chat-entry-menu-{ID}` 누름 → `chat-entry-delete` | 항목을 목록 가운데로 옮긴 뒤(`Scrollable.ensureVisible(…, alignment: 0.5)`, 위 막대 밑에서는 길게 누르기를 막대가 받으므로) `chat-entry-{ID}` 길게 누름(행 가운데, 행 전체가 누를 곳이라 짧은 말풍선에서도 맞음) → `chat-entry-delete` | REQ-008, ⋮ 없앰. 이 도우미를 쓰는 시험 모두가 이 한 곳으로 바뀜 |
| `app/test/chat_storage_test.dart:324-327` (`openDayDelete` 도우미) | `chat-day-menu-{날}` 누름 → `chat-day-delete` | 같은 방식으로 목록 가운데로 옮긴 뒤 `chat-day-{날}` 길게 누름 → `chat-day-delete` | REQ-008 |
| `app/test/chat_approval_test.dart:878-881` | `chat-entry-menu-{summaryKey}` 누름 | 목록 가운데로 옮긴 뒤 `chat-entry-{summaryKey}` 길게 누름 | REQ-008 |
| `app/test/chat_countdown_test.dart:110-115` | 봉인 클래스 `StoredChatEntry`의 네 하위형을 빠짐없이 나열하는 `switch` 식 | `UserAttachment() => 'attachment'` 한 갈래를 더함 | REQ-020 저장 종류 추가(봉인 클래스라 다섯째 하위형이 생기면 컴파일 오류) |
| `app/test/chat_test.dart:277` | `find.text('부탁을 살펴보고 있어요')` findsOneWidget | `find.byKey(Key('chat-typing'))` findsOneWidget | REQ-007, 점 세 개 |
| `app/test/chat_test.dart:286` | `find.text('부탁을 살펴보고 있어요')` findsNothing | `find.byKey(Key('chat-typing'))` findsNothing | REQ-007 |
| `app/test/architecture_test.dart` (끝에 더함) | — | 시험 셋 더함: 고르기 패키지 경계, `path_provider` 경계, 사진·카메라 플랫폼 문구와 Android 권한 빼는 줄(`tools:node="remove"`). 기존 시험은 고치지 않음 | REQ-023, OD-3 |
| (새) `app/test/chat_design_test.dart`, `app/test/chat_task_card_test.dart`, `app/test/chat_attachment_test.dart`, `packages/kolbi_core/test/chat_layout_test.dart`, `packages/kolbi_core/test/chat_entities_test.dart`, `packages/kolbi_core/test/chat_attachments_test.dart`, `packages/kolbi_ui/test/chat_chrome_test.dart` | — | 새 시험 | 이 SPEC의 AC |

바뀌는 곳은 네 파일 여섯 곳(`chat_storage_test.dart` 둘, `chat_approval_test.dart` 하나, `chat_test.dart` 둘, `chat_countdown_test.dart` 하나)과 `architecture_test.dart`의 시험 더하기다. 라이브러리 쪽의 다른 나열 `switch`는 `chat_thread.dart:131-139`와 `chat_retention.dart:98-122` 둘이고 둘 다 plan §B에서 고친다(`_announceChat`은 `default`가 있음). OD-4 (A)·OD-5 (A)로 정해져 `chat_call_test.dart`와 `tokens_contrast_test.dart`는 바뀌지 않는다.

## AC-024 — 첨부 고르기·미리보기·보내기·지우기 (REQ-024, REQ-020, OD-3, OD-11)

- **Given** 대화 모드(390×844), 가짜 고르기에 그림 둘("IMG_1.jpg" 1.2MB, "IMG_2.jpg" 1.2MB)과 파일 하나("견적서.pdf" 3.4MB, 셋 다 임시 경로가 있음), 빈 파일 저장소(버린 임시 사본 경로를 기록함)
- **When** [+] → [사진·동영상]으로 그림 둘, [+] → [파일]로 파일 하나를 고르고 보내면
- **Then** (1) 보내기 전 `chat-attach-preview`에 셋이 있고 파일은 "견적서.pdf · 3.4MB", 줄 아래에 "AI는 아직 첨부를 읽지 못해요"가 있다. (2) `chat-attach-remove-1`(이름 "IMG_2.jpg 빼기")을 누르면 둘이다. (3) 입력칸이 비어 있어도 끝 단추가 켜진 `home-intake-send`이고, 누르면 `chat-attachment-{ID}`가 하나 생기며 그 아래에 같은 안내가 있고, 미리보기 줄이 없어지며, 접수 문장 0개, 요청 0개, 파일 저장소에 파일 둘이고, 보낸 둘과 (2)에서 뺀 하나의 임시 사본이 버려졌다(버린 경로 셋). (4) 다시 그림 하나를 고르고 "내일 예약해 줘"를 넣어 보내면 첨부 말풍선이 그 사용자 말보다 위에 있고 접수 문장이 정확히 1개("내일 예약해 줘")이며 그 문장에 "IMG"가 없다. (5) 첨부 말풍선을 길게 누르면 [이 메시지 지우기]만 있고, 지우면 그 항목의 파일이 파일 저장소에서 사라지고 다른 첨부 파일은 남는다. (6) 하루 머리줄의 [이 날짜 지우기], 메뉴 알약의 [대화 모두 지우기], 시계를 31일 뒤로 두고 앱을 다시 시작(보존 30일)한 경우 각각 파일 저장소가 기록이 가리키는 파일만 남긴다(모두 지우기는 0개). (7) 21MB 파일을 고르면 붙지 않고 "견적서2.pdf은 너무 커서 붙이지 못했어요 (최대 20MB)"가 한 번 보이며, 이미 10개가 있을 때 더 고르면 "한 번에 10개까지 붙일 수 있어요"이고 11번째는 붙지 않으며, 미리보기 합계가 199MB일 때 2MB 파일을 고르면 "한 번에 200MB까지 붙일 수 있어요"이고 붙지 않는다. 붙지 않은 항목의 임시 사본도 버려진다. (8) 가짜 고르기가 사진 접근 거절을 돌려주면 "설정 앱에서 콜비의 사진 접근을 켜 주세요"가 보이고 미리보기 줄이 없다. 취소면 아무 글도 없다. (9) 비서 화면을 닫았다 열면 보내지 않은 미리보기 줄은 없고 파일 저장소도 늘지 않았으며, 미리보기에 있던 항목의 임시 사본이 모두 버려지고 가짜 고르기의 임시 파일 정리(`clearTemporaryFiles`)가 1회 불렸다. 복사 완료를 미룬 저장소에서 첨부를 보낸 직후 화면을 닫으면 `clearTemporaryFiles`는 그 복사가 끝나기 전에는 0회, 끝난 뒤에 1회 불리고, 보낸 첨부의 파일이 저장소에 남는다. (10) `kolbi_core` 첨부 규칙 표(`design.md` §11.4, 20줄)가 모두 기대와 같다. 18~20줄의 쓰는 쪽 확장자 다듬기(확장자 없음·9자 이상 → `bin`, 대문자 → 소문자)로 만든 `file`은 모두 읽는 쪽 검사를 통과해, 그 항목을 저장한 뒤 다시 읽어도 남는다. (11) 웹 꼴 파일 저장소(`persistent: false`, 메모리)에서 보낸 첨부 말풍선은 같은 세션에서 그림을 보이고 저장 항목의 `file`이 `{항목 ID}-0.jpg` 꼴이며, 그 말풍선을 지우면 그 파일이 메모리 저장소에서도 사라진다(웹도 같은 정리를 함). 같은 저장 값에 새 저장소를 넣고 다시 그리면(새로 고침) "파일이 이 기기에 없어요"다. (12) 복사를 멈춰 둔(완료를 미룬) 메모리 저장소에서 첨부를 보내는 동안 다른 메시지를 지우면, 그 정리는 복사와 기록 쓰기가 끝난 뒤에 돌고 새 첨부의 파일은 남는다. 합계가 500MB를 넘게 되는 보내기 뒤에는 가장 새 첨부 항목의 파일은 남고 오래된 항목의 파일부터 지워진다. 사진 A를 보낸 뒤 곧이어 동영상 B를 보내고(B 복사를 미룸), A의 기록 쓰기가 끝나기 전에 다른 메시지를 지운 다음 B 복사를 끝내면 A·B 파일이 모두 남는다(정리는 차례가 왔을 때 기록을 다시 읽고, 보호 해제도 같은 줄에서 함). 줄의 한 일이 실패해도(가짜 저장소가 복사 한 번에 실패를 돌려줌) 그 뒤의 일은 돈다. 첨부를 보내는 동안(복사를 미룸) [대화 모두 지우기]를 하면 복사가 끝난 뒤에도 첨부 말풍선이 생기지 않고 파일 저장소는 0개다.

## AC-025 — 연결 시트 (REQ-025, OD-3)

- **Given** 가짜 위치 포트, 대화 모드(390×844)
- **When** [+] → [앱·서비스 연결]을 누르면
- **Then** (1) `chat-connections-sheet`의 맨 위에 `chat-connection-location`이 있고 그 아래에 "곧 연결할 수 있어요 (7)" 묶음 머리 `chat-connections-soon`(48 이상, 접힘 상태를 화면 낭독기에 알림)이 있으며, 처음에는 다른 `chat-connection-…` 줄이 없다. 머리를 누르면 묶음 글 "기기" 아래 `chat-connection-contacts`·`-calendar`·`-mail`·`-maps`, "Google" 아래 `chat-connection-google-calendar`·`-gmail`·`-google-maps` 일곱 줄이 이 순서로 나타나고, 다시 누르면 사라진다. (2) 일곱 줄은 "준비 중"이고 화면 낭독기 이름이 "{이름}, 준비 중"이며, 눌러도 화면 이동·알림·포트 호출이 없다. (3) 위치 줄은 `access()`가 `granted`면 "켜짐 · 근처 가게 찾기에 써요", `notDetermined`·`denied`면 "근처 가게를 찾을 때 물어봐요", `deniedForever`면 "꺼짐"과 `chat-connection-location-settings`, `unavailable`이면 "지금은 쓸 수 없어요"다. (4) [설정 열기]를 누르면 `openSettings()`가 1회다. (5) 시트를 열고 닫는 동안 `access()` 1회, `request()` 0회다. (6) 시트 아래에 "연결하지 않은 앱의 정보는 읽지 않아요"가 있다. (7) 저장 값이 시트를 열기 전과 같다.

## 엣지 케이스

- 결과 요약이 매우 길다(수백 자): 그대로 다 보인다. 넘침은 없어야 한다(AC-021에 긴 요약을 씀).
- 같은 곳에 두 번 건 업무: 시작 요약 자리 바꾸기는 바로 앞 카드와 같은 곳·10초 안일 때만이라 엇갈리지 않는다.
- 위로 스크롤해 둔 채 승인이 오면: 승인 카드는 자리에 오므로 스크롤과 상관없이 보인다. 안 읽은 수에는 기록 항목만 센다.
- 통화 중 `connectedAt`보다 기기 시계가 이르다: 지난 시간은 0:00에서 멈춰 있다(음수 없음).
- 칩이 표시 가림된 카드 번호와 겹친다: 가린 글자(`••••`)에는 칩이 없다.
- 입력칸에 공백만 있다: 끝 단추는 보내기(글이 있음)이고 꺼져 있다(`_canSend`는 다듬은 글 두 글자).
- 웹에서 마우스 올림 단추와 길게 누르기가 둘 다 있다: 같은 메뉴를 연다.
- 업무가 목록에서 사라졌다(지워짐): 카드는 "지워진 업무예요", 결과 말풍선·[다시 걸기] 없음.
- 고르기 창(운영체제)이 열린 동안 세던 카운트다운: 앱이 비활성이 되므로 지금 규칙대로 멈춘다(SPEC-CHAT-001 REQ-010·REQ-011).
- 첨부를 고른 채 보내는 중(접수 대기)이 되면: 끝 단추는 회전 표시의 보내기이고 미리보기 줄은 남는다. 첨부만 보내는 것은 접수를 거치지 않으므로 보내는 중과 상관없다.
- 같은 파일을 두 번 고름: 두 번 붙는다(항목 ID가 달라 파일도 둘).
- 숨겨진 새 버전 레코드가 있는 기기: 첨부 파일 정리를 하지 않는다. [대화 모두 지우기]만 폴더를 지운다.
- 받아들인 기록(SPEC-CHAT-004 내보내기·받아들이기)의 첨부 항목: 파일이 이 기기에 없으므로 "파일이 이 기기에 없어요".
- 웹에서 첨부를 보낸 뒤 새로 고침: 말풍선은 이름·크기와 "파일이 이 기기에 없어요".

## 잔여 위험

- SPEC-SRV-001이 오기 전에는 자유 글(비서 말·결과 요약·통화 글 줄)의 번호·시각·금액이 칩이 되지 않는다(보통 글로 남음). 기기 안 규칙 찾기를 두지 않기로 한 소유자 원칙(2026-12-01)의 대가이고, 잘못된 칩은 생기지 않는다.
- 결과 요약은 서버 문장 그대로라 길이·말투를 앱이 다듬지 못한다.
- 반투명 흐림의 웹 성능과 실제 모양은 소유자 웹 검토에서만 확인된다.
- CHAT-002 후속(`6c1ba05`·`d80b255`·`478303c`)은 `a5f3e15`에서 병합했고 줄 번호를 그 기준으로 다시 맞췄다. 그 뒤 CHAT-002가 또 바뀌면 run M1 첫 단계에서 다시 병합하고 맞춘다(plan §E R10).
- 연결 시트의 접힌 "곧 연결할 수 있어요 (7)" 묶음과 [+] 시트 네 항목(예시 없음)은 감사 질문에 대한 오케스트레이터 결정이라 소유자 웹 검토에서 확인한다.
- 실제 고르기 창·카메라·권한 창은 시험이 가짜로 대신하므로, M5의 손 확인(iOS·Android 한 대씩, 웹 Chrome)으로만 확인된다.
- 운영체제가 앱 캐시를 비우면 첨부 파일이 사라질 수 있다(OD-11의 대가).
- 동영상 첫 장면 그림은 없다(재생 표시 타일). 필요하면 후속에서 의존을 더한다.
- 위 막대 글자는 1.3배까지만 커진다(탭 막대와 같은 선택). 글자 2배를 쓰는 사람에게 이름 알약 글자는 덜 크지만, 같은 이름은 화면 낭독기와 대화 기록의 말풍선에서 그대로 커진다.
- Android 12 이하에서 `file_picker`가 권한을 요구하는지는 run M5에서 README와 소스, 에뮬레이터 손 확인으로만 정해진다. 꼴 B로 정해지면 그 기기들에서 [파일]이 처음에 권한 창을 띄운다.

## 완료 정의 (Definition of Done)

- AC-001~AC-025 PASS, 공통 검증 명령의 출력이 `progress.md` §E.2에 원문으로 남음.
- 바뀐 기존 시험은 AC-023 표의 네 파일 여섯 곳과 `architecture_test.dart`에 시험 셋을 더한 것뿐.
- 서버 변경 없음, 의존은 셋(정확한 버전, `progress.md`에 기록), 새 경고 없음, `flutter build web` 성공.
- M5 손 확인(iOS·Android 실제 기기 한 대씩과 웹 Chrome에서 사진·파일 고르기, 카메라는 기기에서만) 결과가 `progress.md`에 있음.
- 소유자 웹 검토(1456×839 브라우저, 휴대폰 너비)에서 참고 화면 대비 모양을 확인하고 결과를 `progress.md`에 적음.

sync 주석(2026-12-01, 본문 기준은 바꾸지 않음):

- AC-001~AC-025 25/25 PASS. 시험 이름 대응 표와 명령 출력은 `progress.md` §E.2(출력 전문 `.moai/state/verify/SPEC-CHAT-005/final/`, RED 원문 `.moai/state/verify/SPEC-CHAT-005/red/`, 기준선 `.moai/state/verify/SPEC-CHAT-005/baseline/`).
- AC-018·AC-019는 0.1.5(`c56319d`, 소유자 원칙 2026-12-01)에서 고친 범위로 통과했다: 칩은 주어진 구조화 개체 구간에서만 그리고, 시험은 `chatEntitySourceProvider`를 덮어써 구간을 주입한다. 지금 실제 화면에서 칩이 되는 것은 업무 카드의 번호뿐이다. 자유 글 칩은 SPEC-SRV-001로 넘긴다.
- 계획과 다르게 한 점 14개는 `progress.md` §E.2 "계획과 다른 점"에 있다. 바뀐 기존 시험은 AC-023 표의 네 파일 여섯 곳과 `architecture_test.dart`의 시험 더하기뿐이다(완료 정의 둘째 줄).
- 완료 정의 셋째 줄: 서버·`package.json` diff 빔, 의존은 `file_picker` 13.4.1·`image_picker` 1.2.4·`path_provider` 2.1.6 셋, 새 경고 없음(앱 analyze는 기준선 info 1건), `flutter build web` 성공. 병합된 Android 매니페스트에 `CAMERA`·`READ_MEDIA_IMAGES`·`READ_MEDIA_VIDEO`·`READ_EXTERNAL_STORAGE`가 없다(꼴 A).
- 소유자 웹 검토(2026-12-01, 연습 서버, 브라우저 1456×839, 완료 정의 다섯째 줄): 위 막대(AC-001), 알약 입력 막대와 전화 단추(AC-002), Periwinkle 사용자 말풍선과 시각(AC-005), 통화 중 업무 카드의 번호·파형·지난 시간·카드 안 통화 글 창(AC-011·AC-012), 승인 때 노란 테두리·"승인 대기"·[승인하러 가기]와 입력 막대 바로 위의 승인 카드(AC-013), 통화 뒤 접힌 카드 완료 · 통화 26초 · "통화 글 보기 (14줄)" · [다시 걸기]·[자세히 보기](AC-014), 서버 요약 결과 말풍선(AC-016, 연습 서버는 "자동 요약(검증되지 않음)"), [+] 시트 셋(웹이라 카메라 숨김, AC-004 (2)), 연결 시트의 위치 "지금은 쓸 수 없어요"와 접힌 "곧 연결할 수 있어요 (7)"(AC-025). 소유자는 "확인했어", 바꿀 것 없음. 휴대폰 너비 검토는 이 기록에 없다.
- 알려진 한계: 데스크톱에서 마우스 올림 "⋯" 단추가 사용자 말풍선 글 끝과 겹친다. `flutter build apk`는 이 SPEC 밖의 기존 문제(`permission_handler_android`가 compileSdk 37 요구, 앱은 36)로 실패하고 매니페스트 병합만 확인했다.
- 완료 정의 넷째 줄(M5 손 확인)은 아직이다: 실제 기기(iOS·Android)의 사진·파일 고르기와 카메라, Android 12 이하 에뮬레이터의 [파일], 웹 Chrome의 실제 첨부 고르기는 확인하지 않았다(웹 검토에서는 [+] 시트만 봄).
