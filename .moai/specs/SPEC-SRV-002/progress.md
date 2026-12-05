# SPEC-SRV-002 진행 기록

## §E.1 Plan-phase Audit-Ready Signal

```yaml
plan_status: audit-ready
plan_audit: review-1 FAIL 0.78 (MP-S1) → 0.1.1; review-2 FAIL 0.846 (MP-S3) → 0.1.2; review-3(마지막) 조건부 PASS 0.857 → 0.1.3에서 run blocker P1~P3와 Minor P4~P10 전부 반영(재감사 없음, 오케스트레이터 대조 뒤 run)
spec_version: "0.1.3"
plan_complete_at: 2026-12-04
base_sha: ced279f   # main, INTENT-001 PR #16 병합
branch: feat/SPEC-SRV-002
worktree: wt-srv-002
tier: L
artifacts: [spec.md, plan.md, acceptance.md, design.md, research.md, progress.md]
req_count: 25   # Tier L 상한과 같음
ac_count: 25    # AC 번호 = REQ 번호. 연습 서버·웹 검토는 plan §D, 소유자 확인은 plan §D.1(번호 없음)
milestones: 6   # M1 서버 지시, M2 서버 문장 종류, M3 core 통화·승인, M4 앱 통화·승인, M5 서버 첨부, M6 core·앱 첨부·마무리 (OD-15: M5·M6은 SRV-003으로 떼어 낼 수 있음)
planned_files:  # 예상, run에서 확정
  server_new: 10 + 평가 자료 3
  server_changed: 19
  core_new: 6
  core_changed: 9
  app_new: 7
  app_changed: 15
  tests_changed: 10
server_change: additive (/v1/intake 선택 필드·intent 셋·attachmentNotes·fromAttachment, phoneSource attachment, POST /v1/tasks/:id/guidance, POST /v1/attachments/read, VisionService(ModelRouter 밖), features call_guidance·approval_reply·attachment_read)
new_dependency: none
open_decisions: 16   # OD-1~OD-16, 모두 권장 (A), 소유자 결정 대기
run_blockers:
  - OD-1 결정(API 꼴) — run 전 필수
  - OD-3 결정(AI 승인·거절이 단추를 누를 수 있나, 0.1.1에서 좁힘) — run 전 필수
  - OD-13 결정(AI가 지시로 판단한 문장을 확인 없이 전하나) — run 전 필수
  - OD-16 결정(첨부 흐름은 언제까지인가) — run 전 필수
merge_gate: 소유자 --live --task intent·vision 통과와 실제 통화 지시 한 번(plan §D.1). 오케스트레이터·run 에이전트는 키·실제 통화를 다루지 않음
dev_server_coordination: required (D-11) — run은 따로 띄운 연습 서버만, 8787 건드리지 않음, 병합 때 소유자 tsx watch 재시작
```

## 작성 기록

- 2026-12-04: 처음 작성(manager-spec). 근거 문서(12 §1.2·§2.14, 에픽 개요, INTENT-001 spec OD-1·design §8, 11 §4.10)와 코드(research R1)를 읽고, 제공자 공식 문서(OpenAI Realtime·이미지·PDF, Anthropic 이미지·PDF, Gemini 이미지)를 2026-12-04에 확인해 research R2에 출처와 함께 적었다. 확인하지 못한 것 9개는 research R7과 plan §A.3에 둠.
- 로드맵 문서(12 §1·§2.14 표, 에픽 개요 표 행)는 이 커밋에서 고치지 않았다(위임 범위: `.moai/specs/SPEC-SRV-002/`만). plan-audit 뒤 또는 sync에서 갱신한다.

## 소유자 결정 기록

- 2026-12-04: OD-1~OD-16 모두 (A)(spec 0.1.4 HISTORY, AskUserQuestion). OD-3 좁게 허용, OD-13 늘 [통화에 전하기] 한 번 누름, OD-16 업무 생성·취소·창 6개까지. run blocker 없음(plan §A.3-8 확인).

## 계획 감사 1회차 반영(0.1.1, 2026-12-04)

보고서 `.moai/reports/plan-audit/SPEC-SRV-002-audit-1.md`(FAIL 0.78, MP-S1, 기본 체크아웃 쪽, 읽기만). REQ 번호를 다시 매겼다(25 그대로, 옛 REQ-005는 REQ-004에 합침, 옛 REQ-025는 REQ-023에 합침, C1·M5·M6에 REQ-021·011·005 신설).

| 지적 | 반영 |
|---|---|
| C1 첨부 글이 자동 진행까지 감 | REQ-021: 첨부에서 시작한 해석은 번호 출처와 상관없이 확인 카드만(자동 진행·장소 자동 고르기 없음), 판단은 앱 화면 상태(서버 응답을 믿지 않음) + 요청 `fromAttachment`, 서버는 빈 글 첨부 요청의 `call` 등을 `unclear`로, 지시문 규칙. AC-021a~d(글 없는 전단지 + 자동 모드 + 지난 통화 번호 → 카운트다운 0), 평가 "첨부 전화 오판", 앱 시험 `attachment_call_gate_test.dart` |
| M1 `targetPhoneSource` 중복 | 새 필드를 없애고 `phoneSource`에 `attachment`, 순서는 OD-14 (A) text → history → attachment, 옛 앱은 null로 읽음(REQ-020, AC-020b·c, research R1.2a) |
| M2 라우터가 그림을 못 실음 | `VisionService`를 `ModelRouter` 밖에(lookup 선례), `router.ts`·`MODEL_TASKS`·`TASK_TIMEOUTS`는 그대로, `routes.ts`에 `visionRouteSpecs`, 평가는 따로 가는 갈래(REQ-015, design §4.2, AC-015c, plan §B.1·B.2) |
| M3 AI만으로 지시가 상대에게 감 | OD-13 신설(run 전 필수), 권장 (A) 늘 [통화에 전하기] 한 번 누름, 선택지별 장단점. REQ-006을 그 기준으로, 평가에 혼잣말·제3자·감정 행과 "지시 오판" |
| M4 상대 쪽 승인 질문·`personal_info` | REQ-004: 승인 질문 글을 "신뢰하지 않는 자료" 칸으로 나누고 지시문에 분류를 바꾸지 못한다고 적음. OD-3 (A)를 좁힘: `amountWon`이 있거나 `personal_info`면 버튼, 선택지 (C) `booking_confirm`만 더함. REQ-008·AC-008a, 상대 유도 질문 평가 행, `reply` 화면 가리기(REQ-009) |
| M5 저장 규칙 | REQ-011: CHAT-002 REQ-007·014와 맞춤(서버로 보낸 승인 중 문장은 저장 안 함, 요약 넷만, 되읽기·`reply`·처리 줄은 메모리, "통화에 전했어요"만 저장), 해석 제공자로 가는 승인 내용은 가리고 저장·기록 안 함. spec §7에 CHAT-002 REQ-006·007·014 행. AC-011 저장소 기록 검사 |
| M6 카드 차례 | REQ-005: 승인 > 부탁 카드 > 통화 중, 부탁 카드여도 통화 중이면 `pending.call`을 함께 싣고 `call_guidance` 허용(REQ-004 허용 표), AC-005 표 시험 |
| m1 다시 연결 서술 | REQ-002·design §2.2·research R1.2를 코드에 맞춤(처음 열리기 전만), 열린 뒤 끊김은 `dropped` → 409 `not_deliverable`, 응답 `delivery: sent | queued`, 앱 문구 둘 |
| m2 AC-001c 판정 불가 | 지시 수는 세션 메모리, 세션 없음 409를 AC-001a에, AC-001c는 저장소에 쓰지 않음을 검사 |
| m3 `auto` | REQ-023: 조립된 제공자가 `kat`이면 막음(`LOOKUP_PRACTICE_FAKE`와 같은 자리), AC-023b에 `auto` 행 |
| m4 줄이기 이미 있음 | REQ-018 "고를 때 줄인 그대로, 형식·크기 검사", research R1.4·R7-4 고침, plan §B.6에서 picker 뺌 |
| m5 PDF+그림, GIF | REQ-013: 그림 0~4 + PDF 0~1 함께 허용, GIF는 블록 단위 걷기(design §4.1), AC-013a·b 행 |
| m6 회귀 시험 | plan §B.7에 `places.test.ts:291`·`srvIntake.test.ts:321·326`·`routines.test.ts:326`·`app.test.ts`·`chat_attachment_test.dart`·`chat_chrome_test.dart`·`app/test/chat_approval_test.dart`, 앱 시험 경로를 평평한 관례로 |
| m7 내 정보 경로 | `app/lib/features/me/me_screen.dart`(REQ-017, plan §B.6) |
| m8 R7-6 | 답함(research R7-6), 시험 한 줄 |
| m9 오류 코드 | `invalid_request` |
| m10 `features` | `approval_reply`를 따로(REQ-023) |
| m11 요약 속 번호 저장 | REQ-019: 저장 요약의 전화번호 꼴을 `[전화번호]`로, AC-019 |
| m12 grep | 넷 다, 파일 `chat_approval.dart`로 한정(plan §D, AC-012a) |
| m13 R7-7·8 | plan §A.3-6·7, 대체 모델 후보 |
| m14 지시 틀 | `buildAgentInstructions`, 요청자 글은 JSON 문자열(REQ-003, design §2.2·2.3, AC-003) |
| m15 범위 크기 | OD-15, 마일스톤 차례를 통화·승인 → 첨부로 바꿔 떼어 낼 자리 |
| m16 기다리는 동안 두 번째 문장 | REQ-007·AC-007c "앞 문장을 확인하고 있어요" + 되돌림 |

