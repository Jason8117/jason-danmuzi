# SPEC-CHAT-005 인수 기준 (0.1.0)

## 공통 검증 명령

```bash
cd packages/kolbi_core && dart test                       # 표시 항목·업무 카드 모델·칩 찾기 예시 표, CHAT-002 금액 표 그대로
cd packages/kolbi_ui && flutter --suppress-analytics test  # 새 부품 + 기존 chat_widgets_test 그대로
cd app && flutter --suppress-analytics test                # 전체 회귀(D-2)
cd app && flutter --suppress-analytics analyze             # 기준선 대비 새 경고 없음
git diff --stat f5c997b -- server/                         # 빈 출력(서버 변경 없음)
git diff --name-only f5c997b -- app/pubspec.yaml packages/kolbi_core/pubspec.yaml packages/kolbi_ui/pubspec.yaml  # 빈 출력
git diff --name-only f5c997b                               # plan.md §B의 파일과 이 SPEC 문서만
```

시험은 가짜 저장소와 가짜 실시간 채널(`app.calls.live.emit`), `tester.pump(Duration)`만 쓴다. 지난 시간·파형·점 세 개가 있는 화면에서는 `pumpAndSettle`을 쓰지 않는다. "요청 N개"는 `FakeCallsRepository.createRequests`(`app/test/support/fakes.dart:89`), "접수 문장"은 `intakeCalls`(`:104`)다. "대화 업무"는 대화에서 시작해 업무 카드가 생긴 업무다. "저장 값"은 모든 `chatHistory.*` 값을 이은 문자열이다(SPEC-CHAT-004 시험과 같음). OD는 모두 권장값으로 적었다(`spec.md` §5). 소유자가 다르게 정하면 해당 AC를 고친다. "배치 단언"은 그림 비교가 아닌 `tester.getRect`·`tester.takeException()`·지침 검사다(OD-10 (A)).

## AC-001 — 위 막대 (REQ-001, OD-2)

- **Given** 기록이 있는 비서 화면(390×844)
- **When** 화면이 그려지면
- **Then** (1) `assistant-close`·`assistant-orb`·`chat-menu`가 각각 하나이고 모두 위 막대 안(`getRect`의 위쪽이 화면 위 120 안)에 있으며, 앱 막대 제목 "AI 비서"는 없다. (2) 이름 알약은 "콜비"이고 `assistant-status-chip`은 없다. (3) 부탁을 보내 접수가 걸려 있는 동안 알약 자리에 `assistant-status-chip` "처리하고 있어요", 듣는 중 "듣고 있어요"가 보이고 끝나면 다시 "콜비"다. (4) 기록 목록의 첫 항목 위쪽이 위 막대 아래쪽보다 위로 스크롤될 수 있다(막대가 목록 위에 겹침). (5) `chat-menu`를 누르면 [비서 설정]과 [대화 모두 지우기]가 보이고, [비서 설정]은 설정 화면을 연다. (6) 고대비(`highContrast: true`)에서 위 막대에 `BackdropFilter`가 없다. (7) 기록이 없는 첫 화면(음성 모드)에는 지금처럼 "AI 비서" 앱 막대가 있다.

## AC-002 — 입력 막대와 끝 단추 (REQ-002, OD-8)

- **Given** 대화 모드
- **When** 입력칸이 비어 있으면
- **Then** (1) `chat-plus`, `assistant-intake-field`, `chat-mic`, `chat-call`(툴팁 "전화 부탁하기")이 한 줄에 있고 `home-intake-send`는 없다. (2) 입력칸 안내 글은 "콜비에게 부탁하기"다. (3) 두 글자를 넣으면 `chat-call`이 사라지고 `home-intake-send`(툴팁 "보내기", 켜짐)가 그 자리에 보이며, 한 글자면 보내기는 꺼져 있다. (4) 보내서 접수가 걸려 있는 동안(입력칸 빔) 끝 단추는 회전 표시의 `home-intake-send`다(`chat_test.dart:283` 그대로). (5) 입력 막대 위쪽에 Orb·상태 칩 줄이 없다.

## AC-003 — 전화 단추는 확인 카드만 (REQ-003)

