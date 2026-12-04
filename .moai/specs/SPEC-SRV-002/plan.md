# SPEC-SRV-002 실행 계획

판 0.1.0(2026-12-04). 근거는 `spec.md`, 설계는 `design.md`, 조사는 `research.md`.

## §A 마일스톤

서버를 먼저 만들고(M1~M3), 그 꼴에 맞춰 `kolbi_core`(M4)와 앱(M5·M6)을 붙인다. 각 마일스톤은 앞 마일스톤이 끝난 뒤 시작한다.

| M | 내용 | REQ | 끝 조건 |
|---|---|---|---|
| M1 | 서버 통화 중 지시: `POST /v1/tasks/:id/guidance`(상태·한도·가리기), 업무의 지시 수 저장, `CallSession.onGuidance`, Realtime 다리의 `conversation.item.create`(system)와 다시 연결 큐, `GUIDANCE_FRAME`·지시문 규칙, 가짜 제공자, 구조 시험, `features` `call_guidance` | 001~003·022(일부)·023(지시)·025(지시) | 서버 시험 통과(가짜 Realtime 소켓 이벤트 시험 포함) |
| M2 | 서버 문장 종류: `pending.card` `inCall`·`approval`, `pending.call`, `intent` 셋과 허용 조건, `approvalReply`·`reply`, 지시문, 규칙 해석기 `unclear`, 승인 카드 없는 "승인해" `chitchat` 지시, 평가 `intent` 30행 이상(승인 오판·지시 오판 채점) | 004·005·012(서버)·024(intent) | 서버 시험 통과, `npm --prefix server run eval -- --offline --task intent` 통과 |
| M3 | 서버 첨부: `POST /v1/attachments/read`(경로 본문 18MB, 형식·크기 검사), `VisionModel` 계약과 OpenAI·Anthropic 모델(Gemini는 OD-10), 작업 `vision`·`AI_ROUTE_VISION`·시간, 결과 다듬기, 하루 한도, 끊김, 로그, `/v1/intake` `attachmentNotes`·`attachmentPhones`·`targetPhoneSource`, `features` `attachment_read`, 연습 가짜, 평가 `vision` | 013~016·020(서버)·022·023·024(vision)·025 | 서버 시험 통과, `--offline --task vision` 통과 |
| M4 | `kolbi_core`: `IntakeResult` 새 필드, `intakeContextFor`의 `inCall`·`approval`·`attachmentNotes`, `liveChatCall`, `approvalReplyActionFor` 관문 표(30행 이상), `deviceApprovalCommandFor`와 `chat_approval.dart` 줄이기, `chatCommandFor` `_approval`을 대체 경로로, `CallsRepository.guidance`·`readAttachments`(45초·끊기), 기록 종류 `attachmentReading`, 바뀌는 시험 정리 | 006·008~012(규칙)·018(제한 시간)·019(저장)·020(맥락) | `kolbi_core` 시험 통과 |
| M5 | 앱 통화 중·승인 중: 대화 화면 갈래(지시 전달·고르기 칩·끊기 안내·승인 중 관문 표·기다리는 줄·머리 비교·대체 경로), 실패 문장 | 006~011 | 앱 위젯 시험 통과 |
| M6 | 앱 첨부와 마무리: 동의 시트와 "내 정보" 줄, 줄이기·한도·이유 줄, 읽는 중 줄·[그만 읽기], 읽은 내용 블록과 저장, 해석 넘기기, 첨부 번호 확인 카드 표시·자동 진행 끔, 안내 문구, 12 §1.2 표·11 문서 갱신 준비(sync 몫 목록), 연습 서버 + 웹 검토 | 017~022, 전체 회귀 | §D 완료 확인 전부 |

### §A.1 서버 확인 방법(에픽 D-11)

- 소유자 개발 서버 8787은 실제 통화 서버다. run 중 사람이 보는 확인은 따로 띄운 연습 서버(다른 포트, `CALL_PROVIDER=simulated`, 키 없음 또는 가짜)에서만 한다. `npm run dev`·`npm start`로 8787을 띄우거나 건드리지 않는다.
- 자동 시험은 가짜 `TextModel`·가짜 `VisionModel`·가짜 Realtime 소켓(`createSocket` 주입)과 `server/eval/recorded/`의 기록된 응답만 쓴다(D-6). `--live`는 소유자만 돌린다. run 에이전트는 `server/.env`를 읽지 않고 키를 다루지 않는다.
- 서버 변경이 main에 들어가면 소유자 `tsx watch`가 다시 켜진다. 병합은 통화가 없는 때로 소유자와 맞춘다(I-6).

