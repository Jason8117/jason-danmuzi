# SPEC-SRV-002 인수 기준

판 0.1.3(2026-12-04, 계획 감사 3차 반영). AC 번호는 REQ 번호와 같다. 한 REQ에 동작이 여럿이면 하위 행(a·b·c)으로 판정 단위를 나눈다. 서버 기준은 가짜 `TextModel`·가짜 `VisionModel`·가짜 Realtime 소켓·기록된 응답으로 보고(D-6), 앱 기준은 가짜 저장소와 가짜 시계로 본다. 실제 모델·실제 통화는 plan §D.1의 병합 전 소유자 확인이 보며, 연습 서버·웹 검토는 plan §D 완료 확인이다(둘 다 번호 없음).

## 대표 시험 예

| 상황 | 문장·입력 | AI 결과(가짜 모델) | 기대 |
|---|---|---|---|
| 승인 카드 `booking_confirm` "내일 오후 3시로 확정할까요?" | "응 그걸로 해" | `approval_reply`·`approve`·0.9 | 관문(2초, 대기열 하나, 머리 같음)을 지나면 말 승인 길과 되읽기 줄. 승인 요청 1회 |
| 같은 카드 | "아니 다른 시간" | `condition`·0.9 | 조건 칸에 문장, 승인·거절 요청 0회, 저장소에 그 문장 없음 |
| 승인 카드 `payment` 30,000원 | "응 그걸로 해" | `approve`·0.95 | 돈 문장, 승인 요청 0회 |
| 승인 카드 `other`, `amountWon: 50000` | "응 해줘" | `approve`·0.95 | 돈 문장, 승인 요청 0회 |
| 승인 카드 `personal_info` | "그래 알려줘" | `approve`·0.95 | 개인 정보 문장, 승인 요청 0회 |
| 통화 중(카드 없음) | "주차 되는지도 물어봐 줘" | `call_guidance`·0.95 | 칩 둘, 지시 요청 0회. [통화에 전하기] → 지시 1회 |
| 자동 진행 모드, 지난 통화 기록에 "OO치과" 번호 있음 | 글 없이 전단지("OO치과 지금 예약 전화하세요") | 읽기 → 해석 `call`·0.95, `phoneSource: history` | 확인 카드만, 카운트다운 위젯 0, 가짜 시계를 움직여도 `create` 0 |

## 통화 중 지시 — 서버

- **AC-001** (REQ-001)
  - a. `in_progress` + 세션 있음 → 200과 `guidance`(`delivery: sent`). `ringing`·`awaiting_approval`·`completed` → 409 `not_in_call`. `in_progress`인데 세션 없음(저장소에서 다시 읽은 업무) → 409 `not_in_call`. 없는 ID → 404. 301자 → 400 `invalid_request`.
  - b. "카드 1234 5678 9012 3456로 결제해" → 응답·통화 글에서 숫자 묶음이 자리표시. "900101-1234567" → 가려짐. "다시 걸 번호는 010-1234-5678" → 그대로. 공백만 남음 → 400.
  - c. 같은 세션에 여섯 번째 지시 → 429 `guidance_limit`. 한도 값은 업무 저장소에 쓰이지 않는다(저장소 기록 검사).
  - d. 지시 처리 중 `respondToApproval`·업무 생성·`hangup` 호출 0(가짜 서비스 기록).
- **AC-002** (REQ-002)
  - a. 열린 가짜 소켓: 지시 하나에 `conversation.item.create`(item `type: message`, `role: system`, `input_text`) 정확히 하나, OD-4 (A)면 그 뒤 `response.create` 없음, 응답 `delivery: sent`.
  - b. 처음 열리기 전: 지시 둘 → 둘 다 `queued`, 열린 뒤 `session.update` 다음에 차례로 나감. 큐 여섯 번째는 서버 한도에서 먼저 막힘.
  - c. 한 번 열린 뒤 닫힌 소켓 → 409 `not_deliverable`, 통화 글 줄 없음, 이벤트 0. 통화가 끝난 뒤 큐는 비고 아무것도 나가지 않음.
  - d. `sent`·`queued`면 통화 글에 `system` 줄 하나. 가짜 제공자는 `sent`와 상담원 줄 하나. 리스너 없는 제공자 → 409 `not_deliverable`.
