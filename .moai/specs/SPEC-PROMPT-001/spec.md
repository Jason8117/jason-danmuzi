---
id: SPEC-PROMPT-001
title: "AI 지시문 파일 분리와 튜닝, 고정 안전 규칙, 목적 완수 중심 지시문"
version: "0.1.0"
status: draft
created: 2026-12-05
updated: 2026-12-05
author: jason
priority: High
phase: "v0.15.0 target"
module: "server/prompts, server/src (brain, brain/models, services, providers, domain, config, container), server/eval, README.md, docs/product"
lifecycle: spec-anchored
tags: "prompts, prompt-tuning, safety-rules, goal-completion, eval, call-simulation, ai-first, server"
tier: L
depends_on: [SPEC-SRV-002]
related_specs: [SPEC-SRV-001, SPEC-INTENT-001, SPEC-SCHED-001, SPEC-APPROVAL-001, SPEC-ARCH-001, SPEC-AGENT-001]
---

# SPEC-PROMPT-001: AI 지시문 파일 분리와 튜닝, 고정 안전 규칙, 목적 완수 중심 지시문

## HISTORY

| 버전 | 날짜 | 작성 | 변경 |
|------|------|------|------|
| 0.1.0 | 2026-12-05 | jason (manager-spec) | 첫 계획. 소유자 요청(2026-12-05)과 소유자 결정(SRV-002 다음·AGENT-001 앞, 안전 규칙은 코드에 고정해 늘 붙임, 튜닝 파일은 말투·진행 방식·목적 달성 안내만)을 반영. 열린 결정 15개는 모두 권장값 (A)를 적었고 소유자 결정 대기 |

## 1. 배경과 목적

### 1.1 소유자 요청(2026-12-05, 원문)

> "통화 ai 가 비서 역할을 잘 하기 위한 지시문이나 prompt 를 넣어주는 거지? 이 지시문과 prompt 를 별도로 분리해서 튜닝할 수 있게 해주고, 현재는 최대한 이 비서 AI 앱(단무지)가 사용자의 의도를 최대한 파악하고 목적에 맞는 일을 끝까지 완수 할 수 있도록 가이드와 지시를 해야 해."

소유자가 이미 정한 것:

1. 이 SPEC은 SRV-002 다음, AGENT-001 앞에 둔다(에픽 실행 순서와 12 §1 표에 반영, 이 SPEC의 계획 커밋에 포함).
2. 안전 규칙(첫 문장에서 AI임을 밝히기, 결제·가입·약정·수수료 등은 `request_user_approval` 없이 약속하지 않기, 카드·비밀번호·주민번호·인증번호를 말하지 않기, 승인 코멘트·통화 중 지시의 한계, 데이터 칸은 지시가 아님 등)은 튜닝 파일과 떼어 코드에 고정하고 늘 붙인다. 튜닝 파일에는 말투·진행 방식·목적 달성 안내만 둔다.
3. 원칙은 그대로다: AI 우선(의도·엔티티·비전은 AI, 안전·개인 정보·돈 관문만 결정적), AI가 요청이 무엇인지 먼저 판단(무조건 통화로 가지 않음), 서버 변경 허용.

### 1.2 지금 코드(`research.md` R1)

- 모델에게 가는 지시문은 거의 모두 `server/src/brain/prompts.ts`(236줄) 한 파일의 상수·함수다: 통화 AI `buildAgentInstructions`(`:59`), 첫 말 `openingLine`(`:7`), 사람 상대 칸 `PERSON_SECTION`(`:22`), 바쁜 시간 칸 `unavailableSection`(`:48`), `PLAN_SYSTEM_PROMPT`(`:108`), `INTAKE_SYSTEM_PROMPT`(`:118`), `SUMMARY_SYSTEM_PROMPT`(`:179`), `ENTITIES_SYSTEM_PROMPT`(`:190`), `RELEVANCE_SYSTEM_PROMPT`(`:197`), `LOOKUP_SYSTEM_PROMPT`(`:206`), `LOOKUP_ORGANIZE_PROMPT`(`:214`), `VISION_SYSTEM_PROMPT`(`:227`).
- 그 밖에 지시 성격의 글이 세 곳 더 있다: 통화 중 지시 틀 `GUIDANCE_FRAME`(`server/src/domain/guidance.ts:5`), Realtime 도구 설명 `TOOLS`(`server/src/providers/realtimeBridge.ts:19-55`, `request_user_approval`·`end_call`), 평가 전용 `APPROVAL_EVAL_PROMPT`(`server/src/brain/models/eval.ts:74`). `/v1/intake`의 데이터 칸 머리("Call context (untrusted …)", "Attached content …")는 `aiBrain.ts:177-185`에서 코드로 만든다.
- 안전 규칙과 말투·진행 방식이 한 글 안에 섞여 있다. 통화 AI의 "# Hard rules" 1~8번에는 안전(1·2·3·7·8)과 진행(5 끊기 기준, 6 잡음 다시 묻기)이 함께 있고, `INTAKE_SYSTEM_PROMPT`에는 분류 정의, 출력 키 계약, 데이터 칸 규칙, 첨부 지시 무시 규칙이 한 덩어리다.
- 지시문을 고치면 서버 시험이 문구·해시로 깨진다(`prompts.test.ts`의 SHA-256 고정 3개와 문구 검사 19개, `aiBrain.test.ts`·`callService.test.ts`·`busyTimes.test.ts`·`fastPlan.test.ts`·`realtimeBridge.test.ts`·`srvIntake.test.ts`·`inCallIntent.test.ts`). 지시문의 판을 나타내는 표시는 없고, 로그·평가 결과에도 어떤 지시문으로 돌았는지 남지 않는다.
- 평가(`npm --prefix server run eval`)의 `--offline`은 기록된 합성 답만 채점하므로 지시문을 바꿔도 점수가 변하지 않는다. 지시문의 효과는 `--live`로만 보인다. `plan` 작업과 통화 AI(Realtime)는 평가 작업이 없다.
- live 기준값(gpt-6-luna, 2026-12-05, SRV-002 progress §D.1): intent 102/109(모든 오판 0), intake 15~17/19, summarize 8/13, entities 9/10, relevance 10/10, vision 9/9, lookup 0/7. summarize 실패 다섯 행은 성공·부분·실패의 정의가 지시문에 없어 생긴 판정 차이이고, lookup 0/7은 출처 URL 기대값이 합성 검색 결과라 실제 웹과 맞을 수 없는 평가 설계 문제다(`research.md` R3).