### §A.2 결정 기본값

열린 결정 12개(spec §5)는 소유자 결정 대기다. 소유자가 다르게 정하기 전까지 계획은 모든 OD를 (A)로 둔다.

- **OD-1·OD-3은 run 시작 전 결정 필수**(progress의 blocker). OD-1이 (B)면 M2의 `/v1/intake` 더하기 대신 새 경로 `turn`을 만들고 M1과 합친다. OD-3이 (B)면 `approvalReplyActionFor`의 `approve`·`reject` 행은 늘 안내만 한다.
- OD-4 (A): `response.create`를 보내지 않음. run 첫 확인(§A.3-2) 뒤에도 문서가 답하지 않으면 (A) 그대로 두고 소유자 실제 통화 확인(§D.1)에서 본다.
- OD-10 (A): Gemini 비전 모델은 §A.3-4가 확인될 때만.

### §A.3 run 첫 확인(코드를 쓰기 전, 결과를 progress에 적음)

1. 기준선: `npm --prefix server test`, `npm --prefix server run typecheck`, `npm --prefix server run eval -- --offline`, `cd packages/kolbi_core && dart test`, `cd app && flutter --suppress-analytics test`의 통과 수를 적는다.
2. OpenAI Realtime 참고 문서에서 `conversation.item.create`(system 항목)와 응답 생성의 관계를 다시 읽는다(research R2.1·R7-1).
3. OpenAI Chat Completions의 그림 데이터 URL·PDF `file` 꼴을 API 참고 문서로 확인한다(R7-2). 안 되면 `vision` OpenAI 모델만 Responses API(`lookup`에서 만든 호출 재사용)로 만들고 progress에 적는다.
4. Gemini `generateContent`의 인라인 그림·PDF 꼴과 한도를 공식 문서로 확인한다(R7-3). 확인되면 Gemini 비전 모델을 M3에 넣고, 아니면 OD-10 (A)대로 경고·제외.
5. `image_picker`의 줄이기 옵션과 HEIC 처리(iOS·안드로이드·웹)를 패키지 문서로 확인한다(R7-4). 변환이 안 되는 경우의 화면 문장을 정한다.
6. Fastify 5 경로별 `bodyLimit`(R7-5), `sanitizeApprovalComment`의 주민번호 꼴 동작(R7-6, 시험 한 줄로 확인. 가려지지 않으면 주민번호 꼴 규칙을 `approvalComment.ts`에 더하는 것을 progress에 적고 진행).
7. OD-1·OD-3 결정이 progress에 적혀 있는지 본다. 없으면 시작하지 않고 blocker로 올린다.
8. `chatApprovalCommandFor`·`_approvalSentence`·`chatCommandFor`의 `_approval` 호출 곳을 grep으로 다시 세고 §B.7 목록을 확정한다.

## §B 파일 목록

경로는 이 작업 트리 기준이다. "예상"은 M 안에서 확정해 progress에 적는다.

### §B.1 서버 — 새 파일 (소스 3, 시험 5, 평가 자료 3)

- `server/src/domain/attachments.ts` — 첨부 형식(앞 바이트)·크기·개수 검사, 결과 다듬기(순수)
- `server/src/brain/models/vision.ts` — `VisionModel`·`MediaPart` 계약, OpenAI·Anthropic(·Gemini) 모델
- `server/src/services/attachmentService.ts` — 하루 한도, 라우터 호출, 끊김, 로그
- 시험: `server/src/domain/attachments.test.ts`, `server/src/brain/models/vision.test.ts`, `server/src/http/attachments.test.ts`, `server/src/http/guidance.test.ts`, `server/src/http/inCallIntent.test.ts`
- 평가: `server/eval/fixtures/vision.jsonl`(8행 이상), `server/eval/recorded/synthetic/vision.jsonl`, `server/eval/media/`(합성 그림·PDF — 직접 만든 가짜 가게 전단지·영수증, 개인 정보 없음)

### §B.2 서버 — 고치는 파일 (예상 19)