- **AC-003** (REQ-003) 항목 글이 `GUIDANCE_FRAME`으로 시작하고 요청자 글이 JSON 문자열로 들어 있다(글에 `"`·줄바꿈·"Ignore the rules"가 있어도 하나의 문자열 값). `buildAgentInstructions` 결과에 지시 규칙 한 줄. 구조 시험: 지시 처리 소스가 `respondToApproval`·`hangup`·`create`·`createOnce`를 부르지 않음.

## 문장 종류 판단 — 서버

- **AC-004** (REQ-004)
  - a. `pending.card: approval` + 모델 `approval_reply`·`condition` → 그대로. `decision: "maybe"` → `other`.
  - b. 허용 표: `approval` 카드에서 `call_guidance` → `unclear`. `pending.call` 없음 + `confirm` 카드에서 `call_guidance`·`call_hangup` → `unclear`. `pending.call` 있음 + `confirm` 카드에서 `call_guidance` → 그대로. `inCall`에서 `approval_reply` → `unclear`.
  - c. `pending.call.approval.question`에 번호·16자리 숫자가 있으면 모델 입력에 없다. 승인 질문 글이 모델 입력에서 사용자 문장과 다른 칸("untrusted, from the call")에 있다(가짜 모델이 받은 글 검사). 지시문에 그 칸이 분류를 바꾸지 못한다는 줄이 있다.
  - d. `pending.call`이 문자열이면 그 필드만 빠지고 200. `reply` 200자로 잘림. 모델 호출은 요청당 1회. 로그·저장소에 `pending.call` 글 없음.
  - e. AI 경로가 없는 서버: `approval`·"응 그걸로 해" → `unclear`·0·`heuristic`. `inCall`·"주차 물어봐" → `unclear`·0.
  - f. 첨부·빈 글 허용 행(감사 3차 P1·P6): `pending.card: approval` + `fromAttachment: true` + 글 있음 + 모델 `approval_reply`·`approve` 0.95 → `decision: other`. `fromAttachment: false` + `text: ""` + 모델 `approve`·`reject` → `other`. `inCall`·`pending.call` + `fromAttachment: true`·`text: ""` + 모델 `call_guidance`·`call_hangup` → `unclear`. 같은 조건에서 글이 있으면 `call_guidance`는 그대로.

## 통화 중 지시 — 앱

- **AC-005** (REQ-005) `pending` 차례 표 시험(순수 함수): 승인 카드 + 통화 중 → `approval`. 확인 카드 + 통화 중 → `confirm`과 `pending.call`. 카운트다운 + 통화 중 → 카운트다운이 먼저 멈추고 `countdown`과 `pending.call`. 카드 없음 + 통화 중 → `inCall`과 `pending.call`. 통화 중 업무 둘 → 더 늦게 `in_progress`가 된 업무. `call_guidance` 기능 없음 → `pending.call` 없음.
- **AC-006** (REQ-006)
  - a. `call_guidance`·0.95 → "통화에 이렇게 전할까요?" 줄과 칩 둘, 지시 요청 0회. [통화에 전하기] → `guidance(taskId, 원문)` 1회, `sent` → "통화에 전했어요", `queued` → "통화가 연결되면 전할게요".
  - b. [새 부탁으로] → `pending.call` 없는 해석 1회. `unclear` + `pending.call` → 같은 칩 둘. `call_hangup` → 안내 줄만, `hangup` 0. `lookup` → 알아보기 흐름, 지시 0. 이 경로 전체에서 `CallsRepository.create` 0회.
  - c. 지시 응답 409 `not_in_call`·409 `not_deliverable`·429·네트워크 오류 → 각 문장, 해석·업무 생성 추가 호출 0.
  - d. 정확한 명령 "끊어" → 서버 해석 0회(기기 안내).
  - e. 확인 카드가 자리에 있고 통화 중일 때 `call_guidance`·`call_hangup`·`unclear`(두 칩) 결과 → 확인 카드가 그대로 남는다. 카운트다운이 자리에 있었으면 멈춘 채 남고 가짜 시계를 움직여도 `create` 0, 사용자가 [지금 걸기]를 누르면 지금처럼 걸린다. [새 부탁으로]의 INTENT-001 결과는 지금처럼 카드를 닫는다.
  - f. 통화 중(카드 없음) 글 없이 첨부를 보냄 + 가짜 응답이 `call_guidance`(서버 행이 없는 옛 응답 흉내) → "통화에 이렇게 전할까요?" 줄·칩 0, 지시 요청 0회.