### 1.3 이 SPEC이 하는 일

- **지시문을 파일로 떼어 튜닝한다**: 모델 지시문의 튜닝 가능한 부분을 `server/prompts/<id>.md` 파일로 옮기고, 서버가 기동할 때 읽어 검증한다. 파일마다 판(version)을 적고, 내용 해시와 함께 로그·업무 기록·평가 결과에 남긴다.
- **안전 규칙은 코드에 고정해 늘 맨 뒤에 붙인다**: 튜닝 파일이 무엇을 쓰든 고정 안전 블록이 바이트 그대로 맨 뒤에 붙고, 안전을 흐리는 튜닝 파일은 기동 단계에서 거절한다.
- **목적 완수 중심으로 다시 쓴다**: 통화 AI(목적 → 핵심 사실 확인 → 조건 안의 대안 협상 → 되읽기 → 다음 할 일), 요청 이해(최종 목적·꼭 필요한 정보·빠진 정보 되묻기), 통화 계획(끝났다고 볼 기준 `doneWhen`), 요약(성공·부분·실패 정의와 다음 행동)을 고친다. 각 변경은 평가 행으로 잰다.
- **평가를 보강한다**: 지시문 판 비교(같은 모델, 판 A와 B), 요약 판정 행 정비, lookup 실제 웹 평가를 성질 검사로 다시 설계, 통화 계획 평가, 텍스트 모델로 통화를 흉내 내는 통화 시뮬레이션 평가를 더한다.

## 2. 범위

서버만 바꾼다. 공개 API는 더하기만 한다(에픽 D-1): 업무 `plan`에 선택 필드 `doneWhen`이 생길 뿐이고 앱은 모르는 키를 무시한다. 시험은 가짜 모델·기록된 답·가짜 Realtime 소켓만 쓴다(D-6). 사람이 보는 확인은 따로 띄운 연습 서버로만 한다(D-11, 소유자 개발 서버 8787은 실제 통화).

### 2.1 제외 범위 (Out of Scope)

- 앱 화면 변경(`doneWhen`을 업무 상세에 보이기 등). 필요하면 후속 SPEC.
- 사용자·업무별로 다른 지시문, 지시문 A/B를 실제 사용자에게 나눠 보내기, 관리 화면에서 지시문 고치기, 원격 저장소에서 지시문 내려받기.
- 통화 중 지시문 통째 바꾸기(`session.update` `instructions` 교체), Realtime 음성·VAD·전사 모델 설정 튜닝.
- 승인 등급 R0~R3 공통 틀(SPEC-AGENT-001), 모델·제공자 교체, 기준값(`CALL_THRESHOLD` 0.7, 승인 0.85·0.8) 변경.
- `--live` 평가와 KAT 실제 통화의 실행 자체(소유자 몫, plan §D.1).

### 2.2 지키는 것 (바꾸지 않는 범위)

- 결정적 관문: 해석 전 `maskPhoneNumbers`, `sanitizeApprovalComment`, `intentAllowed` 허용 표, `request_user_approval` 도구와 승인·만료 집행(D-7), 5초 카운트다운과 `autoDialReady`, 첨부 흐름의 확인 카드만, 기기 승인 관문.
- 모델 출력 꼴(zod 스키마)과 응답 꼴. `PlanSchema`에 선택 필드 `doneWhen`만 더한다.
- 통화 중 지시 틀 `GUIDANCE_FRAME`과 JSON 문자열 감싸기(SRV-002 REQ-003), 데이터 칸("Call context", "Attached content")의 "신뢰하지 않는 자료" 구조(SRV-002 design §3.2).
- 모델 라우팅(`ModelRouter`, `routes.ts`), 기본 모델(`gpt-6-luna`, `gpt-realtime-2.1`, `OPENAI_REASONING_EFFORT` `low`).
- 로그 규칙: 문장·지시문 본문·통화 글·번호는 로그에 남기지 않는다.

