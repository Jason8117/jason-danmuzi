# SPEC-CHAT-002 진행 기록

## §E.1 Plan-phase Audit-Ready Signal

```yaml
plan_status: audit-ready
plan_complete_at: 2026-11-30
base_sha: ef52458   # main, SPEC-CHAT-004 병합(PR #7) 직후
tier: L
artifacts: [spec.md, plan.md, acceptance.md, design.md, research.md, progress.md]
req_count: 18
ac_count: 18
planned_files: 29   # 새 파일 7, 고침 22 (plan.md §B). OD-9 (A)면 -4, OD-10 (A)면 -2
server_change: none
new_dependency: none
open_decisions: 10  # OD-1, OD-2, OD-4~OD-11 소유자 결정 대기(권장 기본값 있음). OD-3만 2026-11-29 결정
version: 0.1.0
plan_audit: not-run
committed: true
```

- 작성: manager-spec, 2026-11-30. 작업 트리 `wt-chat-002`(브랜치 `feat/SPEC-CHAT-002`, base `ef52458`).
- 0.0.4 요약 문서를 전체 계획으로 바꿈. §1.1 소유자 결정은 REQ-001~REQ-013으로, §1.2 카드 번호는 OD-9·REQ-015, SPEC-CHAT-004 sync 감사 N1은 OD-10·REQ-016으로.
- 요구사항은 권장 기본값으로 적었다. 소유자가 다르게 정하면 해당 REQ·AC(각 AC에 표시)와 `plan.md` §B 파일 수를 고친다.
- 확인한 것: 인용한 줄 번호는 `ef52458` 작업 트리에서 직접 읽어 맞춤(`research.md`). 승인 모델에 종류·금액 필드가 없음(`call_models.dart:115-144`, 서버 `types.ts:43-52`). 저장 가리기 정규식이 밑줄을 일부러 잇지 않음(`chat_retention.dart:36-38`). 서버는 승인 코멘트만 가리고 통화 목표는 가리지 않음(`callService.ts:377`, `prompts.ts:25`). 등록부의 `taskStatus` 빌더를 부르는 시험이 없음. 기존 시험 영향은 시험 파일을 읽어 판정함(`research.md` R5, `acceptance.md` AC-018 표).
- 확인하지 못한 것: 기존 시험 판정의 실행 확인(시험을 돌리지 않음), 통화 AI의 "[민감정보 삭제]" 처리, 밝은 승인 카드의 실제 모양, 실기기 단호한 알림.
- 읽지 않은 것: `server/.env`(규칙대로). 개발 서버는 건드리지 않음.