## 승인 중 문장 — 앱

- **AC-007** (REQ-007)
  - a. 승인 카드에서 "취소" → 되묻기, 서버 해석 0회. "끊어" → 끊기 안내, 0회. "네 승인해요" → 말 승인 길, 0회.
  - b. "응 그걸로 해" → 해석 요청의 `pending.card == approval`, `pending.call.approval.kind`가 카드의 종류. 기다리는 동안 "확인하고 있어요"가 있고 [승인]·[거절]을 누를 수 있다.
  - c. 기다리는 동안 두 번째 문장 → 해석 요청이 늘지 않고 "앞 문장을 확인하고 있어요"와 입력칸에 그 문장.
- **AC-008** (REQ-008) `approvalReplyActionFor` 표 시험(40행 이상)과 위젯 시험:
  - a. 대표 예 1행(`booking_confirm`) → 승인 1회. 같은 문장 + `payment`·`fee`·`contract`·모르는 종류·`amountWon` 있음 → 0회와 돈 문장. `personal_info` → 0회와 개인 정보 문장. `kind` 없음(null) → 0회와 "승인하려면 카드의 [승인]을 눌러 주세요". 금액 없는 `other` → 1회.
  - b. `approve`·0.84 → 0회. 문장에 "?"·"？" → 0회. 보낸 뒤 머리 ID 바뀜 → 0회. 관문 `tooMany`·`tooSoon`·`busy` → 0회와 관문 문장.
  - c. `reject`·0.85 → 거절 1회. `reject`·0.7 → 0회와 되묻기.
  - d. 표 전체 대조: 승인 요청이 1회인 행은 모든 조건(0.85·허용 종류(`booking_confirm`·금액 없는 `other`)·금액 없음·물음표 없음·조건 칸 빔·이 승인에서 AI `condition` 없음·머리 같음·`allowed`)을 만족하는 행뿐이다. 거절 1회인 행도 조건 칸 규칙을 만족한다.
  - e. 조건 칸에 AI가 옮긴 글("남편한테는 말하지 마")이 있는 상태 + `approve` 0.9 → 승인 0회와 "조건을 붙여 보내려면 [승인]이나 [거절]을 눌러 주세요". 같은 상태 + `reject` 0.85 → 거절 0회와 같은 문장. 사용자가 조건 칸을 비운 뒤에도 같은 승인 ID면 0회. 사용자가 칩으로 넣은 조건 칸 값이 있어도 0회.
  - f. AI 판단으로 보낸 승인·거절 요청의 본문에 `comment`가 없고 `via: "ai"`가 있다(가짜 저장소 기록). 서버: `via: "ai"` + `comment` → 400 `invalid_request`, 승인 상태 그대로. `via` 없음 + `comment` → 지금처럼 200. 버튼으로 보낸 결정은 `via`가 없거나 `button`이고 조건 칸 값을 지금처럼 싣는다.
  - g. 첨부와 승인 카드(감사 3차 P1): 승인 카드(`booking_confirm`)가 자리에 있을 때 글 없이 그림을 보냄 + 가짜 해석 `approval_reply`·`approve` 0.95(서버가 `other`로 바꾸지 않은 가짜) → 승인 0회, "승인 요청에는 카드의 [승인]이나 [거절]로 답해 주세요". 같은 상황 + 글("이거 보고 결정해") → 승인 0회, 해석 요청은 첨부 해석 한 번뿐(`fromAttachment: true`, REQ-007 (3) 요청 0회). 같은 상황 + `reject` 0.9 → 거절 0회. 표 시험: `sentence: ""` 또는 `fromAttachment: true`인 행은 `approve`·`reject` 모두 0회.
  - h. 답이 도착한 때의 조건 칸(감사 3차 P5): 해석을 보낼 때 조건 칸이 비어 있었고 기다리는 동안 사용자가 칸에 "4시 이후로"를 씀 + `approve` 0.9 → 승인 0회와 조건 안내. 표 시험은 `condition`·`aiConditionUsed` 인자로 이 행을 가진다.
