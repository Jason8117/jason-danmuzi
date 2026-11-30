# SPEC-CHAT-002 인수 기준 (0.1.1)

## 공통 검증 명령

```bash
cd packages/kolbi_core && dart test                       # 대기열·승인 명령·승인 말·금액 읽기·밑줄 예시 표 포함
cd packages/kolbi_ui && flutter --suppress-analytics test  # 바뀌지 않음(회귀)
cd app && flutter --suppress-analytics test                # 전체 회귀(D-2)
cd app && flutter --suppress-analytics analyze             # 기준선 대비 새 경고 없음
git diff --stat ef52458 -- server/                         # 빈 출력(서버 변경 없음)
git diff --name-only ef52458 -- app/pubspec.yaml packages/*/pubspec.yaml packages/kolbi_ui/  # 빈 출력
git diff --name-only ef52458                               # plan.md §B의 파일과 이 SPEC 문서만
```

시험은 가짜 저장소와 가짜 실시간 채널, `tester.pump(Duration)`만 쓴다. 카운트다운이 끼는 시험은 `pumpAndSettle`을 쓰지 않는다. "응답 N개"는 `FakeCallsRepository.decisions`(`app/test/support/fakes.dart:81`), "끊기 N개"는 `cancelCalls`(`:176`), "요청 N개"는 `createRequests`(`:89`), "접수 문장"은 `intakeCalls`(`:104`)다. "대화 작업"은 대화에서 시작해 진행 상태 카드가 생긴 작업이고, "다른 작업"은 처음부터 작업 목록에만 있는 작업(`mixedTasks()`의 `a` 등, `shell_support.dart:98-127`)이다. "승인을 보냄"은 `app.calls.live.emit({'type': 'task.updated', 'task': …'approvals': [pendingApproval(id: …)]})`이다. "저장 값"은 모든 `chatHistory.*` 값을 이은 문자열이다(SPEC-CHAT-004 시험과 같음). OD는 모두 정해졌다(`spec.md` §5, 2026-11-30). 각 AC는 결정된 값으로 적었다. "카드가 N초 보임"은 승인 카드가 자리에 올라온 뒤 `tester.pump`로 지난 시간이다.

## AC-001 — 승인 카드가 자리에, 순서대로 (REQ-001)

- Given 비서가 열려 있고 대화 작업 T가 통화 중, When T에 승인 A(질문 "예약금 1만 원 결제가 필요합니다. 진행할까요?")를 보내면, Then 자리(`chat-pending-slot`)에 `chat-approval` 카드가 하나 있고 그 안에 "{T 곳} 통화", "상대방이 기다리고 있어요", 질문, "응답이 없으면 진행하지 않는 것으로 처리돼요", 남은 초, 빠른 칩 넷(금액 칩 "1만 원까지만"과 기존 셋, AC-019), "조건 덧붙이기 (선택)" 칸, [거절]·[승인], [자세히 보기]가 보인다.
- Given 대화 작업 T1·T2, When T2의 승인(요청 시각 10:00:05) 다음 T1의 승인(10:00:01)이 같은 스냅숏으로 오면, Then 자리에는 T1의 승인 카드와 "다른 승인 요청 1개가 기다려요"가 보이고, T1 승인이 끝나면(스냅숏에서 승인 상태 `approved`) T2의 카드가 온다.
- Given 비서가 열려 있고 다른 작업 `a`에 승인이 있음, When 비서를 열면, Then 자리에 승인 카드가 없고 빈 대화면 지금 SCR-A01이 보인다(OD-4 (A)).
- Given 대화 작업의 승인 카드가 자리에 있음, When 업무 상세에서 같은 승인에 답해 스냅숏이 바뀌면, Then 카드가 사라진다.
- (`kolbi_core`) `chatApprovalQueue` 예시 표: 초점이 먼저, 요청 시각 → 만료 시각 → 작업 ID 순, 끝난 작업의 승인·대화 작업도 초점도 아닌 작업의 승인은 빠짐, 계획 승인 대기(`awaiting_approval`, `pendingApproval` 없음)는 빠짐.

