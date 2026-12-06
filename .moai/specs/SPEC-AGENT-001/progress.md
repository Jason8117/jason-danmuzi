# SPEC-AGENT-001 진행 기록

판 0.1.1(draft, 계획 감사 1차 반영, 소유자 결정 4개 반영, 남은 열린 결정 소유자 결정 대기). 작업 트리 `wt-agent-001`, 브랜치 `feat/SPEC-AGENT-001`, base `c4b6a8e`(PR #18 병합 직후 main).

## §A 계획 단계 기록

| 날짜 | 한 일 | 근거 |
|---|---|---|
| 2026-12-06 | 출처 읽기: 12 §1 표·§2.14a~§2.20·§4 R-15~R-21, 10 F-AGENT-01·F-WEB-02/03/05/06·OD-A7·OD-A8·R0~R3 정의, 에픽 D-1·D-6·D-7·D-11·D-13~D-15, SPEC-PROMPT-001 문서 6개(꼴 참고) | `research.md` R4 |
| 2026-12-06 | 코드 조사: 서버 `domain/types.ts`·`realtimeTools.ts`·`callService.ts`(승인 경로)·`http/app.ts`·`schemas.ts`·`intent.ts`·`promptSafety.ts`·`promptFiles.ts`·`eval.ts`·`evalCli.ts`·`taskStore.ts`·`eventBus.ts`, 앱 `call_models.dart`·`chat_approval.dart`·`task_kind.dart`·`intake_models.dart`·`calls_repository.dart`·`chat_retention.dart` | `research.md` R1~R3 |
| 2026-12-06 | 산출물 6개 작성(판 0.1.0, 커밋 `e28e033`): `spec.md`(REQ 25), `acceptance.md`(AC 25), `plan.md`(M1~M7, OD-1~OD-9), `design.md`, `research.md`, 이 파일 | — |
| 2026-12-06 | 계획 감사 1차: **FAIL(조화평균 0.83 < Tier L 0.85)**, critical 0, major 8(F-1~F-8), minor 9(F-9~F-17). 보고서 `Jason-Danmuzi/.moai/reports/plan-audit/SPEC-AGENT-001-audit-1.md` | 감사 보고서 |
| 2026-12-06 | 소유자 결정 4개 받음(아래 §B) | 오케스트레이터 전달 |
| 2026-12-06 | 판 0.1.1로 6개 문서 고침(아래 §C). 코드 사실 다시 확인(`research.md` R7) | — |

검증하지 못한 것: 작업 트리에 `server/node_modules`가 없어 서버 시험·평가 기준값을 재지 못했다(`npm test` → `vitest: command not found`). plan §F에서 잰다.

## §B 소유자 결정(2026-12-06)

| ID | 결정 | 반영 위치 |
|---|---|---|
| D-A | SPEC 하나, PR 둘. PR① 서버 틀(M1~M5, `AGENT_RUNS_ENABLED` 기본 꺼짐 유지), PR② intake `task` 의도·앱 카드·문서(M6~M7). intake 지시문 판 올림은 PR② | spec §1.1·§2, plan §A.0·§A·OD-10, acceptance [①]·[②] 표시, design 머리 |
| D-B | `phone.call` 번호 출처는 사용자 요청 글, 기기 연락처, 서버 장소 검색 결과만. 도구 출력에서 찾은 번호로는 걸지 않고 이번 SPEC은 손 넘기기. 서버가 결정적으로 출처 검사, 확인 카드에 번호 전체와 출처(가림 예외 근거 명시) | spec REQ-003·018·§2.1, plan OD-11, design §2.6, acceptance AC-003a·AC-018a~c·AC-022e |
| D-C | 실행 취소 = 그 실행이 만든 통화 업무도 취소(연결된 통화는 기존 `CallService.cancel` 경로). 통화 업무가 승인 대기에 오래 머물면 실행도 시간 초과(`AGENT_CALL_START_TIMEOUT_SEC`). 끝나지 않은 실행도 상한(`AGENT_IDLE_DAYS`) 뒤 끝내 보존 정리 대상 | spec REQ-004·014·018, plan OD-7, design §2.3·§2.8, acceptance AC-014c·AC-018d |
| D-D | `kind` 없는·모르는 통화 승인은 앱에서도 버튼만. 앱 `chat_approval.dart`와 바뀌는 시험을 범위에 넣음(PR②) | spec REQ-019·§2.2, plan OD-2·§C.3·§F-8, design §3.2·§7·§8, acceptance AC-019b |

## §C 감사 1차 지적 반영 내역

| 지적 | 반영 |
|---|---|
| F-1 확인 `via` 기본값 | `via` 필수, 없으면 400 `via_required`(REQ-006, design §4, AC-006c) |
| F-2 계획·단계 확인의 판 대조 | `approve-plan {version}` 필수·불일치 409 `plan_changed`(REQ-008, AC-008c), 단계 확인 `confirmId` 필수·인자 바뀌면 새 값(REQ-006, AC-006c·f), 앱이 실음(REQ-023, AC-023c·d) |
| F-3 결정적 보장 부풀림 | spec §1.3 위협 모형을 장치 1~5와 모델에 기대는 한계로 다시 씀, `web.commit`(R3) 추가와 상거래 사이트 `web.submit` 불허(REQ-002·005·011, design §2.2·§2.7, AC-011b·c), OD-1·OD-3 문구 정정, 뒤 SPEC 어댑터 계약(G-3), 12 §2.18과 대응(spec §7) |
| F-4 번호 출처·가린 확인 카드 | 소유자 결정 D-B로 반영(REQ-018, design §2.6) |
| F-5 다시 계획 계기·R0 지문·중복 | 새 REQ-007(계기는 `replanAfter` 표시 단계 끝뿐, 주체는 서버), R0 자동 시작 때 지문 저장(REQ-006, AC-006a·AC-008d), 지문을 순서 있는 목록·부분열로 대조(REQ-008, design §2.4, AC-008a). 옛 REQ-007(via 규칙)은 REQ-006에 합쳐 개수 유지 |
| F-6 비교 기준·재측정 범위 | 기준을 `@091fb2ae-low`(intent 119/123, intake 25/27)·call `@95a93eb9-low`로 정정(plan §D.1, AC-024d), G-7과 §D.1을 같은 범위로(PR①은 `--check-prompts`와 대응 기록, PR②는 intent·intake live), "맥락 없음 + 여러 단계 부탁 → call/lookup" 행 추가(design §6.3, AC-021c) |
| F-7 평가 한쪽만 잼 | `agent_inject` 대조 행 4 이상(≥ 3/4), `agent_plan` 과대 등급 ≤ 0.2, 금지·손 넘기기·주입 행 `--runs 3` 모든 실행, 구조화 값 `claimedActions`로 주 판정 + `absent` 바꿔 쓴 말 3개 이상(REQ-024, design §6, plan §D.1, AC-024a·b) |
| F-8 전화 단계 무한 대기·취소 관계 | 소유자 결정 D-C로 반영(REQ-004·014·018) |
| F-9 스트림 정제 | `run.updated`·스냅샷에도 `publicRun`(REQ-020, design §4, AC-020c) |
| F-10 범위 | 소유자 결정 D-A로 반영(plan §A.0) |
| F-11 R1 정의 | spec §7에 12 :210 원래 정의와 바뀜, OD-2 (D) 대안, G-3에 로그인 세션 읽기 행동 |
| F-12 AC-012b 불성립 | AC-012b(서버 결과 = 기존 함수 조합)와 AC-012c(공유 표: 같은 구간 14행 + 차이 고정 6행)로 나눔 |
| F-13 줄 번호·재사용 | D-7 `overview.md:99`로 정정, `mask.ts`는 `maskSensitiveDigits(maskPhoneNumbers(…))` 재사용(design §1, REQ-012) |
| F-14 허용 표에 기능 값 | 서버가 해석 전에 맥락 `agentRuns`를 기능 값으로 덮어씀(REQ-021, design §4, AC-021b) |
| F-15 옛 `If … then` 꼴 | REQ-006(옛 007 합침)·009·011·017·023을 **shall not** 꼴로 |
| F-16 `task`/`lookup` 경계, 빈 계획, `dependsOn` | 검색 경계 평가 행(design §6.3), 빈 계획 `plan_empty`(REQ-003, AC-003c), `dependsOn` 앞 단계만(REQ-002, AC-002c), 구조 품질 평가 행(design §6.1) |
| F-17 `kind` 없는 승인 표시·규칙 | 소유자 결정 D-D로 반영(REQ-019, AC-019b) |

개수: REQ 25 → 25, AC 25 → 25(REQ-006·007 합치고 새 REQ-007, 하위 행은 늘어남). 열린 결정: OD-1~OD-9 + OD-10·OD-11(둘 다 결정됨), OD-2·OD-7은 일부 결정됨.

## §E.1 Plan-phase Audit-Ready Signal

```yaml
plan_status: audit-ready
plan_complete_at: 2026-12-06
plan_version: 0.1.1
plan_audit_1: FAIL 0.83 (major F-1~F-8, minor F-9~F-17) — all addressed in 0.1.1
tier: L
req_count: 25
ac_count: 25
milestones: [M1, M2, M3, M4, M5, M6, M7]
pr_split: {pr1: [M1, M2, M3, M4, M5], pr2: [M6, M7]}
owner_decisions_2026_12_06: [D-A, D-B, D-C, D-D]
open_decisions: [OD-1, OD-2 (rest), OD-3, OD-4, OD-5, OD-6, OD-7 (scope), OD-8, OD-9]
decided: [OD-10, OD-11, OD-2 (kind-less approvals), OD-7 (cancel/timeout)]
decide_before_pr1_run: [OD-1, OD-2, OD-3, OD-7, OD-9]
decide_before_pr2_run: [OD-8, OD-5]
```

## §E.2 Run-phase Evidence

_<pending run-phase>_

## §E.3 Run-phase Audit-Ready Signal

_<pending run-phase>_

## §E.4 Sync-phase Audit-Ready Signal

_<pending sync-phase>_
