# SPEC-CHAT-004 진행 기록

## §E.1 Plan-phase Audit-Ready Signal

```yaml
plan_status: audit-ready
plan_complete_at: 2026-11-29
version: 0.1.3
base_sha: 5a008d0   # run은 SPEC-CHAT-001 병합 뒤 그 SHA에서 시작
tier: M
artifacts: [spec.md, plan.md, acceptance.md, progress.md]
req_count: 16
ac_count: 16
planned_files: 16   # 새 파일 4, 고침 12 (그중 6개는 SPEC-CHAT-001이 만드는 파일)
server_change: none
new_dependency: none   # OD-2 결정: 이번에는 암호화하지 않음(Phase 0 계정 때 다시)
open_decisions: 0      # OD-1~OD-6 모두 2026-11-29 소유자 결정
plan_audit: "review-1 FAIL 0.79 → 0.1.2 반영; review-2 PASS-with-debt 0.87 (.moai/reports/plan-audit/SPEC-CHAT-004-review-2.md) → 0.1.3에서 MF-1·MF-2·S1~S6과 OD-6 소유자 결정 반영"
committed: false
```

- 작성: manager-spec, 2026-11-29. SPEC-CHAT-001 OD-3의 소유자 결정(기기 저장)으로 새로 뗀 SPEC. 순서는 CHAT-001 다음, CHAT-002 앞.
- 0.1.1(2026-11-29): 소유자 결정 반영. 날짜별 지우기 추가로 REQ·AC 12 → 13.
- 0.1.2(2026-11-29): plan-audit 1차 반영. 저장용 항목 꼴은 CHAT-001 것을 그대로 씀(M1), 저장소가 원본·바뀜 번호·불러오기 때 지우기(M2), 기존 시험 표 보강(M3), 상한 없는 긴 숫자 가리기(M4), 다른 ID 레코드 지우기(M5), 실제로 건 곳 이름만 저장(S1 소유자 결정 → OD-5), S2~S11. REQ·AC 13 → 16(Tier M 상한 16), 파일 14 → 16, Tier M 그대로.
- 0.1.3(2026-11-29): plan-audit 2차 반영. 원인을 담은 바뀜 신호와 `ref.listen`(MF-1), 보낸 직후부터 가린 값 표시(MF-2, 소유자 결정), OD-6 결정(숨김·덮어쓰지 않음·새 대화는 메모리만·설정 안내·보존 기간 미적용), 시작 함수(S1), 구분 기호와 예시 다섯 줄(S2), 가린 뒤 자름(S3), 보내는 중 모두 지우기(S5), 해석 결과 기억(S6). REQ·AC 16/16, 파일 16 그대로.
- 확인한 것: `app/pubspec.yaml`에 보안 저장소·파일 경로 패키지가 없음(`shared_preferences`만 있음), 설정 초기화·프로필 초기화 기능이 지금 없음(`settings_screen.dart`는 [저장]만), 앱 시작 지점 `app/lib/main.dart:11-28`, `_seoulDay`(`packages/kolbi_core/lib/src/tasks/task_groups.dart:42-45`), `clockProvider`(`app/lib/core/clock.dart:4`), `places_test.dart:500-545`·`:700-708`, `autopilot_test.dart:265`·`:1082`·`:1104`·`:1201`.
- 나중에 지킬 일: "이 기기 초기화"나 로그아웃을 만들 때 대화 기록 `clear()`를 부를 것, 계정 이동 중인 레코드는 시작 때 지우기의 예외로 정할 것(`plan.md` §A.6).

## §E.2 Run-phase Evidence

_<run-phase 대기>_

## §E.3 Run-phase Audit-Ready Signal

_<run-phase 대기>_

## §E.4 Sync-phase Audit-Ready Signal

_<sync-phase 대기>_