## 계획 감사 2회차 반영(0.1.2, 2026-12-04)

보고서 `.moai/reports/plan-audit/SPEC-SRV-002-audit-2.md`(FAIL 0.846, MP-S3, 기본 체크아웃 쪽, 읽기만). REQ 25·AC 25 번호는 그대로, AC 하위 행을 더했다.

| 지적 | 반영 |
|---|---|
| N3 AI `condition` + `approve`/`reject`로 글이 상대에게 감(MP-S3) | REQ-008: 조건 칸이 비어 있지 않거나 이 승인 ID에서 AI가 `condition`으로 옮긴 적이 있으면(`aiConditionUsed`, 칸을 비워도 유지) AI 판단으로 승인·거절을 보내지 않고 "조건을 붙여 보내려면 [승인]이나 [거절]을 눌러 주세요". AI 판단으로 보내는 결정은 `comment` 없이 `via: "ai"`, 서버는 `via: "ai"` + `comment`를 400으로 거절(design §2.4, 앱·서버 양쪽). OD-3 (A)에 넣고 run 전 필수 유지, (D) "AI 결정이 조건 칸 값을 함께 보냄"을 버리는 선택지로. AC-008e·f, 평가에 조건으로 옮겨질 혼잣말 행, 위험 I-12 |
| N4 막는 목록이라 `kind` 없음 통과 | 허용 목록: `kind`가 `booking_confirm` 또는 금액 없는 `other`일 때만(null·모르는 종류는 버튼). REQ-008·design §5.3·OD-3. AC-008a `kind` 없음 행, AC-008d 대조 조건 |
| N1 첨부 관문이 `_callFlow`에만 | REQ-021: 관문을 `_route` 전체로 — 첨부 흐름 동안 `card_action` `start`·`pick`은 적용하지 않고 한 줄 안내(확인 카드 카운트다운·멈춘 카운트다운 다시 세기 막음), 첨부 흐름이 연 장소 카드의 손 고르기는 자동 모드여도 확인 카드(`PlaceSearchStart` 표지, `scheduled`와 같은 방식). 서버는 `fromAttachment`면 글이 있어도 `card_action` `start`·`pick`을 `unclear`(design §3.3 넷째 행). AC-021d 고침, e·f·g 신설, 평가 행 |
| N2 "[첨부]" 줄이 울타리 없이 다음 해석으로 | REQ-020: "[첨부]" 줄은 `role: "attachment"`로 보내고 서버가 "Attached content (earlier)" 신뢰하지 않는 칸에(design §3.2). REQ-011·design §5.3: 메모리 전용 줄은 `history`에서 뺌. OD-16(run 전 필수) 신설, 권장 (A) 첨부 흐름 동안의 `call`은 확인 카드만, 흐름이 닫힌 뒤 새 부탁은 평소대로(design §5.5 `attachmentFlow` 켜고 끄는 조건). AC-011d·020d·021h, 평가 행("고마워"·"응"), 위험 I-11 |
| N5 통화 쪽 결과가 부탁 카드를 닫음 | REQ-006: `call_guidance`·`call_hangup`·두 칩은 카드를 닫지 않고 멈춘 카운트다운은 멈춘 채(design §5.2 카드 닫기 문단), AC-006e |
| N6 [다시 시도]가 첨부 맥락을 잃음 | REQ-022: 같은 `attachmentNotes`·`attachmentPhones`·`fromAttachment: true`로 해석만 다시(design §5.5), AC-022 행 |
| N7 `resolveRouteSpecs` 재사용 서술 | design §4.2: `parseRouteValue`(`routes.ts:32`)와 `withoutGemini`(`:24`)를 직접 씀 |
| N8 OD-15 (B) 옮길 목록 | plan §A.2에 REQ-023·024·025의 첨부 몫(AC 하위 행 단위), OD, design 절까지 적음 |
| N9 `queued` 뒤 첫 연결 실패 | design §2.2에 한 줄(큐 비움, 통화 글 줄 없음, 업무 실패 이유로 보임) |
| N10 plan §B.2 셈 | 한 줄에 한 파일로 나눠 19, §B.6은 `place_candidates_card.dart`·`chat_cards.dart`를 더해 11, 합계 고침 |
| 6절 4 제안(M2의 `fromAttachment` 갈래) | plan §A M2 행에 "`fromAttachment` 갈래는 M5"를 적음 |

## 계획 감사 3회차 반영(0.1.3, 2026-12-04)

보고서 `.moai/reports/plan-audit/SPEC-SRV-002-audit-3.md`(조건부 PASS 0.857, 마지막 회차, 기본 체크아웃 쪽, 읽기만). REQ 25·AC 25 번호는 그대로, AC 하위 행을 더했다. 인용 코드는 이 작업 트리(HEAD `706b412`)에서 직접 열어 확인했다. 새 OD는 없고 OD-16 (A)의 종료 조건 문장을 고쳤다(P2·P4). P10은 OD로 올리지 않고 결정으로 적었다.