## AC-002 — 승인 카드가 앞서고 카운트다운은 멈춤 (REQ-002)

- Given 자동 진행 사전 값, 대화 작업 T가 통화 중, 새 부탁의 카운트다운이 세는 중(2초 지남), When T에 승인을 보내면, Then 자리에는 승인 카드만 있고 카운트다운 카드(`chat-countdown-*`)는 없으며, 100ms씩 100번(10초) 지나도 요청은 0개다.
- Given 같은 상태, When [거절]을 눌러 승인이 끝나면, Then 카운트다운 카드가 "잠시 멈췄어요. 걸려면 [지금 걸기]를 눌러 주세요."로 돌아오고, 10초 더 지나도 요청은 0개이며, [지금 걸기]를 누르면 요청이 정확히 하나다.
- Given 확인 카드에서 [이대로 시작]을 눌러 보내는 중(만들기 응답을 붙잡아 둠), When 승인이 오고 그다음 만들기 응답을 보내면, Then 요청은 하나, 진행 상태 카드가 하나 더해지고 승인 카드는 그대로 자리에 있다.
- Given 대화 기록·대기 카드가 모두 빔(앱을 새로 켬), 대화 작업 T가 저장된 진행 상태 항목으로 남아 있고 T에 승인이 있음, When 비서를 열면, Then 빈 화면(Orb) 대신 대화 배치와 승인 카드가 보인다.

## AC-003 — 버튼으로 답함 (REQ-003)

- Given 승인 카드, When 칩 "금액이 더 나오면 거절해 주세요"를 누르고 [승인]을 누르면, Then 응답이 정확히 하나(`approve: true`, `comment: '금액이 더 나오면 거절해 주세요'`)이고, 대화 기록에 "승인 요청에 답했어요(승인)"이 하나 더해진다.
- Given 승인 카드, When 조건 칸을 비운 채 [거절]을 누르면, Then 응답 하나(`approve: false`, `comment: null`)와 "승인 요청에 답했어요(거절)" 하나.
- Given 응답을 붙잡아 둔 가짜 저장소, When [승인]을 누르면, Then 응답이 올 때까지 [거절]·[승인]·칩·칸이 비활성이고 다시 눌러도 응답은 하나다.
- Given 응답이 409(`approval_closed`)로 실패, When [승인]을 누르면, Then 조건 칸 값과 카드가 그대로이고 요약은 더해지지 않는다.

## AC-004 — 만료는 서버, 요약은 한 번 (REQ-004)

- Given 승인 카드가 자리에 있음, When 그 승인의 상태가 `expired`인 스냅숏을 보내면, Then 카드가 사라지고 "승인 요청에 답하지 않아 거절됐어요"가 하나 더해지며 응답은 0개다. 같은 스냅숏을 한 번 더 보내도 요약은 하나다.
- Given 만료 31초 전의 승인 카드(가짜 시계), When 시간이 지나 30초·10초를 지나면, Then "30초 남았어요"·"10초 남았어요"를 각각 한 번 알린다(기존 승인 카드 규칙, `approval_card.dart:46-61`).
- Given 비서가 닫혀 있음, When 대화 작업의 승인이 만료되고 비서를 다시 열면, Then 만료 요약은 없다(비서가 보인 적 없는 승인).

## AC-005 — 말 승인은 정해진 말과 조건에서만 (REQ-005, OD-1 (C))