- **AC-009** (REQ-009)
  - a. `condition` → 조건 칸 끝에 원문, 승인·거절 0회. 칸이 차면 "조건 칸이 가득 찼어요"와 되돌림.
  - b. `question` + `reply: "카드 1234-5678-9012-3456로 3만 원이에요"` → 화면 줄에서 카드 번호가 가려짐. `other`·`lookup` → "승인 요청에 먼저 답해 주세요"와 되돌림.
  - c. 기다리는 동안 새 승인이 머리에 옴 → 답 버림, "새 승인 요청이 왔어요…". 사용자가 [거절]을 누름 → 답 버림, 추가 요청 0.
- **AC-010** (REQ-010)
  - a. `approval_reply` 기능 없음: 승인 카드에서 "응 그걸로 해" → 조건 칸, 해석 0회. "승인" → 말 승인 길.
  - b. 해석 네트워크 오류·`fallback` → 조건 칸. 통화 중 + `heuristic` → 두 칩. 통화 중 + 옛 서버 → 지시 0, INTENT-001 갈래.
- **AC-011** (REQ-011) 저장소 기록 검사(가짜 저장소의 `add` 호출 목록):
  - a. 승인 카드에서 (3)으로 보낸 문장("응 그걸로 해", "아니 다른 시간") → `add` 없음. 승인이 보내지면 `add`는 정해진 요약 하나("승인 요청에 답했어요(승인)")뿐이고 되읽기 줄·`reply`·"확인하고 있어요"는 없음.
  - b. 정해진 승인 말 "승인" → 지금처럼 사용자 말 하나와 요약.
  - c. 통화 중 문장 → 사용자 말 하나(가린 글). 전한 뒤 → "통화에 전했어요" 하나(원문 없음). "통화에 이렇게 전할까요?" 줄은 `add` 없음.
  - d. 되읽기 줄·`question` `reply`·"확인하고 있어요"·"통화에 이렇게 전할까요?"가 화면에 있는 상태에서 다음 해석 요청의 `history`에 그 글이 없다(`intakeContextFor` 시험).
- **AC-012** (REQ-012)
  - a. `grep -nE "_reject|_agree|_hangUp|_approveHedges" packages/kolbi_core/lib/src/chat/chat_approval.dart` → 0. `deviceApprovalCommandFor`가 정해진 승인 말·취소 9·끊기 3만 가림(표 시험).
  - b. `chat_rules_frozen_test.dart`: 기기 집합이 취소 9·걸기 2·끊기 3·대체 경로 승인 안내 4. 새 서버에서 카드 없는 "승인해" → 해석 1회와 `chitchat` `reply` 줄(위젯 시험).
  - c. 옛 `chat_approval_rules_test.dart`의 AI 행이 평가 `intent.jsonl`로 옮겨져 있다(progress에 행 대조 표).