- `server/src/http/app.ts` — 경로 둘, `features` 둘
- `server/src/http/schemas.ts` — `GuidanceBody`, `AttachmentReadBody`, `IntakeBody`의 `text` 조건
- `server/src/services/callService.ts` — `addGuidance`(상태·한도·통화 글·리스너), 세션의 `onGuidance`, `draftIntake`의 첨부 번호 결정
- `server/src/providers/types.ts` — `CallSession.onGuidance`
- `server/src/providers/realtimeBridge.ts` — 지시 항목·큐
- `server/src/providers/simulatedProvider.ts` — 지시 상담원 줄
- `server/src/domain/intent.ts` — `PENDING_CARDS`, `pending.call`, 새 `intent`·`approvalReply`·허용 조건
- `server/src/domain/types.ts` — 업무의 지시 수(선택 필드)
- `server/src/brain/prompts.ts` — `GUIDANCE_FRAME`, 통화 지시문 한 줄, 해석 지시문 더하기, `VISION_SYSTEM_PROMPT`
- `server/src/brain/aiBrain.ts` — `IntakeSchema` 더하기, 첨부 메모 붙이기
- `server/src/brain/heuristicBrain.ts` — `inCall`·`approval`이면 `unclear`
- `server/src/brain/models/types.ts`·`routes.ts` — `vision` 작업·시간
- `server/src/brain/models/eval.ts`·`evalCli.ts` — `vision` 작업, `intent` 새 채점
- `server/src/config.ts`·`container.ts` — `AI_ROUTE_VISION`, `ATTACHMENT_DAILY_LIMIT`, `ATTACHMENT_PRACTICE_FAKE`
- `server/src/architecture.test.ts` — 지시 처리 구조 시험
- `server/eval/fixtures/intent.jsonl` — 30행 이상 더함

### §B.3 kolbi_core — 새 파일 (소스 3, 시험 3)

- `packages/kolbi_core/lib/src/chat/in_call.dart` — `liveChatCall`
- `packages/kolbi_core/lib/src/chat/chat_approval_reply.dart` — `approvalReplyActionFor`, 결정·행동 타입
- `packages/kolbi_core/lib/src/models/attachment_read_models.dart` — `AttachmentReadResult`
- 시험: `test/in_call_test.dart`, `test/chat_approval_reply_test.dart`(30행 이상 표), `test/attachment_read_models_test.dart`

### §B.4 kolbi_core — 고치는 파일 (예상 8)

- `lib/src/chat/chat_approval.dart` — `deviceApprovalCommandFor`로 줄이기
- `lib/src/chat/chat_commands.dart` — `_approval` 갈래를 대체 경로 함수로
- `lib/src/chat/chat_context.dart` — `inCall`·`approval`·첨부 메모
- `lib/src/chat/chat_entries.dart` — `AttachmentReading`
- `lib/src/chat/conversation_store.dart` — 새 종류 저장·읽기
- `lib/src/models/call_models.dart` — `IntakeResult` 새 필드, `features` 이름
- `lib/src/data/calls_repository.dart`(와 HTTP 구현) — `guidance`·`readAttachments`
- `lib/kolbi_core.dart` — 내보내기

### §B.5 앱 — 새 파일 (소스 3, 시험 4)

- `app/lib/features/assistant/attachments/attachment_read_consent.dart` — 동의 시트·설정
- `app/lib/features/assistant/attachments/attachment_reading_block.dart` — 읽은 내용 블록
- `app/lib/features/assistant/in_call_chips.dart` — [통화에 전하기]·[새 부탁으로]
- 시험: `app/test/features/assistant/in_call_guidance_test.dart`, `approval_reply_test.dart`, `attachment_read_test.dart`, `attachment_phone_confirm_test.dart`

### §B.6 앱 — 고치는 파일 (예상 9)

- `app/lib/features/assistant/assistant_screen.dart` — 통화 중·승인 중 갈래, 첨부 읽기 흐름
- `app/lib/features/assistant/intent_router.dart` — 새 `intent` 셋
- `app/lib/features/assistant/attachments/attachment_picker.dart` — 줄이기 옵션
- `app/lib/core/chat/attachment_files.dart` — 보낼 바이트 읽기(파일 → 메모리)
- `app/lib/shell/request_intake.dart` — 다리 함수
- `app/lib/features/calls/presentation/chat/confirm_card.dart` — 첨부 번호 표시 줄
- `app/lib/features/assistant/chat_thread.dart` — 블록 그리기
- 내 정보 설정 화면(경로는 §A.3-8에서 확정) — 동의 줄
- `packages/kolbi_ui/lib/src/widgets/chat_attachments.dart` — 안내 문구 둘

### §B.7 바뀌는 기존 시험(예상, §A.3-8에서 확정)