- Given 대화 승인이 하나, 카드가 자리에 3초 보임, 조건 칸 "다른 시간도 물어봐 주세요", When "승인"을 글로 보내면, Then 응답이 정확히 하나(`approve: true`, `comment: '다른 시간도 물어봐 주세요'`)이고, "승인 요청에 답했어요(승인)" 요약이 하나, 그 아래 되읽기 줄 "말로 승인했어요: {곳} — 예약금 1만 원 결제가 필요합니다. 진행할까요? · 조건: 다른 시간도 물어봐 주세요"가 하나, 그 되읽기의 단호한 알림이 하나다.
- Given 같은 상태(승인마다 새 승인 하나), When "승인해 줘", "승인할게요", "좋아, 승인", "네 승인"을 글로, "승인"·"좋아 승인"을 `SpeechFinal`로 하나씩 보내면, Then 문장마다 응답이 정확히 하나(`approve: true`)다.
- Given 대화 승인 하나, 카드가 3초 보임, When "네", "좋아", "진행해", "그래", "오케이", "승인?"을 글과 `SpeechFinal`로 하나씩 보내면, Then 응답은 0개이고 문장마다 "승인하려면 '승인'이라고 말하거나 카드의 [승인]을 눌러 주세요"가 하나씩이며 카드는 그대로다.
- Given 같은 상태, When "승인 안 해", "승인하지 마", "승인하되 1만 원까지만", "1만 원까지만 승인해 줘"를 보내면, Then 응답은 0개이고 각 문장은 조건 칸으로 옮겨진다(AC-007 규칙, 대화 기록에 사용자 말 없음).
- Given 대화 승인이 둘(대기열 줄 "다른 승인 요청 1개가 기다려요"), When "승인"을 보내면, Then 응답 0개, "승인 요청이 여러 개예요. 카드의 [승인]을 눌러 주세요".
- Given 승인 카드가 자리에 온 지 1.5초, When "승인"을 보내면, Then 응답 0개, "방금 온 승인 요청이에요. 카드를 확인하고 다시 말해 주세요". When 0.6초 더 지나 "승인"을 보내면, Then 응답이 정확히 하나다.
- Given 응답을 붙잡아 둔 가짜 저장소, When "승인"을 두 번 보내면, Then 응답은 하나이고 둘째에 "이미 답을 보내고 있어요".
- Given 응답이 409(`approval_closed`)로 실패, When "승인"을 보내면, Then 조건 칸 값과 카드가 그대로이고 요약·되읽기 줄은 없다.
- Given 말로 승인한 뒤 앱을 다시 켬, Then 저장 값에 질문·조건·"말로 승인했어요"가 없고 "승인 요청에 답했어요(승인)"과 사용자 말 "승인"은 있으며, 되읽기 줄은 화면에 없다.
- (`kolbi_core`) 승인 말 표(`design.md` §5.1)의 원소가 정확히 여덟이다(시험이 셈). `chatApprovalCommandFor` 예시 표는 `design.md` §5.3 전부(25줄 이상), `spokenApproveGate` 예시 넷(`design.md` §5.3 끝)과 같다.

## AC-006 — 말로 거절, 되묻기 (REQ-006)

- Given 승인 카드의 조건 칸에 "다른 시간도 물어봐 주세요", When "거절"을 글로 보내면, Then 응답이 하나(`approve: false`, 그 조건 값)이고 "승인 요청에 답했어요(거절)"이 하나 더해진다. 같은 일을 `SpeechFinal('거절해')`로 해도 같다.
- Given 응답을 붙잡아 둔 상태에서 "거절"을 보낸 뒤, When "거절"을 한 번 더 보내면, Then 응답은 하나이고 비서 말 "이미 답을 보내고 있어요".
- Given 승인 카드, When "취소"·"그만"을 보내면, Then 응답 0개, "승인 요청에는 [거절]이나 [승인]으로 답해 주세요".
- Given 승인 카드가 없고 확인 카드가 열려 있음, When "승인"·"거절"을 보내면, Then 응답 0개, "지금 기다리는 승인 요청이 없어요", 확인 카드 그대로.
- (`kolbi_core`) 문장 일부만 맞는 "거절하고 다른 데 찾아 줘"는 거절이 아니다(15자 넘음 또는 전체 일치 아님).

## AC-007 — 승인 카드가 있을 때 다른 문장은 조건 칸으로 (REQ-007, OD-7)

