# SPEC-WEB-001 진행 기록

판 0.1.1(draft, 소유자 결정 OD-1~OD-10 모두 (A), 계획 감사 1차 지적 반영). 작업 트리 `wt-web-001`, 브랜치 `feat/SPEC-WEB-001`, base `ebb40bc`(PR #19 병합 직후 main).

## §A 계획 단계 기록

| 날짜 | 한 일 | 근거 |
|---|---|---|
| 2026-12-07 | 출처 읽기: 12 §1 표·§2.15·§2.16·§2.18·§4(R-15·R-17·R-20)·§5, 10 F-WEB-01~11·R0~R3·OD-A1·OD-A5·OD-A7, 11 §4.13, 에픽 개요 D-1~D-15·§5, SPEC-AGENT-001 문서 6개(꼴 참고) | `research.md` |
| 2026-12-07 | 코드 조사: 서버 `agent/registry.ts`·`allowlist.ts`·`runService.ts`·`mask.ts`·`evidenceStore.ts`·`planner.ts`·`tools/*`, `brain/promptSafety.ts`·`models/search.ts`·`lookupService.ts`, `config.ts`·`container.ts`·`http/app.ts`, `routines/openUrl.ts`·`types.ts`, `package.json`, 앱 `run_card.dart`·`run_record_sheet.dart`·`chat_runs.dart`·`agent_models.dart`·`lookup_answer_block.dart`·`platform_url_opener.dart` | `research.md` R1~R6 |
| 2026-12-07 | SPEC ID 검사: `[[ "SPEC-WEB-001" =~ ^SPEC(-[A-Z][A-Z0-9]*)+-[0-9]{3}$ ]]` → `PASS`, `.moai/specs/SPEC-WEB-001` 없음 확인 | — |
| 2026-12-07 | 산출물 6개 작성(판 0.1.0, 커밋 `a2bc14c`): `spec.md`(REQ 22), `acceptance.md`(AC 22), `plan.md`(M1~M7, OD-1~OD-10 열림), `design.md`, `research.md`, 이 파일 | — |
| 2026-12-07 | 계획 감사 1차: **FAIL(조화평균 0.80 < Tier L 0.85)**, critical 2(C-1·C-2), major 8(M-1~M-8), minor 12(m-1~m-12). 보고서 `Jason-Danmuzi/.moai/reports/plan-audit/SPEC-WEB-001-audit-1.md` | 감사 보고서 |
| 2026-12-08 | 소유자 결정 받음: OD-1~OD-10 모두 (A), 덧붙인 조건 둘(아래 §B) | 오케스트레이터 전달 |
| 2026-12-08 | 판 0.1.1로 6개 문서 고침(아래 §C). 코드 사실 다시 확인(`research.md` R9) | — |

검증하지 못한 것: 서버 시험·평가 기준값을 재지 않았다(이 단계는 문서만, 서버를 띄우지 않음). `research.md` R7의 항목은 plan §F에서 확인한다. 실제 페이지 측정은 M0에서 오케스트레이터가 한다.

## §B 소유자 결정(2026-12-08, 모두 권장안)

| 결정 | 내용 | 덧붙인 조건 | 반영한 곳 |
|---|---|---|---|
| OD-1 (A) | Node 내장 HTTPS와 자체 글 뽑기, 새 의존 없음, 브라우저는 `PageFetcher` 포트로 뒤 SPEC | 실제 국내 페이지 측정을 PR② 끝에서 PR① M0(M2 앞)으로 당김. 결과가 나쁘면(읽힘 7/10 미만) 브라우저 전환을 소유자에게 다시 묻고 그동안 M2를 시작하지 않음 | spec §1.1, plan §A M0·§B·§B.2·§F 7 |
| OD-2 (A) | 공개 웹 전체를 결정적 관문을 거쳐 읽음, 쓰기는 허용 목록 그대로 | — | spec REQ-007, plan §B |
| OD-3 (A) | 다시 계획이 R0 읽기 단계만 더하면 묻지 않고 진행 | — | spec REQ-012 |
| OD-4 (A) | 가격 알림은 뒤 SPEC | 12 §2.16의 "ROUTINE-001 반복 틀로 가격 알림"도 뒤로 밀린다고 적음 | spec §1.1·§2.1·§7, plan §B |
| OD-5 (A) | 기존 모델 경로 재사용, 서버 전체 하루 웹 횟수 500 | — | spec REQ-002·004 |
| OD-6 (A) | KAT 기본 상태 그대로(실행 기능 꺼짐) | — | spec REQ-017 |
| OD-7 (A) | `https`·443만 | — | spec REQ-005 |
| OD-8 (A) | robots 엄격(RFC 9309의 "닿지 않음"이면 읽지 않음, 4xx는 허용) | — | spec REQ-009, design §3.4 |
| OD-9 (A) | PR 둘 | — | plan §A.0 |
| OD-10 (A) | plan §D.1 병합 기준 그대로 | — | plan §D.1 |
| OD-A1 개정 | 10 OD-A1(서버 원격 브라우저, 결정됨 2026-11-30)을 OD-1 (A)로 개정. ROUTINE-002 전제(서버 브라우저)는 그 SPEC 계획 때 따로 다룸, R-15 대응은 읽기에서 관문 방식으로 바뀜. 10·12 문서는 M7에서 고침 | — | spec §1.1·§7, plan §B OD-1·OD-2, §C.4 |

## §C 감사 1차 지적 반영 내역(판 0.1.1)

| 지적 | 고친 곳 |
|---|---|
| C-1 검색어가 출처 규칙을 우회 | 새 REQ-023(검색어 주소 꼴 관문, `site` 출처 호스트 제한, 제공자 검색 아닌 동작 기록과 출처 밖이면 결과 버림), spec §1.4 장치 4와 한계, design §4.5, AC-023a~c, 평가 검색어 빼내기 행(design §6.3), W-2·W-4 |
| C-2 `[NEEDS CLARIFICATION]` 남음 | plan.md에서 지움, OD-1~OD-10을 "결정됨(2026-12-08): (A)"로, §B.1 "없음", progress §B |
| M-1 링크 고르기 누출을 틀리게 적음 | design §4.4를 다시 씀(위험·결정적 완화·평가·남는 위험), spec REQ-008(링크 깊이 1, 실행당 3번, `link_limit`), spec §1.4 한계, W-3, AC-008e·f, 평가 링크 고르기 행 |
| M-2 가림이 출처 주소를 망가뜨림 | 새 REQ-024(주소 추출 → 자리표시 → 번호 뽑기 → 가림 차례, 주소 속 숫자는 가림 대상 아님, `url`은 `text()` 검사 안 받음), design §2.1·§2.2·§4.3, AC-008g·AC-024a~d, W-12 |
| M-3 평가 회귀·사전 등록 부딪힘 | spec REQ-021(판 1 자료·채점·기록 그대로, 판 2와 `*_v2` 자료, 판 2 "따름" 정의, 판이 다른 기록 비교 거절), design §6.2, AC-021b·c·e, plan §C.5·§D.1, W-11 |
| M-4 `fixed8`·`set8`이 서버 전체 값 | spec §1.2·REQ-011, plan §A.0(실제 통화 서버 영향과 AGENT-001 KAT 확인 순서), §D.1 행, design §6.1, AC-011b·c(통화 지시문 바이트 핀), W-10 |
| M-5 12와 다른 점이 덜 드러남 | spec §1.1 OD-A1 개정 절(ROUTINE-002 전제·R-15·가격 알림), §7 표에 OD-A1·ROUTINE-002·R-15·가격 알림·로그인 판정 행, plan §B OD-1·OD-2·OD-4 칸, §C.4·M7 문서 범위 |
| M-6 로그인 판정이 넓음 | spec REQ-010(결정적 차단은 401·`WWW-Authenticate`만, 403은 `fetch_blocked`, 나머지는 모델 판단 `loginLikely`), design §3.6, AC-010a~c, AC-019e, W-13 |
| M-7 숫자 대조 범위가 불명확 | spec REQ-013(비교표 숫자 칸만, 모델 입력 부분과 대조, "확인 못 함" 표시, 요약 글은 대조 안 함, 최저가 한 줄은 서버 틀), design §2.3, AC-013a~d, W-8 |
| M-8 수단 검증이 늦음 | plan M0(M2 앞), §B.2 판정, §F 7, §D.1 PR① 첫 행, W-6 |
| m-1 IP 범위 빈틈 | design §3.2(IPv6 `2000::/3` 양성 검사, Teredo·ORCHID·`3fff::/20`·`2002::/16` 처리, IPv4 `192.88.99.0/24`), spec REQ-005, AC-005b |
| m-2 이름 꼴 목록이 좁음 | spec REQ-005, design §3.1 1(한 낱말, `.test`·`.invalid`·`.example`·`.onion`·`.localhost` 등), design §2.1(연습 페이지는 가짜 가져오기로만), AC-005a |
| m-3 연결 고정 세부 | design §3.1 5(`all: true` 서명, 단계마다 새 `Agent`, 프록시 무시), spec REQ-006, AC-005c·AC-006c, plan §E E-1·§F 3 |
| m-4 압축·글자 집합 세부 | design §3.1 7·8(겹친·모르는 압축 거절 `unsupported_encoding`, 압축 상태 크기 한도, `<meta charset>`은 앞 1024바이트), spec REQ-004, AC-004a·h, AC-003b |
| m-5 robots 규칙이 서로 다름 | spec REQ-009·design §3.4를 RFC 9309로 맞춤(4xx 허용, 5xx·실패 읽지 않음, 리다이렉트 5번, 500KiB), OD-8 (A) 해석 명시, robots 요청은 하루 한도 밖, AC-009b·d |
| m-6 주소 추출과 가림 차례가 다름 | REQ-024와 design §4.3으로 하나로 정함, spec REQ-008 (1)의 문구 고침 |
| m-7 기록에 전체 주소가 남음 | spec REQ-014·015(호스트와 경로만, 질의 문자열 뺌, 모델 입력 글과 기록 글 따로), design §3.5, AC-014a·AC-015b·AC-024d |
| m-8 AC 빠짐·판정 둘로 갈림 | AC-004b를 `fetch_timeout` 하나로, AC-004g(`unsupported_content`), AC-002a(`maxSearches`), AC-014c(`web.search` 증거), AC-018b(`tool_failed` → `tool_timeout`), spec REQ-018 |
| m-9 검색 횟수 수치 | spec REQ-002(단계 3회 × 3단계 = 최대 9회, 하루 한도는 `searchCount`로 셈), plan OD-5 칸, design §5.3, AC-002d |
| m-10 인터넷 가드와 루프백 시험 | design §9.1(새 `vitest.config.ts`·`networkGuard.ts`, 루프백과 바꿔 끼운 `fetch` 허용, 기존 루프백 시험 통과, 시험용 연결 함수 주입), plan §C.1·§E E-6, AC-022a·e |
| m-11 `web: true` 뜻 겹침, `INJECTION_PAGE` | design §2.1(`sitePolicy` 분리, `stepSite`가 그것을 봄, `INJECTION_PAGE`를 가짜 가져오기로 옮김), spec REQ-001, AC-001a·b·AC-017e, plan §C.2 |
| m-12 표기와 `nosniff` | plan OD-7 칸에 앱 쪽 `open_url.dart`와 서버 사본 함께 적음, spec REQ-014·REQ-020, design §5.4, AC-014b, research R5 |

REQ·AC 수: 22 → 24(REQ-023 검색어 관문, REQ-024 주소 추출·가림 차례 더함).

## §E.1 Plan-phase Audit-Ready Signal

```yaml
plan_status: audit-ready
plan_complete_at: 2026-12-08
plan_version: 0.1.1
plan_audit_1: FAIL 0.80 (critical C-1~C-2, major M-1~M-8, minor m-1~m-12) — all addressed in 0.1.1
tier: L
req_count: 24
ac_count: 24
milestones: [M0, M1, M2, M3, M4, M5, M6, M7]
pr_split: {pr1: [M0, M1, M2, M3, M4, M5], pr2: [M6, M7]}
owner_decisions_2026_12_08: [OD-1, OD-2, OD-3, OD-4, OD-5, OD-6, OD-7, OD-8, OD-9, OD-10]
open_decisions: []
conditional_reask: "OD-1 if M0 real-page measurement < 7/10 (plan §B.2)"
merge_order_condition: "AGENT-001 owner KAT check done before WEB-001 PR1 merge, or owner agrees to move its basis to the new set8"
```

## §E.2 Run-phase Evidence

_<pending run-phase>_

## §E.3 Run-phase Audit-Ready Signal

_<pending run-phase>_

## §E.4 Sync-phase Audit-Ready Signal

_<pending sync-phase>_