- **Given** 대화 모드, 대기 카드 없음
- **When** `chat-call`을 누르면
- **Then** (1) 자리에 확인 카드(`chat-confirm`)가 곳·번호·부탁할 일이 빈 편집 상태로 열리고 [이대로 시작]은 꺼져 있다. (2) 요청 0개, 접수 문장 0개, 기록에 사용자 말이 더해지지 않는다. (3) 곳·번호·부탁할 일을 채워 [이대로 시작]을 누르면 요청이 정확히 1개다(하나뿐인 출입구). (4) 다른 확인 카드가 보내는 중일 때 누르면 카드가 바뀌지 않고 "지금은 다른 전화를 거는 중이에요" 비서 말이 한 번 더해진다. (5) 세던 카운트다운 카드가 있을 때 누르면 그 카드는 "앞의 부탁은 걸지 않고 새 부탁으로 넘어갔어요"로 닫히고 요청 0개다.

## AC-004 — [+] 시트 (REQ-004, OD-3)

- **Given** 대화 모드
- **When** `chat-plus`를 누르면
- **Then** (1) [부탁 예시]와 [반복 알림 만들기]가 보인다. (2) [부탁 예시]에서 예시 하나를 고르면 그 목표가 입력칸에 들어가고 접수 문장 0개다. (3) [반복 알림 만들기]는 반복 알림 시트를 빈 양식으로 연다. (4) 카운트다운이 세는 중에 [+]를 열면 카운트다운이 "잠시 멈췄어요" 상태로 바뀌고 요청 0개다.

## AC-005 — 말풍선 색과 묶음 (REQ-005, OD-5)

- **Given** `kolbi_core` 표시 항목 예시 표(`design.md` §3.4, 9줄)와 그 기록을 미리 저장한 비서 화면
- **When** 함수를 돌리고 화면을 그리면
- **Then** (1) 표 9줄이 모두 기대와 같다. (2) 화면에서 60초 안의 사용자 말 둘은 시각 글자가 하나("오후 2:23" 꼴)이고, 61초 떨어진 둘은 둘이다. (3) 같은 날 1시간 이상 벌어진 곳에 시간 구분선이 하나 있다. (4) 어두운 테마 사용자 말풍선 바탕이 `#A6ACFF`, 글자가 `#171B2E`이고 `textContrastGuideline`을 통과한다. (5) 밝은 테마 `KolbiChatBubble.user`의 바탕은 지금 값(`primaryContainer`)이다. (6) 1456×839에서 긴 비서 말풍선의 너비가 560 이하다.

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
- **Then** (1) 화면에 `Icons.more_vert`가 `chat-menu` 밖에 없고, 터치 환경에서 `chat-entry-menu-…`·`chat-day-menu-…`가 없다. (2) 비서 말을 길게 누르면 [복사]와 [이 메시지 지우기]가 보이고, [복사]는 그 말을 클립보드에 넣고 "복사했어요"를 보인다(가짜 클립보드 채널로 확인). (3) [이 메시지 지우기]는 지금처럼 그 항목만 지운다. (4) 업무 카드를 길게 누르면 [이 메시지 지우기]만 보인다. (5) 하루 머리줄을 길게 누르면 [이 날짜 지우기]가 보이고 지금처럼 확인 창을 연다. (6) 마우스를 항목 위에 올리면(`TestPointer(kind: mouse)` 이동) `chat-entry-menu-{ID}`가 보이고 누르면 같은 메뉴가 열린다. 마우스를 치우면 사라진다. (7) 화면 낭독기 사용자 동작에 "복사", "이 메시지 지우기", 머리줄에 "이 날짜 지우기"가 있다.

## AC-009 — 똑똑한 스크롤 (REQ-009)

- **Given** 400×700, 기록이 화면보다 길고 통화 중인 대화 업무가 있다
- **When** (a) 맨 아래에서 새 비서 말이 오거나 통화 글이 늘면, (b) 위로 스크롤한 뒤 새 비서 말 둘이 오거나 통화 글이 늘면, (c) 위에 있을 때 사용자가 문장을 보내면
- **Then** (a) 목록이 맨 아래(`pixels == maxScrollExtent`)다. (b) 스크롤 위치가 바뀌지 않는다. (c) 목록이 맨 아래다(`chat_test.dart:742-761` 그대로). 동작 줄이기에서는 한 프레임 안에 옮겨진다.

## AC-010 — 맨 아래 단추 (REQ-010)

- **Given** AC-009 (b) 상태
- **When** 화면을 보면
- **Then** (1) `chat-jump`가 "새 메시지 2" 글과 이름 "새 메시지 2개 보기"로 보이고 입력 막대 위, 대화 열 오른쪽 끝에 있다. (2) 누르면 맨 아래로 가고 단추가 사라진다. (3) 새 항목 없이 화면 반 이상 위로 올라가면 이름 "맨 아래로"인 꺾쇠 단추가 보인다. (4) 맨 아래에서는 없다.