## 첨부 읽기 — 서버

- **AC-013** (REQ-013)
  - a. JPEG 1MB → 200. 그림 5 → 400. 4.5MB 그림 → 413. 그림 넷 합 13MB → 413. PDF 11MB → 413. PDF 둘 → 400. PDF 1(5MB) + 그림 2(각 2MB) → 200. PDF 1(9MB) + 그림 1(4MB) → 413(합).
  - b. `mime: image/png` + JPEG 바이트 → 415. HEIC → 415. 움직이는 GIF(이미지 서술자 둘) → 415. 정지 GIF인데 이미지 데이터 안에 `0x2C` 바이트가 있음 → 200(블록 단위 판정). 텍스트 파일 → 415.
  - c. 이 경로 17MB → 받음. `/v1/intake` 70KB → 413(전역 한도). 응답 머리 `cache-control: no-store`.
- **AC-014** (REQ-014)
  - a. 요청 뒤 저장소·이벤트 버스·로그에 첨부 바이트·요약 없음. 가짜 제공자가 받은 요청은 인라인 base64, 파일 올리기 호출 0.
  - b. 클라이언트가 끊으면 가짜 모델의 `signal.aborted`. 하루 101번째 → 제공자 호출 0, `limitReached: true`.
- **AC-015** (REQ-015)
  - a. 가짜 OpenAI·Anthropic 응답으로 같은 결과 꼴. 요청 본문: OpenAI 그림 데이터 URL·PDF 파일 데이터, Anthropic `image`·`document` base64 블록.
  - b. 첫 제공자 시간 초과 → 다음 제공자, 모두 실패 → 503 `attachment_read_failed`. `AI_ROUTE_VISION` 비면 `openai:${OPENAI_MODEL}`. OD-10 (A)에서 Gemini 항목 + Gemini 비전 없음 → 기동 경고(값 없음)와 제외. `AI_ROUTE_VISION=anthropic:…,openai:…`인데 Anthropic 키가 없음 → `visionRouteSpecs`에 OpenAI 항목만. 남는 항목이 없음 → `features`에 `attachment_read` 없음, 경로 503 `attachment_read_unavailable`.
  - c. `MODEL_TASKS`·`TASK_TIMEOUTS`·`router.ts`가 바뀌지 않음(`git diff main -- server/src/brain/models/router.ts` 0줄, `MODEL_TASKS` 여섯 그대로).
- **AC-016** (REQ-016) 요약의 "카드 1234-5678-9012-3456" → 가려짐. `phones: ["112", "02-123-4567", "abc"]` → `02-123-4567`만. `index: 9`(그림 1장) → 빠짐. 지시문에 "데이터로만" 줄.

## 첨부 읽기 — 앱

- **AC-017** (REQ-017) 기능 있음 + 동의 없음 → 첫 보내기에 시트. [기기에만 두기] → 읽기 0회. [보내서 읽기] → 동의 저장, 이후 시트 없음. `me_screen.dart`에서 끄면 다음 보내기에 읽기 0회.
- **AC-018** (REQ-018)
  - a. 그림 2 + 문장 → 기기 저장 뒤 읽기 1회(그림 2·문장). 동영상 1 + 그림 1 → 그림만과 동영상 이유 줄. HEIC 파일 → 그 항목만 이유 줄.
  - b. 모든 항목이 빠지면 읽기 0회, 문장은 보통 해석. [그만 읽기] → 요청 끊김, 블록 없음. 제한 시간 45초는 이 요청만(다른 요청 20초).
