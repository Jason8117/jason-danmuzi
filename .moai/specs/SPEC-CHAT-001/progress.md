# SPEC-CHAT-001 진행 기록

## §E.1 Plan-phase Audit-Ready Signal

```yaml
plan_status: audit-ready
plan_complete_at: 2026-11-29
base_sha: 5a008d0
tier: L
artifacts: [spec.md, plan.md, acceptance.md, design.md, research.md, progress.md]
req_count: 23
ac_count: 23
planned_files: 33   # 새 파일 19, 고침 13, 삭제 1 (plan.md §B)
server_change: none
new_dependency: none
open_decisions: 0   # OD-1~OD-13 모두 2026-11-29 소유자 결정(OD-3은 권장안과 다름: 기기 저장 → SPEC-CHAT-004)
version: 0.1.3
plan_audit: "review-1 FAIL 0.82 → 0.1.2 반영; review-2 PASS-with-debt 0.90 (.moai/reports/plan-audit/SPEC-CHAT-001-review-2.md) → 0.1.3에서 N1~N5 반영(3차 감사 불요 판단, 감사자 의견)"
committed: false    # 계획 산출물은 아직 커밋하지 않음
```

- 작성: manager-spec, 2026-11-29. 기준 작업 트리 `main` `5a008d0`(AUTOPILOT-001 병합 직후).
- 나누기: 소유자 결정의 네 영역과 첫 화면 전환을 세 SPEC으로 나눔(OD-1 확정). 0.1.1에서 OD-3이 "기기 저장"으로 바뀌어 저장·보존·지우기를 작은 SPEC-CHAT-004(Tier M, 전체 문서)로 떼어 이 SPEC 바로 다음에 둠. SPEC-CHAT-002·003은 요약 문서.
- 0.1.3(2026-11-29): plan-audit 2차 반영. 실패 뒤에는 사용자가 다시 눌러야만 다음 요청·`network` 오류 안내와 목록 새로 읽기(N1), 낭독기 꺼짐→켜짐만(N2), 지워진 뒤 늦은 결과(N3), 수·줄 번호(N4), 도우미 복사(N5). 파일 33, REQ·AC 23/23 그대로.
- 0.1.2(2026-11-29): plan-audit 1차(FAIL 0.82) 반영. 보내는 중·결과를 대화 제어기로(M1), 입력칸 비우기와 입력·듣기 중 멈춤(M2), 기존 시험 변경표 보강(M3), SPEC-CHAT-004와 저장용 항목 약속 통일(M4), S1~S11. 파일 31 → 33개(`intake_flow_test.dart`, `request_intake.dart`), REQ·AC 23/23 그대로, Tier L 그대로.
- 0.1.1(2026-11-29): OD 13개 모두 결정 반영, REQ-001에 저장소 포트·직렬화·다시 그릴 때 안전 상태 추가, 파일 29 → 31개, REQ·AC는 23/23 그대로.
- 확인한 것: 인용한 줄 번호는 `5a008d0` 작업 트리에서 직접 읽어 맞춤. 시험은 돌리지 않음(계획 단계). 기존 시험 영향은 시험 파일을 읽어 판정함(`research.md` R4, `acceptance.md` AC-023 표 1).
- 확인하지 못한 것: 기존 시험 판정의 실행 확인, 대화 위로 계획 카드를 열었다 돌아올 때의 위젯 수명(`research.md` R6), 실기기 받아쓰기 지연.
- 읽지 않은 것: `server/.env`(규칙대로 읽지 않음). 개발 서버는 건드리지 않음.

## §E.2 Run-phase Evidence

_<run-phase 대기>_

## §E.3 Run-phase Audit-Ready Signal

_<run-phase 대기>_

## §E.4 Sync-phase Audit-Ready Signal

_<sync-phase 대기>_
