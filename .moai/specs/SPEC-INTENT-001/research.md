# SPEC-INTENT-001 조사 기록

판 0.1.2(2026-12-03, 계획 감사 2회차 조건 반영). base `98ea493`(`origin/feat/SPEC-CHAT-003` 끝). 코드 주장은 이 작업 트리에서 grep으로 확인했다. 웹 문서는 2026-12-03에 공식 페이지를 직접 읽었다.

## R1. 코드에서 확인한 지금 상태

### R1.1 서버 해석은 전화 초안만 만든다

- `server/src/brain/prompts.ts:113` `INTAKE_SYSTEM_PROMPT`의 첫 줄: "You turn a user's one-line request into a draft for a phone call an AI assistant will make for them."
- `server/src/brain/aiBrain.ts:101` `IntakeSchema`에 목적 필드가 없다. `:176`에서 `this.router.run("intake", …, IntakeSchema)`로 한 번 부른다.
- `server/src/brain/models/types.ts:2` `MODEL_TASKS = ["intake", "plan", "summarize", "entities", "relevance"]`. 작업별 경로는 `server/src/config.ts:41-45`의 `AI_ROUTE_*`와 `server/src/brain/models/routes.ts`(비면 `openai:${defaultModel}`).
- 제공자 호출: `openaiText.ts`는 `chat/completions` + `response_format: json_object`(`:61`, `:72`), `anthropicText.ts`는 `POST /v1/messages`(`:24`), `geminiText.ts`는 `generateContent`(`:22`). 웹 검색 도구를 쓰는 호출은 아직 없다. OpenAI 웹 검색은 Responses API에만 있으므로 새 호출 꼴이 필요하다.

### R1.2 규칙 해석기

- `server/src/brain/heuristicBrain.ts:56`이 문장을 목표로 삼아 `source: "heuristic"`인 전화 초안을 늘 돌려준다. AI 키가 없으면 이 경로다(`server/src/container.ts:62`, AI 작업 경로가 하나도 없으면 `AiBrain` 없음).
- 앱 확인 카드의 "AI 없이 간단히 정리했어요. 내용을 확인해 주세요."(`app/lib/features/calls/presentation/chat/confirm_card.dart:433`)가 이 결과다. 소유자가 본 화면이 이것이다.

### R1.3 대화 화면의 갈래

`app/lib/features/assistant/assistant_screen.dart`: `:707` `chatCommandFor` → `:743` `reminderDraftFor` → `:760` `_intake` 호출(정의 `:764`) 순서. 모델 호출 실패 때는 `server/src/brain/aiBrain.ts:177`이 규칙 해석기로 떨어진다(키 있는 서버에서도 `heuristic` 결과가 나옴, REQ-022의 `fallback` 구분 근거). 규칙 해석기는 가린 글을 받는다(`server/src/services/callService.ts:499-503`, 자리표시 `PHONE_PLACEHOLDER = "[전화번호]"`, `server/src/domain/intake.ts:5`). 앱 요청 제한 시간은 모든 요청에 20초 고정이다(`packages/kolbi_core/lib/src/network/api_client.dart:41`). `_intake` 결과는 자동 진행·장소 후보·확인 카드 가운데 하나로만 끝난다. 알아보기·답하기 경로는 앱·서버 어디에도 없다(`grep -rn "lookup" server/src`는 멱등 키 찾기 주석 둘뿐).

### R1.4 지울·남길 낱말 규칙

- `packages/kolbi_core/lib/src/chat/chat_commands.dart`(297줄): `:74` `chatCancelWords`, `:85` `_edit`, `:86` `_start`, `:87` `_save`, `:88` `_filler`, `:89` `_approval`, `:90` `_hangUp`, `:91` `_trust`, `:94` `chatPoliteTails`, `:96-107` 순서·이름 꼬리, `:178-240` 판정.
- `packages/kolbi_core/lib/src/routines/reminder_intent.dart:91` `reminderDraftFor`.
- `packages/kolbi_core/lib/src/chat/chat_approval.dart:132` `chatApprovalCommandFor`, `:182` `spokenApproveGate`(12 §1.2 표의 `:179`는 3줄 어긋남, 이번 개정에서 고치지 않음).
- 시험: `packages/kolbi_core/test/chat_commands_test.dart`, `chat_rules_frozen_test.dart`, `reminder_intent_test.dart`, `chat_approval_rules_test.dart`.

### R1.5 쓸 수 있는 것(다시 만들지 않음)