- Given 승인 카드, When "1만 원까지만 해 주세요"를 글로 보내면, Then 접수 문장은 0개, 대화 기록에 그 사용자 말이 없고, 조건 칸 값이 "1만 원까지만 해 주세요"이며, 비서 말 "조건 칸에 옮겼어요. [승인]이나 [거절]을 눌러 주세요"가 하나, 입력칸은 비어 있다.
- Given 같은 상태, When 이어서 [승인]을 누르면, Then 응답 하나의 `comment`가 그 문장이다. 저장 값에 "1만 원까지만"이 없다.
- Given 조건 칸이 500 코드 포인트로 가득 참, When 문장을 보내면, Then "조건 칸이 가득 찼어요"와 문장이 입력칸에 돌아온다.

## AC-008 — 통화 글 묶음 (REQ-008, OD-2)

- Given 대화 작업 T, When T가 `planning`이면, Then `chat-live-T`가 없다. When `in_progress`이고 통화 글 5줄이면, Then `chat-live-T`에 마지막 3줄만 보이고 [전체 보기]를 누르면 5줄, [접기]로 3줄.
- Given 통화 중, When 통화 글 한 줄이 더해진 스냅숏이 오면, Then 그 줄이 보이고 화면 낭독기 알림은 0개다.
- Given 통화 중, When 상태가 `summarizing`이 되면, Then 묶음은 "통화 글 보기 (N줄)" 한 줄로 접히고 누르면 펼쳐진다.
- Given 통화 중, When 진행 상태 카드(`chat-task-T`) 안에서 상태 문구 "통화 중"을 찾으면, Then 하나다(묶음이 상태 문구를 다시 쓰지 않음, `chat_test.dart:698-704`와 같은 조건).
- 저장 값에 통화 글 문장("네, 라 파스타입니다." 등)이 없다.

## AC-009 — 통화 끊기 (REQ-009, OD-11)

- Given 통화 중인 대화 작업 T, When `chat-hangup-T`를 누르면, Then 끊기가 정확히 하나(`cancelCalls == ['T']`), 확인 창 없음, 응답 전에는 버튼이 비활성, 성공하면 "통화를 끊었어요" 하나.
- Given 통화가 끝난 작업, Then `chat-hangup-T`가 없다.
- Given 통화 중, When "끊어"·"통화 끊어"를 글·음성으로 보내면, Then 끊기 0개, "통화를 끊으려면 [통화 끊기]를 눌러 주세요".

## AC-010 — 알림 띠 [답하기]는 대화로 (REQ-010, OD-3)

- Given 오늘 화면, 다른 작업 `a`에 승인(`mixedTasks()`), When 알림 띠의 [답하기]를 누르면, Then 비서 화면이 열리고 자리에 `a`의 승인 카드가 있으며 업무 상세(`detailOf('a')`)는 없다.
- Given 업무 탭의 다른 작업 상세가 열려 있음, When 그 상세가 아닌 작업의 [답하기]를 누르면, Then 열린 화면이 닫히고 비서가 열려 그 승인 카드가 보인다.
- Given 대화 작업 T1의 승인 카드가 자리에 있고 비서가 닫힘, When 다른 작업 `a`의 [답하기]를 누르면, Then 자리에는 `a`의 카드(초점)와 "다른 승인 요청 1개가 기다려요"(OD-5 (A)).
- Given [답하기]를 누르기 직전 그 승인이 끝남, When 누르면, Then 비서가 열리고 "그 승인 요청은 이미 끝났어요"가 하나, 승인 카드는 없다.

## AC-011 — 대화가 열려 있으면 띠를 띄우지 않음 (REQ-011)

- Given 비서가 열려 있음, When 대화 작업에 승인이 오면, Then `SnackBar`가 0개이고 승인 카드가 자리에 있다.
- Given 비서가 열려 있음, When 다른 작업에 승인이 오면, Then `SnackBar`가 하나이고, [답하기]를 누르면 비서가 닫히지 않고 그 승인 카드가 자리에 온다.
- Given 비서 위에 계획 카드(`/assistant/plan`)가 열려 있음, When 대화 작업에 승인이 오면, Then `SnackBar`가 하나이고 [답하기]는 계획 카드를 닫고 비서의 승인 카드로 간다.
- 업무 상세·통화 중 화면에서 그 업무의 승인은 지금처럼 띠가 없다(`live_call_test.dart:171-177` 그대로).