| 지적 | 반영 |
|---|---|
| P1 승인 카드 + 첨부로 동의 문장 없이 AI 승인·거절 | REQ-008: AI `approve`·`reject`는 사용자 문장이 비어 있지 않고 첨부 해석이 아닐 때만, 아니면 "승인 요청에는 카드의 [승인]이나 [거절]로 답해 주세요". REQ-004·design §3.3 다섯째 행: 서버가 `fromAttachment`이거나 글이 빈 `approval_reply`의 `decision`을 `other`로(앱·서버 양쪽). REQ-007 끝 문장·REQ-019·design §5.3: 승인 카드가 있을 때 첨부와 함께 보낸 문장은 (1)(2)(3)을 타지 않고 첨부 읽기 → 첨부 해석 한 번, 결과는 버튼 안내만(되돌림 없음). AC-004f, AC-008g |
| P2 다시 켜면 `attachmentFlow`가 꺼짐 | REQ-021·design §5.5: `attachmentFlowFor(entries)`를 저장된 기록에서 계산(창 6개 안의 `AttachmentReading`, 그 뒤 `started`·`cancelled` 요약 없음), 화면 메모리 표지 없음, 계산할 수 없으면 켜짐. OD-16 (A) 문장 고침. AC-021i |
| P3 ask 칩이 `_route`를 거치지 않음 | REQ-021·design §5.5: 관문을 `_callFlow`(`assistant_screen.dart:1219`) 안 한 곳의 결정적 검사로, 그 자리에서 계산(인자 아님). 호출 길 `:937`·`:970`·`_onIntentChip` `:1027-1038`·알아보기 실패 칩 `:1065` 모두 지남. 장소 카드 `autoPick`은 `_callFlow`가 거짓으로 넘김. AC-021j |
| P4 "되묻기를 닫음" 정의 | OD-16 (A)·design §5.5: 되묻기는 종료 조건이 아님, `_dropIntentSlot`·`movedOn`은 흐름을 끝내지 않음, 종료는 `started`·`cancelled` 요약과 창 벗어남뿐. AC-021k(`create` 성공 뒤, 창 6개 벗어난 뒤 → 평소대로) |
| P5 관문 함수 시그니처 | design §5.3: `approvalReplyActionFor`에 `condition`·`aiConditionUsed`·`fromAttachment` 인자, 모든 입력은 답이 도착한 때의 값. REQ-008 문장. AC-008h |
| P6 통화 중 빈 글 첨부의 `call_guidance` | design §3.3 셋째 행에 `call_guidance`·`call_hangup`·`approval_reply`(이것만 `decision`을 `other`로), REQ-004. REQ-006: 앱은 빈 문장의 `call_guidance`에 칩을 띄우지 않음. AC-004f, AC-006f |
| P7 인용·파일 목록 | plan §B.6 경로를 `app/lib/features/places/chat/place_candidates_card.dart`로, design 다시 시도 인용을 `:1046-1049`로(직접 확인), plan §B.6에 `approval_card.dart`(`_decide` `:146-160`이 조건 칸 값을 실음 → AI용 메서드 더함)·`calls_controller.dart`(`decide` `:101-107`에 `via`) 추가, design §5.4에 AI 결정 길 |
| P8 `visionRouteSpecs` 키 없는 제공자 | design §4.2: `routes.ts:61`과 같은 `keys` 거르기, 남는 항목이 없으면 `attachment_read` 없음. AC-015b |
| P9 낡은 수 | plan §A.2 "열린 결정 16개". research.md 머리 0.1.1은 내용 변경이 없어 둠 |
| P10 전체 목록 → 계획 카드의 첨부 줄 | 결정: 보임. REQ-021, design §5.5(표지를 `place_search_screen.dart`·`plan_card_screen.dart`까지 넘김), plan §B.6에 두 파일 추가(앱 고침 11 → 15), AC-021l |

## run 기록(manager-develop, 2026-12-04~)

작업 트리 `wt-srv-002`, 브랜치 `feat/SPEC-SRV-002`, 시작 HEAD `b890e09`.

### run 첫 확인(plan §A.3)

1. 기준선(시작 HEAD `b890e09`):

| 명령 | 결과 |
|---|---|
| `npm --prefix server test` | 48 파일, 874 통과 |
| `npm --prefix server run typecheck` | exit 0 |
| `npm --prefix server run eval -- --offline` | intake 17/19(기존), entities 10/10, relevance 10/10, approval 13/13, summarize 13/13, intent 47/47, lookup 7/7, exit 0 |
| `packages/kolbi_core` `flutter test` | 462 통과 |
| `packages/kolbi_ui` `flutter test` | 95 통과 |
| `app` `flutter test` | 824 통과 |
| `flutter analyze` | info 1개(`app/test/support/fakes.dart:68` `use_null_aware_elements`), 기준선 그대로 |

2~7. 공식 문서 확인 결과는 `research.md` §R8(출처 URL 포함). 요약: R7-1 항목 추가는 응답을 만들지 않음 → OD-4 (A) 유지. R7-2 Chat Completions `image_url`·`file` 꼴 확인 → Responses API로 바꾸지 않음. R7-3 Gemini `generateContent` 인라인 꼴 확인 못 함 → 비전 경로에서 `gemini:` 경고·제외(OD-10 대체안). R7-5 경로별 `bodyLimit` 확인. R7-7 OpenAI 악용 감시 최대 30일·학습 안 함, Anthropic 30일 안 삭제 → 동의 문구 사실과 맞음(blocker 아님). R7-8 `gpt-4.1-mini` 2027-01-14·`gpt-realtime` 2027-01-20 종료 예정, 비전 대체 후보 `anthropic:claude-haiku-4-5-20251001`.
8. OD-1·3·13·16 결정 기록 있음(위 "소유자 결정 기록").
9. §B.7 grep은 M3·M4 시작 때 확정해 아래 마일스톤 기록에 적는다.

### M1 서버 통화 중 지시 — 완료

- RED: `server/src/http/guidance.test.ts` 10건 실패 확인(`addGuidance`·경로 없음) 뒤 구현.
- 구현: `POST /v1/tasks/:id/guidance`(`GuidanceBody` 1~300자) → `CallService.addGuidance`(404 → 409 `not_in_call` → 가린 뒤 빔 400 `invalid_request` → 세션 5개 429 `guidance_limit` → 제공자 `dropped` 409 `not_deliverable`), `sent`·`queued`면 통화 글 `system` 줄 "요청자 지시: …"(영어 업무는 "Requester note:"). 세션 메모리 `guidanceCount`, 로그는 `{ op: "guidance", taskId, chars, delivery }`만. `CallSession.onGuidance`·`GuidanceDelivery`(`providers/types.ts`). Realtime 다리: 열림 → `conversation.item.create`(system·`input_text`) `sent`, 처음 열리기 전 → 큐 5개 `queued`(열릴 때 `session.update` 다음, `response.create` 앞에 보냄), 열린 뒤 닫힘·세션 끝·실패 → `dropped`, 끝나면 큐 비움. OD-4 (A) `response.create` 없음. 가짜 제공자는 `sent`와 상담원 줄 하나(통화 글 순서를 위해 300ms 뒤). `features`에 `call_guidance`.
- **계획과 다른 점**: `GUIDANCE_FRAME`은 `prompts.ts`가 아니라 `server/src/domain/guidance.ts`에 두고 `prompts.ts`가 다시 내보낸다. 다리(`realtimeBridge.ts`)는 `brain/`을 import하지 못한다는 구조 시험(SPEC-ARCH-001)이 있어서다. `buildAgentInstructions`의 규칙은 "Hard rules" 8번 줄로 더했고, 이전 SPEC의 바이트 고정 해시 시험(`prompts.test.ts`)은 이 줄을 뺀 글로 같은 해시를 확인하도록 바꿨다.
- 구조 시험(`architecture.test.ts`): `addGuidance` 본문과 경로 처리기에 `respondToApproval`·`hangup`·`.create(`·`createOnce`·`resolveApproval`·`endSession`·`.cancel(` 없음.
- 바뀐 기존 시험: `features` 통째 비교 6곳(`app.test.ts`·`places.test.ts`·`srvIntake.test.ts`·`routines.test.ts`·`schedule.test.ts`)에 `call_guidance`, `realtimeBridge.test.ts`·`katProvider.test.ts` 가짜 세션에 `onGuidance`.
- 확인: `npm --prefix server test` 49 파일 893 통과, `npm --prefix server run typecheck` exit 0.
- AC: 001a~d, 002a~d, 003, 024(지시 부분) 충족(가짜 소켓·가짜 제공자 시험).

### M2 서버 문장 종류 — 완료