- 가리기 `maskPhoneNumbers`(`server/src/domain/intake.ts:31`), 사용자가 쓴 번호 `findPhoneNumberInText`(`:44`), 번호 꼴 검사 `checkTargetNumber`(`server/src/domain/phone.ts:57`).
- 반복 일정 검사 `RoutineScheduleBody`(`server/src/routines/schedule.ts`, `server/src/http/schemas.ts`).
- 앱: `showTaskInChat`(`app/lib/shell/chat_tab.dart`), `openPlaceInMap`(`app/lib/shell/connections.dart`), `startCallFromChat`(`chat_call_start.dart:21`), `sanitizeForStorage`(`packages/kolbi_core/lib/src/chat/conversation_store.dart`), 대화 기록 종류(`chat_entries.dart`, `kind` 문자열, 모르는 종류는 null로 건너뜀 `:43`).
- 기능 목록: `server/src/http/app.ts:208` `features`, 앱 `call_models.dart:665` `features`와 `has()`.
- 평가: `server/src/brain/models/eval.ts:16` `EVAL_TASKS = ["intake", "entities", "relevance", "approval", "summarize"]`, 기대값 `server/eval/fixtures/*.jsonl`(`intake.jsonl` 19행), 기록 `server/eval/recorded/synthetic/`.

## R2. 제공자 웹 검색 공식 문서(2026-12-03 확인)

### R2.1 OpenAI — Responses API `web_search`

출처: https://developers.openai.com/api/docs/guides/tools-web-search (platform.openai.com 주소에서 넘어감), 가격 https://developers.openai.com/api/docs/pricing

- 도구 이름 `"type": "web_search"`. `web_search_preview`는 옛 통합용으로 남음. Chat Completions는 도구가 아니라 검색 전용 모델을 씀.
- `tool_choice: "auto"`면 검색은 선택, `"required"`면 반드시 검색.
- `user_location`: `"type": "approximate"`와 선택 `country`(ISO 두 글자)·`timezone`(IANA)·`city`·`region`.
- `filters.allowed_domains`/`blocked_domains`(각 100개까지, Responses + `web_search`만).
- 인용: 응답의 `message.content[0].annotations`에 `url_citation`(`start_index`·`end_index`·`url`·`title`). 본 출처 전체는 `include: ["web_search_call.action.sources"]`.
- 표시 요구: 웹 결과나 그 정보를 보일 때 인라인 인용을 "눈에 띄는 누를 수 있는 링크"로 보여야 함.
- 가격(가격 페이지): "Web search (incl. images)" $10.00 / 1k calls + 검색 글 토큰은 모델 단가. 미리 보기 도구(추론 모델 아닌 것)는 $25.00 / 1k calls. 어느 행이 Responses API에 해당하는지는 페이지가 밝히지 않음.

### R2.2 Anthropic — Messages API `web_search` 서버 도구

출처: https://platform.claude.com/docs/en/agents-and-tools/tool-use/web-search-tool (docs.claude.com에서 넘어감), 인용과 구조화 출력 https://platform.claude.com/docs/en/build-with-claude/citations

- 도구 판 셋: `web_search_20250305`(기본), `web_search_20260209`(동적 거르기), `web_search_20260318`(응답 포함 조절). 요청 꼴 `{ "type": "web_search_20250305", "name": "web_search", "max_uses": 5 }`.
- `20260209` 이후 판은 동적 거르기 때문에 기본 설정으로는 Legacy ZDR·HIPAA 대상이 아님(`allowed_callers: ["direct"]`로 끔). 이 SPEC은 기본판 `web_search_20250305`를 쓴다.
- `max_uses`: 한 턴의 검색 수 제한, 실패한 검색도 셈, 넘으면 `max_uses_exceeded` 오류 결과.
- `allowed_domains`·`blocked_domains`(둘 중 하나만), `user_location`(`type: approximate`, `city`·`region`·`country`·`timezone` 중 하나 이상).
- 인용은 늘 켜짐. 글 블록의 `citations[]`가 `web_search_result_location`(`url`·`title`·`encrypted_index`·`cited_text` 150자까지).
- 표시 요구: 최종 사용자에게 API 출력을 바로 보일 때 원 출처 인용을 포함해야 함. 가공·결합해 보일 때는 법무 검토에 따라 적절히 표시.
- 오류는 200 응답 안의 `web_search_tool_result_error`(`too_many_requests`·`invalid_tool_input`·`max_uses_exceeded`·`query_too_long`·`request_too_large`·`unavailable`). 긴 검색은 `stop_reason: "pause_turn"`.
- 가격: 검색 1,000회에 $10 + 토큰. 오류 난 검색은 청구 안 함. 사용량 `usage.server_tool_use.web_search_requests`.
- 인용 문서: "Citations and structured outputs are incompatible … the API returns a 400 error"(문서·`search_result` 블록 인용 기준으로 적힘). 웹 검색 인용은 늘 켜지므로 같은 제약으로 보고 설계(OD-4 (A))했다. 웹 검색 + `output_config.format` 조합을 문서가 직접 말하지는 않음.

