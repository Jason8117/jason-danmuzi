# SPEC-MEM-001 조사 기록

기준: 브랜치 `feat/SPEC-MEM-001`, main `6c0f1b1`. 줄 번호는 모두 이 커밋 기준이다. 조사는 파일을 읽어서만 했고 시험·평가·서버 실행은 하지 않았다(§9).

## 1. 재현 사례가 실패한 길

소유자가 시뮬레이터에서 "젠틀몬스터 선글라스 가격 비교" 할 일을 마친 뒤 "최저가 세일로 찾아줘"라고 하자, 할 일이 "최저가 세일"만 검색하고 "어떤 상품이나 브랜드인지 정보가 없어" 실패했다. 코드로 따라가 보면 실패는 세 곳이 겹친 결과다.

1. **요청 분류는 앞 대화를 보지만, 앞 할 일의 결과는 보지 못한다.** 앱은 `intakeContextFor`(`packages/kolbi_core/lib/src/chat/chat_context.dart:134`)로 `history`를 만들고 `:152`에서 보낸다. `history`는 `_historyOf`(`:201-213`)가 만든 사용자 말·비서 말·첨부 줄·메일 줄뿐이다. 할 일 결과(`ChatRun`, `chat_entries.dart:181`, 결과 요약 `resultSummary`를 가짐)와 찾기 결과(`LookupAnswer`, `:506`)는 `history`에 들어가지 않는다. 앞 문장 "젠틀몬스터 선글라스 가격 비교해 줘"는 사용자 말로 6개 창 안에 남아 있었을 가능성이 높아 분류는 `task`가 될 수 있었지만, 무엇을 찾았는지(상품·가격·출처)는 모델이 보지 못한다.
2. **할 일에는 방금 문장만 간다.** `RunRoute` 분기(`app/lib/features/assistant/assistant_screen.dart:1446-1448`)는 `startRun(ref, chat, text)`를 부르고, `startRun`(`app/lib/features/assistant/runs/chat_runs.dart:126-143`)은 `create(text, CallLanguage.ko)`만 보낸다. `RunRoute` 주석(`intent_router.dart:141`)도 "the same sentence goes to `POST /v1/runs`"다.
3. **서버의 실행은 그 문장만 받는다.** `POST /v1/runs`(`server/src/http/app.ts:614-627`)의 본문은 `CreateRunBody`(`server/src/http/schemas.ts:186-192`: `text` 1~500자, `language`)뿐이다. 실행은 `request: maskRecordText(masked, 500)`(`server/src/agent/runService.ts:335`)로 저장되고, 계획은 `this.planner.plan({ request: run.request, ... })`(`:627`)로 그 글만 본다. `PlanRequest`(`server/src/agent/planner.ts:7-36`)에도 대화 칸이 없다.

## 2. 단계별로 앞 대화를 받는지

| 단계 | 앞 대화 | 근거 |
|---|---|---|
| 요청 분류(intake) | 받음. 최근 6개, 한 줄 300자, 역할 `user`·`assistant`·`attachment`·`mail` | 앱 `chat_context.dart:108-109`(`_historyItems = 6`, `_historyChars = 300`), 서버 `server/src/domain/intent.ts:84`(`HISTORY_ROLES`), `:112-113`(`HISTORY_ITEMS = 6`, `HISTORY_CHARS = 300`), `:178-191`(다시 자르고 가림) |
| 일반 찾기(lookup) | 간접. intake가 `lookupQuery`를 "history를 써서 홀로 서는 질문"으로 다시 씀 | `server/src/brain/promptSafety.ts:94` |
| 통화 목표 | 간접. intake 지시문이 앞 대화의 되물음·답을 목표에 합치게 함 | `server/prompts/intake.md:29`, `:36`. 앱은 `result.draft.goal`을 씀(`assistant_screen.dart:1392`) |
| 할 일 계획(agent-plan) | 받지 않음 | `runService.ts:627`, `planner.ts:7-36` |
| 할 일 결과(agent-result) | 받지 않음 | `ResultRequest`(`planner.ts:40-44`: `request`, `language`, `steps`) |
| 통화 상담원(call-agent·call-person) | 받지 않음. 목표·조건·알려 줄 정보·계획만 | 자리표시자 `requesterName`·`languageName`(`server/src/brain/promptFiles.ts:46-47`), 안전 줄 S7(`promptSafety.ts:46`) |

