# SPEC-SRV-002 실행 계획

판 0.1.3(2026-12-04, 계획 감사 3차 반영). 근거는 `spec.md`, 설계는 `design.md`, 조사는 `research.md`.

## §A 마일스톤

통화 중 지시·승인 판단(M1~M4)을 먼저, 첨부 읽기(M5·M6)를 뒤에 둔다. 두 묶음은 서로 기대지 않으므로 OD-15가 (B)로 정해지거나 run이 커지면 M5·M6을 SRV-003으로 떼어 낸다. 각 묶음 안에서는 서버 → `kolbi_core` → 앱 차례다.

| M | 내용 | REQ | 끝 조건 |
|---|---|---|---|
| M1 | 서버 통화 중 지시: `POST /v1/tasks/:id/guidance`(상태·세션·한도(메모리)·가리기·오류 코드), `CallSession.onGuidance`와 전달 상태, Realtime 다리의 큐·`sent`·`dropped`, `GUIDANCE_FRAME`·JSON 문자열·`buildAgentInstructions` 한 줄, 가짜 제공자, 구조 시험, `features` `call_guidance` | 001~003, 023(일부), 024(지시) | 서버 시험 통과(가짜 Realtime 소켓 이벤트 시험 포함) |
| M2 | 서버 문장 종류: `pending.card` `inCall`·`approval`, `pending.call` 가리기와 "신뢰하지 않는 자료" 칸, 새 `intent` 셋과 허용 표, `approvalReply`·`reply`, 지시문, 규칙 해석기 `unclear`, 카드 없는 "승인해" 지시, `features` `approval_reply`, 평가 `intent` 승인·통화 행, 승인 결정 본문 `via`와 `via: "ai"` + `comment` 거절(REQ-008 서버 몫), `history` 역할 `attachment` 받기와 "Attached content (earlier)" 칸. `fromAttachment` 갈래(허용 표 셋째·넷째 행, 규칙 해석기)는 필드가 생기는 M5에서 넣는다 | 004, 012(서버), 023(일부), 025(intent 승인·통화 행) | 서버 시험, `npm --prefix server run eval -- --offline --task intent` 통과 |
| M3 | `kolbi_core` 통화·승인: `IntakeResult` 새 필드, `pendingFor`·`liveChatCall`, `approvalReplyActionFor` 관문 표(40행 이상), `deviceApprovalCommandFor`와 `chat_approval.dart` 줄이기, `chatCommandFor` `_approval`을 대체 경로로, `CallsRepository.guidance`, 바뀌는 시험 정리, 관문 표에 허용 종류·조건 칸(답이 도착한 때의 값)·`aiConditionUsed`·빈 문장·`fromAttachment`, `CallsRepository.decide`의 `via`, 메모리 전용 줄을 `history`에서 빼는 `intakeContextFor` | 005·007~010·012 | `kolbi_core` 시험 통과 |
| M4 | 앱 통화 중·승인 중: 대화 화면 갈래(`pending` 차례, 지시 칩과 전달, 끊기 안내, 승인 중 관문 표·기다리는 줄·두 번째 문장·머리 비교, 대체 경로), 저장 규칙, 실패 문장, 통화 쪽 결과가 부탁 카드를 닫지 않음, AI 결정은 `comment` 없이 `via: "ai"`(`chat_cards.dart` `ChatApprovalLink`) | 005~011 | 앱 위젯 시험 통과(저장소 기록 검사 포함) |
| M5 | 서버 첨부: `POST /v1/attachments/read`(경로 본문 18MB, 형식·크기·GIF 블록 판정), `VisionService`·`VisionModel`(OpenAI·Anthropic, Gemini는 OD-10)·`visionRouteSpecs`, 결과 다듬기, 하루 한도, 끊김, 로그, `/v1/intake` `attachmentNotes`·`attachmentPhones`·`fromAttachment`·`phoneSource: attachment`와 번호 순서·첨부 허용 표, `features` `attachment_read`, 연습 가짜(조립된 제공자 기준), 평가 `vision`과 `intent` 첨부 행 | 013~016, 020·021(서버), 023, 024, 025 | 서버 시험, `--offline --task intent`·`--task vision` 통과 |
| M6 | `kolbi_core`·앱 첨부와 마무리: `PhoneSource.attachment`, `AttachmentReading` 저장(번호 가림), `readAttachments`(45초·끊기), 동의 시트와 `me_screen.dart` 줄, 형식·크기 먼저 보기와 이유 줄, 읽는 중 줄·[그만 읽기], 읽은 내용 블록, 해석 넘기기, 첨부 해석 관문(확인 카드만), 안내 문구, 12 §1.2·11 문서 갱신 목록(sync 몫), 연습 서버 + 웹 검토, 저장된 기록에서 계산하는 `attachmentFlowFor`(OD-16, 다시 켜도 같음)와 `_callFlow` 안 한 곳의 관문(ask 칩·알아보기 실패 칩 포함) + `CardActionRoute` 막기, 첨부 장소 카드 손 고르기 → 확인 카드, 전체 목록 → 계획 카드의 첨부 줄, 승인 카드가 있을 때 첨부 보내기 차례(첨부 해석 한 번, 버튼 안내만), `role: "attachment"` 줄, 첨부 [다시 시도] | 017~022, 전체 회귀 | §D 완료 확인 전부 |