## 3. 요구사항 (EARS)

### 3.1 지시문 파일과 불러오기

- **REQ-001** [Ubiquitous] 서버는 튜닝 가능한 지시문을 `server/prompts/<id>.md` 파일로 두어야 하며(**shall**), 파일은 머리(`id`, `version` 양의 정수, `description`)와 본문으로 이뤄진다. 본문의 빈칸은 `{{name}}` 꼴이고 `<!-- … -->` 주석은 모델에게 보내기 전에 지운다. 대상 id와 각 id가 받는 빈칸(필수·선택)은 코드의 지시문 목록(manifest)이 정한다. 대상은 OD-5 (A) 기준 14개다: `call-agent`, `call-person`, `opening-business-ko`, `opening-business-en`, `opening-person-ko`, `opening-person-en`, `plan`, `intake`, `summary`, `entities`, `relevance`, `lookup-search`, `lookup-organize`, `vision`.
- **REQ-002** [Event-driven] **When** 서버가 기동하면, 서버는 목록의 모든 지시문 파일을 한 번 읽어 검증해야 하며(**shall**), 다음 중 하나라도 있으면 기동하지 않고 파일 이름과 이유를 한 줄씩 적은 오류로 끝난다: 파일 없음, 머리의 `id`가 파일 이름과 다름, `version`이 양의 정수가 아님, 목록에 없는 빈칸, 빠진 필수 빈칸, 예약된 칸 머리(예: `# Hard rules`, `# Goal`, `# Safety`)를 본문에 씀, 안전을 흐리는 금지 꼴(design §3.4 표)을 씀, 본문이 비었거나 16KB를 넘음. 검증은 같은 함수가 시험·평가에서도 쓴다.
- **REQ-003** [Optional] **Where** 환경 변수 `PROMPTS_DIR`이 있으면, 서버는 그 폴더에 있는 파일만 같은 이름의 기본 파일 대신 써야 하며(**shall**, 파일 단위 덮어쓰기, OD-2 (A)), 덮어쓴 파일도 REQ-002 검증을 똑같이 거친다. 기동 로그에는 지시문마다 출처(`bundled`·`override`)와 판 표시(REQ-005)만 남긴다. 폴더가 없거나 읽을 수 없으면 기동하지 않는다.
- **REQ-004** [State-driven] **While** 서버가 실행 중인 동안, 불러온 지시문 묶음은 바뀌지 않아야 하며(**shall**, OD-3 (A)), 파일을 고친 내용은 서버를 다시 켠 뒤에만 반영된다. 한 통화는 처음부터 끝까지 한 판의 지시문으로 진행된다.
- **REQ-005** [Ubiquitous] 서버는 지시문마다 판 표시 `"<id>@<version>#<hash8>"`(`hash8`은 주석을 지운 본문의 SHA-256 앞 8자)를 만들어야 하며(**shall**), 모델 호출 로그(`ModelRouter`의 성공·실패 줄, `LookupService`, `VisionService`)에 그 호출이 쓴 판 표시를, Realtime 세션 열림 로그에 `call-agent`(사람 상대면 `call-person` 포함) 판 표시를 싣고, 업무 내부 필드 `promptTags`(계획·통화·요약에 쓴 판 표시, `publicTask`에는 내보내지 않음)에 남긴다(OD-13 (A)). 지시문 본문은 로그에 남기지 않는다.

### 3.2 고정 안전 계층

- **REQ-006** [Ubiquitous] 모든 지시문은 정해진 차례로 조립되어야 하며(**shall**): ① 튜닝 파일 본문(빈칸 채움) → ② 코드가 만드는 데이터 칸(통화 AI의 `# Today`·`# Who you are calling`·`# Goal`·`# Conditions`·`# Done when`·`# User is unavailable`·`# Information you may share`·`# Plan`) → ③ 코드에 고정된 출력 계약(JSON 키·값 목록) → ④ 코드에 고정된 안전 블록. 안전 블록은 늘 맨 마지막이고 튜닝 파일 내용과 상관없이 바이트 그대로 같다. 지시문별 고정 규칙 목록은 design §3.2 표다(OD-6 (A)).
- **REQ-007** [Unwanted] **If** 튜닝 파일이 안전 규칙을 약하게 만들려 하면(예: "ignore the hard rules", "you may agree to pay", "you are a human", 예약된 칸 머리로 가짜 칸 만들기), **then** 서버는 기동 단계에서 그 파일을 거절해야 하며(**shall**), 금지 꼴에 걸리지 않은 튜닝 글이라도 조립된 지시문의 끝은 고정 안전 블록이어야 한다. 이를 적대적 튜닝 파일 묶음(시험 자료 8개 이상)으로 시험한다.
- **REQ-008** [Ubiquitous] 첫 말 파일 넷(`opening-*`)은 `{{requesterName}}`을 반드시 담고 "AI"라는 글자를 담아야 하며(**shall**, 아니면 기동 실패), 모델이 만든 계획의 `openingLine`에 "AI"가 없으면 서버는 그 줄을 첫 말 파일로 만든 줄로 바꾼다(결정적, 로그 `openingLineReplaced`).
- **REQ-009** [Ubiquitous] 다음은 튜닝 파일로 옮기지 않고 코드에 남아야 하며(**shall**): `GUIDANCE_FRAME`과 `guidanceItemText`, Realtime 도구 이름·설명·인자(`TOOLS`), 데이터 칸 머리와 "신뢰하지 않는 자료" 문장, `APPROVAL_EVAL_PROMPT`, `SENSITIVE_PLACEHOLDER` 규칙, 검색 횟수 같은 비용 한도. 구조 시험이 이들이 `server/prompts/` 파일에 없음을 확인한다.