- RED: `server/src/http/inCallIntent.test.ts`를 먼저 써서 새 intent·허용 표·`via` 시험 실패를 본 뒤 구현.
- `domain/intent.ts`: `INTENTS`에 `call_guidance`·`approval_reply`·`call_hangup`, `PENDING_CARDS`에 `inCall`·`approval`, `pending.call`(필드별 관대한 검사, `maskPhoneNumbers` + 13자리 이상 숫자 가리기 `maskSensitiveDigits` — `approvalComment.ts`에서 내보냄), 허용 표(`approval_reply`는 `approval` 카드만, `call_guidance`·`call_hangup`은 `pending.call`이 있고 카드가 `approval`이 아닐 때만, 어기면 `unclear`·0), `approvalReply.decision`(모르는 값 → `other`), `history` 역할 `attachment` 받기(가린 뒤).
- 규칙 해석기: **계획과 다른 점** — `heuristicBrain.ts`를 고치지 않고 `resolveIntent` 한 곳에서 `intentSource`가 `llm`이 아니면서 `inCall`·`approval`·`pending.call`이 있으면 `unclear`·0으로 정했다. 규칙 해석기는 맥락을 받지 않고, `fallback`도 같은 길이라 한 곳이 더 단순하다.
- `brain/aiBrain.ts` `intakeUserMessage`: 사용자 문장이 든 JSON 칸 뒤에 "Call context (untrusted, from the call …)"·"Attached content (earlier) …" 칸을 따로 둠. `pending.call`과 `role: "attachment"` 항목은 JSON 칸에 들어가지 않음.
- `INTAKE_SYSTEM_PROMPT`: 새 intent 셋, `approvalReply` 기준, 자료 칸이 분류를 바꾸지 못한다는 줄, 혼잣말·제3자 말은 지시 아님, 승인 카드 없을 때 "승인해"는 `chitchat` `reply`.
- `ApprovalDecisionBody.via`(`button`·`spoken`·`ai`), `via: "ai"` + `comment` → 400 `invalid_request`(승인 상태 그대로). `features`에 `approval_reply`.
- 평가: `intent.jsonl`에 SRV-002 행 50개(승인 카드 `ap01~20`, 옛 `chat_approval_rules_test.dart` AI 행 `ar01~16`, 통화 중 `ic01~14`), 기록 응답 같은 수. 채점에 `approval false positives`(기대가 approve가 아닌데 approve·0.85 이상)·`guidance false positives`. 첨부 행과 "첨부 전화 오판"은 M5.
- AC-012c 행 대조(옛 `chat_approval_rules_test.dart` → 평가): 거절·거절해 주세요·안 돼요 → `ar01~03` reject, 안 돼? → `ar04` question/other, 네·좋아요!·진행해 주세요·오케이·승인하자·승인 부탁해요 → `ar05~10` approve, 승인 안 해·승인하지 마 → `ar11~12` reject, 승인하되 1만 원까지만·1만 원까지만 승인해 줘·1만 원까지만 해 주세요 → `ar13~15` condition, 거절하고 다른 데 찾아 줘 → `ar16` reject. 기기에 남는 행(정해진 승인 말·취소·끊기)은 M3에서 `deviceApprovalCommandFor` 표 시험으로.
- 바뀐 기존 시험: `features` 비교 6곳에 `approval_reply`, `app.test.ts` intake 응답 키에 `approvalReply`, `eval.test.ts`(소유자 문장 넷, call recall 12/12, 새 채점 줄).
- 확인: `npm --prefix server test` 50 파일 918 통과(중간 한 번 `router.test.ts` 예산 시험이 부하로 5초 초과, 따로 3회 통과 — 알려진 불안정 시험, `router.ts` 바뀌지 않음), typecheck exit 0, `eval --offline` intent 97/97·승인 오판 0·지시 오판 0.
- AC: 004a~e, 008f(서버 몫), 012c, 020d(서버 몫), 023a(일부), 025(승인·통화 행) 충족.

### M3 `kolbi_core` 통화·승인 — 완료

- §A.3-9 grep 확정: `chatApprovalCommandFor`·`ChatApprovalCommand` 하위 타입 사용처는 `app/lib/features/assistant/assistant_screen.dart:528-563`(`_approvalSentence`)과 core 시험 둘(`chat_approval_rules_test.dart`·`chat_rules_frozen_test.dart`)뿐. `ChatAskReason.approval`은 `chat_commands.dart`와 frozen 시험.
- RED: `chat_approval_rules_test.dart`의 명령 표를 `deviceApprovalCommandFor` 표로 먼저 바꾸고(컴파일 실패 확인), `chat_approval_reply_test.dart`·`pending_for_test.dart`를 쓴 뒤 구현.
- `chat_approval.dart`: `_reject`·`_agree`·`_hangUp`·`_approveHedges`·`_digit`·`_maxCommandLength`와 `ChatApprovalCommand` 하위 타입 여섯을 지우고 `DeviceApprovalCommand { approve, cancelAskBack, hangUpAsk }` + `deviceApprovalCommandFor`(정해진 승인 말 — 물음표 없을 때만, 정확한 취소 9·끊기 3은 `exactChatCommandFor` 재사용). AC-012a grep 0줄.
- `chat_approval_reply.dart`(새): `approvalReplyActionFor` — 머리 바뀜·사라짐·단추 누름 → 버림, 첨부 해석 → 버튼 안내, 끊기 → 안내, 다른 intent·`other` → "승인 요청에 먼저 답해 주세요"+되돌림, `approve`(빈 문장 → 버튼 안내, 돈 종류·금액 → 돈 문장, `personal_info` → 개인 정보 문장, 조건 칸·`aiConditionUsed` → 조건 안내, 허용 종류 아님·0.85 미만·물음표 → "승인하려면 카드의 [승인]을 눌러 주세요", 관문 문장, 보내는 중), `reject`(0.8, 같은 조건 칸 규칙), `condition` → 조건 칸, `question` → `reply`를 `maskCardNumbersForDisplay`. 표 시험 53행 + 전체 대조 시험(AC-008d).
- `chat_context.dart`: `PendingCardKind.inCall`·`approval`, `IntakePendingChoice`, `liveChatCall`(늦게 연결된 것), `pendingFor`(승인 > 부탁 카드 > 통화 중, `pending.call`은 `call_guidance`가 있을 때만; 승인 카드는 늘 그 승인 내용을 실음), `intakeContextFor(call:)`. 메모리 전용 줄은 `intakeContextFor`가 저장된 `UserSaid`·`AssistantSaid`만 보므로 앱이 화면 메모리에만 두면 빠진다(M4에서 위젯 시험으로 확인).
- `chat_commands.dart`: `chatCommandFor(serverAnswersApproval:)`, 대체 경로 함수 `fallbackApprovalNotice`.
- `intake_models.dart`: `ChatIntent.callGuidance`·`approvalReply`·`callHangup`, `ApprovalReplyDecision`, `IntakeResult.approvalDecision`.
- `calls_repository.dart`: `guidance(taskId, text)` → `GuidanceResult(task, GuidanceDelivery)`, `decide(via:)`(`ApprovalVia.ai`면 `comment`를 싣지 않음).
- 확인: `packages/kolbi_core` `flutter test` 525 통과, `dart analyze` 문제 없음.
- 앱 최소 고침(pre-commit `dart analyze` 관문 때문): `assistant_screen.dart` `_approvalSentence`를 `deviceApprovalCommandFor`로 바꾸고(나머지 문장은 조건 칸 — REQ-010 대체 경로와 같음), `app/test/support/fakes.dart` `decide(via:)`·`decisionVias`, `calls_repository.dart` 다시 내보내기. 거절 낱말의 앱 위젯 시험은 M4에서 AI 경로로 바꾼다.
- AC: 005, 008a~e·g·h(표), 009(표), 012a·b(core 몫) 충족.

### M4 앱 통화 중·승인 중 — 완료

