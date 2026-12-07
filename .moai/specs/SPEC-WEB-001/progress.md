# SPEC-WEB-001 진행 기록

판 0.1.0(draft, 첫 계획, 열린 결정 OD-1~OD-10 소유자 결정 대기). 작업 트리 `wt-web-001`, 브랜치 `feat/SPEC-WEB-001`, base `ebb40bc`(PR #19 병합 직후 main).

## §A 계획 단계 기록

| 날짜 | 한 일 | 근거 |
|---|---|---|
| 2026-12-07 | 출처 읽기: 12 §1 표·§2.15·§2.16·§2.18·§4(R-15·R-17·R-20)·§5, 10 F-WEB-01~11·R0~R3·OD-A1·OD-A5·OD-A7, 11 §4.13, 에픽 개요 D-1~D-15·§5, SPEC-AGENT-001 문서 6개(꼴 참고) | `research.md` |
| 2026-12-07 | 코드 조사: 서버 `agent/registry.ts`·`allowlist.ts`·`runService.ts`·`mask.ts`·`evidenceStore.ts`·`planner.ts`·`tools/*`, `brain/promptSafety.ts`·`models/search.ts`·`lookupService.ts`, `config.ts`·`container.ts`·`http/app.ts`, `routines/openUrl.ts`·`types.ts`, `package.json`, 앱 `run_card.dart`·`run_record_sheet.dart`·`chat_runs.dart`·`agent_models.dart`·`lookup_answer_block.dart`·`platform_url_opener.dart` | `research.md` R1~R6 |
| 2026-12-07 | SPEC ID 검사: `[[ "SPEC-WEB-001" =~ ^SPEC(-[A-Z][A-Z0-9]*)+-[0-9]{3}$ ]]` → `PASS`, `.moai/specs/SPEC-WEB-001` 없음 확인 | — |
| 2026-12-07 | 산출물 6개 작성(판 0.1.0): `spec.md`(REQ 22), `acceptance.md`(AC 22), `plan.md`(M1~M7, OD-1~OD-10 열림), `design.md`, `research.md`, 이 파일 | — |

검증하지 못한 것: 서버 시험·평가 기준값을 재지 않았다(이 단계는 문서만, 서버를 띄우지 않음). `research.md` R7의 여덟 가지는 plan §F에서 확인한다.

## §B 소유자 결정

아직 없음. plan §B의 OD-1~OD-10이 모두 열림이다. 오케스트레이터가 묻는다.

## §E.1 Plan-phase Audit-Ready Signal

```yaml
plan_status: audit-ready
plan_complete_at: 2026-12-07
plan_version: 0.1.0
tier: L
req_count: 22
ac_count: 22
milestones: [M1, M2, M3, M4, M5, M6, M7]
pr_split: {pr1: [M1, M2, M3, M4, M5], pr2: [M6, M7]}
open_decisions: [OD-1, OD-2, OD-3, OD-4, OD-5, OD-6, OD-7, OD-8, OD-9, OD-10]
decide_before_pr1_run: [OD-1, OD-2, OD-3, OD-5, OD-6, OD-7, OD-8, OD-9, OD-10]
decide_before_pr2_run: [OD-4]
```

## §E.2 Run-phase Evidence

_<pending run-phase>_

## §E.3 Run-phase Audit-Ready Signal

_<pending run-phase>_

## §E.4 Sync-phase Audit-Ready Signal

_<pending sync-phase>_