## AC-011 — 업무 카드 머리줄과 지난 시간 (REQ-011)

- **Given** 대화 업무 "라 파스타", 번호 `+8221234567`
- **When** 상태가 `planning` → `in_progress`(`connectedAt` = 지금 − 106초)로 바뀌면
- **Then** (1) 카드 안에 "라 파스타 통화", "02-123-4567", 상태 글자(`TaskStatus.label`)가 정확히 하나씩 있다. (2) 통화 중에는 파형(`KolbiCallWave`)과 "1:46"이 보이고 `tester.pump(Duration(seconds: 1))` 뒤 "1:47"이 된다. (3) `connectedAt`이 없으면 파형만 있고 시간이 없다. (4) 지난 시간 노드는 `liveRegion`이 아니고, 1초가 지나도 알림이 없다. (5) 업무가 목록에 없으면 "라 파스타 — 지워진 업무예요"가 그대로다. (6) `kolbi_core` 모델 시험이 단계 넷·지난 시간(음수면 0)·통화 시간 규칙을 고정한다.

## AC-012 — 카드 안 통화 글 창 (REQ-012, OD-4)

- **Given** 대화 업무가 통화 중이고 통화 글이 6줄
- **When** 화면을 보면
- **Then** (1) `chat-live-task-1`이 `chat-task-task-1`의 자손이다. (2) 마지막 3줄만 보이고, [전체 보기]로 6줄, [접기]로 3줄이다(`chat_call_test.dart`의 기존 시험 그대로 통과). (3) 창 위쪽에 흐림(`ShaderMask`)이 있고 3줄 이하면 없다. (4) `chat-hangup-task-1`이 카드 안 단추 줄에 있다. (5) 통화가 끝나면 "통화 글 보기 (6줄)"이고 0줄이면 접힌 줄이 없다.

## AC-013 — 승인과 카드를 잇기 (REQ-013)

- **Given** 대화 업무 둘(task-1, task-2)에 승인이 하나씩 와서 task-1 승인이 자리의 머리다
- **When** task-2 카드의 `chat-task-approval-task-2`를 누르면
- **Then** (1) 두 카드 모두 attention 색 테두리이고 [승인하러 가기]가 있다. (2) 누른 뒤 자리의 승인 카드 키가 `chat-approval-{task-2의 승인 ID}`이고 "다른 승인 요청 1개가 기다려요"가 보인다. (3) 초점이 자리 승인 카드의 [거절]에 있다. (4) 이미 알린 승인이면 단호 알림이 다시 나오지 않는다. (5) 자리 승인 카드 머리줄(`chat-approval-task`)을 누르면 기록이 움직여 `chat-task-task-2`가 화면 안(`hitTestable`)에 온다. (6) 대화 기록에 없는 업무의 승인(다른 업무)은 머리줄을 눌러도 아무 일이 없다. (7) 승인이 끝나면 테두리와 단추가 사라진다.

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
- **Then** (a) `chat-task-result-task-1`이 카드 바로 아래 비서 쪽에 그 글로 있다. (b) "라 파스타 통화를 마치지 못했어요. [다시 걸기]로 다시 해 볼 수 있어요"다. (c) 결과 말풍선이 없다. (d) 결과 말풍선을 길게 눌러도 지우기 메뉴가 없다. (e) 업무 카드 항목을 지우면 결과 말풍선도 사라진다.

## AC-017 — 통화 끝 알림 (REQ-017)

- **Given** 비서 화면이 열려 있고 대화 업무가 `in_progress`
- **When** `completed`(결과 `success`)로 바뀌고, 같은 업무 스냅숏이 다시 오면
- **Then** (1) 공손한 알림 "라 파스타 통화가 끝났어요. 목표 달성"이 정확히 한 번 있다. (2) 결과가 없으면 "라 파스타 통화가 끝났어요"다. (3) 화면을 열 때 이미 `completed`였던 업무는 알리지 않는다. (4) 통화 글 새 줄은 지금처럼 알리지 않는다.

## AC-018 — 칩 찾기와 모양 (REQ-018)