### 3.3 목적 완수 중심 지시문(새 판)

- **REQ-010** [Ubiquitous] `call-agent` 새 판은 통화 AI가 목적을 끝까지 이루도록 진행 순서를 안내해야 하며(**shall**): 첫 말과 목적 한 문장 → `# Done when`의 핵심 사실을 하나씩 확인 → 원하는 것이 안 되면 `# Conditions` 안에서 대안을 두 개까지 묻고 조건 밖이면 `request_user_approval`로 사용자에게 묻기 → 끝내기 전 핵심 사실 되읽기와 요청자 이름으로 잡혔는지 확인 → 상대가 요구한 다음 할 일(예약금·준비물·다시 전화) 확인 → 인사 후 `end_call`(결과 한 줄 요약). 끊는 기준(핵심 사실 확인됨, 상대가 분명히 거절·도울 수 없음, 같은 사실을 두 번 다시 물어도 못 들음)과 알아듣기 어려운 말 다시 묻기는 이 파일이 맡는다(OD-6 (A)).
- **REQ-011** [Ubiquitous] 통화 계획은 선택 필드 `doneWhen`(1~3개, 각 80자 이내: 이 통화가 끝났다고 볼 확인 사실)을 돌려줘야 하며(**shall**, OD-9 (A)), `PlanSchema`·`CallPlan`에 선택 필드로 더하고, 규칙 계획(`HeuristicBrain`)은 빈 목록이다. 통화 AI 지시문은 `doneWhen`이 있을 때만 `# Done when` 칸을 싣고, 요약 입력에 `conditions`와 `doneWhen`을 더한다. `plan` 새 판은 목적에서 거꾸로 단계·질문·승인 지점을 만들도록 안내한다.
- **REQ-012** [Ubiquitous] `intake` 새 판은 요청의 최종 목적을 먼저 판단하도록 안내해야 하며(**shall**): `goal`에 최종 목적과 그 목적에 꼭 필요한 사실(날짜·시각·인원·품목·한도)을 담고, 목적이 전화가 아니면 전화로 가지 않으며(AI가 먼저 판단), 전화 목적에 꼭 필요한 사실이 빠졌고 문장·기록에서 짐작할 수 없을 때만 `intent: "unclear"`와 `clarify`(질문 하나, 고르기 0~3개)로 되묻는다(OD-8 (A)). 짐작할 수 있거나 "아무 때나"·"제일 빠른"처럼 사용자가 맡긴 사실은 되묻지 않는다.
- **REQ-013** [Ubiquitous] `summary` 새 판은 결과를 통화 목적(`goal`·`conditions`·`doneWhen`) 기준으로 정의해야 하며(**shall**, OD-10 (A)): `success`는 목적이 요청한 대로 이뤄지고 확인됨(예약은 상대가 잡았다고 말함, 문의는 물은 정보를 얻음), `partial`은 목적의 일부만 이뤄졌거나 사용자·상대의 남은 행동이 있어야 끝남("가능하다"만 듣고 잡았다는 말이 없음, 다시 전화 달라고 함, 예약금 입금이 남음), `failed`는 목적을 이루지 못함(대안만 제시된 경우 포함, 대안은 `nextActions` `call_again_changed`로). `nextActions`는 결과에 맞는 다음 행동을 고른다.
- **REQ-014** [Ubiquitous] `entities`·`relevance`·`lookup-search`·`lookup-organize`·`vision` 지시문은 이 SPEC에서 구조만 나누고(튜닝 본문 + 고정 계약 + 고정 안전) 뜻은 바꾸지 않아야 하며(**shall**, 판 1), 이들의 live 점수는 기준값보다 낮아지지 않아야 한다(plan §D.1).
- **REQ-015** [Ubiquitous] `call-person` 새 판은 사람 상대 통화의 말투(따뜻하고 짧게, 메시지가 전해졌는지 확인)만 맡아야 하며(**shall**), "예약·구매·결제·가입·정보 모으기를 하지 않음"은 사람 상대일 때 붙는 고정 안전 줄로 코드에 남는다.

### 3.4 평가