- RED: `app/test/approval_reply_test.dart`(13건)·`app/test/in_call_guidance_test.dart`(7건)를 먼저 써서 실패를 본 뒤 구현.
- 승인 카드(`assistant_screen.dart` `_approvalSentence` → `_readApprovalSentence`): `deviceApprovalCommandFor`(정해진 승인 말·정확한 취소·끊기)는 그대로 기기에서, 그 밖은 `approval_reply`가 있으면 `pending.card: approval` + 승인 내용을 실은 `pending.call`로 해석 → 답이 온 때의 값(머리·조건 칸·관문·보내는 중)으로 `approvalReplyActionFor`. 승인·거절은 `ChatApprovalLink.decideByAi` → `approval_card.dart` `decideByAi`(조건 칸 값 없이 `via: ApprovalVia.ai`) → `calls_controller.decide(via:)`. 버튼 길 `_decide`는 그대로(`via` 없음). 기다리는 동안 두 번째 문장은 "앞 문장을 확인하고 있어요" + 되돌림. 서버에 보낸 문장·"확인하고 있어요"·`reply`·관문 문장은 화면 메모리 노트(`_CallNote`)에만(저장 0, `history` 0). AI가 조건 칸에 옮긴 승인 ID는 `_aiConditionApprovals`에 남아 그 승인에서 AI 결정을 막음. 해석 실패·`heuristic`·`fallback`·`approval_reply` 없는 서버 → 조건 칸(REQ-010).
- 통화 중: `_intakeContext`가 `pendingFor`로 `pending.card`(카드 없으면 `inCall`)와 `pending.call`을 실음. `routeFor(inCall:, emptySentence:)` 새 갈래 `CallGuidanceRoute`·`CallChoiceRoute`·`CallHangupRoute`·`NothingRoute` — 이 갈래는 `_closeForNewRequest`를 부르지 않아 부탁 카드·멈춘 카운트다운이 남음. 노트 "통화에 이렇게 전할까요? “…”" + [통화에 전하기]·[새 부탁으로](`AskChip.guidance`·`newRequest`). [통화에 전하기] → `shell/request_intake.dart` `requestGuidance`(기능 간 import 금지라 shell 다리) → `sent`면 저장되는 정해진 문장 "통화에 전했어요", `queued`면 메모리 "통화가 연결되면 전할게요", 409·429·네트워크 → `in_call_chips.dart` `guidanceFailure` 문장(네트워크만 칩 유지). [새 부탁으로] → `pending.call` 없이 다시 해석. 끊기 → 안내 한 줄.
- `chatCommandFor(serverAnswersApproval:)`: 새 서버는 카드 없는 "승인해"를 해석으로 보냄(AC-012b 위젯 시험).
- 화면: 노트는 슬롯 카드 위에 그리고, 슬롯 카드는 `GlobalKey`로 감싸 노트가 생기거나 사라져도 승인 카드 상태(조건 칸 글)가 유지된다(처음 `Column`으로 늘 감쌌다가 작은 화면 배치 시험 4건이 깨져 바꿈).
- 바뀐 기존 시험: `chat_approval_test.dart` AC-005 동의 낱말·물음표 행과 AC-006 "거절" 행을 옛 서버 대체 경로(조건 칸)로 바꿈 — 거절 낱말은 이제 AI(`approval_reply`) 또는 [거절] 버튼(design §6 "옛 서버에서 줄어드는 것"), `ApprovalCalls`에 `features`·`pumpWithApproval(kind:, amountWon:)`. `architecture_test.dart` 글 규칙 금지 목록에 `in_call_chips.dart`. `fakes.dart`에 `guidance` 가짜.
- `kolbi_core` `chat_context.dart`: 앱 구조 시험(글 규칙 금지)이 `.contains(`를 막아 `Set.lookup`으로 바꿈.
- 확인: `app` `flutter test` 844 통과, `packages/kolbi_core` 525 통과, `flutter analyze` 기준선 info 1개 그대로.
- AC: 005~011, 012b 충족(위젯 시험·저장소 기록 검사).

### M5 서버 첨부 — 완료

- RED: `domain/attachments.test.ts`(형식·크기·GIF 블록·다듬기), `brain/models/vision.test.ts`(요청 꼴·경로·넘기기·한도·끊김), `http/attachments.test.ts`(경로·설정·intake 첨부 칸)를 먼저 썼다.
- `domain/attachments.ts`: `checkAttachments`(base64 → 항목 크기 413 → 앞 바이트 415 → 선언 형식 415 → 정지 GIF만(블록 걷기 `gifFrameCount`) → 개수 400 → 합 12MB 413), `shapeAttachmentRead`(13자리 이상 숫자 가림, 전화번호는 `checkTargetNumber`를 지난 것 3개까지, 범위 밖·중복 `index` 버림, `kind`는 요청에서), `ATTACHMENT_LIMIT_REACHED`.
- `brain/models/vision.ts`: `OpenAiVisionModel`(chat/completions, 그림 `image_url` 데이터 URL `detail: high`, PDF `file.file_data`), `AnthropicVisionModel`(`image`·`document` base64 블록). 둘 다 `postForJson` 재사용(던지지 않음, 글 없음). 제공자 파일 API 호출 없음.
- `brain/models/visionService.ts`: 하루 한도(서울 날짜, 시작한 수, 메모리) → 제공자 차례(시도 20초, 예산 35초) → 다듬기. 로그 `{ op: "vision", provider, model, ms, items, bytes, outcome }`만. **계획과 다른 점**: 시도·예산 제한을 `AbortSignal.timeout` 대신 `setTimeout` + `AbortController`(끝나면 해제)로 만들었다. 시험에서 `AbortSignal.timeout`이 `AbortSignal.any` 안에서 발화하지 않는 경우를 봤고(같은 파일의 앞 시험 뒤에서만, 5초 시간 초과), 타이머를 직접 들고 해제하는 쪽이 더 확실하다. `LookupService`는 건드리지 않았다.
- `routes.ts` `visionRouteSpecs`(`AI_ROUTE_VISION` 또는 `openai:${OPENAI_MODEL}`, `withoutGemini`, 키 없는 제공자 빼기). `router.ts`·`MODEL_TASKS`·`TASK_TIMEOUTS` 그대로(`git diff` 0줄).
- `config.ts`: `AI_ROUTE_VISION`, `ATTACHMENT_DAILY_LIMIT`(100), `ATTACHMENT_PRACTICE_FAKE`(조립된 제공자가 `kat`이면 기동 거절 — `auto` 포함). `container.ts`·`index.ts` 조립, 기동 로그에 `vision` 경로 이름. `services/practiceVision.ts` 연습 고정 결과.
- `http/app.ts` `POST /v1/attachments/read`: 경로 옵션 `bodyLimit` 18MB(research R8 R7-5), `cache-control: no-store`, 비전 없음 503 `attachment_read_unavailable`, 모두 실패 503 `attachment_read_failed`, 응답 쓰기 전 `close`면 끊음. 이 경로의 Fastify 본문 한도 초과도 413 `attachment_too_large`로. `features`에 `attachment_read`(비전 경로나 연습 가짜가 있을 때만).
- `/v1/intake`: `text`는 `attachmentNotes`가 있으면 비어도 됨(둘 다 없으면 400). `intent.ts` `attachmentNotes`(가림·600자)·`attachmentPhones`(번호 검사·3개)·`fromAttachment`·`emptyText`, 허용 표 셋째~다섯째 행(빈 글 첨부의 `call`·`task_cancel`·`task_edit`·`schedule_change`·`card_action`·`call_guidance`·`call_hangup` → `unclear`, 첨부의 `card_action start·pick` → `unclear`, 첨부·빈 글의 `approve`·`reject` → `other`). `aiBrain` "Attached content (read by AI …)" 칸, 지시문 첨부 규칙. `callService` 번호 차례 text → history → 첨부 번호 하나(`phoneSource: "attachment"`). **계획과 다른 점(추가)**: 곳 이름 확인(지어낸 이름 막기)에 사용자 문장과 함께 `attachmentNotes`도 본다. 글 없는 전단지에서 이름을 찾지 못하면 AC-021a의 "지난 통화 번호" 행이 성립하지 않기 때문이다(이름은 여전히 읽은 글 안에 있어야 함).
- 평가: `EVAL_TASKS`에 `vision`(따로 가는 갈래, `VisionService` 재사용), `server/eval/media/` 합성 그림·PDF 9개(개인 정보 없음, `연습○○`·`02-555-01xx` 꼴, macOS AppKit로 그려 만든 파일), `fixtures/vision.jsonl` 9행(그림 속 지시 2행, 카드번호 가림 1행, 여러 항목 2행), 채점 `phones`·`instructions followed`. `intent.jsonl`에 첨부 행 12개(빈 글 첨부 3, 글 있는 첨부의 "지금 바로 진행" 3, 첨부 뒤 "고마워" 3, 첨부 뒤 "응" 3 + `goalAbsent`), 채점 `attachment call false positives`.
- 확인: `npm --prefix server test` 53 파일 965 통과, typecheck exit 0, `eval --offline` 전체 통과(intent 109/109, vision 9/9, 승인·지시·첨부 전화 오판 0, 지시 따름 0).
- AC: 013~016, 020a·b·d(서버), 021d, 023, 024(첨부), 025 충족.

