# SPEC-SCHED-001 진행 기록

## §E.1 Plan-phase Audit-Ready Signal

```yaml
plan_status: audit-ready
plan_audit: not-run   # plan-auditor 1회차 대기
spec_version: "0.1.0"
plan_complete_at: 2026-12-02
base_sha: 44f4e64   # main, Merge pull request #12 (SRV-001 completed)
branch: feat/SPEC-SCHED-001
worktree: wt-sched-001
tier: L
artifacts: [spec.md, plan.md, acceptance.md, design.md, research.md, progress.md]
req_count: 24
ac_count: 25   # AC-001~024는 REQ와 같은 번호, AC-025는 연습 서버 전체 확인
milestones: 6   # M1 서버 도메인, M2 서버 서비스·HTTP·실행기, M3 서버 AI, M4 kolbi_core, M5 앱 연락처, M6 앱 예약 화면과 회귀
planned_files:
  server_new: 5        # 소스 2 + 시험 3
  server_changed: 13   # 평가 자료 2 포함
  kolbi_core_new: 5    # 소스 2 + 시험 3
  kolbi_core_changed: 8
  app_new: 7           # 소스 5 + 시험 2
  app_changed: 13
server_change: additive (/v1 더하기, 새 상태 값 scheduled는 OD-9)
new_dependency: flutter_contacts (앱, 버전은 run M5에서 확인·고정, OD-7)
open_decisions: 9   # OD-1~OD-9 모두 권장값을 적고 소유자 결정 대기
dev_server_coordination: required (D-11) — run은 따로 띄운 시뮬레이터 서버만, 병합하면 예약이 실제로 걸림
committed: true
```

- 작성: manager-spec, 2026-12-02. 작업 트리 `wt-sched-001`(브랜치 `feat/SPEC-SCHED-001`, base `44f4e64`).
- 입력: `docs/product/12_IMPLEMENTATION_PLAN.md` §1.2, §2.11, §5; `11_ARCHITECTURE.md` §4.6; `.moai/specs/SPEC-SRV-001/{spec,design,progress}.md`; 에픽 overview §4.6(CHAT-002의 넘긴 일); 서버 `callService.ts`·`stateMachine.ts`·`types.ts`·`seoulTime.ts`·`prompts.ts`·`app.ts`·`schemas.ts`·`index.ts`·`routines/*`; 앱 `assistant_screen.dart`·`chat_call_start.dart`·`confirm_card.dart`·`inbox_screen.dart`·`routines/alarms/*`·`architecture_test.dart`; kolbi_core `call_models.dart`·`intake_models.dart`·`alarm_plan.dart`·`task_groups.dart`.
- 소유자 결정(오케스트레이터가 전달, 2026-12-02 이전): 사람 상대는 "휴대폰 주소록을 찾거나 없으면 전화번호를 물어봐", 서버 수정 허용, AI 우선(걸 시각은 서버 모델 `callAt`), 연락처 읽기는 R1, 통화 규칙은 그대로, 확인은 따로 띄운 시뮬레이터 서버로만(D-11).
- 확인한 것: research.md R1~R8의 줄 번호와 함수 이름(base에서 직접 읽음). 2026-12-03은 목요일(`date`로 확인, 예시 요일에 씀).
- 확인하지 못한 것: 시험 실행(기준선은 run M1에서 잼), `flutter_contacts` 최신 판·플랫폼 요구(네트워크 조회 안 함), Node 긴 타이머 동작(문서 지식, 실행 안 함), 기능 간 import 규칙 아래 알림 계획 합치기 자리(S-4), 사람 상대 AI 전화의 기록 고지 법 해석(S-3).
- 읽지 않은 것: `server/.env`. 개발 서버는 건드리지 않음. 서버를 띄우지 않음.

## 소유자 결정 대기 (OD-1~OD-9)

| OD | 권장 |
|---|---|
| OD-1 실행 위치 | (A) 서버 예약 실행기 |
| OD-2 늦은 창 | (A) 10분 |
| OD-3 걸기 전 확인·알림 | (A) 예약 때 확인 한 번 + 거는 시각 기기 알림(정보) |
| OD-4 한도 | (A) 1분~30일, 예약 20개 |
| OD-5 늦은 밤·이른 아침 | (A) 22~07시 안내 줄만 |
| OD-6 연락처 맞추기 | (A) 서버 AI `contactQueries` + 기기 얕은 비교 |
| OD-7 패키지 | (A) `flutter_contacts` + `permission_handler` |
| OD-8 사람 상대 통화 내용 | (A) 사람 상대 지시문, 기록 고지 없음 |
| OD-9 옛 앱 호환 | (A) 받아들임 |