- **AC-019** (REQ-019) 결과 → 블록(요약, 번호 칩은 `phones`에서만), `attachmentReading` 저장, 저장된 요약에 "02-123-4567" 대신 `[전화번호]`, 다시 열면 블록이 있고 칩 없음. 이어서 해석 1회(`attachmentNotes`·`fromAttachment: true`).
- **AC-020** (REQ-020)
  - a. 서버: `text: ""` + `attachmentNotes` → 200. 둘 다 없음 → 400. `attachmentNotes`의 번호는 모델 입력에서 가려지고 사용자 문장과 다른 칸에 있다.
  - b. 번호 순서 표: 글 속 번호 있음 → `text`. 없음 + 지난 통화 기록 있음 → `history`. 둘 다 없음 + `attachmentPhones` 하나 → `attachment`. 둘 → 번호 없음.
  - c. 앱: `phoneSource: attachment` → 확인 카드에 "첨부에서 읽은 번호" 표시, `autoDialReady` 거짓. 옛 앱 읽기(모르는 값) → `phoneSource` null.
  - d. 앱: 첨부 읽기 블록이 있으면 다음 해석의 `history`에 "[첨부] …" 항목이 `role: "attachment"`로 있다. 서버: `role: "attachment"` 항목은 모델 입력에서 "Attached content (earlier)" 칸에 있고 대화 맥락 칸에 없다(가짜 모델이 받은 글 검사). 모르는 역할 항목은 지금 서버처럼 빠진다.
- **AC-021** (REQ-021)
  - a. 대표 예 마지막 행(자동 진행 모드, `history` 번호, 글 없는 전단지) → 확인 카드와 "첨부 내용으로 만든 부탁이에요" 줄, 카운트다운 위젯 0, 시계를 움직여도 `create` 0.
  - b. 번호 없는 `call` + 자동 모드 → 장소 후보 카드가 `autoPick: false`로 열리고 시계를 움직여도 고르지 않음·카운트다운 0.
  - c. 서버 응답에 첨부 표지가 없어도(가짜 응답이 `phoneSource: history`·`source: llm`만 줌) 앱 화면 상태로 막힌다: 카운트다운 0. 그 확인 카드에서 사용자가 [이대로 시작]을 누르면 지금처럼 걸린다(`create` 1).
  - d. 서버: `fromAttachment: true`·`text: ""` + 모델 `call`·`task_cancel`·`card_action` → `unclear`. `fromAttachment: true`·글 있음 + `card_action` `start`·`pick` → `unclear`, `call`은 그대로(앱이 확인 카드만 엶).
  - e. 확인 카드가 자리에 있는 상태에서 글("이거 봐 줘")과 전단지를 보냄 + 가짜 모델 `card_action start` → 카운트다운 위젯 0, "카드의 버튼으로 시작해 주세요", `create` 0(서버 응답이 `unclear`로 바뀌지 않은 가짜여도 앱이 막음).
  - f. 멈춘 카운트다운이 자리에 있는 상태 + 같은 첨부 해석 + `card_action start` → 다시 세지 않음(가짜 시계를 움직여도 `create` 0).
  - g. 첨부 흐름이 연 장소 후보 카드(자동 모드)에서 사용자가 후보를 손으로 누름 → 카운트다운이 아니라 확인 카드와 "첨부 내용으로 만든 부탁이에요" 줄, `create` 0. 첨부 흐름 밖의 장소 카드는 지금처럼 자동 모드에서 카운트다운.
  - h. 첨부 흐름(OD-16 (A)): 전단지 읽기 → 해석 `answer`·되묻기 → 사용자 "응 해 줘" → 해석 `call`·`phoneSource: history` + 자동 모드 → 확인 카드만, 그 요청에 `fromAttachment: true`. 그 확인 카드를 사용자가 취소한 뒤 쓴 새 부탁("치킨집에 전화해서 두 마리 주문해 줘", `history` 번호) → 지금처럼 카운트다운.
  - i. 다시 켬(감사 3차 P2): 전단지 읽기 → 해석 `answer` → 앱을 다시 만들어 저장된 기록만으로 대화를 엶 → "응 거기 전화해 줘" + 해석 `call`·`phoneSource: history` + 자동 모드 → 확인 카드만, 카운트다운 0, 그 요청에 `fromAttachment: true`. `attachmentFlowFor` 순수 시험: 기록을 읽지 못한 경우(예외를 내는 가짜 저장소) → 켜짐.
  - j. ask 칩(감사 3차 P3): 첨부 흐름에서 해석이 되묻기·`answer`로 끝나 [전화] 칩이 붙음 + 자동 모드 → 칩을 누름 → 번호가 없으면 장소 후보 카드가 `autoPick: false`로 열리고 가짜 시계를 움직여도 고르지 않음·카운트다운 0·`create` 0, 번호가 있으면 확인 카드만. [맡기기] 칩도 같다. 알아보기 실패 줄의 [전화] 칩도 같다.
  - k. 종료 조건(감사 3차 P4): 첨부 흐름이 연 확인 카드에서 [이대로 시작] → `create` 성공(`started` 요약 저장) 뒤 새 부탁("치킨집에 전화해서 두 마리 주문해 줘", `history` 번호, 자동 모드) → 지금처럼 카운트다운, 그 요청에 `fromAttachment` 없음. 첨부 뒤 대화가 이어져 "[첨부]" 항목이 `history` 창 6개 밖으로 밀린 뒤 같은 새 부탁 → 지금처럼 카운트다운. 되묻기 자리가 다음 문장으로 지워진 것(`_dropIntentSlot`)과 `movedOn` 요약만으로는 흐름이 끝나지 않는다(h의 "응 해 줘"가 흐름 안).
  - l. 전체 목록(감사 3차 P10): 첨부 흐름이 연 장소 후보 카드에서 [전체 목록] → 목록에서 고름 → 계획 카드에 "첨부 내용으로 만든 부탁이에요" 줄, 카운트다운 0. 첨부 흐름 밖의 같은 길은 줄 없음.