## AC-012 — 업무 탭 승인 행 (REQ-012, OD-6)

- Given 업무 탭(`mixedTasks()`), When "승인 요청" 묶음의 `라 파스타`(a, 통화 중 승인) 행을 누르면, Then 비서가 열리고 `a`의 승인 카드가 자리에 있다.
- Given 같은 업무 탭, When "승인 요청" 묶음의 `우리동네 치과`(b, `awaiting_approval`) 행을 누르면, Then 지금처럼 업무 상세(`detailOf('b')`)가 열린다. "진행 중" 묶음의 `헤어살롱 봄`(c) 행도 업무 상세다(`shell_test.dart:243-253` 그대로).
- Given 오늘 화면, When "확인이 필요해요"의 `라 파스타` 행을 누르면, Then 지금처럼 업무 상세(`shell_test.dart:238-241`, `approval_flow_test.dart:45-74` 그대로, OD-6 (A)).

## AC-013 — 상세와 통화 중 화면은 [자세히 보기] 뒤에 (REQ-013)

- Given 대화 승인 카드, When [자세히 보기]를 누르면, Then 업무 탭의 그 업무 상세가 열린다(`openTask`). 진행 상태 카드의 [자세히 보기]도 같다(`chat_test.dart:711-719` 그대로).
- 업무 상세의 승인 카드·[통화 보기]·통화 중 화면의 [통화 끊기]·고정 승인 카드 시험(`live_call_test.dart`의 AC-011 (1)~(3)·AC-012, `approval_card_test.dart`, `approval_flow_test.dart`)은 수정 없이 통과한다.

## AC-014 — 저장하지 않는 것 (REQ-014)

- Given 대화 작업 T, When 승인 A(질문 "예약금 1만 원 결제가 필요합니다…")에 조건 "카드 말고 현장 결제로"를 적고 [승인]하고, 통화 글이 오가고, [통화 끊기]를 누른 뒤 앱을 다시 켜면, Then 저장 값에 질문·"1만 원"·조건 문장·통화 글 문장·금액 칩 문구가 없고, 요약 두 줄("승인 요청에 답했어요(승인)", "통화를 끊었어요")은 있으며 그 JSON `payload`는 `{'template': …}`뿐이다(곳 이름 없음).
- (`kolbi_core`) 새 요약 틀 넷의 `toJson` 뒤 `fromJson` 왕복이 같고, `sanitizeForStorage`를 지나도 같다. 모든 `Summary`(started 제외)에 `targetName`이 없다는 기존 시험(`chat_commands_test.dart:227-263`)이 새 틀까지 포함해 통과한다.
- Given 앱을 다시 켬, T에 아직 승인이 있음, When 비서를 열면, Then 승인 카드는 스냅숏에서 다시 그려진다(저장본에서 되살린 것이 아님: 저장 값에 승인 ID가 없음).

## AC-015 — 카드 번호는 화면에서만 가림 (REQ-015, OD-9 (A))