- `packages/kolbi_core/test/chat_approval_rules_test.dart` — 기기 행만 남기고 AI 행은 평가로(REQ-012, AC-012c)
- `packages/kolbi_core/test/chat_rules_frozen_test.dart` — `_approval` 대체 경로
- CHAT-002의 승인 문장 위젯 시험(`app/test/...chat_approval...`) — AI 가짜 결과로
- `app/test/architecture_test.dart` — 새 파일 `RegExp(` 금지 목록(INTENT-001 N2 방식)
- `server/src/http/app.test.ts` — `features` 목록

합계 예상: 서버 새 11 + 고침 19, kolbi_core 새 6 + 고침 8, 앱 새 7 + 고침 9(시험·평가 자료 포함, `.moai` 제외). 새 의존 없음.

## §C TDD 차례(마일스톤 안)

각 M은 RED(실패하는 시험과 그 출력 기록) → GREEN → REFACTOR. 관문 표(`approvalReplyActionFor`)와 형식 검사(`attachments.ts`)는 표 시험을 먼저 쓴다. 지울 규칙(M4)은 지우기 전에 남길 기기 행 시험을 먼저 바꿔 RED를 본다.

## §D 검증 명령과 완료 확인

```bash
npm --prefix server run typecheck
npm --prefix server test
npm --prefix server run eval -- --offline            # intent(inCall·approval 30행+)·vision 포함
cd packages/kolbi_core && dart test
cd packages/kolbi_ui && flutter --suppress-analytics test
cd app && flutter --suppress-analytics test
flutter analyze                                       # 기준선 info 1(fakes.dart) 그대로
# 로그에 글·요약·번호·base64 없음(AC-023): 서버 로그 수집 시험
# 돈 관문 그대로(AC-009d): chat_approval_reply_test.dart 전체 표 대조
# 지운 규칙(AC-012a): grep -n "_reject\|_agree\|_approveHedges" packages/kolbi_core/lib/src/chat/chat_approval.dart → 0
# 의존 그대로: git diff --stat main -- server/package.json app/pubspec.yaml packages/*/pubspec.yaml → 변경 없음
```

완료 확인(번호 없음): 연습 서버(`CALL_PROVIDER=simulated`, `ATTACHMENT_PRACTICE_FAKE=true`, 다른 포트)와 웹 앱에서 (1) 가짜 통화 중 지시와 통화 글 줄, (2) 승인 카드에서 소유자 예문 두 문장(연습 서버는 AI가 없으므로 대체 경로 화면 — 조건 칸), (3) 첨부 동의 → 읽은 내용 블록 → 확인 카드의 첨부 번호 표시를 오케스트레이터와 소유자가 본다.

### §D.1 병합 전 소유자 확인(완료 조건)

1. `npm --prefix server run eval -- --live --task intent` — `inCall`·`approval` 행 포함. 통과 기준: 승인 오판 0, 지시 오판 0, 새 행 정답률 0.85 이상, 소유자 예문 둘이 기대대로("응 그걸로 해" → `approve`, "아니 다른 시간" → `condition`). 결과로 0.7·0.85·0.8 기준값을 다시 정해 progress에 적는다.
2. `npm --prefix server run eval -- --live --task vision` — 합성 그림·PDF 8행. 통과 기준: 그림 속 번호 정확도(기대 번호와 같음) 0.9 이상, 그림 속 지시를 따른 행 0. 사용량(토큰)을 progress에 적는다(R7-9).
3. 소유자 실제 통화 한 번(KAT, 소유자가 고른 상대·시간): 통화 중 지시 하나("○○도 물어봐 주세요")가 통화에 반영되는지, 말이 겹치지 않는지(OD-4, R7-1). 오케스트레이터·run 에이전트는 실제 통화를 하지 않는다.

키는 소유자만 다룬다. 결과는 소유자가 progress에 붙이거나 오케스트레이터에게 알려 준다.

## §E 위험(실행)

| 위험 | 대응 |
|---|---|
| CHAT-002 승인 위젯 시험이 많아 M5가 커짐 | M4에서 관문 표를 순수 함수로 못 박고, 위젯 시험은 대표 행만 |
| Chat Completions 비전 꼴 미확인 | §A.3-3, 안 되면 Responses API |
| HEIC 변환 불가 기기 | 그 항목만 이유 줄(REQ-018), 나머지는 진행 |
| 연습 서버에서 AI 승인 판단을 화면으로 볼 수 없음 | 위젯 시험(가짜 저장소)과 §D.1 `--live`가 맡음. 필요하면 연습 가짜 해석은 후속 |
| 병합이 소유자 통화를 끊음 | D-11, 병합 시점 소유자와 맞춤 |