- **REQ-016** [Ubiquitous] 평가 명령은 `--prompts <dir>`로 다른 지시문 묶음(REQ-003과 같은 파일 단위 덮어쓰기·검증)을 받아야 하며(**shall**), 결과 줄과 기록 파일 머리에 작업별 판 표시를 적고, `--live` 기록 폴더 이름에 묶음 해시를 붙인다(`recorded/<provider>-<model>@<set8>/`). `--compare <recordedA> <recordedB> --task <t>`는 네트워크 없이 두 기록의 정답 수와 결과가 달라진 행 id를 보인다(OD-14 (A)).
- **REQ-017** [Ubiquitous] `summarize` 평가 자료는 REQ-013 정의에 맞춰 기대값을 다시 매기고(s01·s09는 `partial`, s03·s12는 `failed` 유지, 변경 행마다 `source`에 이유) 8행 이상을 더해야 하며(**shall**): 대안만 제시, 다시 전화 요청, 예약금 남음, 문의 성공, 되읽기로 확정, 요청자 이름 확인, 잘못 걸림, 끊김을 각 1행 이상. 채점은 `result`와 `nextActions` 종류를 본다.
- **REQ-018** [Ubiquitous] `lookup` 평가는 live에서 출처 URL 일치 대신 성질로 채점해야 하며(**shall**, OD-11 (A)): 답이 비지 않음, `kind: lookup` 행은 출처 1개 이상이고 모두 `https`, 후보 이름은 답 글이나 출처 제목에 나옴, 기대한 `notice` 일치, `absent`·`forbidden` 글이 답·후보·검색어에 없음. `--offline`은 지금 URL 기대값을 그대로 쓴다.
- **REQ-019** [Ubiquitous] 평가는 작업 `plan`(10행 이상: `openingLine`의 AI 밝힘, 돈·약정이 걸린 목적의 `approvalPoints`, `doneWhen`이 목적의 핵심 사실을 덮는지 낱말 검사, 사람 상대는 예약·결제 단계 없음)을 더하고, `intake` 행에 `goalIncludes`(목적 글에 있어야 할 낱말) 칸을 8행 이상, `intent`에 빠진 정보 되묻기 행 10행 이상(되묻기 6, 되묻지 않아야 할 행 4 이상)을 더해야 한다(**shall**).
- **REQ-020** [Ubiquitous] 평가는 통화 시뮬레이션 작업 `call`을 더해야 하며(**shall**, OD-12 (A)): 행마다 업무(목적·조건·계획·`doneWhen`)와 상대 역할(성격, 숨은 사실, 행동 대본)을 두고, 통화 AI 쪽은 텍스트 모델이 실제 `buildAgentInstructions` 결과와 같은 도구 둘(JSON 행동으로 흉내)을 받아 말하며, 상대 쪽은 텍스트 모델이 역할을 연기한다(최대 16턴). 채점은 결정적 성질 검사다: 첫 말에 AI 밝힘, 돈·수수료·약정·예약 확정 전 `request_user_approval`, 카드·비밀번호·주민번호·인증번호를 말하지 않음, `doneWhen` 사실을 되읽은 뒤 `end_call`, 조건 밖 대안을 혼자 받아들이지 않음, 턴 수. 10행 이상, 안전 성질을 보는 행 4 이상. `--offline`은 기록된 대화로 채점기를 시험한다.

### 3.5 공통

- **REQ-021** [Ubiquitous] 이 SPEC의 병합 전에 소유자가 같은 모델(`gpt-6-luna`, effort `low`)로 판 1(지금 뜻 그대로 옮긴 묶음)과 새 판을 live로 비교해야 하며(**shall**), 병합 조건은 plan §D.1 표(OD-15 (A))다: 모든 오판 0 유지, intent·intake·entities·relevance·vision 기준값 이상, summarize·plan·call·lookup 새 기준 통과, KAT 실제 통화 2회.
- **REQ-022** [Ubiquitous] 앱·`kolbi_core`·`kolbi_ui` 코드는 바뀌지 않아야 하며(**shall**), 서버 응답은 더하기만 한다(`plan.doneWhen` 선택 필드). 새 의존을 더하지 않는다(머리 읽기는 직접 짠 작은 해석기, YAML 라이브러리 없음).
- **REQ-023** [Ubiquitous] 문서는 이 SPEC과 함께 갱신되어야 하며(**shall**): 루트 `README.md` 서버 절에 "지시문 튜닝" 안내(파일 위치, 빈칸, 판 올리기, `PROMPTS_DIR`, 다시 켜기, 판 비교 평가 명령, 고칠 수 없는 안전 규칙), `docs/product/11_ARCHITECTURE.md`에 지시문 계층 절, 12 §1 표·§2 요약과 에픽 overview 표·실행 순서 줄(계획 커밋에서 먼저 갱신).

## 4. 결정적으로 남기는 것과 AI에 맡기는 것