- **Given** `design.md` §6.2 예시 표 13줄과, 결과 요약에 "070-4413-9566", 통화 글 줄에 "오후 7시 반"이 있는 화면
- **When** 함수를 돌리고 화면을 그리면
- **Then** (1) 표 13줄이 모두 기대와 같다. (2) CHAT-002 금액 예시 표(`chat_approval_rules_test.dart`)가 그대로 통과한다. (3) 결과 말풍선 안 번호와 카드 안 통화 글의 시각이 칩(이름 "전화번호 070-4413-9566, 누르면 메뉴", "시각 오후 7시 반, 누르면 메뉴")이다. (4) 사용자 말풍선 안의 같은 번호는 칩이 아니다. (5) 업무 상세 화면(`/calls/task-1`)의 통화 글에는 칩이 없다. (6) 칩의 누를 곳이 48×48 이상이다.

## AC-019 — 칩 누름 (REQ-019, OD-7)

- **Given** AC-018의 화면
- **When** 번호 칩을 누르면
- **Then** (1) `chat-token-sheet`에 [복사]와 [콜비에게 이 번호로 전화 부탁]이 있다. (2) [복사]는 "070-4413-9566"을 클립보드에 넣고 "복사했어요"를 보인다. (3) [콜비에게 이 번호로 전화 부탁]은 번호 칸이 "070-4413-9566"이고 곳·부탁할 일이 빈 확인 카드를 열며 요청 0개다. (4) 시각·금액 칩의 시트에는 [복사]만 있다.

## AC-020 — 저장하지 않는 것 (REQ-020)

- **Given** AC-014·AC-016·AC-018을 거친 대화
- **When** 저장 값을 읽으면
- **Then** (1) 결과 요약 글, "목표 달성", "통화 1분 46초", 시각 글자("오후 2:23"), "새 메시지", 통화 글 줄이 저장 값에 없다. (2) 저장 항목의 `kind`는 `userSaid`·`assistantSaid`·`summary`·`taskStatus`뿐이고 `schemaVersion`은 1이다. (3) 전화 단추·[다시 걸기]·칩으로 연 확인 카드는 저장 값에 사용자 말을 남기지 않는다. (4) 앱을 다시 그리면(같은 저장 값, 같은 업무 목록) 결과 말풍선이 스냅숏에서 다시 보인다.

## AC-021 — 접근성과 화면 크기 (REQ-021)

- **Given** 통화 중 대화 업무 하나, 승인 하나, 끝난 업무 하나(결과 요약 있음)가 있는 대화
- **When** 1456×839, 390×844(글자 1배), 360×640(글자 2배)에서 각각 그리면
- **Then** (1) `tester.takeException()`이 `null`(넘침 없음). (2) 세 크기 모두 `androidTapTargetGuideline`, `iOSTapTargetGuideline`, `labeledTapTargetGuideline`, `textContrastGuideline`을 통과한다(고대비 경우 포함). (3) 입력 막대 아래쪽이 화면 아래(안전 영역 제외)에 붙고, 자리 카드 아래쪽과 입력 막대 위쪽의 틈이 1 미만이며, 자리와 입력의 높이 합이 화면의 85% 이하다. (4) 위 막대 위쪽이 0이다. (5) 화면 낭독기 순회 순서에서 닫기 < 기록 첫 항목 < 맨 아래 단추 < 자리 카드 < 입력칸이다. (6) 동작 줄이기에서 파형·점이 멈추고 강조 움직임이 없다.

## AC-022 — 넓은 화면 (REQ-022)

- **Given** 1456×839
- **When** 그리면
- **Then** (1) 위 막대 너비가 1456이다. (2) 기록 목록·자리·입력 막대의 너비가 720 이하이고 가운데(좌우 여백 차 1 미만)다. (3) `chat-jump`의 오른쪽 끝이 대화 열 오른쪽 끝 안쪽 `AppSpace.lg` ± 1이다.

## AC-023 — 바꾸지 않는 것과 기존 시험 (REQ-023)

- **Given** 이 SPEC의 변경
- **When** 공통 검증 명령을 돌리면
- **Then** (1) 앱·`kolbi_ui`·`kolbi_core` 시험이 모두 통과하고, 기존 시험은 아래 표의 변경 밖에서 고치지 않았다. (2) `chat_test.dart:806-825`(출입구·`openTask` 위치)가 통과한다. (3) 서버·`pubspec.yaml` diff가 빈 출력이다. (4) `flutter analyze`에 기준선 대비 새 경고가 없다. (5) `chat_approval_test.dart`의 말 승인·만료·끊기·띠 시험, `chat_countdown_test.dart`의 멈춤 시험, `chat_storage_test.dart`의 저장·보존·가리기 시험이 그대로 통과한다.