- Given 자동 진행 사전 값, 접수가 부탁의 통화 목표를 "카드 4111 1111 1111 1111로 예약금 결제"로 돌려주는 가짜, When "카드 4111 1111 1111 1111로 예약금 결제해 줘"를 보내면, Then 접수 문장은 원문 그대로(`intakeCalls`에 "4111 1111 1111 1111"이 있음), 말풍선은 "카드 ••••로…"(SPEC-CHAT-004 그대로), 카운트다운 카드의 "부탁할 일"에는 "4111"이 없고 "••••"와 안내 "카드 번호처럼 보이는 숫자는 화면에서만 가렸어요. 전화로는 그대로 전해질 수 있어요"가 보인다. 카운트다운이 끝나 만들어진 요청의 `goal`은 원문이다(서버로는 가리지 않음).
- Given 확인 카드의 부탁 칸에 사용자가 "카드 4111-1111-1111-1111 결제"를 적음, When 읽기 표시로 돌아오면, Then 읽기 표시에 "4111"이 없고 같은 안내 한 줄이 보이며, 고치기 칸을 다시 열면 원문이 보인다. [이대로 시작]을 누르면 만들기 요청의 `goal`은 원문이다.
- Given 확인 카드의 부탁이 "7시에 2명, 010-1234-5678로 연락"(13자리 미만), Then 읽기 표시가 원문 그대로이고 안내 줄은 없다.
- 기존 시험 `chat_storage_test.dart:623-636`("…the server got the original", 접수 문장 원문 단언 `:631`)은 수정 없이 통과한다.

## AC-016 — 밑줄 (REQ-016, OD-10 (B) 기준)

- (`kolbi_core`) `maskForStorage('4111_1111_1111_1111') == '••••'`, `maskForStorage('010-1234-5678, 010-9876-5432')`는 그대로, 기존 예시 표(`chat_store_test.dart:13-33`)는 모두 그대로 통과한다.
- 이미 저장된 기록은 다시 가리지 않는다: 밑줄 카드 번호가 든 저장본(SPEC-CHAT-004 형식)을 읽어 다시 켜도 그 값은 바뀌지 않고, 새로 더한 항목부터 가려진다.

## AC-017 — 접근성 (REQ-017)

- Given 화면 낭독기 알림 기록, When 승인 A가 자리에 오면, Then 단호한(assertive) 알림 "승인 요청: {곳} — {질문}"이 정확히 하나이고, 같은 카드의 살아 있는 영역 알림은 없다. 비서를 닫았다 다시 열어도 A로는 다시 알리지 않는다. 승인 B가 오면 B로 하나 더.
- Given 800×2400·글자 1.0, When 대화 승인 카드(금액 칩 포함)와 통화 중 진행 상태 카드(묶음·[통화 끊기] 포함)를 그리면, Then 네 지침(`androidTapTargetGuideline`, `iOSTapTargetGuideline`, `labeledTapTargetGuideline`, `textContrastGuideline`)을 통과한다.
- Given 360×640·글자 2.0, When 같은 화면을 그리면, Then 넘침 예외가 없고, 승인 카드 안 스크롤로 [거절]·[승인]을 `ensureVisible`로 눌러 응답이 하나 가며, 입력줄(`assistant-intake-field`)이 화면 안에 있다.

## AC-018 — 바꾸지 않는 것과 기존 시험 (REQ-018)

- Given 공통 검증 명령, When 서버·의존·`kolbi_ui` diff를 보면, Then 빈 출력이다.
- Given 전체 회귀, When 돌리면, Then 모두 통과하고 아래 표 밖의 시험 파일은 바뀌지 않는다.

### AC-018 표 — 바뀌는 기존 시험