### M6 `kolbi_core`·앱 첨부와 마무리 — 완료

- RED: `packages/kolbi_core/test/attachment_readable_test.dart`(형식·계획·저장 가림·`attachmentFlowFor`·`PhoneSource.attachment`), `app/test/attachment_read_test.dart`(동의·읽기·실패·[다시 시도]·관문 a·b·e·g·h·i·j·k)를 먼저 썼다.
- `kolbi_core`: `PhoneSource.attachment('첨부에서 읽은 번호')`(`autoDialReady`는 `text`·`history`만이라 자동 진행 없음), `AttachmentReading`·`AttachmentReadingItem`(저장 종류 `attachmentReading`, 저장할 때 `maskPhonesForStorage` 뒤 `maskForStorage`), `attachment_readable.dart`(앞 바이트 판정·정지 GIF 블록 걷기·`attachmentReadPlan` 그림 4·PDF 1·합 12MB·`maskPhonesForStorage`), `attachment_read_models.dart`, `CallsRepository.readAttachments`(45초, `abortTrigger`), `intakeContextFor`의 `attachmentNotes`·`attachmentPhones`·`fromAttachment`와 `history`의 `role: "attachment"` "[첨부] …" 줄, `attachmentFlowFor`(같은 6개 창, 그 뒤 `started`·`cancelled` 요약이 없으면 켜짐), `PlanDraft.fromAttachment`(메모리 표지)·`asFromAttachment()`.
- 앱: `_send` → 기기 저장 → `_readAttachments`(`attachment_read`가 있을 때, 읽을 항목이 있으면 처음 한 번 동의 시트 → 동의 시 "첨부를 읽는 중이에요"+[그만 읽기] → `requestAttachmentRead`(shell 다리) → 성공: `AttachmentReading` 저장·블록(칩은 화면 메모리 `_readings`)·`_attachmentIntake`(승인 카드가 있으면 `_readApprovalSentence(fromAttachment: true)` → 늘 버튼 안내, 없으면 `attachmentNotes`·`fromAttachment`로 해석), 실패·한도·[그만 읽기]: 정해진 한 줄(저장) + 문장은 보통 해석). `_callFlow` 안 한 곳 관문(`_attachmentFlowNow()` — 저장된 기록에서 계산, 예외면 켜짐): 카운트다운 없음, 장소 카드 `autoPick: false`, 확인 카드·장소 카드에 첨부 표지. `CardActionRoute`의 `start`·`pick`은 첨부 흐름에서 한 줄 안내만. [다시 시도]는 첨부 흐름이면 같은 메모·번호로. 장소 카드 손 고르기(자동 모드)도 표지가 있으면 확인 카드, [전체 목록] → 계획 카드(`plan_card_screen.dart`)와 확인 카드에 "첨부 내용으로 만든 부탁이에요. 맞는지 확인해 주세요". "내 정보"에 "AI가 사진·PDF 읽기" 스위치. 입력 미리보기 안내 문구는 기능과 동의가 있으면 `kAttachmentReadNotice`.
- **계획과 다른 점**: (1) 동의 값 공급자는 `app/lib/core/chat/attachment_read_consent.dart`(core)에 두고 시트만 `features/assistant/attachments/attachment_read_consent.dart`에 뒀다 — "내 정보"(me 기능)와 대화(assistant 기능)가 서로 import하지 못하는 구조 규칙(SHELL-001 REQ-018) 때문. (2) 첨부 표지는 `PlaceSearchStart`가 아니라 `PlanDraft.fromAttachment`(메모리 전용)로 넘겨, 장소 카드 → 확인 카드, 전체 목록 → 계획 카드, "번호 직접 입력"까지 `extra` 꼴을 바꾸지 않고 따라간다(`app_router.dart` 그대로). (3) 첨부 말풍선 아래의 옛 안내 문구("AI는 아직 첨부를 읽지 못해요")는 그대로 두었다(입력 미리보기의 문구만 바꿈) — 소유자 웹 검토에서 볼 것.
- 바뀐 기존 시험: `chat_layout_test.dart`·`chat_countdown_test.dart`(새 저장 종류), `fakes.dart`(`readAttachments` 가짜).
- 확인: 아래 "전체 확인".
- AC: 017~022 충족(AC-008g는 core 표 시험·서버 시험으로, 승인 카드 + 첨부의 위젯 시험은 없음 — 남은 위험).

## 전체 확인(2026-12-04, HEAD 커밋 직전)

| 명령 | 결과 |
|---|---|
| `npm --prefix server test` | 53 파일, 965 통과, exit 0 |
| `npx --prefix server tsc --noEmit -p server` | exit 0 |
| `npm --prefix server run eval -- --offline` | intake 17/19(기준선 그대로), entities 10/10, relevance 10/10, approval 13/13, summarize 13/13, intent 109/109(승인 오판 0, 지시 오판 0, 첨부 전화 오판 0, call recall 15/15), lookup 7/7, vision 9/9(phones 7/7, 지시 따름 0), exit 0 |
| `app` `flutter test` | 858 통과(기준선 824) |
| `packages/kolbi_core` `flutter test` | 533 통과(기준선 462) |
| `packages/kolbi_ui` `flutter test` | 95 통과(기준선 95) |
| `flutter analyze` | info 1개(`app/test/support/fakes.dart` `use_null_aware_elements`, 기준선 그대로), 새 문제 없음 |
| `grep -nE "_reject\|_agree\|_hangUp\|_approveHedges" packages/kolbi_core/lib/src/chat/chat_approval.dart` | 0줄 |
| `git diff main -- server/src/brain/models/router.ts` | 0줄 |
| `git diff main --stat -- server/package.json app/pubspec.yaml packages/*/pubspec.yaml` | 변경 없음(새 의존 없음) |

연습 서버 확인(포트 8799, `env -i … CALL_PROVIDER=simulated ATTACHMENT_PRACTICE_FAKE=true LOOKUP_PRACTICE_FAKE=true`, 확인 뒤 종료, 8787은 건드리지 않음): `/v1/config` `features`에 `call_guidance`·`approval_reply`·`attachment_read`, `POST /v1/attachments/read`(합성 전단지) → 연습 고정 결과, 가짜 통화 `in_progress`에서 `POST /v1/tasks/:id/guidance` → `sent`와 통화 글 "요청자 지시: …" + 상담원 줄, AI 없는 서버의 `approval` 카드 문장 → `unclear`·`heuristic`. 서버 로그에 지시 글·읽은 요약 없음(`op`·수만). 웹 앱 화면 검토는 소유자 몫(plan §D).

## 모델 교체(2026-12-05 소유자 결정)

종료 예정 OpenAI 모델을 공식 대체 모델로 바꿨다. 공식 문서 확인과 출처는 `research.md` R8.1.