### R2.3 Google — Gemini `google_search`(검색 근거)

출처: https://aistudio.google.com/docs/google-search (ai.google.dev에서 넘어감), 구조화 출력 https://aistudio.google.com/docs/structured-output

- 도구 이름 `google_search`(`tools=[{"type": "google_search"}]`), 옛 모델은 `google_search_retrieval`.
- 문서 예시는 Interactions API(`POST /v1beta/interactions`). 응답에 `google_search_call`(검색어), `google_search_result`의 `search_suggestions`(HTML 조각), 글 `annotations`의 `url_citation`(`url`·`title`·`start_index`·`end_index`). Generate Content API의 `groundingMetadata`는 `webSearchQueries`만 언급되고 `groundingChunks`·`groundingSupports`는 이 페이지에 없음.
- 표시 요구: `search_suggestions`를 화면에 그려야 하며 세부는 이용 약관.
- 가격: Gemini 3 이상은 모델이 실행한 검색어마다 청구, 한 달 5,000회 무료 후 1,000회에 $14. 인용되지 않은 검색어도 셈. 유료 등급 기본 한도 하루 1,500회(프로젝트).
- 구조화 출력 + 내장 도구(`google_search` 포함) 결합은 Gemini 4·3 계열의 미리 보기 기능.

### R2.5 Node.js 연결 끊김 감지(2026-12-03 확인)

출처: https://nodejs.org/api/http.html

- `http.IncomingMessage`의 `'close'`: "Emitted when the request has been completed." 변경 기록 v16.0.0: "The close event is now emitted when the request has been completed and not when the underlying socket is closed." 그러므로 요청 쪽 `close`로는 클라이언트가 응답 전에 끊었는지 알 수 없다(본문을 다 읽으면 늘 나옴).
- `http.ServerResponse`의 `'close'`: "Indicates that the response is completed, or its underlying connection was terminated prematurely (before the response completion)."
- `response.writableFinished`: "Is `true` if all data has been flushed to the underlying system, immediately before the `'finish'` event is emitted."
- 결론: 응답 쪽 `close`에서 `writableFinished`가 거짓이면 응답을 다 쓰기 전에 연결이 끊긴 것이다(design §3.2-2b). Fastify의 `reply.raw`가 이 `ServerResponse`다.
- 끊긴 제공자 호출: fetch를 `AbortSignal`로 끊으면 응답 본문이 오지 않아 사용량(`usage.server_tool_use.web_search_requests`, OpenAI `web_search_call` 항목)을 받을 수 없다. Anthropic 문서는 "A web search that fails with an error is not billed"라고만 적어, 우리가 끊은 호출에서 이미 돈 검색은 청구될 수 있다고 본다(R2.2).

### R2.4 정리

| 항목 | OpenAI | Anthropic | Gemini |
|---|---|---|---|
| 도구 | `web_search`(Responses) | `web_search_20250305` 등 | `google_search` |
| 지금 서버 호출과 같은가 | 아님(지금은 `chat/completions`) | 같은 `/v1/messages` | 문서는 Interactions, 서버는 `generateContent`(미확인) |
| 인용 | `url_citation` 주석 | `web_search_result_location` | `url_citation` 주석 |
| 검색 수 제한 | 지시문과 결과 검사(문서에 `max_uses` 같은 값 없음) | `max_uses` | 문서에 없음 |
| 위치 | `user_location` | `user_location` | 문서에 없음 |
| 표시 요구 | 누를 수 있는 인라인 링크 | 원 출처 인용 | 검색 추천 HTML |
| 단가(1,000회) | $10 + 검색 글 토큰 | $10 + 토큰 | $14(월 5,000 무료) |

## R3. 소유자 지적과 결정

spec §1.1·§1.3의 원문 그대로. 12 §1.2(2026-12-01) AI 우선 원칙이 이미 `chatCommandFor`·`chatApprovalCommandFor`·`reminderDraftFor`를 SRV-002 대상으로 정했고, 2026-12-03 결정으로 앞 둘 가운데 대화 명령과 알림이 이 SPEC으로 왔다. 승인 중 문장은 OD-1.