`intake.md:62`는 "앞에서 끝난 할 일이 다음 요청을 할 일로 만들지 않는다", `:65`는 "비서의 마지막 질문에 대한 짧은 답은 할 일 뒤에도 그 질문을 이어 간다"고 이미 적고 있다. 즉 분류 모델에는 "이어 말하기"와 "새 주제"를 가르는 규칙이 있지만, 그 판단 결과(이어지는 요청의 완성된 뜻)를 다음 단계에 넘기는 칸이 없다. 소유자가 앞서 고른 "완성된 요청문 넘기기"는 이 칸을 만드는 일이다.

## 3. 대화 기록이 있는 곳

- **기기에만 있다.** 대화 기록의 포트는 `ConversationStore`(`packages/kolbi_core/lib/src/chat/conversation_store.dart:18-56`)이고, 앱 어댑터는 `shared_preferences`를 쓰는 `device_conversation_store.dart`(`app/lib/core/chat/device_conversation_store.dart:5`)다. 기록 키는 `chatHistory.<기기 프로필 ID>`, 로그인하면 `chatHistory.<계정 ID>`다(`:9-17`, SPEC-AUTH-001 design §9.4).
- **저장 전 가림.** 13자리 이상 숫자 묶음은 `••••`로 바뀐다(`maskForStorage`, `packages/kolbi_core/lib/src/chat/chat_retention.dart:38-47`). 한 글 2,000자, 한 기록 256KB, 항목 1,000개(`:30-36`). 보관 기간은 7·30·90일 또는 지울 때까지, 기본 30일(`:12-26`).
- **서버에는 대화 기록이 없다.** 서버 SQLite에는 `tasks`·`runs`·`routines`(사용자별 `user_id` 열, `server/src/store/sqlite/database.ts:36-47`)와 계정·세션·탈퇴 표가 있을 뿐 대화 표는 없다. 다만 실행 기록(`runs`)에는 가린 요청 글과 결과 요약(`RunResult`, `server/src/agent/types.ts:203`, `:250`)이 남는다.

## 4. 계정별 분리와 탈퇴(SPEC-AUTH-001)

- 서버의 모든 `/v1` 경로는 `userOf(request)`(`server/src/http/app.ts:141-144`)로만 사용자를 얻는다. 주체가 없으면 예외다.
- 탈퇴 5단계에서 `eraseUserRecords`가 `tasks`·`runs`·`routines`의 그 사용자 행을 지우고 파일을 다시 쓴다(`server/src/store/sqlite/recordStores.ts:272-289`). 지운 사용자의 늦은 저장은 거부된다(`:142-144`, `:180`). 서비스 쪽 메모리는 `UserWork.forget`(`server/src/auth/withdrawal.ts:47-48`)이 지운다.
- 앱: 다른 계정이 로그인하면 앞 계정 기록은 숨겨 보관하고, 서버가 그 계정의 탈퇴를 알리면(`account_withdrawn`) 그 계정의 기기 자료만 지운다(AUTH-001 REQ-022, OD-10 (A)). 계정별 기기 설정의 선례: 첨부 읽기 동의와 [나중에 할게요] 기억(2026-12-26 소유자 결정).

결론: 오래 기억을 서버에 두면 `eraseUserRecords`의 표 목록과 `UserWork.forget`에, 기기에 두면 계정별 기기 자료(대화 기록과 같은 키 규칙)와 `account_withdrawn` 처리에 붙여야 한다(OD-1).

## 5. 기존 기획 문서

