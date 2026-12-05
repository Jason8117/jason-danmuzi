# SPEC-SRV-002 조사 기록

판 0.1.1(2026-12-04, 계획 감사 1차 반영). base `ced279f`(main, INTENT-001 PR #16 병합). 코드 주장은 이 작업 트리에서 grep·읽기로 확인했다. 웹 문서는 2026-12-04에 공식 페이지를 직접 읽었다(옛 주소는 새 주소로 넘어감, 아래는 넘어간 뒤 주소).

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
- Realtime 다리(`server/src/providers/realtimeBridge.ts`): `:89` 지시문을 다리마다 한 번 만듦, `:176-196` 열릴 때 `session.update`(지시문·도구) + `response.create`, `:124-127` 도구 답은 `conversation.item.create`(`function_call_output`) + `response.create`. 다시 연결(`REALTIME_CONNECT_RETRIES = 2`)은 **처음 열리기 전에만** 한다: `close`·`error` 처리기가 `if (!opened) maybeRetryOrFail(...)`(`:258`, `:268`)이고 `maybeRetryOrFail`(`:271-285`)이 다시 연결한다. 한 번 열린 뒤 닫히면 다시 연결하지 않고, 그 뒤 `sendAi`(`:98-100`)는 소켓이 열려 있지 않으면 조용히 버린다(0.1.0의 "다시 연결 중" 서술은 틀렸음, 감사 m1). 실제 통화 제공자 KAT는 이 다리를 씀(`server/src/providers/kat/katProvider.ts:410`). 가짜 제공자는 `simulatedProvider.ts`.
- 통화 모델 기본 `OPENAI_REALTIME_MODEL = "gpt-realtime"`(`server/src/config.ts:35`).
- 승인 조건 가리기 `sanitizeApprovalComment`(`server/src/domain/approvalComment.ts:19`): 13자리 이상 숫자 묶음 가림, 하이픈 전화번호 꼴은 남김.

### R1.2a 번호 출처와 자동 진행(감사 C1·M1)

- 서버 `IntakeResult.phoneSource: "text" | "history" | null`(`server/src/domain/types.ts:250`), 결정은 글 속 번호 → 이름이 있으면 지난 통화 기록(`server/src/services/callService.ts:510-515`).
- 앱 `PhoneSource { text, history, previousCall, search }`(`packages/kolbi_core/lib/src/models/intake_models.dart:9-21`), 읽기는 `PhoneSource.values.where(...).firstOrNull`(`:213-215`)이라 모르는 값은 null.
- `autoDialReady`(`packages/kolbi_core/lib/src/autopilot/autopilot.dart:71-88`)는 AI 해석(또는 연습 서버의 규칙 해석)이고 번호 출처가 `text`·`history`일 때만 참. 화면은 그때 카운트다운을 연다(`app/lib/features/assistant/assistant_screen.dart:1229` 근처), 번호가 없으면 장소 후보 카드를 `autoPick: callStartMode == auto`로 연다(`:1250` 근처, `place_candidates_card.dart:137-170`).
- 그래서 첨부에서 읽은 가게 이름이 지난 통화 기록과 맞거나 장소 자동 고르기가 되면, 번호 출처 표지만으로는 자동 진행을 막지 못한다 → REQ-021의 화면 상태 관문.

### R1.2b 모델 라우터(감사 M2)

- `ModelRouter.run(task, { system, user, maxTokens }, schema)`은 단계의 `TextModel.completeJson`만 부른다(`server/src/brain/models/router.ts:29-55`). `TASK_TIMEOUTS: Record<ModelTask, …>`(`routes.ts:7`). `lookup`은 `MODEL_TASKS`에 정리 단계로 들어 있고 검색은 `LookupService`(`server/src/brain/models/lookupService.ts:58`)가 자기 예산으로 따로 돈다. 비전은 이 선례대로 `VisionService`로 따로 둔다(design §4.2).

### R1.3 해석(INTENT-001 결과)

- `server/src/domain/intent.ts`: `INTENTS` 10개, `PENDING_CARDS = ["confirm","countdown","placeChoice","nameForm","reminderForm","none"]`(`:22`), 맥락 검사는 필드별(`:89`).
- 앱 갈래 `app/lib/features/assistant/intent_router.dart`, 맥락 만들기 `packages/kolbi_core/lib/src/chat/chat_context.dart` `intakeContextFor`.
- `IntakeBody.text`는 1~1000자(`server/src/http/schemas.ts:36-39`).
- INTENT-001 design §8: "통화 중 문장은 SRV-002가 같은 `/v1/intake` 맥락 필드로 지시·승인 답 분류를 더한다", "첨부 읽기 결과는 `history`의 한 줄 요약으로".

### R1.4 첨부

- 기기 저장만: `app/lib/core/chat/attachment_files.dart`("Nothing here reaches the server"), 규칙 `packages/kolbi_core/lib/src/chat/chat_attachments.dart`(보내기 10개·200MB, 폴더 500MB, 그림 확장자에 heic·heif·bmp 포함).
- 안내 문구 `kAttachmentNotice = 'AI는 아직 첨부를 읽지 못해요'`(`packages/kolbi_ui/lib/src/widgets/chat_attachments.dart:11`).
- 앱 의존에 이미 `image_picker 1.2.4`, `file_picker 13.4.1`, `path_provider 2.1.6`이 있다(`app/pubspec.yaml`). 사진첩·카메라는 고를 때 이미 `maxWidth: 2048`·`maxHeight: 2048`·`imageQuality: 85`로 줄인다(`app/lib/features/assistant/attachments/attachment_picker.dart:109-136`). 파일 선택기로 고른 그림은 줄이지 않는다.
- 기기 저장 가리기 `maskForStorage`는 전화번호 꼴을 남긴다(`packages/kolbi_core/lib/src/chat/chat_retention.dart:76-78`, `isPhoneToken`). 그래서 `attachmentReading` 저장 때 번호를 따로 가린다(REQ-019).
- "내 정보" 화면: `app/lib/features/me/me_screen.dart`.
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
4. (줄이기 자체는 코드에 이미 있음, R1.4.) 남은 확인: `image_picker`가 줄인 결과를 iOS에서 JPEG로 내는지(HEIC가 그대로 오면 그 항목은 "이 형식은 아직 읽지 못해요"). 계획은 앞 바이트 판정으로 거르므로 답이 어느 쪽이든 안전하다. run 중 실기기에서 보고 progress에 적는다.
5. Fastify 5의 경로별 `bodyLimit` 옵션(전역 64KB를 이 경로만 넘김).
6. **답함(감사 m8)**: `DIGIT_CHAIN = /\d(?:[ -]?\d)*/g`(`approvalComment.ts:9`)가 하이픈을 이어 `900101-1234567`을 한 묶음으로 잡고, `PHONE_TOKEN = /^0\d{1,2}-\d{3,4}-\d{4}$/`(`:11`)은 0으로 시작하고 하이픈이 둘이어야 하므로 이 토큰은 예외가 아니다. 숫자 13자리라 가려진다. 시험 한 줄(AC-001b)로만 고정한다.
7. 제공자들의 API 입력 보관 정책(악용 감시 보관 기간 등). 동의 문구의 "우리 서버에는 남기지 않아요"는 우리 서버만 말한다. plan §A.3-6에서 확인한다.
8. `gpt-4.1-mini`·`gpt-realtime`의 종료 예정(INTENT-001 sync에서 `gpt-4.1-mini`가 Deprecated 표시로 적힘). plan §A.3-7에서 확인하고, 대체 후보는 `anthropic:claude-haiku-4-5-20251001`(R2.4의 비전·PDF 지원 모델 목록에 있음).
9. 그림 한 장(2048px, `detail: high`)의 실제 토큰·비용 — 소유자 `--live --task vision` 사용량으로 재어 progress에 적음.

## R8. run 첫 확인 결과(2026-12-04, plan §A.3)

| 항목 | 결과 | 출처 |
|---|---|---|
| R7-1 Realtime `conversation.item.create` | 항목만 더하고 응답은 만들지 않는다. 문서: "After adding the user message to the conversation, send the `response.create` event to initiate a response from the model." 음성 VAD 켜짐이면 상대 말이 끝날 때 저절로 응답하므로, 더한 `system` 항목은 다음 차례 응답에 반영된다고 본다. 말 도중 `system` 항목의 반영은 문서에 예시가 없음 → OD-4 (A) 그대로(`response.create` 보내지 않음), 실제 반영은 소유자 KAT 통화(plan §D.1-3) | https://developers.openai.com/api/docs/guides/realtime-conversations |
| R7-2 Chat Completions 그림·PDF 꼴 | 확인됨. 그림 `{ "type": "image_url", "image_url": { "url": "<URL 또는 base64>", "detail": "auto|low|high|original" } }`, 파일 `{ "type": "file", "file": { "file_data", "file_id", "filename" } }`. `url`에 `data:<mime>;base64,` 데이터 URL을 쓴다(images-vision 안내의 데이터 URL 꼴). Responses API로 바꾸지 않음 | https://developers.openai.com/api/reference/resources/chat/subresources/completions/methods/create |
| R7-3 Gemini `generateContent` 인라인 | 확인 못 함. 문서 예시는 Interactions API(`/v1beta/interactions`, `type: document`, 파일당 50MB)뿐이고 `generateContent`·`inline_data`는 없음 → OD-10 (A) 대체안: 비전 경로에서 `gemini:` 항목은 경고하고 뺀다 | https://aistudio.google.com/docs/document-processing |
| R7-5 Fastify 5 경로별 `bodyLimit` | 확인됨. 경로 옵션 `bodyLimit`: "prevents the default JSON body parser from parsing request bodies larger than this number of bytes." 전역 값을 경로에서 덮음 | https://fastify.dev/docs/latest/Reference/Routes/ |
| R7-7 제공자 입력 보관 | OpenAI: 학습에 쓰지 않음, 악용 감시 기록 최대 30일("retained for up to 30 days"), 그림·파일은 CSAM 검사. Anthropic: 상용 API 입력·출력은 30일 안에 지움(Files API·ZDR·정책 집행 예외). 동의 문구 "우리 서버에는 남기지 않아요"는 우리 서버만 말하므로 사실과 맞음 → blocker 아님. 문구에 제공자 쪽 보관(최대 30일)을 더할지는 소유자 웹 검토에서 볼 것 | https://developers.openai.com/api/docs/guides/your-data , https://privacy.claude.com/en/articles/7996866-how-long-do-you-store-my-organization-s-data |
| R7-8 모델 종료 예정 | `gpt-4.1-mini`: Deprecated, 종료 2027-01-14, 대체 `gpt-6-luna`. `gpt-realtime`: Deprecated, 종료 2027-01-20, 대체 `gpt-realtime-2.1`. 비전 기본 `openai:${OPENAI_MODEL}`은 그대로 두고(계획), `AI_ROUTE_VISION` 대체 후보는 `anthropic:claude-haiku-4-5-20251001`(R2.4). 종료 전 기본 모델 교체는 소유자 결정(이 SPEC 밖) | https://developers.openai.com/api/docs/deprecations |
| R7-4 `image_picker` iOS 출력 | 실기기 없음 → 확인 못 함. 앞 바이트 판정으로 HEIC는 이유 줄로 빠지므로 안전(계획 그대로) | — |

### R8.1 종료 예정 모델 교체(2026-12-05, 소유자 결정)

| 항목 | 결과 | 출처 |
|---|---|---|
| 종료 일정과 대체 모델 | `gpt-5-nano` 종료 2026-12-11 → `gpt-6-luna`. `gpt-4.1-mini` 종료 2027-01-14 → `gpt-6-luna`. `gpt-realtime` 종료 2027-01-20 → `gpt-realtime-2.1`(mini는 `gpt-realtime-2.1-mini`) | https://developers.openai.com/api/docs/deprecations |
| `gpt-6-luna` 지원 범위 | Chat Completions·Responses·Batch 지원, Realtime 미지원. 입력 텍스트·이미지, 출력 텍스트. PDF·파일 입력은 모달리티 목록에 없음. 기능: 스트리밍, structured outputs, function calling, web search, 이미지 입력. JSON mode는 언급 없음. `reasoning.effort`는 none/low/medium(기본)/high/xhigh/max(`minimal` 없음). "Chat Completions supports function calling only with `reasoning_effort` set to `none`" — 우리 Chat Completions 호출은 함수 호출을 쓰지 않으므로 해당 없음 | https://developers.openai.com/api/docs/models/gpt-6-luna |
| Chat Completions `reasoning_effort` | 확인됨. 파라미터 이름 `reasoning_effort`, 값 `none`·`minimal`·`low`·`medium`·`high`·`xhigh`·`max`, 기본 `medium`, "Not all reasoning models support every value." Responses API는 `reasoning: { effort }`(지금 `search.ts`가 쓰는 꼴) | https://developers.openai.com/api/reference/resources/chat/subresources/completions/methods/create |
| `gpt-6-luna`에서 `response_format: json_object` | **확인 필요.** API 참조는 `json_object`를 "older JSON mode"로 설명하고 막는 모델을 적지 않음. structured outputs 안내의 JSON mode 지원 표는 "`gpt-3.5-turbo`, `gpt-4-*`, `gpt-4o-*`, and compatible GPT-5 models"까지만 적고 GPT-6은 없음. 모델 페이지는 structured outputs만 적음 → 소유자 `--live` 평가(intake·entities·relevance·summarize·intent·vision)로 판정. 400이 나면 해당 단계는 `http_status`로 실패하고 다음 제공자로 넘어감(경로에 다음 제공자가 있을 때) | https://developers.openai.com/api/reference/resources/chat/subresources/completions/methods/create , https://developers.openai.com/api/docs/guides/structured-outputs |
| PDF 입력 | PDF 안내는 Chat Completions가 `file` 부분으로 PDF만 받고, 글과 쪽 그림을 함께 읽으려면 "a model that accepts image inputs"가 필요하다고만 적음(모델 이름 없음). `gpt-6-luna`는 이미지 입력을 받지만 모달리티 목록에 PDF가 없으므로 **확인 필요** → `--live --task vision`. 거절(4xx)되면 `VisionService`가 실패 종류만 남기고 다음 제공자(Anthropic)로 넘김 — 시험으로 고정(`vision.test.ts` "refuses a PDF") | https://developers.openai.com/api/docs/guides/pdf-files |
| `gpt-realtime-2.1` | Realtime(`v1/realtime`)만 지원. 입력 text·audio·image, 출력 text·audio. function calling 지원. 추론 모델("supports configurable reasoning effort"), 값·기본값은 모델 페이지에 없음 | https://developers.openai.com/api/docs/models/gpt-realtime-2.1 |
| Realtime 세션 설정이 2.1에서 그대로 되는지 | 확인됨(문서 기준). 대화 안내의 `session.update` 예시가 `type: "realtime"`, `model: "gpt-realtime-2.1"`, `output_modalities: ["audio"]`, `voice: "marin"`을 씀. 클라이언트 이벤트 참조: `audio.input.format`에 `audio/pcmu`(G.711 μ-law), `transcription.model`에 `gpt-4o-mini-transcribe`, `language` ISO-639-1, `turn_detection` `server_vad`(기본), 목소리 `marin`, 세션 `tools`·`tool_choice: "auto"` 모두 있음. 모델 목록에 `gpt-realtime-2.1`·`gpt-realtime-2.1-mini`. `reasoning.effort`(minimal~xhigh, 기본 `low`)는 추론 Realtime 모델용으로 적혀 있으나 2.1에 대한 명시는 없음 → 보내지 않음(문서 기본 `low`). 다리 코드는 바꾸지 않음. 실제 음성 품질·지연·도구 호출은 **KAT 실제 통화로 확인** | https://developers.openai.com/api/docs/guides/realtime-conversations , https://developers.openai.com/api/reference/resources/realtime/client-events |

정한 것:

- 기본값: `OPENAI_MODEL` `gpt-6-luna`, `OPENAI_REALTIME_MODEL` `gpt-realtime-2.1`, lookup 고정 기본(`LOOKUP_DEFAULT_MODEL`) `gpt-6-luna`. 비전 기본은 계속 `openai:${OPENAI_MODEL}`.
- 추론 노력: 기준은 `server/src/brain/models/reasoning.ts` 한 곳. 이름이 `gpt-5`·`gpt-6`·`o`+숫자로 시작하고 `-chat`이 없으면 추론 모델. 추론 모델에만 Chat Completions `reasoning_effort`, Responses `reasoning: { effort }`를 보냄. 기본 `low`(gpt-6-luna와 gpt-5 계열 모두 받는 값, 해석 첫 시도 9초 예산, lookup은 web_search에 minimal보다 높은 값이 필요 — R8.1 INTENT-001). `OPENAI_REASONING_EFFORT`로 덮음(허용 값 검증, 틀리면 키 이름과 허용 값만 적고 기동 멈춤). `gpt-4.1-mini` 같은 비추론 모델에는 보내지 않음.
- 지연: `low`에서도 추론 토큰이 생겨 `gpt-4.1-mini`보다 느릴 수 있음. 해석은 단일 제공자일 때 15초, 여러 제공자일 때 첫 시도 9초 — `--live --task intake`의 p50/p95로 확인하고, 넘치면 `OPENAI_REASONING_EFFORT=none`(gpt-6-luna만 받음)이나 `AI_ROUTE_INTAKE`로 조정.