## R4. 안전 근거

- F-WEB-06(12 §2.15 AGENT-001): 페이지·메일 글은 데이터로만. 이 SPEC은 짧은 알아보기에 같은 원칙을 미리 적용한다(REQ-020).
- 12 §4 R-4: 카카오 결과 저장 금지. OD-3 (A)가 카카오를 답에 섞지 않는 이유 가운데 하나.
- 개인 정보(0.1.1 고침): 목적 판단 호출은 지금 해석보다 **더 많이** 내보낸다. 지금은 이번 문장 하나지만, 새로는 지난 말풍선 6개(사람 이름이 들 수 있음), 업무 목록의 상대 이름·상태·시각, 카드의 후보 이름이 함께 나간다. 받는 곳은 지금 해석과 같은 제공자·경로이고 번호·카드 번호는 가리지만, 원칙이 넓어지는 것은 사실이다(소유자 결정 2026-12-01 "가린 문장만 서버로"의 범위를 지난 말까지 넓힘). 그래서 맥락은 말풍선 글로 한정하고(결과 블록·통화 글·요약 제외), 검색 호출에는 맥락을 보내지 않는다. 검색 호출은 가린 `query` 한 문장과 나라·시간대뿐이므로 지금 해석보다 적게 내보낸다(design §2.5). 검색 제공자가 해석 제공자와 다르면(경로 설정에 따라) 나가는 회사가 하나 늘 수 있다.

## R5. 바뀌는 시험의 크기

`chat_commands_test.dart`·`chat_rules_frozen_test.dart`가 지우는 낱말 집합을 직접 본다. 대화 화면 시험 가운데 "명령 → 카드 동작" 갈래를 기대하는 것은 M3에서 grep으로 세어 progress에 적는다(plan §A.3-4).

## R6. 범위를 정하며 본 다른 길

- 서버 원격 브라우저로 페이지를 열어 읽기: WEB-001(소유자 결정, 그대로).
- 카카오 장소 검색과 합치기: OD-3.
- 해석과 알아보기를 한 경로로: OD-2 (B)·(C).

## R7. 확인하지 못한 것

1. `OPENAI_MODEL` 기본값 `gpt-4.1-mini`가 Responses `web_search`를 받는지(문서 예시 모델은 다른 이름). run 첫 확인(plan §A.3-3).
2. OpenAI 가격 페이지의 어느 행이 Responses `web_search`에 해당하는지.
3. Gemini `generateContent`에서 `google_search`와 근거 메타데이터를 지금도 쓰는지(문서는 Interactions API 기준). OD-10 (A)면 이번에 필요 없음.
4. 한국 지역(동네 치과·병원) 결과 품질과 번호 정확도. `--live` 평가로 소유자가 봄(OD-6).
5. 세 제공자 표시 약관의 세부(Gemini 이용 약관, Anthropic의 "가공해 보일 때" 기준). 출시 전 소유자 확인(I-11).
6. Anthropic 웹 검색 인용과 `output_config.format`을 함께 쓸 때의 동작(문서는 문서 인용 기준으로만 금지를 적음).
7. 검색 1회의 결과가 몇 토큰으로 청구되는지(두 문서 모두 토큰으로 청구한다고만 적음). 소유자 `--live`의 `usage`로 잰다(OD-6).
8. `package:http` `^1.6.0`에서 진행 중 요청을 끊는 가장 단순한 방법(plan §A.3-5). 끊지 못하면 [그만 찾기]는 결과만 버리고 서버는 끝까지 검색한다(한도는 시작한 수로 세므로 같음).
10. 끊긴 호출에서 제공자가 실제로 청구한 검색 수. 서버는 받을 수 없으므로 3으로 추정해 기록하고, 실제 값은 소유자가 제공자 콘솔로만 본다(spec I-12).
9. 실제 모델이 소유자 두 문장을 어떻게 읽는지. 병합 전 소유자 `--live --task intent`(plan §D.1)로만 알 수 있다.

## R8. run 첫 확인(2026-12-03, plan §A.3)

### R8.1 알아보기 기본 모델(OD-6 (A))