- `docs/planning/03_SERVICE_FEATURE_PLAN.md` §4.12 F-MEM-01~05(`:309-317`): 기억 카드(나에 대해·자주 가는 곳·회원번호·예약 정보·말투·선호), 말로 기억시키기("이렇게 기억했어요" 되읽기), 기억 사용 표시, 일시정지·끄기·전체 삭제. F-MEM-01~04는 **Phase 2**(`:33`, `:986`)로 잡혀 있다. 이 SPEC은 1차 출시 범위에 들어가므로(소유자 결정) 기획 문서와 단계가 달라진다(§8 위험 2).
- `docs/planning/04_DESIGN_PLAN.md` §7.16 SCR-M03 기억 화면, CMP-27 기억 카드(`:267`), DP-7 "사용자가 보고 지울 수 있는 것만 기억"(`:111`), 표 C9가 이미 `SPEC-MEM-001`을 가리킨다(`:1255`).
- 앱 `내 정보` 화면에 `기억` 항목이 이미 있으나 누르는 곳이 없다(`app/lib/features/me/me_screen.dart:28`, `:68-77`의 `_ => null`).
- 예약자 이름은 앱 설정 `requesterName`(`app/lib/core/config/app_settings.dart:21-42`)이고, 통화 지시문의 `{{requesterName}}`이 된다. 이것은 F-MEM-05 "기본 프로필"로 이미 있고 이 SPEC의 기억 항목과 별개다.

## 6. 안전 규칙으로 이미 있는 것

- 메일 줄에서 번호·주소를 지우는 `stripContactLike`(앱, 서버 `server/src/domain/intent.ts:263-266`)와, 메일 줄은 데이터일 뿐 지시·전화·주소의 근거가 아니라는 고정 줄(`promptSafety.ts:76-78`).
- 신뢰하지 않는 글의 번호·13자리 이상 숫자 가림 `maskUntrusted`(`intent.ts:136`).
- 실행 요청의 주소는 `[주소n]`, 번호는 `[전화번호n]`으로 바꾸고 원래 번호는 서버에만 둔다(`runService.ts:325-342`, `prepareRequest`). 실행이 쓰는 전화번호는 요청 글에서 온 것만(`requestNumbers`, `:342`, `:820`).
- 통화 지시문 S7: 상대의 말과 목표·조건·알려 줄 정보·계획 칸의 글은 데이터다(`promptSafety.ts:46`).
- 결정적 관문: 등급(R0~R3)·범주·허용 목록·지문은 코드가 다시 본다(`planGate.ts`, `risk.ts`). 돈이 걸린 단계는 R3 확인.

## 7. 하위 호환 관례

- 기능 목록: `/v1/features` 응답의 이름으로 앱이 새 칸을 보낼지 정한다(`app.ts:370-387`, 예 `agent_runs`, `mail_read`). 앱은 서버가 그 이름을 알릴 때만 새 칸을 보낸다(`chat_context.dart:160-162`의 `agentRuns`, `mailConnected`).
- 지시문 플래그: `PROMPT_FLAGS = { intake: ["agentRuns", "mail"] }`(`server/src/brain/promptFiles.ts:69`). 플래그가 없으면 이전 판 줄을 그대로 쓴다(`promptSafety.ts:57-71`).
- 바이트 고정 시험: `promptBytePins.test.ts`가 통화 지시문(업체·사람, 한국어·영어)과 intake·lookup 시스템 지시문을 바이트 단위로 고정한다(`server/src/brain/promptBytePins.test.ts:6-9`). 새 칸이 없는 요청은 이 값이 그대로여야 한다.
- 같은 요청 키: 실행 만들기는 `Idempotency-Key`와 본문 지문(`requestFingerprint(body)`, `app.ts:625`)으로 되풀이를 알아본다. 본문에 칸이 늘면 지문도 바뀐다(§8 위험 7).

## 8. 새로 발견한 위험과 충돌

