# SPEC-CHAT-002 진행 기록

## §E.1 Plan-phase Audit-Ready Signal

```yaml
plan_status: audit-ready
plan_complete_at: 2026-11-30
base_sha: ef52458   # main, SPEC-CHAT-004 병합(PR #7) 직후
tier: L
artifacts: [spec.md, plan.md, acceptance.md, design.md, research.md, progress.md]
req_count: 19
ac_count: 19
planned_files: 26   # 새 파일 7, 고침 19 (plan.md §B). OD-9 (A)로 서버 목표 가림 파일 셋 빠짐
server_change: none
new_dependency: none
open_decisions: 0   # OD-3 2026-11-29, 나머지 2026-11-30 소유자 결정. OD-1 (C), OD-8 (B), OD-9 (A), 나머지 권장 기본값
owner_decisions_applied: 2026-11-30
version: 0.1.1
plan_audit: not-run
committed: true
```

- 작성: manager-spec, 2026-11-30. 작업 트리 `wt-chat-002`(브랜치 `feat/SPEC-CHAT-002`, base `ef52458`).
- 0.0.4 요약 문서를 전체 계획으로 바꿈. §1.1 소유자 결정은 REQ-001~REQ-013으로, §1.2 카드 번호는 OD-9·REQ-015, SPEC-CHAT-004 sync 감사 N1은 OD-10·REQ-016으로.
- 0.1.0의 요구사항은 권장 기본값으로 적었고, 0.1.1에서 소유자 결정으로 고쳤다(맨 아래 줄).
- 확인한 것: 인용한 줄 번호는 `ef52458` 작업 트리에서 직접 읽어 맞춤(`research.md`). 승인 모델에 종류·금액 필드가 없음(`call_models.dart:115-144`, 서버 `types.ts:43-52`). 저장 가리기 정규식이 밑줄을 일부러 잇지 않음(`chat_retention.dart:36-38`). 서버는 승인 코멘트만 가리고 통화 목표는 가리지 않음(`callService.ts:377`, `prompts.ts:25`). 등록부의 `taskStatus` 빌더를 부르는 시험이 없음. 기존 시험 영향은 시험 파일을 읽어 판정함(`research.md` R5, `acceptance.md` AC-018 표).
- 확인하지 못한 것: 기존 시험 판정의 실행 확인(시험을 돌리지 않음), 통화 AI가 원문 카드 번호를 상대에게 말하는지(OD-9 (A) 잔여 위험), 실제 승인 질문의 금액 표현 꼴, 밝은 승인 카드의 실제 모양, 실기기 단호한 알림.
- 읽지 않은 것: `server/.env`(규칙대로). 개발 서버는 건드리지 않음.
- 2026-11-30 소유자 결정 반영(0.1.1, manager-spec): OD-1 (C) 말로도 확정(승인 말 표 여덟과 전체 일치, 대화 승인 하나·카드 2초 이상·보내는 중 아님·물음표 아님, 되읽기 줄은 메모리만), OD-8 (B) 금액 칩(질문 문장 읽기, 확신 없으면 칩 없음, 대화 승인 카드에만), OD-9 (A) 화면만 가림(서버로는 원문, `chat_storage_test.dart:631` 그대로), OD-2·OD-4~OD-7·OD-10·OD-11 권장 기본값. REQ-005·REQ-015 고쳐 씀, REQ-019·AC-019 새로 둠(19/19). 계획 파일 29 → 26. plan audit-ready 상태 유지(plan_audit는 아직 돌리지 않음).