| 파일 | 시험(줄) | 바뀌는 점 |
|---|---|---|
| `app/test/live_call_test.dart` | "approval alerts from the live and assistant screens"(`:166-209`)의 (4)(`:178-189`) | 통화 중 화면 위에서 다른 작업 `c`의 [답하기]를 누르면 업무 상세 대신 비서가 열리고 `c`의 승인 카드(`chat-approval`)가 보임. `detailOf('c')`·`tabTasks` 선택 단언을 비서·승인 카드 단언으로 |
| 같은 시험 | (5)(`:191-208`) | 비서가 열린 채 다른 작업 `c`의 승인: 띠는 지금처럼 하나(OD-4 (A): `c`는 대화 작업이 아님). [답하기] 뒤 "assistant closes first"(`:205`) 대신 비서가 그대로이고 `c`의 승인 카드가 자리에 옴, `detailOf('c')` 없음 |
| `app/test/shell_test.dart` | "opening a task switches to the tasks tab"(`:229`)의 (5)(`:279-283`) | 오늘 화면에서 받은 띠의 [답하기]: `expectOnTask('a')` 대신 비서와 `a`의 승인 카드. 이 단락만 바뀌고 (1)~(4)·(6)·(7)은 그대로 |
| `app/test/chat_test.dart` | "fillers and approvals are asked back; nothing goes to intake or decide"(`:591-610`)의 `:603` | 기대 문장 "승인 요청은 업무 화면에서 답할 수 있어요" → "지금 기다리는 승인 요청이 없어요". 나머지 단언(접수 하나, 응답 0개, 확인 카드) 그대로 |
| `packages/kolbi_core/test/chat_commands_test.dart` | "every ask carries one sentence for the assistant"(`:135`)의 `:139-141` | 같은 문장 바꿈. 예시 표의 `ask:approval` 줄(`:62`, `:109`, `:111`)은 그대로 |
| `packages/kolbi_core/test/chat_store_test.dart` (OD-10 (B)) | "maskForStorage (AC-004)" 예시 표(`:13-33`) | 밑줄 줄을 더함(기존 줄은 그대로) |

소유자 결정(OD-1 (C), OD-8 (B), OD-9 (A))은 이 표에 줄을 더하지 않는다: 말 승인은 승인 카드가 있을 때만의 새 동작이고(승인 카드가 없을 때의 "승인" 문장 바꿈은 위 `chat_test.dart:603`·`chat_commands_test.dart:139-141` 그대로), 금액 칩은 대화 승인 카드에만 있으며(`approval_card_test.dart:67-90`의 칩 셋 단언과 `unit_test.dart:139`의 `kApprovalQuickReplies` 셋 그대로), 서버로 가는 값은 원문이라 `chat_storage_test.dart:631`이 그대로다.

그 밖의 시험 파일(`approval_card_test`, `approval_flow_test`, `accessibility_test`, `assistant_test`, `today_test`, `inbox_test`, `intake_flow_test`, `places_test`, `autopilot_test`, `chat_countdown_test`, `routines_test`, `follow_up_test`, `plan_card_test`, `history_test`, `font_overflow_test`, `architecture_test`, `trust_notice_test`, `calls_controller_test`, `outcome_card_test`, `theme_test`, `design_contrast_test`, `unit_test`, `platform_speech_recognizer_test`, `kolbi_ui`의 모든 시험, `kolbi_core`의 나머지 시험)은 수정하지 않는다. 다음 둘은 읽기로 "그대로 통과"라고 판정했고 run M1에서 실행으로 확인한다: `chat_storage_test.dart:599-621`(대화 작업에 승인이 있어 다시 켠 뒤 승인 카드가 자리에 뜨지만 단언은 진행 상태 카드와 저장 값뿐), `chat_test.dart:657-709`(통화 중 상태에서 카드 안 상태 문구를 하나만 찾음, 묶음은 상태 문구를 쓰지 않음). 다르면 blocker로 보고한다.

## AC-019 — 금액 칩 (REQ-019, OD-8 (B))

- Given 대화 승인 카드(질문 "예약금 1만 원 결제가 필요합니다. 진행할까요?"), Then 칩 줄 맨 앞에 `chat-approval-amount` "1만 원까지만"이 있고 그 뒤에 기존 칩 셋이 있다. When 금액 칩을 누르면, Then 조건 칸이 "1만 원까지만 진행해 주세요"이고 응답은 0개다. 한 번 더 눌러도 조건 칸은 그대로다. When [승인]을 누르면, Then 응답 하나의 `comment`가 "1만 원까지만 진행해 주세요"다.
- Given 질문 "다음 주 화요일로 바꿀까요?"의 대화 승인 카드, Then 금액 칩이 없고 칩은 기존 셋이다.
- Given 질문 "예약금 1만 원과 보증금 2만 원이 필요해요"의 대화 승인 카드, Then 금액 칩이 없다(금액 둘, 확신 없음).
- Given 같은 승인(질문에 "1만 원")을 업무 상세와 통화 중 화면에서 봄, Then `chat-approval-amount`와 "1만 원까지만"이 없고 칩은 기존 셋이다(대화 카드에만).
- (`kolbi_core`) `approvalAmountFor`·`approvalAmountLabel`이 `design.md` §3.3 예시 표(26줄) 전부와 같다. 문구 예: 30,000 → "3만 원", 15,000 → "1만 5천 원", 5,000 → "5,000원", 12,345 → "12,345원", 1,200,000 → "120만 원".

