# SPEC-INTENT-001 진행 기록

## §E.1 Plan-phase Audit-Ready Signal

```yaml
plan_status: audit-ready
plan_audit: pending   # plan-auditor 1회차 전
spec_version: "0.1.0"
plan_complete_at: 2026-12-03
base_sha: 98ea493   # origin/feat/SPEC-CHAT-003 끝(CHAT-003 PR #15 병합 대기)
branch: feat/SPEC-INTENT-001
worktree: wt-intent-001
tier: L
artifacts: [spec.md, plan.md, acceptance.md, design.md, research.md, progress.md]
req_count: 25   # Tier L 상한과 같음
ac_count: 25    # AC 번호 = REQ 번호. 연습 서버·웹 검토는 plan §D 완료 확인(번호 없음)
milestones: 6   # M1 서버 목적 판단, M2 서버 알아보기, M3 kolbi_core, M4 앱 갈래, M5 답 블록, M6 낱말 규칙 지우기·회귀·문서
planned_files:  # 예상, run에서 확정
  server_new: 8 + 평가 자료 3
  server_changed: 12
  core_new: 5
  core_changed: 6
  app_new: 6
  app_changed: 8
scope_split: 한 SPEC 권장(OD-1 (A)). OD-1이 (B)면 INTENT-001 / INTENT-002로 나눔
server_change: additive (/v1/intake 선택 필드·응답 필드, POST /v1/lookup, 모델 작업 lookup, features intent·lookup)
new_dependency: none
open_decisions: 10   # OD-1~OD-10, 모두 권장 (A), 소유자 결정 대기
dev_server_coordination: required (D-11) — run은 따로 띄운 연습 서버만, 병합 때 소유자 tsx watch 재시작
```

## 작성 기록

- 2026-12-03: 앞선 작성자가 `spec.md`만 쓰고 멈춤. 이어받아 spec을 보완(OD-10 Gemini 검색 추천, 위험 I-11, OD-4·OD-6 문서 근거와 비용 계산 고침, REQ-014 OpenAI Responses 새 호출 명시, REQ-018 제공자 표시 요구, REQ-010 줄 번호)하고 나머지 다섯 문서를 썼다. 제공자 웹 검색 문서는 research R2에 출처 URL과 함께 적었다.
- 로드맵: EPIC-KOLBI-APP overview 표·실행 순서와 12 §1 표·§1.2 표·§2.13a·§2.14·개정 이력을 고쳤다.