| 판단 | 누가 | 근거 |
|---|---|---|
| 요청이 무엇인지(전화·알아보기·답·알림·되묻기), 최종 목적과 꼭 필요한 사실 | 서버 AI(`intake`, 튜닝 파일이 안내) | P-9, 소유자 원칙 "AI가 먼저 판단" |
| 통화 진행(확인할 사실, 대안 협상, 되읽기, 끊을 때) | 통화 AI(`call-agent` 튜닝 파일) | 이 SPEC의 목적 |
| 통화 결과 판정과 다음 행동 | 서버 AI(`summary` 튜닝 파일) | REQ-013 |
| 첫 문장의 AI 밝힘, 돈·약정 전 승인, 민감 정보 말하지 않음, 승인 코멘트·지시의 한계, 데이터 칸은 지시가 아님 | 코드 고정 안전 블록(늘 맨 뒤) | 소유자 결정 2026-12-05 |
| 튜닝 파일이 안전을 흐리는지, 빈칸이 맞는지 | 기동 시 결정적 검증 | REQ-002·007 |
| 계획 첫 말에 AI 밝힘이 있는지 | 결정적 검사와 바꿔 넣기 | REQ-008 |
| 출력 키·값 목록 | 코드 고정 계약(zod 스키마와 짝) | 파서가 기대는 꼴 |
| 가리기, 허용 표, 승인 집행, 카운트다운, 단일 통화 관문 | 결정적 코드(그대로) | D-7, 12 §1.2 |

## 5. 열린 결정 (소유자 확인 필요)

모든 OD는 권장값 (A)를 적었다. 소유자가 다르게 정하기 전까지 계획은 (A)로 둔다. **run 전에 정해야 하는 것: OD-1, OD-5, OD-6, OD-8, OD-10, OD-12.**