### AC-023 표 — 바뀌는 기존 시험

| 파일:줄 | 지금 | 바뀐 뒤 | 까닭 |
|---|---|---|---|
| `app/test/chat_storage_test.dart:319-322` (`deleteEntry` 도우미) | `chat-entry-menu-{ID}` 누름 → `chat-entry-delete` | `chat-entry-{ID}` 길게 누름 → `chat-entry-delete` | REQ-008, ⋮ 없앰. 이 도우미를 쓰는 시험 모두가 이 한 곳으로 바뀜 |
| `app/test/chat_storage_test.dart:324-327` (`openDayDelete` 도우미) | `chat-day-menu-{날}` 누름 → `chat-day-delete` | `chat-day-{날}` 길게 누름 → `chat-day-delete` | REQ-008 |
| `app/test/chat_approval_test.dart:788-791` | `chat-entry-menu-{summaryKey}` 누름 | `chat-entry-{summaryKey}` 길게 누름 | REQ-008 |
| `app/test/chat_test.dart:277` | `find.text('부탁을 살펴보고 있어요')` findsOneWidget | `find.byKey(Key('chat-typing'))` findsOneWidget | REQ-007, 점 세 개 |
| `app/test/chat_test.dart:286` | `find.text('부탁을 살펴보고 있어요')` findsNothing | `find.byKey(Key('chat-typing'))` findsNothing | REQ-007 |
| (새) `app/test/chat_design_test.dart`, `app/test/chat_task_card_test.dart`, `packages/kolbi_core/test/chat_layout_test.dart`, `packages/kolbi_core/test/chat_tokens_test.dart`, `packages/kolbi_ui/test/chat_chrome_test.dart` | — | 새 시험 | 이 SPEC의 AC |

OD-4를 (B)로 정하면 `app/test/chat_call_test.dart`의 통화 글 시험 셋(마지막 3줄·[전체 보기]·접힘 문구)이 이 표에 더해진다. OD-5를 (B)로 정하면 `packages/kolbi_ui/test/tokens_contrast_test.dart`에 짝 하나가 더해진다.

## 엣지 케이스

- 결과 요약이 매우 길다(수백 자): 그대로 다 보인다. 넘침은 없어야 한다(AC-021에 긴 요약을 씀).
- 같은 곳에 두 번 건 업무: 시작 요약 자리 바꾸기는 바로 앞 카드와 같은 곳·10초 안일 때만이라 엇갈리지 않는다.
- 위로 스크롤해 둔 채 승인이 오면: 승인 카드는 자리에 오므로 스크롤과 상관없이 보인다. 안 읽은 수에는 기록 항목만 센다.
- 통화 중 `connectedAt`보다 기기 시계가 이르다: 지난 시간은 0:00에서 멈춰 있다(음수 없음).
- 칩이 표시 가림된 카드 번호와 겹친다: 가린 글자(`••••`)에는 칩이 없다.
- 입력칸에 공백만 있다: 끝 단추는 보내기(글이 있음)이고 꺼져 있다(`_canSend`는 다듬은 글 두 글자).
- 웹에서 마우스 올림 단추와 길게 누르기가 둘 다 있다: 같은 메뉴를 연다.
- 업무가 목록에서 사라졌다(지워짐): 카드는 "지워진 업무예요", 결과 말풍선·[다시 걸기] 없음.

## 잔여 위험

- 칩 찾기 규칙 밖의 번호·시각 꼴은 칩이 되지 않는다(보통 글로 남음). 잘못된 칩보다 빠진 칩을 택했다.
- 결과 요약은 서버 문장 그대로라 길이·말투를 앱이 다듬지 못한다.
- 반투명 흐림의 웹 성능과 실제 모양은 소유자 웹 검토에서만 확인된다.
- CHAT-002가 아직 sync 감사 중이라 그 브랜치가 바뀌면 이 계획의 줄 번호가 어긋날 수 있다(plan §E R10).

## 완료 정의 (Definition of Done)

- AC-001~AC-023 PASS, 공통 검증 명령의 출력이 `progress.md` §E.2에 원문으로 남음.
- 바뀐 기존 시험은 AC-023 표의 다섯 곳뿐.
- 서버·의존 변경 없음, 새 경고 없음.
- 소유자 웹 검토(1456×839 브라우저, 휴대폰 너비)에서 참고 화면 대비 모양을 확인하고 결과를 `progress.md`에 적음.