| 모델 | 문서 | Responses `web_search` | 단가(입력/출력, 1M 토큰) | 상태 |
|---|---|---|---|---|
| `gpt-5-nano` | https://developers.openai.com/api/docs/models/gpt-5-nano | 지원(도구 목록: function_calling, web_search, file_search, code_interpreter, mcp) | $0.05 / $0.40 | Deprecated(GPT-6 Luna 권장) |
| `gpt-4.1-mini` | https://developers.openai.com/api/docs/models/gpt-4.1-mini | 지원 | $0.40 / $1.60 | Deprecated |
| `gpt-4.1-nano` | https://developers.openai.com/api/docs/models/gpt-4.1-nano | 지원 안 함(도구 목록에 web_search 없음) | $0.10 / — | Shut down |

- 단가 표: https://developers.openai.com/api/docs/pricing. 표준 글 모델 가운데 입력 단가가 가장 낮은 것이 `gpt-5-nano`($0.05)이고, 웹 검색 지원이 모델 문서로 확인된다. 그러므로 **기본 모델은 `gpt-5-nano`**(`AI_ROUTE_LOOKUP`이 비면 `openai:gpt-5-nano`). `gpt-4.1-mini`는 지원되지만 더 비싸다.
- 웹 검색 가격: "$10.00 / 1k calls + Search content tokens billed at model rates"(`gpt-4o-mini`·`gpt-4.1-mini`만 검색 글을 호출당 입력 8,000토큰 고정으로 셈). `gpt-5-nano`는 검색 글을 모델 단가로 셈.
- 웹 검색 안내 문서(https://developers.openai.com/api/docs/guides/tools-web-search): "For models still using `gpt-5`, web search requires reasoning effort above `minimal`." 그러므로 `gpt-5` 계열 이름이면 Responses 요청에 `reasoning: { effort: "low" }`를 싣는다.
- 남은 위험: 두 모델 모두 Deprecated. 종료 일정은 모델 문서에 없었다. 종료되면 `AI_ROUTE_LOOKUP`으로 바꾼다(소유자).

### R8.2 요청·응답 꼴(문서 다시 읽음, R2와 같음)

- OpenAI Responses: 요청 `{ model, tools: [{ type: "web_search", user_location: { type: "approximate", country, timezone } }], input }`. 출력 `output[]`에 `{ type: "web_search_call", status, action: { type: "search", query } }`와 `{ type: "message", content: [{ type: "output_text", text, annotations: [{ type: "url_citation", start_index, end_index, url, title }] }] }`. 검색 수는 `web_search_call` 항목 수로 센다(`action.type == "search"`). 문서 예시 모델은 `gpt-6.2-astra`.
- Anthropic: 도구 `{ type: "web_search_20250305", name: "web_search", max_uses, user_location: { type: "approximate", country, timezone } }`. 응답 `content[]`에 `server_tool_use`, `web_search_tool_result`(오류면 `content`가 `{ type: "web_search_tool_result_error", error_code }`), 글 블록 `citations[]`의 `web_search_result_location`(`url`·`title`·`encrypted_index`·`cited_text`), `usage.server_tool_use.web_search_requests`, `stop_reason`(`end_turn`·`pause_turn`). `pause_turn`은 받은 assistant 메시지를 그대로 다시 보내 이어 감. 문서 헤더 예시 `anthropic-version: 2026-10-21`(서버 `anthropicText.ts`가 보내는 판은 바꾸지 않음).

### R8.3 앱 요청 끊기

- `package:http` 1.6.0(`pubspec.lock`)에 `AbortableRequest`(`abortTrigger: Future<void>`)가 있고(`lib/src/abortable.dart`), IO·브라우저 클라이언트 모두 지원. 그러므로 [그만 찾기]는 실제로 요청을 끊고, 서버는 `reply.raw` `close` + `!writableFinished`로 이를 감지한다(plan §A.3-5 첫 길).

### R8.4 기준선(이 작업 트리, HEAD 0fd65b1)

| 명령 | 결과 |
|---|---|
| `npm --prefix server test` | 43 files, 823 passed |
| `npm --prefix server run eval -- --offline` | 통과(intake 17/19 callAt=2 기존 그대로, entities 10/10, relevance 10/10, approval 13/13, summarize 13/13) |
| `cd packages/kolbi_core && dart test` | +446 All tests passed |
| `cd packages/kolbi_ui && flutter test` | +95 All tests passed |
| `cd app && flutter test` | +694 All tests passed |

원문: `.moai/state/verify/SPEC-INTENT-001/baseline/`.

### R8.5 호출 곳(§A.3-4)

`chatCommandFor`·`reminderDraftFor`·`chatApprovalCommandFor`를 부르는 앱 코드는 `app/lib/features/assistant/assistant_screen.dart`(`:478` 승인, `:707` 명령, `:743` 알림)뿐이다.