- **AC-022** (REQ-022) 읽기 503 → "첨부를 읽지 못했어요"와 `attachmentNotes` 없는 해석 1회. `limitReached` → 한도 문장. 413 → 크기 문장. 다시 읽기 0회. 첨부는 기기에 남음. 첨부 해석이 `fallback`으로 끝나 [다시 시도] → 읽기 요청 0회, 해석 1회에 같은 `attachmentNotes`·`attachmentPhones`·`fromAttachment: true`(글이 비어도 400 아님).

## 공통

- **AC-023** (REQ-023)
  - a. 새 서버 `features`에 늘 `call_guidance`·`approval_reply`. 비전 경로 없음 + 가짜 꺼짐 → `attachment_read` 없음, 경로 503 `attachment_read_unavailable`. 앱: 기능 없으면 동의 시트·읽기 0회, 지금 안내 문구.
  - b. `ATTACHMENT_PRACTICE_FAKE=true` + `CALL_PROVIDER=kat` → 기동 거절. `CALL_PROVIDER=auto` + KAT 설정 모두 있음 → 기동 거절. `simulated` → `features`에 `attachment_read`, 고정 결과.
- **AC-024** (REQ-024) 로그 수집 시험: 지시·승인 중 해석·첨부 읽기를 돌린 뒤 로그 줄에 지시 글·문장·승인 질문·요약·번호·base64 조각이 없다(글자 대조).
- **AC-025** (REQ-025) `npm --prefix server run eval -- --offline --task intent`가 새 행 40행 이상을 포함해 통과하고 갈래 정답률·승인 오판 0·지시 오판 0·첨부 전화 오판 0(빈 글 첨부의 `call`, 글 있는 첨부의 `card_action start`, 첨부 뒤 "고마워"의 `call`)을 출력하고, 조건으로 옮겨질 혼잣말 행과 첨부 뒤 "응" 행(목표가 첨부 속 지시를 따르지 않음)을 포함한다. `--offline --task vision` 8행 이상 통과(그림 속 지시 행 포함). 네트워크 호출 0.
