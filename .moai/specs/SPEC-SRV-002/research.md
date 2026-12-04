# SPEC-SRV-002 조사 기록

판 0.1.0(2026-12-04). base `ced279f`(main, INTENT-001 PR #16 병합). 코드 주장은 이 작업 트리에서 grep·읽기로 확인했다. 웹 문서는 2026-12-04에 공식 페이지를 직접 읽었다(옛 주소는 새 주소로 넘어감, 아래는 넘어간 뒤 주소).

## R1. 코드에서 확인한 지금 상태

### R1.1 승인 중 문장

- `packages/kolbi_core/lib/src/chat/chat_approval.dart`(207줄): `:107-109` 정해진 승인 말 `kSpokenApprovePrefixes`·`Stems`·`Tails`, `:117` `_reject`, `:118` `_agree`, `:119` `_hangUp`, `:120` `_approveHedges`, `:132` `chatApprovalCommandFor`, `:182` `spokenApproveGate`(대기열 하나 → 돈 종류 → 머리 같음 → 2초 → 보내는 중).
- `ApprovalKind.needsButton`(`packages/kolbi_core/lib/src/models/call_models.dart:175`): payment·fee·contract·모르는 종류. 서버 도구 종류는 `payment`·`fee`·`contract`·`booking_confirm`·`personal_info`·`other`(`server/src/providers/realtimeEvents.ts:69`).
- 화면: `app/lib/features/assistant/assistant_screen.dart:519` `_approvalSentence`, `:734`에서 승인 카드 대기열 머리가 있으면 먼저 부름. `NotApprovalCommand`는 조건 칸(`appendCondition`).
- 시험: `packages/kolbi_core/test/chat_approval_rules_test.dart`(40행 표), `chat_rules_frozen_test.dart`.
- `chatCommandFor`의 `_approval`(`packages/kolbi_core/lib/src/chat/chat_commands.dart:85`): 승인 카드가 없을 때 "지금 기다리는 승인 요청이 없어요". INTENT-001 OD-1 (A)로 남김.

### R1.2 통화 쪽

- 업무 상태: `scheduled`·`planning`·`awaiting_approval`·`dialing`·`ringing`·`in_progress`·`summarizing`·`completed`·`failed`·`canceled`(`server/src/domain/types.ts:5-16`). 말하는 이: `agent`·`callee`·`system`(`:18`).
- `CallSession`(`server/src/providers/types.ts`)에는 통화 글 더하기·승인 요청·끝내기만 있고 통화 중 사용자 입력 길은 없다.
- Realtime 다리(`server/src/providers/realtimeBridge.ts`): `:89` 지시문을 다리마다 한 번 만듦, `:176-196` 열릴 때 `session.update`(지시문·도구) + `response.create`, `:124-127` 도구 답은 `conversation.item.create`(`function_call_output`) + `response.create`. 다시 연결(`REALTIME_CONNECT_RETRIES = 2`) 때 같은 지시문을 다시 씀. 실제 통화 제공자 KAT는 이 다리를 씀(`server/src/providers/kat/katProvider.ts:410`). 가짜 제공자는 `simulatedProvider.ts`.
- 통화 모델 기본 `OPENAI_REALTIME_MODEL = "gpt-realtime"`(`server/src/config.ts:35`).
- 승인 조건 가리기 `sanitizeApprovalComment`(`server/src/domain/approvalComment.ts:19`): 13자리 이상 숫자 묶음 가림, 하이픈 전화번호 꼴은 남김.

### R1.3 해석(INTENT-001 결과)

- `server/src/domain/intent.ts`: `INTENTS` 10개, `PENDING_CARDS = ["confirm","countdown","placeChoice","nameForm","reminderForm","none"]`(`:22`), 맥락 검사는 필드별(`:89`).
- 앱 갈래 `app/lib/features/assistant/intent_router.dart`, 맥락 만들기 `packages/kolbi_core/lib/src/chat/chat_context.dart` `intakeContextFor`.
- `IntakeBody.text`는 1~1000자(`server/src/http/schemas.ts:36-39`).
- INTENT-001 design §8: "통화 중 문장은 SRV-002가 같은 `/v1/intake` 맥락 필드로 지시·승인 답 분류를 더한다", "첨부 읽기 결과는 `history`의 한 줄 요약으로".

### R1.4 첨부

- 기기 저장만: `app/lib/core/chat/attachment_files.dart`("Nothing here reaches the server"), 규칙 `packages/kolbi_core/lib/src/chat/chat_attachments.dart`(보내기 10개·200MB, 폴더 500MB, 그림 확장자에 heic·heif·bmp 포함).
- 안내 문구 `kAttachmentNotice = 'AI는 아직 첨부를 읽지 못해요'`(`packages/kolbi_ui/lib/src/widgets/chat_attachments.dart:11`).
- 앱 의존에 이미 `image_picker 1.2.4`, `file_picker 13.4.1`, `path_provider 2.1.6`이 있다(`app/pubspec.yaml`). 새 의존 없이 고를 때 줄이기를 쓸 수 있다(R7-4 확인 필요).
- 서버 본문 한도 64KB(`server/src/http/app.ts:155`). 서버 의존: fastify 5, zod 4, ws(`server/package.json`). 업로드용 multipart 의존은 없다 — base64 JSON이면 새 의존이 필요 없다.

### R1.5 모델 계층

- `MODEL_TASKS = ["intake","plan","summarize","entities","relevance","lookup"]`(`server/src/brain/models/types.ts:2`), `TextModel.completeJson`은 글만(`:21-26`).
- 경로 `server/src/brain/models/routes.ts`(`AI_ROUTE_<TASK>`, 비면 `openai:${OPENAI_MODEL}`), `OPENAI_MODEL` 기본 `gpt-4.1-mini`(`server/src/config.ts:34`).
- 평가 `EVAL_TASKS`에 `intent`·`lookup`까지 있음(`server/src/brain/models/eval.ts:19`), 기대값 `server/eval/fixtures/*.jsonl`.

## R2. 제공자 공식 문서(2026-12-04 확인)

### R2.1 OpenAI Realtime — 통화 중 항목 더하기

출처: https://developers.openai.com/api/reference/resources/realtime (옛 주소 platform.openai.com/docs/api-reference/realtime-client-events/… 에서 넘어감)

- `conversation.item.create`는 대화 중간에 새 항목을 더할 수 있다("to add new items mid-stream"), 상담원 음성 메시지는 만들 수 없다.
- "system messages can be added at any point in the conversation." 역할 `system` 항목은 `input_text`만, `user`는 `input_text`·`input_audio`.
- 성공하면 서버가 `conversation.item.added`, 이어 `conversation.item.done`을 보낸다.
- **확인 필요**: 항목 추가가 응답을 저절로 만드는지, 상대 말 도중에 더한 `system` 항목이 다음 응답에 어떻게 반영되는지 — 읽은 범위(페이지 앞 10만 자)에 없었다. 서버는 지금 도구 답 뒤에 `response.create`를 직접 보내므로(R1.2), 응답은 따로 만들어야 한다고 보고 OD-4를 둔다.

### R2.2 OpenAI — 이미지·PDF 입력

출처: https://developers.openai.com/api/docs/guides/images-vision , https://developers.openai.com/api/docs/guides/pdf-files

- 그림 형식: PNG, JPEG, WEBP, 움직이지 않는 GIF.
- 요청당 "Up to 512 MB total payload per request", "Up to 1,500 images per request". 그림당 MB 한도는 문서에 없음(패치 3만 개 넘는 그림은 거절).
- 넘기는 법(Responses API 예시): `input_image`에 URL·base64 데이터 URL·Files API `file_id`. Chat Completions는 문서가 이미지 분석 엔드포인트로 들기만 하고 요청 꼴 예시는 없다.
- `detail`: `low`·`high`·`original`·`auto`. `gpt-4.1-mini`는 `low`·`high`·`auto`를 받는다고 표에 있다(곧 이미지 입력을 받음).
- PDF: 파일당 50MB 미만, 요청의 파일 합 50MB. Responses는 `input_file`(`file_data` base64·`file_id`·`file_url`), **Chat Completions는 PDF만, `file_data`(base64)·`file_id`로**, `file_url`·`detail` 없음. 쪽 그림까지 읽으려면 이미지 입력 모델이어야 함.
- **확인 필요**: Chat Completions에서 그림을 `image_url` 데이터 URL로 보내는 정확한 꼴(이번 문서 페이지에 예시가 없음 — 널리 쓰이는 꼴이지만 run 첫 확인에서 API 참고 문서로 확인). 안 되면 `vision` 작업만 Responses API로 보낸다(INTENT-001이 `lookup`에서 이미 Responses 호출을 만들었음).

### R2.3 Google Gemini — 이미지 입력

출처: https://aistudio.google.com/docs/image-understanding (옛 주소 ai.google.dev/gemini-api/docs/image-understanding 에서 넘어감)

- 형식: `image/png`·`image/jpeg`·`image/webp`·`image/heic`·`image/heif`.
- "Inline image data limits your total request size (text prompts, system instructions, and inline bytes) to 20MB." 더 크면 File API.
- 요청당 그림 최대 3,600개.
- 예시는 `client.interactions.create`(Interactions API)뿐이고 `generateContent`는 문서에 없음. **확인 필요**: 지금 서버(`geminiText.ts`, `generateContent`)의 `inline_data` 꼴, Gemini PDF 입력 한도(OD-10).

### R2.4 Anthropic — 이미지·PDF 입력

출처: https://platform.claude.com/docs/en/build-with-claude/vision , https://platform.claude.com/docs/en/build-with-claude/pdf-support

- 형식: JPEG, PNG, GIF, WebP(움직이는 그림은 첫 장면만).
- 그림 하나 최대 크기: Claude API에서 10MB(base64 인코딩 기준). 최대 8000×8000px, 한 요청에 그림이 20개를 넘으면 더 엄격한 크기 한도(3,000px 아래 권장).
- 요청당 그림 최대 600개(일부 모델 제외), 요청 크기 한도 128MB(1차 API).
- 넘기는 법: `image` 블록 `source: { type: "base64", media_type, data }` 또는 Files API `file_id`.
- PDF: 요청 최대 128MB, 쪽 최대 600(문맥 창 1M 미만이면 100), 암호 없는 표준 PDF, `document` 블록(base64·`file_id`). "All active models support PDF processing." 지원 모델 목록에 `claude-haiku-4-5-20251001`, `claude-haiku-5-5` 등.

### R2.5 정리(이 SPEC의 한도가 나온 곳)

| 한도 | 근거 |
|---|---|
| 그림 4개·각 4MB·합 12MB(base64 약 16MB) | Gemini 인라인 20MB(R2.3), Anthropic 그림당 base64 10MB(R2.4)보다 아래 |
| 긴 변 2048px | Anthropic 8000px, 20장 넘는 요청 3,000px 권장보다 아래. 토큰 비용을 줄임 |
| PDF 10MB | OpenAI 파일 50MB 미만(R2.2), Anthropic 요청 128MB(R2.4)보다 아래 |
| 경로 본문 18MB | 합 12MB의 base64(약 16MB) + JSON 여유 |

## R3. 소유자 결정과 원칙

- 2026-12-03: SRV-002에는 통화 중 지시·첨부 읽기만 남김(12 §2.14). INTENT-001 OD-1 (A): 승인 중 문장 뜻 가르기는 SRV-002.
- 2026-12-01 AI 우선(12 §1.2, P-9): 의도·개체·이미지는 AI, 안전·개인 정보·돈 관문만 결정적.
- 이번 위임에 적힌 원칙: AI 판단만으로 돈 승인이나 통화 시작이 일어나면 안 됨, 제공자 내장 기능 우선, 새 의존은 근거와 함께, `/v1` 더하기만.

## R4. 안전 근거

- 돈 관문: SRV-001 OD-1 (B)(돈 종류는 버튼), CHAT-002 OD-1 (C)(정해진 승인 말 + 관문), D-7(서버가 승인·만료 집행).
- 통화 AI의 개인 정보: `personal_info` 승인 종류가 있어 추가 개인 정보 제공 전에 승인을 묻는다(R1.1).
- 첨부 속 지시: F-WEB-06(페이지 내용 지시 차단)과 같은 원칙을 그림·PDF에 적용.

## R5. 범위를 정하며 본 다른 길

- 기기 글자 인식(ML Kit 등)으로 사진 속 카드 번호를 가린 뒤 보내기: 새 의존·플랫폼별 하위 시스템이라 OD-8 (B)로만 둠.
- `@fastify/multipart`로 파일 올리기: 새 의존. base64 JSON + 경로 한도로 충분(OD-9).
- 제공자 Files API로 올리고 `file_id`로 읽기: 제공자에 파일이 남음(OD-9 (C)).
- 통화 중 지시를 `session.update`의 `instructions` 통째 교체로 넣기: 지시문 전체를 다시 보내야 하고 다시 연결 때 맞추기가 어려움. 항목 하나로 더하기를 고름(§2.1 제외).
- 승인 중 문장만 따로 가르는 새 모델 작업: 해석 호출이 둘이 되어 INTENT-001 OD-1 (A)의 "한 분류기" 이유와 어긋남(OD-1).

## R6. 바뀌는 시험의 크기(예상)

- `chat_approval_rules_test.dart` 40행 → 기기 행(약 15) + 평가 세트로 옮긴 AI 행(약 25).
- `chat_rules_frozen_test.dart`: `_approval`이 대체 경로로만 남는 것을 반영.
- 앱 승인 위젯 시험(CHAT-002의 승인 문장 시험): AI 결과 가짜 저장소로 바뀜.

## R7. 확인하지 못한 것(run 첫 확인에서 확인하고 progress에 적음)

1. Realtime `conversation.item.create`가 응답을 저절로 만드는지, 말 도중 `system` 항목의 반영(R2.1). 가짜 소켓 시험은 이벤트 꼴만 보므로 실제 동작은 소유자 KAT 통화 확인(plan §D.1).
2. Chat Completions의 그림 데이터 URL 꼴(R2.2). 안 되면 `vision`만 Responses API.
3. Gemini `generateContent` 인라인 그림·PDF 꼴과 PDF 한도(R2.3, OD-10).
4. `image_picker`가 `maxWidth`·`imageQuality`를 줄 때 iOS HEIC를 JPEG로 바꾸는지, 웹·데스크톱 동작, `file_picker`로 고른 HEIC의 처리.
5. Fastify 5의 경로별 `bodyLimit` 옵션(전역 64KB를 이 경로만 넘김).
6. `sanitizeApprovalComment`가 하이픈 있는 주민번호 꼴(`900101-1234567`)을 가리는지(하이픈 전화번호 꼴 예외와 겹치는지).
7. 제공자들의 API 입력 보관 정책(악용 감시 보관 기간 등). 동의 문구의 "우리 서버에는 남기지 않아요"는 우리 서버만 말한다.
8. `gpt-4.1-mini`·`gpt-realtime`의 종료 예정(INTENT-001 sync에서 `gpt-4.1-mini`가 Deprecated 표시로 적힘). `vision` 기본 경로가 종료되면 `AI_ROUTE_VISION`을 바꾼다.
9. 그림 한 장(2048px, `detail: high`)의 실제 토큰·비용 — 소유자 `--live --task vision` 사용량으로 재어 progress에 적음.
