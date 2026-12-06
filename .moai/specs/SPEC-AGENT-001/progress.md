# SPEC-AGENT-001 진행 기록

판 0.1.0(draft, 열린 결정 9개 소유자 결정 대기). 작업 트리 `wt-agent-001`, 브랜치 `feat/SPEC-AGENT-001`, base `c4b6a8e`(PR #18 병합 직후 main).

## §A 계획 단계 기록

| 날짜 | 한 일 | 근거 |
|---|---|---|
| 2026-12-06 | 출처 읽기: 12 §1 표·§2.14a~§2.20·§4 R-15~R-21, 10 F-AGENT-01·F-WEB-02/03/05/06·OD-A7·OD-A8·R0~R3 정의, 에픽 D-1·D-6·D-7·D-11·D-13~D-15, SPEC-PROMPT-001 문서 6개(꼴 참고) | `research.md` R4 |
| 2026-12-06 | 코드 조사: 서버 `domain/types.ts`·`realtimeTools.ts`·`callService.ts`(승인 경로)·`http/app.ts`·`schemas.ts`·`intent.ts`·`promptSafety.ts`·`promptFiles.ts`·`eval.ts`·`evalCli.ts`·`taskStore.ts`·`eventBus.ts`, 앱 `call_models.dart`·`chat_approval.dart`·`task_kind.dart`·`intake_models.dart`·`calls_repository.dart`·`chat_retention.dart` | `research.md` R1~R3 |
| 2026-12-06 | 계획에 큰 영향을 준 사실: (1) 앱은 모르는 업무 `kind`를 "알 수 없는 작업"으로 보여 실행을 `/v1/tasks`와 분리, (2) 앱은 모르는 `intent`를 `unclear`로 읽어 새 의도는 맥락 플래그로만 허용, (3) 앱의 버튼만 받는 승인 종류가 돈 셋 + 모름뿐이라 R3 대응을 거기에 맞춤(회귀 없음), `kind`가 없는 승인은 지금 말로도 받는 틈을 OD-2에 적음, (4) 서버 업무 저장소에 보존 기한이 없어 실행 저장소에만 기한을 둠, (5) 승인 결정의 `via`가 `schemas.ts`에서 버려져 실행 확인은 `via`를 서비스까지 넘김 | `research.md` R1·R2 |
| 2026-12-06 | 산출물 6개 작성: `spec.md`(REQ 25), `acceptance.md`(AC 25, 하위 행 포함), `plan.md`(M1~M7, OD-1~OD-9), `design.md`, `research.md`, 이 파일 | — |

검증하지 못한 것: 작업 트리에 `server/node_modules`가 없어 서버 시험·평가 기준값을 재지 못했다(`npm test` → `vitest: command not found`). plan §F에서 잰다.

## §E.1 Plan-phase Audit-Ready Signal

```yaml
plan_status: audit-ready
plan_complete_at: 2026-12-06
tier: L
req_count: 25
ac_count: 25
milestones: [M1, M2, M3, M4, M5, M6, M7]
open_decisions: [OD-1, OD-2, OD-3, OD-4, OD-5, OD-6, OD-7, OD-8, OD-9]
decide_before_run: [OD-1, OD-2, OD-3, OD-7, OD-8]
```

## §E.2 Run-phase Evidence

_<pending run-phase>_

## §E.3 Run-phase Audit-Ready Signal

_<pending run-phase>_

## §E.4 Sync-phase Audit-Ready Signal

_<pending sync-phase>_