## 엣지 케이스

- 승인이 온 순간 첫 통화 안내 시트가 비서 위에 떠 있음: 시트는 그대로(카운트다운은 이미 가려짐 규칙으로 멈춤), 시트를 닫으면 승인 카드가 자리에 있음.
- 같은 작업에 승인이 연달아 옴(앞 승인 끝, 새 승인 시작): 새 승인 ID로 카드가 바뀌고 단호한 알림이 한 번 더.
- 초점 작업의 승인이 끝난 뒤 같은 작업에 새 승인: 그 작업이 대화 작업이 아니면 저절로 오지 않음(초점은 끝난 승인과 함께 비워짐). 띠가 뜸.
- 진행 상태 항목을 사용자가 지운 대화 작업(SPEC-CHAT-004 REQ-011): 대화 작업이 아니게 되어 그 뒤 승인은 띠로 옴.
- 통화가 끊긴 직후 늦게 온 승인 스냅숏(끝난 작업): 대기열에서 빠짐.
- 비서를 첫 경로로 연 웹 딥 링크에서 [답하기]: 닫을 화면이 없으면 비서만 엶.

## 잔여 위험

- 말 승인(OD-1 (C)): 받아쓰기가 다른 말을 승인 말 표의 문장으로 잘못 알아들으면 결제를 포함한 승인이 확정될 수 있다. 소유자가 이를 알고 정했다. 앱은 정해진 짧은 말, 대화 승인 하나, 카드 2초 이상, 되읽기로 그 가능성을 줄일 뿐 없애지 못한다.
- 금액 칩(OD-8 (B)): 질문 문장이 표에 없는 꼴로 금액을 말하면 칩이 없거나(안전한 쪽), 드물게 다른 숫자를 금액으로 읽을 수 있다. 칩은 조건 칸에 글을 넣을 뿐 보내지 않으므로 사용자가 보고 고칠 수 있다.
- 카드 번호(OD-9 (A)): 접수 문장과 통화 목표는 원문으로 서버·통화 AI에 가므로, 통화 AI가 통화 목표에 든 카드 번호를 상대에게 말할 수 있다(`server/src/brain/prompts.ts:25`). 앱은 카드에 "화면에서만 가렸어요" 안내를 보일 뿐이다.
- 옛 앱으로 내렸을 때 새 요약 틀 항목은 읽지 못해 버려진다(SPEC-CHAT-004 REQ-005 동작).
- 승인 카드는 밝은 테마라 어두운 대화 위에서 눈에 띄게 다르다(통화 중 화면과 같은 선택). 소유자 웹 검토에서 볼 것.
- 실기기(iOS·Android)의 단호한 알림 동작은 위젯 시험이 지나지 않는다.

## 완료 정의 (Definition of Done)

- AC-001~AC-019 통과, 명령 출력이 `progress.md` §E.2에 있음.
- 새 경고 없음, 고친 파일만 서식 적용(D-5).
- OD-1~OD-11의 소유자 결정이 `spec.md` §5에 적혀 있음(2026-11-30 반영 완료). 권장값과 다르게 정한 OD-1·OD-8·OD-9는 REQ-005·REQ-019·REQ-015와 AC-005·AC-019·AC-015에 반영되어 있음.
- 연습 서버 시연: 대화에서 건 통화에 승인이 오면 띠 없이 대화 승인 카드가 뜨고, [거절]·[승인]·말 승인·금액 칩·통화 글·[통화 끊기]가 대화 안에서 동작함을 소유자가 웹에서 확인.