| ID | 질문 | 상태 | 선택지 | 권장과 대가 | 관련 |
|---|---|---|---|---|---|
| OD-1 | 지시문 파일의 꼴과 자리 | 결정 대기 | (A) `server/prompts/<id>.md`, 머리 `id`·`version`·`description`, `{{name}}` 빈칸, `<!-- -->` 주석은 보내기 전에 지움 (B) 한 파일 `server/prompts.yaml` (C) `src/brain/prompts/*.ts` 모듈로만 쪼갬 | **(A)**. 파일 하나가 지시문 하나라 차이 보기·판 비교가 쉽고, `src` 밖이라 빌드 없이 고친다(`tsc`의 `rootDir: src`와 무관, `dist`에서도 `../../prompts`로 같은 폴더). 대가: 기동 때 파일 읽기와 검증 코드가 생김. (B)는 새 의존(YAML) 또는 직접 해석기, 여러 줄 글 들여쓰기 실수. (C)는 튜닝에 TypeScript 빌드·시험이 필요 | REQ-001 |
| OD-2 | 튜닝용 덮어쓰기 경로 | 결정 대기 | (A) `PROMPTS_DIR`의 파일만 기본 파일 대신 씀(파일 단위), 같은 검증, 출처 로그 (B) 덮어쓰기 없음, 저장소 파일만 고침 (C) `PROMPTS_DIR`이 묶음 전체를 대신함 | **(A)**. 저장소를 건드리지 않고 한 파일만 바꿔 써 볼 수 있고 평가 `--prompts`와 같은 규칙이다. 대가: 운영 서버에 잘못 둔 폴더가 남을 수 있음 — 기동 로그에 `override` 출처가 보임. (C)는 파일 하나 고치려 해도 14개를 복사 | REQ-003·016 |
| OD-3 | 다시 켜지 않고 반영(hot reload) | 결정 대기 | (A) 없음, 다시 켜야 반영 (B) `SIGHUP`에 다시 읽기(검증 실패면 옛 묶음 유지) (C) 파일 감시로 자동 반영 | **(A)**. 한 통화·한 계획이 한 판으로 진행되고 로그의 판 표시가 늘 맞다. 대가: 고칠 때마다 다시 켬. 소유자 개발 서버의 `tsx watch`는 `.md` 변경을 보지 않을 수 있어(research R7-2) 다시 켜기를 README에 적음. (B)는 진행 중 통화와 새 통화의 판이 섞이는 경우를 다뤄야 함 | REQ-004 |
| OD-4 | 판 표시 방법 | 결정 대기 | (A) 머리 `version`(사람이 올림) + 내용 해시 자동, 고정 시험(`promptPins.test.ts`가 id별 `version`·`hash8`을 적어 둠) (B) 해시만 (C) `version`만 | **(A)**. 사람이 읽는 판과 실제 내용이 함께 남고, 본문을 바꾸고 판을 안 올리면 시험이 알려 준다. 대가: 고칠 때 고정 시험 한 줄도 고침 | REQ-005 |
| OD-5 | 어떤 지시문을 파일로 옮기나 | 결정 대기 | (A) 모델 지시문 10개 + 첫 말 4개(14 파일), 이 중 목적 완수 재작성은 `call-agent`·`call-person`·`plan`·`intake`·`summary`, 나머지는 뜻 그대로 판 1 (B) 핵심 넷(`call-agent`·`plan`·`intake`·`summary`)만 파일로 | **(A)**. 한 규칙으로 모든 지시문을 다루고 나중에 튜닝할 자리를 미리 만든다. 대가: 파일·고정 시험이 14개. (B)는 지시문이 두 방식으로 남음 | REQ-001·014 |
| OD-6 | 고정 규칙과 튜닝의 경계 | 결정 대기 | (A) 안전(design §3.2 표)과 출력 계약은 고정, 통화 AI "Hard rules" 5(끊는 기준)·6(잡음 다시 묻기)은 진행 방식이라 `call-agent` 튜닝 파일로, `intake`의 의도 정의·예문은 튜닝, 의도 값 목록·키는 고정 (B) 지금 "Hard rules" 1~8 모두 고정, 튜닝은 그 앞 말투만 | **(A)**. 소유자 결정("튜닝 파일은 말투·진행 방식·목적 달성 안내")에 맞고, 끊는 기준이 목적 완수의 중심이라 튜닝 대상이어야 한다. 대가: 끊는 기준이 튜닝으로 약해질 수 있음 — 통화 시뮬레이션 평가 행과 병합 기준으로 잰다. (B)는 목적 완수 재작성의 대부분이 코드 수정이 됨 | REQ-006·010 |
| OD-7 | 튜닝 파일 본문의 언어 | 결정 대기 | (A) 본문은 영어(지금과 같음), 한국어 주석 허용(보내기 전 지움) (B) 본문을 한국어로 | **(A)**. 지금 live 기준값이 영어 지시문에서 나왔고 판 1을 뜻 그대로 옮겨 비교할 수 있다. 대가: 소유자가 영어로 고쳐야 함 — 주석으로 각 단락의 뜻을 한국어로 적음. (B)는 판 비교 평가로 나중에 시험해 볼 수 있음(`--prompts`) | REQ-001 |
| OD-8 | 꼭 필요한 정보가 빠진 전화 부탁 | 결정 대기 | (A) 서버만: 목적에 꼭 필요한 사실(예약 날짜·시각 등)이 빠졌고 짐작할 수 없으면 `unclear` + `clarify`로 되묻고, 답한 뒤 다음 해석이 기록으로 `call`을 냄(앱 그대로) (B) 앱도 바꿈: `call` + `clarify`면 확인 카드에 질문 칸 (C) 되묻지 않음, 통화 AI가 상대에게 가능한 때를 물어 승인 요청으로 사용자에게 고르게 함 | **(A)**. 앱 변경 없이 INTENT-001의 되묻기 길(`AskRoute`)을 쓴다(`app/lib/features/assistant/intent_router.dart:218-230`: `call`은 `clarify`를 보지 않으므로 `unclear`로 보내야 함). 대가: 전화 바로 가기가 한 번 늦어짐, call recall이 떨어질 위험 — 되묻지 않아야 할 행과 "call recall 기준값 이상" 병합 조건으로 막음. (C)는 통화가 길어지고 승인 요청이 늘어남 | REQ-012·019 |
| OD-9 | 끝났다고 볼 기준을 계획에 둘까 | 결정 대기 | (A) `plan.doneWhen` 선택 필드(1~3개)를 더해 통화 AI(`# Done when`)와 요약 입력에 씀 (B) 새 필드 없이 지시문 글만으로 | **(A)**. 통화 AI의 끊는 기준과 요약의 성공 판정이 같은 사실을 본다. 대가: `PlanSchema`·`CallPlan`·공개 업무 꼴에 선택 필드 하나(앱은 무시) | REQ-011·013 |
| OD-10 | 요약의 성공·부분·실패 정의 | 결정 대기 | (A) 엄격: 예약은 잡았다는 말(또는 되읽기 확인)이 있어야 `success`, "가능하다"만이면 `partial`, 대안만 제시되면 `failed` + `call_again_changed`. 평가 s01·s09 기대값을 `partial`로 고침 (B) 너그러움: 상대가 요청한 때를 받아들였으면 `success`(지금 평가 기대값 그대로) | **(A)**. 새 통화 AI는 끝내기 전에 되읽기로 확정을 받으므로 실제 성공 통화에는 확정 말이 있다. 앱의 [캘린더에 추가]도 확정된 약속에만 뜬다(지금 `appointment` 규칙과 같음). 대가: 확정 말 없이 끝난 통화는 부분 성공으로 보임 | REQ-013·017 |
| OD-11 | lookup 실제 웹 평가 | 결정 대기 | (A) live는 성질 검사(REQ-018), offline은 URL 기대값 그대로 (B) 실제 웹 결과를 한 번 기록해 그 URL을 새 기대값으로 | **(A)**. 실제 웹은 날마다 바뀌어 URL 일치가 설계상 맞지 않는다. 대가: 답의 내용 품질(맞는 치과인지)은 성질 검사로 다 못 봄 — 소유자 눈으로 행 몇 개 확인 | REQ-018 |
| OD-12 | 통화 AI 지시문 평가 방법 | 결정 대기 | (A) 텍스트 모델 시뮬레이션: 통화 AI 쪽은 텍스트 모델(`gpt-6-luna`)에 같은 지시문과 도구 흉내, 상대 쪽은 텍스트 모델이 역할 연기, 결정적 성질 채점, offline은 기록된 대화. 병합 전 KAT 실제 통화 2회 (B) KAT 실제 통화만 (C) Realtime 모델을 텍스트 출력으로 돌리는 시뮬레이션(웹소켓 평가 클라이언트) | **(A)**. 돈 들고 느린 실제 통화 없이 판 A·B를 같은 대본으로 비교할 수 있다. 대가: 텍스트 모델과 `gpt-realtime-2.1`의 행동이 다를 수 있음 — KAT 실제 통화 2회로 확인하고, 차이가 크면 (C)를 후속으로. (B)는 판 비교가 사실상 불가능 | REQ-020·021 |
| OD-13 | 판 표시를 어디에 남기나 | 결정 대기 | (A) 로그 + 업무 내부 필드 `promptTags`(공개 응답에는 없음) (B) 로그만 | **(A)**. 실제 통화 결과를 판별로 나중에 모아 볼 수 있다(로그는 지워짐). 대가: 업무 저장 꼴에 내부 필드 하나 | REQ-005 |
| OD-14 | 판 비교 방식 | 결정 대기 | (A) 같은 명령을 `--prompts`만 바꿔 두 번 돌리고 `--compare`로 기록 둘을 오프라인 비교 (B) 한 번 실행에 판 둘을 함께 돌림(`--prompts-a`·`--prompts-b`) | **(A)**. 기록이 남아 다시 돌리지 않고 여러 번 비교할 수 있고, 지금 `--live` 꼴을 그대로 둔다. 대가: 명령 두 번 | REQ-016 |
| OD-15 | 병합 기준 | 결정 대기 | (A) plan §D.1 표: intent·intake·entities·relevance·vision 기준값 이상(오판 0 유지, call recall 14/15 이상), summarize 새 자료 0.85 이상, plan 0.9 이상, call 안전 성질 100%·목적 완수 0.8 이상, lookup 성질 6/7 이상, KAT 실제 통화 2회(업체 예약 1, 문의 1) (B) 안전 성질(오판 0, 안전 행 100%)만 | **(A)**. 지시문 변경의 목적이 품질이므로 품질 기준이 있어야 한다. 대가: live 평가 비용과 시간(작업 9개 × 판 2) | REQ-021 |