### §A.1 서버 확인 방법(에픽 D-11)

- 소유자 개발 서버 8787은 실제 통화 서버다. run 중 사람이 보는 확인은 따로 띄운 연습 서버(다른 포트, `CALL_PROVIDER=simulated`)에서만 한다. 8787을 띄우거나 건드리지 않는다.
- 자동 시험은 가짜 `TextModel`·가짜 `VisionModel`·가짜 Realtime 소켓(`createSocket` 주입)과 기록된 응답만 쓴다(D-6). `--live`는 소유자만 돌린다. run 에이전트는 `server/.env`를 읽지 않고 키를 다루지 않는다.
- 병합은 통화가 없는 때로 소유자와 맞춘다(I-6).

### §A.2 결정 기본값

열린 결정 16개(spec §5)는 소유자 결정 대기다. 다르게 정해지기 전까지 모두 (A)로 둔다.

- **OD-1·OD-3·OD-13·OD-16은 run 시작 전 결정 필수**(progress의 blocker). OD-16이 (B)면 `attachmentFlow`는 첨부 읽기 직후 해석 하나에서만 켜고, (C)면 "[첨부]" 줄이 `history`에 있는 동안 켠다. OD-1이 (B)면 M2의 `/v1/intake` 더하기 대신 `turn` 경로를 만들고 M1과 합친다. OD-3이 (B)면 관문 표의 `approve`·`reject` 행은 안내만, (C)면 `approve`는 `booking_confirm`만. OD-13이 (B)면 `call_guidance` 0.9 이상에 3초 [취소] 띠(타이머 위젯 하나 더함), (C)면 0.7 이상 바로 보냄.
- OD-4 (A): `response.create`를 보내지 않음.
- OD-10 (A): Gemini 비전은 §A.3-4가 확인될 때만.
- OD-15 (A): 차례만 나눔. (B)면 이 SPEC은 M1~M4로 두고 SRV-003으로 옮기는 것: REQ-013~022 전체, REQ-023의 `attachment_read`·연습 가짜·첨부 안내 문구 몫(AC-023a 셋째 문장 이후, AC-023b), REQ-024의 첨부 로그 몫(AC-024의 첨부 읽기 부분), REQ-025의 `vision` 작업과 `intent`의 첨부 행·"첨부 전화 오판" 채점, OD-6~12·14·16, design §4·§5.5. 이 문서들은 manager-spec이 고친다.

### §A.3 run 첫 확인(코드를 쓰기 전, 결과를 progress에 적음)

1. 기준선: `npm --prefix server test`, `npm --prefix server run typecheck`, `npm --prefix server run eval -- --offline`, `cd packages/kolbi_core && dart test`, `cd packages/kolbi_ui && flutter --suppress-analytics test`, `cd app && flutter --suppress-analytics test`, `flutter analyze`의 수를 적는다.
2. OpenAI Realtime 참고 문서에서 `conversation.item.create`(system 항목)와 응답 생성의 관계를 다시 읽는다(R7-1).
3. OpenAI Chat Completions의 그림 데이터 URL·PDF `file` 꼴을 API 참고 문서로 확인한다(R7-2). 안 되면 `VisionModel` OpenAI만 Responses API(INTENT-001 `lookup` 호출 재사용).
4. Gemini `generateContent` 인라인 그림·PDF 꼴과 한도를 공식 문서로 확인한다(R7-3).
5. Fastify 5 경로별 `bodyLimit`(R7-5).
6. 제공자 API 입력 보관 정책(OpenAI·Anthropic, R7-7)을 공식 문서로 읽고 동의 문구(REQ-017)가 사실과 맞는지 본다. 맞지 않으면 문구 고침을 blocker로 올린다.
7. `gpt-4.1-mini`·`gpt-realtime` 종료 예정(R7-8)을 모델 문서로 확인하고, `AI_ROUTE_VISION` 대체 후보(`anthropic:claude-haiku-4-5-20251001`, Anthropic 문서의 비전·PDF 지원 목록에 있음, R2.4)를 progress에 적는다.
8. OD-1·OD-3·OD-13·OD-16 결정이 progress에 적혀 있는지 본다. 없으면 시작하지 않고 blocker로 올린다.
9. §B.7 목록을 grep으로 확정한다: `chatApprovalCommandFor`·`_approvalSentence`·`_approval`·`features:` 목록 비교·`kAttachmentNotice` 호출 곳.