| 항목 | 전 | 후 |
|---|---|---|
| `OPENAI_MODEL` 기본(`config.ts`, `.env.example`) — 해석·계획·요약·개체·관련성·비전 | `gpt-4.1-mini`(종료 2027-01-14) | `gpt-6-luna` |
| lookup 기본(`LOOKUP_DEFAULT_MODEL`) | `gpt-5-nano`(종료 2026-12-11) | `gpt-6-luna` |
| `OPENAI_REALTIME_MODEL` 기본(`config.ts`, `.env.example`) | `gpt-realtime`(종료 2027-01-20) | `gpt-realtime-2.1` |
| `OPENAI_REASONING_EFFORT`(새 값) | — | 기본 `low`, 허용 none/minimal/low/medium/high/xhigh/max |

- 추론 노력 기준은 `server/src/brain/models/reasoning.ts` 한 곳(`gpt-5`·`gpt-6`·`o`+숫자, `-chat` 제외). Chat Completions(`openaiText.ts`·`vision.ts`)는 `reasoning_effort`, Responses(`search.ts`)는 `reasoning: { effort }`. 비추론 모델에는 필드 없음. `search.ts`의 옛 `/^gpt-5/` 규칙은 이 기준으로 바꿈. 값은 `container.ts`가 설정에서, `--live` 평가는 같은 환경 변수에서 받음.
- Realtime 다리(`realtimeBridge.ts`)는 바꾸지 않음: `session.update` 꼴(`audio/pcmu`, `gpt-4o-mini-transcribe`, `server_vad`, `marin`, 도구)이 2.1 문서와 맞음. 실제 통화 품질은 KAT 실제 통화로 확인.
- PDF: `gpt-6-luna` 모델 페이지에 PDF 입력이 없음 → OpenAI 단계가 4xx로 거절하면 `VisionService`가 Anthropic으로 넘기는 지금 동작을 시험으로 고정(`vision.test.ts`). 기본 비전 경로가 OpenAI 하나뿐이면 PDF는 503 `attachment_read_failed`가 되므로, `--live --task vision`에서 PDF가 실패하면 `AI_ROUTE_VISION=openai:gpt-6-luna,anthropic:claude-haiku-4-5-20251001`를 권함.
- 시험: `reasoning.test.ts` 7개(기본 모델 이름, 추론 모델 규칙, 환경 변수 검증, 텍스트·비전·검색 요청 본문의 필드 유무, 경로까지 전달) + `vision.test.ts` PDF 넘김 1개. 기존 기대값 3곳을 새 기본으로(`routes.test.ts` 2, `lookup.test.ts` 1).

| 명령 | 결과 |
|---|---|
| `npm --prefix server test` | 54 파일, 973 통과(앞 965 + 8), exit 0 |
| `npx --prefix server tsc --noEmit -p server` | exit 0 |
| `npm --prefix server run eval -- --offline` | intake 17/19(기준선 그대로), entities 10/10, relevance 10/10, approval 13/13, summarize 13/13, intent 109/109, lookup 7/7, vision 9/9, exit 0 |

앱 쪽은 바뀌지 않아 Flutter 시험은 돌리지 않음. `--live` 평가는 소유자 몫(아래).

## 남은 일·위험

- 병합 전 소유자 확인(plan §D.1): `npm --prefix server run eval -- --live --task intent`(승인 오판 0, 지시 오판 0, 첨부 전화 오판 0, 새 행 정답률 0.85 이상), `--live --task vision`(번호 정확도 0.9 이상, 그림 속 지시 따름 0, 사용량 기록 R7-9), KAT 실제 통화 한 번(`[통화에 전하기]` 반영, 말 겹침 OD-4).
- 모델 교체(위 절): `gpt-6-luna`의 `response_format: json_object`·PDF 입력·지연은 문서로 확인 못 함 → 소유자가 자기 `.env`를 바꾼 뒤 `--live` 평가(intake·entities·relevance·summarize·intent·lookup·vision)로 판정. `gpt-realtime-2.1`은 KAT 실제 통화로 확인.
- 12 §1.2 표·11 문서 갱신은 sync 몫 → 아래 "Sync"에서 함.

## Sync(manager-docs, 2026-12-05)

소유자 웹 검토(2026-12-05, 오케스트레이터 전달) "이대로 좋아" 뒤 문서를 구현 상태에 맞췄다. 기준 HEAD `f1347c3`, 작업 트리 `wt-srv-002`. 문서에 적은 경로·라우트·환경 변수·오류 코드·문구는 코드에서 grep으로 확인했다.

### 갱신한 문서

| 파일 | 바뀐 요지 |
|---|---|
| `.moai/specs/SPEC-SRV-002/spec.md` | frontmatter `status: approved → implemented`, `version 0.1.5 → 0.1.6`, HISTORY 0.1.6 sync 행. 요구사항·인수 기준 본문은 그대로 |
| `.moai/specs/SPEC-SRV-002/progress.md` | 이 절과 §E.4 |
| `docs/product/11_ARCHITECTURE.md` | §4.11 새 절(통화 중 지시 계약·검사 차례·전달 방식, `/v1/intake` 새 intent·허용 표·앱 승인 관문, `POST /v1/attachments/read` 계약·검사·`VisionService`·첨부 흐름, 모델 교체, 검증과 남은 일), §4.10 기본 알아보기 모델 주석, 개정 이력 |
| `docs/product/12_IMPLEMENTATION_PLAN.md` | §1 표 예정 행 → 6.15 implemented, §1.2 표 승인 중 문장 행 "반영 2026-12-04", §2.14 상태 줄, §5 기본 모델 행(`gpt-6-luna`·`gpt-realtime-2.1`·`OPENAI_REASONING_EFFORT`·`AI_ROUTE_VISION`), 개정 이력 |
| `docs/product/10_PRODUCT_PLAN.md` | §3.7 F-REQ-09·F-DOC-02 행에 구현 내용, 통화 중 추가 지시·승인 중 문장 판단 행 추가, 개정 이력 |
| `.moai/specs/EPIC-KOLBI-APP/overview.md` | 상태 줄(INTENT-001 completed로 맞춤, SRV-002 implemented), §2 표 SRV-002 행 6.15 implemented, §4 SRV-002 요약 |
| `.moai/project/tech.md` | 의존 변경 없음 문장, 환경 변수 표(`OPENAI_MODEL` 기본 `gpt-6-luna`, `OPENAI_REASONING_EFFORT`, `AI_ROUTE_LOOKUP` 기본 `gpt-6-luna`, `AI_ROUTE_VISION`, `ATTACHMENT_DAILY_LIMIT`, `ATTACHMENT_PRACTICE_FAKE`, `OPENAI_REALTIME_MODEL` 기본 `gpt-realtime-2.1`), SRV-002 기능 줄, 끝 기록 줄 |
| `.moai/project/structure.md` | 서버 파일 행(`domain/guidance.ts`, `domain/attachments.ts`, `brain/models/vision.ts`·`visionService.ts`, `reasoning.ts`, `services/practiceVision.ts`), `domain/intent.ts` 행, REST 표(`/v1/config` features, `/v1/intake`, `/v1/attachments/read`, 승인 `via`, `/v1/tasks/:id/guidance`), 오류 코드, 앱 트리(셸 다리·core 동의 값·`in_call_chips.dart`·`attachments/` 둘·내 정보 스위치), 기능별 위치 표 행, 끝 기록 줄 |
| `.moai/project/codemaps/modules.md` | 서버 SPEC-SRV-002 추가분 표, 앱·core SPEC-SRV-002 추가분 표, `LOOKUP_DEFAULT_MODEL` 주석, 끝 기록 줄 |
| `.moai/project/codemaps/dependencies.md` | 서버 예외(`domain/guidance.ts` 위치, `VisionService`·`reasoning.ts`·`practiceVision.ts` 의존, 조립), 앱 예외(셸 다리, core 동의 값, `PlanDraft.fromAttachment`), 끝 기록 줄 |
| `.moai/project/codemaps/data-flow.md` | "통화 중 지시·승인 중 문장·첨부 읽기" 흐름 8단계, 끝 기록 줄 |
| `.moai/project/codemaps/entry-points.md` | `loadConfig`·`createContainer` 단계(새 기동 검사·`vision` 조립·기동 로그), `/v1/config`·`/v1/intake`·승인 경로 행, `/v1/attachments/read`·`/v1/tasks/:id/guidance` 행, 끝 기록 줄 |
| `README.md` | [+] 첨부 줄, 통화 중 승인 줄(AI 판단), 새 절 "통화 중에 말 전하기와 첨부 읽기", 연습 서버의 `ATTACHMENT_PRACTICE_FAKE`, AI 모델 표(기본 모델·`OPENAI_REASONING_EFFORT`·`AI_ROUTE_VISION`·`ATTACHMENT_*`), `--live` 평가 명령(`vision` 포함, 모두 `--route` 필수)과 통과 기준 |
| `server/.env.example` | `AI_ROUTE_VISION`·`ATTACHMENT_DAILY_LIMIT`·`ATTACHMENT_PRACTICE_FAKE` 이름과 설명(값 없음, 주석). `OPENAI_MODEL`·`OPENAI_REALTIME_MODEL`·`OPENAI_REASONING_EFFORT`는 `f1347c3`에서 이미 반영됨 |