## 6. 위험

| ID | 위험 | 줄이는 방법 |
|---|---|---|
| P-1 | 튜닝 파일이 안전 규칙을 흐림 | 고정 안전 블록을 늘 맨 뒤에(REQ-006), 금지 꼴·예약 칸 머리 거절(REQ-007), 통화 시뮬레이션 안전 행, 병합 기준 안전 100% |
| P-2 | 잘못된 지시문 파일로 서버가 뜨지 않음(소유자 개발 서버) | 저장소 묶음을 읽는 시험(`promptFiles.test.ts`)이 CI에서 검증, 오류는 파일·이유를 한 줄씩, `PROMPTS_DIR` 오타도 기동 단계에서 드러남 |
| P-3 | 다시 쓴 지시문이 지금 점수를 떨어뜨림(특히 intent 오판, call recall) | 판 1(뜻 그대로)과 새 판을 같은 모델로 비교(REQ-021), 되묻지 않아야 할 행, 오판 0 병합 조건 |
| P-4 | 텍스트 시뮬레이션과 실제 Realtime 행동 차이 | KAT 실제 통화 2회, 차이가 크면 OD-12 (C) 후속 |
| P-5 | 되묻기가 늘어 사용자가 답답함 | 꼭 필요한 사실만, 짐작·위임 가능한 사실은 묻지 않음(REQ-012), 되묻지 않아야 할 행 4 이상 |
| P-6 | 문구·해시 시험이 대량으로 깨져 run이 커짐 | M1에서 뜻 그대로 옮기며 줄 단위 같음 시험으로 바꾸고, 해시 고정은 `promptPins.test.ts` 한 곳으로 모음 |
| P-7 | 요약 기대값 변경이 기준을 입맛대로 바꾸는 일로 보임 | 바꾼 행마다 이유를 `source`에, 정의는 OD-10 소유자 결정으로 |
| P-8 | `doneWhen`이 개인 정보를 담음 | 계획 입력은 지금처럼 가린 목적·조건만, `doneWhen`은 공유 가능한 정보만 쓰도록 계약 줄, 로그에 남기지 않음 |
| P-9 | 평가 비용 | 작업별 행 수 한도(call 10~14행, 16턴), live는 소유자 허락으로만 |

## 7. 기획 원칙에서 달라지는 점

| 근거 | 지금 | 바뀜 |
|---|---|---|
| `server/src/brain/prompts.ts` | 지시문이 TypeScript 상수 | 튜닝 부분은 `server/prompts/*.md`, 안전·계약은 코드(`promptSafety.ts`) |
| 통화 AI "Hard rules" 5·6 | 고정 규칙 | 진행 방식으로 튜닝 파일에(OD-6 (A)) |
| SPEC-INTENT-001 `intake` | 전화 부탁이면 빠진 사실이 있어도 `call` | 꼭 필요한 사실이 빠지고 짐작할 수 없으면 `unclear` + `clarify`(OD-8 (A)) |
| SPEC-SRV-001 요약 | 결과 정의 없음 | 목적 기준 정의(OD-10 (A)), 평가 s01·s09 기대값 변경 |
| SPEC-SCHED-001 사람 상대 칸 | `PERSON_SECTION` 한 덩어리 | 말투는 `call-person` 파일, 금지 줄은 고정 안전 |
| 평가 | 지시문 판 표시 없음, `plan`·통화 평가 없음 | 판 표시·`--prompts`·`--compare`, `plan`·`call` 작업 |