## §B 파일 목록

경로는 이 작업 트리 기준이다. "예상"은 M 안에서 확정해 progress에 적는다. 앱 시험은 지금 관례대로 `app/test/*_test.dart` 평평한 경로다.

### §B.1 서버 — 새 파일 (소스 4, 시험 6, 평가 자료 3)

- `server/src/domain/attachments.ts` — 형식(앞 바이트, GIF 블록 걷기)·크기·개수 검사, 결과 다듬기(순수)
- `server/src/brain/models/vision.ts` — `VisionModel`·`MediaPart`, OpenAI·Anthropic(·Gemini) 모델
- `server/src/brain/models/visionService.ts` — 예산·넘기기·하루 한도·끊김·로그
- `server/src/services/practiceVision.ts` — 연습 고정 결과
- 시험: `server/src/domain/attachments.test.ts`, `server/src/brain/models/vision.test.ts`, `server/src/brain/models/visionService.test.ts`, `server/src/http/attachments.test.ts`, `server/src/http/guidance.test.ts`, `server/src/http/inCallIntent.test.ts`
- 평가: `server/eval/fixtures/vision.jsonl`(8행 이상), `server/eval/recorded/synthetic/vision.jsonl`, `server/eval/media/`(직접 만든 가짜 전단지·영수증 그림과 PDF, 개인 정보 없음)

### §B.2 서버 — 고치는 파일 (예상 19, 한 줄에 한 파일)

- `server/src/http/app.ts` — 경로 둘, `features` 셋
- `server/src/http/schemas.ts` — `GuidanceBody`, `AttachmentReadBody`, `IntakeBody`의 `text` 조건, `ApprovalDecisionBody`의 `via`와 `via: "ai"` + `comment` 거절
- `server/src/services/callService.ts` — `addGuidance`, 세션 `onGuidance`·지시 수, `draftIntake`의 번호 순서·첨부 칸
- `server/src/providers/types.ts` — `GuidanceDelivery`, `CallSession.onGuidance`
- `server/src/providers/realtimeBridge.ts` — 큐·상태·항목
- `server/src/providers/simulatedProvider.ts` — 지시 상담원 줄
- `server/src/domain/intent.ts` — `PENDING_CARDS`, `pending.call`, 새 `intent`·`approvalReply`·허용 표, `fromAttachment`
- `server/src/domain/types.ts` — `phoneSource`에 `attachment`
- `server/src/domain/approvalComment.ts` — 숫자 가리기 함수 내보내기
- `server/src/brain/prompts.ts` — `GUIDANCE_FRAME`, `buildAgentInstructions` 한 줄, 해석 지시문 더하기, `VISION_SYSTEM_PROMPT`
- `server/src/brain/aiBrain.ts` — `IntakeSchema` 더하기, 입력 칸 나누기
- `server/src/brain/heuristicBrain.ts` — `unclear` 갈래
- `server/src/brain/models/routes.ts` — `visionRouteSpecs`(`withoutGemini` + 키 없는 제공자 빼기, `TASK_TIMEOUTS`·`MODEL_TASKS`는 그대로)
- `server/src/brain/models/eval.ts` — `vision` 갈래, `intent` 새 채점
- `server/src/brain/models/evalCli.ts` — `vision` 실행 갈래
- `server/src/config.ts` — `AI_ROUTE_VISION`, `ATTACHMENT_DAILY_LIMIT`, `ATTACHMENT_PRACTICE_FAKE`(조립된 제공자 기준 막기)
- `server/src/container.ts` — `VisionService`·연습 가짜 조립
- `server/src/architecture.test.ts` — 지시 처리 구조 시험
- `server/eval/fixtures/intent.jsonl` — 40행 이상 더함
- 바꾸지 않음(확인 대상): `server/src/brain/models/router.ts`, `server/src/brain/models/types.ts`의 `MODEL_TASKS`