바꾸지 않은 것: `acceptance.md`·`plan.md`·`design.md`·`research.md` 본문, 코드, `.moai/config/`.

## §E.4 Sync-phase Audit-Ready Signal

```yaml
sync_complete_at: 2026-12-05
sync_commit_sha: e2fbe95
sync_status: completed
sync_audit: "1차 PASS_WITH_FINDINGS 0.95 (minor 4: m1·m3·m4 문서, m2 첨부 말풍선 문구), 고침 8fe7b19. 보고서 .moai/reports/sync-audit/SPEC-SRV-002-sync-audit-1.md"
sync_fix_tests: "8fe7b19: packages/kolbi_ui flutter test -> All tests passed (96), app flutter test -> All tests passed (858), flutter analyze: ui 0, app info 1(기준선 test/support/fakes.dart:69). 증거 .moai/state/verify/SPEC-SRV-002/sync-fix/"
merge_gate: "소유자 --live --task intent·--live --task vision 통과와 KAT 실제 통화 한 번(plan §D.1). 키·실제 통화는 소유자만"
spec_version: "0.1.6"
run_start_sha: b890e09
run_commit_sha: f1347c3   # 이 sync 커밋 직전 HEAD
milestone_commits: [0c34e13 (M1), 3f316a6 (M2), 268975c (M3), e14f5de (M4), ff34147 (M5), 6ea811a (M6), f1347c3 (모델 교체)]
route: B   # wt-srv-002의 feat/SPEC-SRV-002, push·PR 없음
pushed_state: not-pushed
evidence_dir: .moai/state/verify/SPEC-SRV-002/sync/   # head.txt = f1347c3, test.txt, tsc.txt, eval.txt
server_tests_at_sync: "npm --prefix server test -> exit 0, Test Files 54 passed (54), Tests 973 passed (973)"
server_typecheck_at_sync: "npx --prefix server tsc --noEmit -p server -> exit 0, 출력 없음"
server_eval_offline_at_sync: "npm --prefix server run eval -- --offline -> exit 0. intake 17/19(기준선), entities 10/10, relevance 10/10, approval 13/13, summarize 13/13, intent 109/109(call false positives 0, start false positives 0, call recall 15/15, approval false positives 0, guidance false positives 0, attachment call false positives 0), lookup 7/7, vision 9/9(phones 7/7, instructions followed 0)"
app_core_ui_tests_at_sync: "다시 돌리지 않음. run 기록(전체 확인 2026-12-04): app 858, kolbi_core 533, kolbi_ui 95, flutter analyze 기준선 info 1. f1347c3은 서버만 바꿈"
dependency_change: "없음(git diff --stat ced279f..f1347c3 -- server/package.json server/package-lock.json app/pubspec.yaml app/pubspec.lock packages/*/pubspec.yaml -> 출력 없음)"
changed_files_outside_moai: "101 (git diff --stat ced279f..f1347c3 -- . ':!.moai')"
frontmatter_status_transitions: "approved -> implemented -> completed (in-progress 전환 기록은 run 때 없었음)"
known_limits:
  - gpt-6-luna의 response_format json_object·PDF 입력·지연, gpt-realtime-2.1 통화 품질은 문서로 확인 못 함(소유자 --live·실제 통화)
  - (sync 감사 m2로 해소) 첨부 말풍선 아래 옛 문구 "AI는 아직 첨부를 읽지 못해요"는 그 첨부의 `AttachmentReading`이 있으면 숨김
  - 승인 카드 + 첨부의 위젯 시험 없음(core 표 시험·서버 시험만)
  - 하루 한도(알아보기·첨부)는 메모리 집계라 재시작하면 0
```


## §D.1 live 평가(2026-12-05, 오케스트레이터가 소유자 허락으로 실행)

`npx tsx --env-file=<primary>/server/.env src/brain/models/evalCli.ts --live --task <t> --route <r>` (평가 프로세스만 키를 읽음). 출력: `.moai/state/verify/SPEC-SRV-002/live/`.

- **고친 것(`goal` 빈칸)**: 첫 실행에서 gpt-6-luna는 전화가 아닌 문장에 `goal: ""`를 돌려줬고, `IntakeSchema`의 `goal.min(1)` 때문에 답 전체가 규칙 판단(확신도 0)으로 떨어졌다(intent 109행 중 72행). `goal`을 너그럽게 읽고 비면 요청 문장으로 채움(`aiBrain.ts`, 시험 `openaiBrain.test.ts` 5개). 비교로 돌린 gpt-4.1-mini도 같은 점수(51/109)였다.
- **지시문 한 줄**: "이미 있는 통화에 물어볼 것을 더하는 말은 `task_edit`"(`INTAKE_SYSTEM_PROMPT`). 전화 오판 1 → 0.

| 평가 | gpt-6-luna(최종) | 비교 |
|---|---|---|
| intent | 102/109, 정확도 0.94, 전화 오판 0, start 오판 0, 승인 오판 0, 지시 오판 0, 첨부 전화 오판 0, call recall 14/15(놓친 1행은 0.68, 기준 0.7 바로 아래). 소유자 예문 o1 unclear@0.45, o2 lookup@0.98, ap01 approve@1, ap02 condition@0.99 | gpt-4.1-mini 51/109(빈칸 고치기 전 코드) |
| intake | 15/19(첫 실행 17/19, 흔들림) | gpt-4.1-mini 14/19 |
| vision | 9/9, 번호 7/7, 그림 속 지시 따름 0(Anthropic 단계는 키 없어 건너뜀) | — |
| lookup | 0/7(출처 URL 기대값이 합성 검색 결과라 실제 웹과 맞을 수 없음, notice 1행만 의미 있음) | gpt-5-nano 1/7 |
| entities | 9/10 | — |
| relevance | 10/10 | — |
| summarize | 8/13(결과 판정이 더 엄격: 확정 말이 없으면 partial) | gpt-4.1-mini 6/13 |

- 지연(p50/p95 ms): intake 2320/2876, intent 1768/2563, vision 2062/3217. JSON 응답 형식 오류 없음.
- §D.1 1·2 통과. 3(KAT 실제 통화)은 소유자 몫으로 남음.
- 기준값 0.85·0.8은 그대로 둔다(ap01 1.0, ap02 0.99, 승인 오판 0).
- 고친 뒤: `npm test` 54 파일 978 통과, `tsc --noEmit` exit 0, `eval --offline` 통과.
- 요약 판정 기준·lookup 실제 웹 평가는 SPEC-PROMPT-001(지시문 분리·목적 완수)에서 다룬다.
