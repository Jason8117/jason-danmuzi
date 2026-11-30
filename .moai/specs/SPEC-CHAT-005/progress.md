# SPEC-CHAT-005 진행 기록

## §E.1 Plan-phase Audit-Ready Signal

```yaml
plan_status: audit-ready
plan_complete_at: 2026-11-30
base_sha: f5c997b   # feat/SPEC-CHAT-002 머리(CHAT-002 sync 감사 대기, 아직 main에 병합 안 됨)
branch: feat/SPEC-CHAT-005
worktree: wt-chat-005
tier: L
artifacts: [spec.md, plan.md, acceptance.md, design.md, research.md, progress.md]
req_count: 23
ac_count: 23
milestones: 5   # M1 kolbi_core 규칙, M2 kolbi_ui 부품, M3 화면 틀·스크롤·메뉴, M4 업무 카드, M5 칩·넓은 화면·접근성·회귀
planned_files: 24   # 새 9, 고침 15 (plan.md §B)
existing_tests_changed: 5   # chat_storage_test.dart 도우미 둘, chat_approval_test.dart:788-791, chat_test.dart:277·:286
server_change: none
new_dependency: none
open_decisions: 10   # OD-1~OD-10 모두 소유자 결정 대기, 권장값으로 REQ·AC 작성
version: 0.1.0
plan_audit: not-run
committed: true
```

- 작성: manager-spec, 2026-11-30. 작업 트리 `wt-chat-005`(브랜치 `feat/SPEC-CHAT-005`, base `f5c997b`). CHAT-002의 대화 속 카드 위에 짓기 때문에 그 브랜치 머리에서 나눴다.
- 입력: 소유자 요청(2026-11-30)과 참고 화면 한 장(오케스트레이터 스크래치 경로, 저장소에 넣지 않음). 참고 화면의 캐릭터 그림은 쓰지 않고 Orb로 바꿈.
- 확인한 것: 인용한 줄 번호는 `f5c997b`에서 직접 읽어 맞춤(`research.md` R1). `.create(`는 `presentation/chat/` 안에서 `chat_call_start.dart:38`에만 있음. `ChatCardRegistry(`·`ChatThread(`·`ChatInputArea(`를 직접 만드는 시험 없음. `chat_call_test.dart`·`chat_test.dart`·`chat_approval_test.dart`에 `pumpAndSettle` 0건. 저장소에 `BackdropFilter`·`matchesGoldenFile` 없음. 승인 카드가 그려질 때 이미 진동함(`approval_card.dart:91`). 기존 시험 영향은 시험 파일을 읽어 판정함(`research.md` R5, `acceptance.md` AC-023 표).
- 확인하지 못한 것: 시험 실행(기준선은 run M1에서 잼), 어두운 테마 `surfaceContainerHigh` 위 Periwinkle 칩 글자의 실제 대비, 반투명 흐림 위 `textContrastGuideline` 판정, 웹 `BackdropFilter` 성능, 실제 결과 요약 길이.
- 읽지 않은 것: `server/.env`(규칙대로). 개발 서버는 건드리지 않음.
- 차이 주의: CHAT-002가 sync 감사 중이라 `feat/SPEC-CHAT-002`가 더 바뀌면 run 시작 전에 base를 다시 맞추고 줄 번호를 확인한다(plan §E R10).