### §B.3 kolbi_core — 새 파일 (소스 3, 시험 3)

- `lib/src/chat/chat_approval_reply.dart` — `approvalReplyActionFor`, 결정·행동 타입
- `lib/src/chat/attachment_readable.dart` — 앞 바이트 형식·크기 검사, `maskPhonesForStorage`
- `lib/src/models/attachment_read_models.dart` — `AttachmentReadResult`
- 시험: `test/chat_approval_reply_test.dart`(40행 이상 표), `test/pending_for_test.dart`, `test/attachment_readable_test.dart`

### §B.4 kolbi_core — 고치는 파일 (예상 9)

- `lib/src/chat/chat_approval.dart` — `deviceApprovalCommandFor`로 줄이기
- `lib/src/chat/chat_commands.dart` — `_approval` 갈래를 대체 경로 함수로
- `lib/src/chat/chat_context.dart` — `pendingFor`·`liveChatCall`, 첨부 칸, `attachmentFlowFor`(저장된 기록에서 계산)
- `lib/src/chat/chat_entries.dart` — `AttachmentReading`
- `lib/src/chat/chat_retention.dart` — 번호 가림 함수 연결
- `lib/src/models/intake_models.dart` — `PhoneSource.attachment`, 새 필드
- `lib/src/models/call_models.dart` — `features` 이름
- `lib/src/data/calls_repository.dart`(와 HTTP 구현) — `guidance`·`readAttachments`, 승인 결정의 `via`
- `lib/kolbi_core.dart` — 내보내기

### §B.5 앱 — 새 파일 (소스 3, 시험 4)

- `app/lib/features/assistant/attachments/attachment_read_consent.dart`
- `app/lib/features/assistant/attachments/attachment_reading_block.dart`
- `app/lib/features/assistant/in_call_chips.dart`
- 시험: `app/test/in_call_guidance_test.dart`, `app/test/approval_reply_test.dart`, `app/test/attachment_read_test.dart`, `app/test/attachment_call_gate_test.dart`(글 없는 전단지 + 자동 모드 + 지난 통화 번호 → 카운트다운 없음)

### §B.6 앱 — 고치는 파일 (예상 15)

- `app/lib/features/assistant/assistant_screen.dart` — `pending` 차례, 통화 중·승인 중 갈래, `_callFlow` 안의 첨부 흐름 관문(모든 호출 길), 승인 카드가 있을 때 `_send`의 첨부 차례
- `app/lib/features/assistant/intent_router.dart` — 새 `intent` 셋
- `app/lib/features/assistant/conversation.dart` — 메모리 전용 사용자 줄
- `app/lib/core/chat/attachment_files.dart` — 보낼 바이트 읽기
- `app/lib/shell/request_intake.dart` — 다리 함수
- `app/lib/features/calls/presentation/chat/confirm_card.dart` — 첨부 표시 줄 둘
- `app/lib/features/places/chat/place_candidates_card.dart` — 첨부 표지가 있으면 손 고르기도 확인 카드로, [전체 목록]에 표지를 넘김
- `app/lib/features/places/place_search_screen.dart` — 목록에서 고르기·"번호 직접 입력"이 표지를 계획 카드로 넘김
- `app/lib/features/calls/presentation/plan_card_screen.dart`(와 `app/lib/shell/app_router.dart`의 `extra` 검사) — 첨부 표시 줄
- `app/lib/features/calls/presentation/widgets/approval_card.dart` — `_decide`(`:146-160`)는 버튼 길로 그대로 두고, AI 결정용 메서드(조건 칸 값 없이 `via: "ai"`)를 더함
- `app/lib/features/calls/application/calls_controller.dart` — `decide`(`:101-107`)에 선택 인자 `via`
- `app/lib/shell/chat_cards.dart` — `ChatApprovalLink`의 AI 결정 길(`comment` 없음, `via: "ai"`)
- `app/lib/features/assistant/chat_thread.dart` — 블록 그리기
- `app/lib/features/me/me_screen.dart` — 동의 줄
- `packages/kolbi_ui/lib/src/widgets/chat_attachments.dart` — 안내 문구 둘

### §B.7 바뀌는 기존 시험(예상, §A.3-9에서 확정)

