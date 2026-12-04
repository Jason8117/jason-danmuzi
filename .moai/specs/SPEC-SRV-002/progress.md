# SPEC-SRV-002 진행 기록

## §E.1 Plan-phase Audit-Ready Signal

```yaml
plan_status: audit-ready
plan_audit: 대기(plan-auditor 1회차 전)
spec_version: "0.1.0"
plan_complete_at: 2026-12-04
base_sha: ced279f   # main, INTENT-001 PR #16 병합
branch: feat/SPEC-SRV-002
worktree: wt-srv-002
tier: L
artifacts: [spec.md, plan.md, acceptance.md, design.md, research.md, progress.md]
req_count: 25   # Tier L 상한과 같음
ac_count: 25    # AC 번호 = REQ 번호. 연습 서버·웹 검토는 plan §D, 소유자 확인은 plan §D.1(번호 없음)
milestones: 6   # M1 서버 지시, M2 서버 문장 종류, M3 서버 첨부, M4 kolbi_core, M5 앱 통화·승인, M6 앱 첨부·마무리
planned_files:  # 예상, run에서 확정
  server_new: 8 + 평가 자료 3
  server_changed: 19
  core_new: 6
  core_changed: 8
  app_new: 7
  app_changed: 9
server_change: additive (/v1/intake 선택 필드·intent 셋·attachmentNotes, POST /v1/tasks/:id/guidance, POST /v1/attachments/read, 모델 작업 vision, features call_guidance·attachment_read)
new_dependency: none
open_decisions: 12   # OD-1~OD-12, 모두 권장 (A), 소유자 결정 대기
run_blockers:
  - OD-1 결정(API 꼴) — run 전 필수
  - OD-3 결정(AI 승인·거절이 단추를 누를 수 있나) — run 전 필수
merge_gate: 소유자 --live --task intent·vision 통과와 실제 통화 지시 한 번(plan §D.1). 오케스트레이터·run 에이전트는 키·실제 통화를 다루지 않음
dev_server_coordination: required (D-11) — run은 따로 띄운 연습 서버만, 8787 건드리지 않음, 병합 때 소유자 tsx watch 재시작
```

## 작성 기록

- 2026-12-04: 처음 작성(manager-spec). 근거 문서(12 §1.2·§2.14, 에픽 개요, INTENT-001 spec OD-1·design §8, 11 §4.10)와 코드(research R1)를 읽고, 제공자 공식 문서(OpenAI Realtime·이미지·PDF, Anthropic 이미지·PDF, Gemini 이미지)를 2026-12-04에 확인해 research R2에 출처와 함께 적었다. 확인하지 못한 것 9개는 research R7과 plan §A.3에 둠.
- 로드맵 문서(12 §1·§2.14 표, 에픽 개요 표 행)는 이 커밋에서 고치지 않았다(위임 범위: `.moai/specs/SPEC-SRV-002/`만). plan-audit 뒤 또는 sync에서 갱신한다.

## 소유자 결정 기록

(결정 대기 — 결정되면 spec §5 아래에 §5.1 표를 더하고 여기 날짜와 함께 적는다.)