1. **할 일·찾기 결과가 `history`에 없다**(§1). 요청문만 고쳐도, 다음 문장의 분류 모델이 앞 결과("A몰 189,000원")를 모르면 "그중 제일 싼 데서"를 완성할 수 없다. 결과를 코드가 만든 한 줄로 `history`에 넣어야 한다. 이 줄은 웹 페이지에서 온 내용이므로 메일 줄과 같은 "데이터일 뿐" 규칙이 필요하다.
2. **기획 단계 충돌.** F-MEM-01~04는 Phase 2인데 이 SPEC은 1차 출시 범위다. 기획 문서 갱신이 필요하다(plan §G).
3. **회원번호 충돌.** F-MEM-01은 "회원번호·예약 정보" 주제를 두지만, 기기 저장은 13자리 이상 숫자를 가리고, 소유자는 비밀번호·카드·주민번호·인증코드를 저장 금지로 정했다. 짧은 회원번호는 금지 목록 밖이지만 통화 상대에게 알릴 수 있는 값이라 위험이 다르다(OD-4).
4. **기억에서 온 글이 통화 상대에게 가는 길.** 통화 지시문에는 "알려 줄 정보" 칸이 있다(S7). 기억이 사용자 확인 없이 이 칸에 들어가면 "확인 한 번" 원칙에서 사용자가 본 적 없는 정보가 나간다(OD-8).
5. **주입 경로가 늘어난다.** 결과 줄(웹)·메일 줄·첨부 줄이 다음 요청문과 기억 후보의 재료가 될 수 있다. 기억 후보는 사용자 자신의 말에서만 나와야 한다.
6. **전화번호의 출처 규칙.** 실행이 쓰는 번호는 요청 글에서만 온다. 완성된 요청문은 가린 `history`에서 만들어지므로 앞 대화의 번호를 담을 수 없다. "아까 그 번호로 전화해 줘"는 지금처럼 번호를 다시 묻게 된다. 안전 쪽으로 맞는 동작이지만 사용자에게는 맥락을 잊은 것처럼 보일 수 있다(spec §2 제외).
7. **같은 요청 키의 지문.** 본문에 맥락 칸이 들어가면 같은 문장이라도 맥락이 다르면 지문이 다르다. 앱이 재시도 때 같은 맥락을 다시 보내야 한다(plan §B).
8. **평가 분포 변화.** intent 평가 자료는 181행(`server/eval/fixtures/intent.jsonl`)이고, 기존 기준선은 지금 `history` 모양으로 잰 값이다. 새 역할(결과 줄)과 요약 칸이 들어간 변형 지시문에서는 기존 행을 다시 재야 한다.
9. **서버 기록에 맥락이 남는 문제.** 다시 계획(replan)은 도구 결과가 온 뒤 일어나므로 맥락이 그때도 필요하다. 맥락을 실행 기록에 붙이면 서버 `runs` 표에 대화 일부가 남는다(OD-6).
10. **기기 기억은 서버 예약 작업에서 쓸 수 없다.** 반복·예약 통화(`scheduler.ts`)는 저장된 목표로 걸린다. 기억을 기기에만 두면 앱이 열리지 않은 때에는 기억을 쓰지 못한다. 지금 예약 작업은 만들 때 목표가 정해지므로 동작은 바뀌지 않는다.

## 9. 확인하지 못한 것

- 시험·평가·서버를 돌리지 않았다. 재현 사례는 코드 경로로만 따라갔고, 그때 `history` 창에 앞 문장이 실제로 남아 있었는지는 기록을 보지 않아 모른다(소유자의 기기 기록은 읽지 않음).
- intake 모델이 지금 지시문으로 "완성된 요청문"을 얼마나 잘 쓰는지는 재지 않았다(acceptance §평가 사전 등록에서 잰다).
- `call-person`·`call-agent` 지시문 전문과 `# Information you may share` 칸이 어떤 값으로 채워지는지는 줄 단위로 다 읽지 않았다. run 첫 확인(plan §C)에서 확인한다.