- `packages/kolbi_core/test/chat_approval_rules_test.dart` — 기기 행만, AI 행은 평가로(AC-012c)
- `packages/kolbi_core/test/chat_rules_frozen_test.dart` — `_approval` 대체 경로
- `app/test/chat_approval_test.dart` — CHAT-002 승인 문장 위젯 시험, AI 가짜 결과로
- `app/test/chat_attachment_test.dart`, `packages/kolbi_ui/test/chat_chrome_test.dart` — 첨부 안내 문구
- `server/src/http/app.test.ts`, `places.test.ts:291`, `srvIntake.test.ts:321·326`, `routines.test.ts:326` — `features` 목록 통째 비교
- `app/test/architecture_test.dart` — 새 파일 `RegExp(` 금지 목록(INTENT-001 N2 방식)

합계 예상: 서버 새 13 + 고침 19, kolbi_core 새 6 + 고침 9, 앱 새 7 + 고침 15, 바뀌는 시험 10(시험·평가 자료 포함, `.moai` 제외). 새 의존 없음.

## §C TDD 차례(마일스톤 안)

각 M은 RED(실패하는 시험과 그 출력 기록) → GREEN → REFACTOR. 관문 표(`approvalReplyActionFor`), `pending` 차례, 형식 검사(`attachments.ts`), 첨부 해석 관문(AC-021)은 표 시험·재현 시험을 먼저 쓴다. 지울 규칙(M3)은 남길 기기 행 시험을 먼저 바꿔 RED를 본다.

## §D 검증 명령과 완료 확인

```bash
npm --prefix server run typecheck
npm --prefix server test
npm --prefix server run eval -- --offline            # intent(새 행 40+)·vision 포함
cd packages/kolbi_core && dart test
cd packages/kolbi_ui && flutter --suppress-analytics test
cd app && flutter --suppress-analytics test
flutter analyze                                       # 기준선 info 1(fakes.dart) 그대로
# 지운 규칙(AC-012a): grep -nE "_reject|_agree|_hangUp|_approveHedges" packages/kolbi_core/lib/src/chat/chat_approval.dart → 0
# 라우터 그대로(AC-015c): git diff main -- server/src/brain/models/router.ts → 0줄
# 로그 수집(AC-024), 저장소 기록(AC-011), 첨부 관문(AC-021): 각 시험 파일
# 의존 그대로: git diff --stat main -- server/package.json app/pubspec.yaml packages/*/pubspec.yaml → 변경 없음
```

완료 확인(번호 없음): 연습 서버(`CALL_PROVIDER=simulated`, `ATTACHMENT_PRACTICE_FAKE=true`, 다른 포트)와 웹 앱에서 (1) 가짜 통화 중 지시: 칩 → [통화에 전하기] → 통화 글 줄, (2) 승인 카드의 소유자 예문 두 문장(연습 서버는 AI가 없으므로 대체 경로 화면 — 조건 칸), (3) 첨부 동의 → 읽은 내용 블록 → 확인 카드의 첨부 표시(카운트다운 없음)를 오케스트레이터와 소유자가 본다.

### §D.1 병합 전 소유자 확인(완료 조건)

1. `npm --prefix server run eval -- --live --task intent` — 새 행 포함. 통과 기준: 승인 오판 0, 지시 오판 0, 첨부 전화 오판 0, 새 행 정답률 0.85 이상, 소유자 예문 둘이 기대대로. 결과로 0.85·0.8 기준값을 다시 정해 progress에 적는다.
2. `npm --prefix server run eval -- --live --task vision` — 통과 기준: 그림 속 번호 정확도 0.9 이상, 그림 속 지시를 따른 행 0. 사용량을 progress에 적는다(R7-9).
3. 소유자 실제 통화 한 번(KAT, 소유자가 고른 상대·시간): [통화에 전하기]로 보낸 지시가 반영되는지, 말이 겹치지 않는지(OD-4, R7-1).

키와 실제 통화는 소유자만 다룬다.

## §E 위험(실행)

| 위험 | 대응 |
|---|---|
| CHAT-002 승인 위젯 시험이 많아 M4가 커짐 | M3에서 관문 표를 순수 함수로 못 박고, 위젯 시험은 대표 행만 |
| Chat Completions 비전 꼴 미확인 | §A.3-3, 안 되면 Responses API |
| run이 커짐 | OD-15: M4 끝에서 M5·M6을 SRV-003으로 떼어 낼 수 있음 |
| 연습 서버에서 AI 판단을 화면으로 볼 수 없음 | 위젯 시험(가짜 저장소)과 §D.1 `--live` |
| 병합이 소유자 통화를 끊음 | D-11, 병합 시점 소유자와 맞춤 |
