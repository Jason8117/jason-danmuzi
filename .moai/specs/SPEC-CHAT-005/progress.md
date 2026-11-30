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
req_count: 25
ac_count: 25
milestones: 6   # M1 kolbi_core 규칙, M2 kolbi_ui 부품, M3 화면 틀·스크롤·메뉴, M4 업무 카드, M5 첨부·연결 시트, M6 칩·넓은 화면·접근성·회귀
planned_files: 38   # 새 16, 고침 22 (plan.md §B). 0.1.0의 24는 25의 잘못 센 값
existing_tests_changed: 6   # chat_storage_test.dart 도우미 둘, chat_approval_test.dart:788-791, chat_test.dart:277·:286, architecture_test.dart(시험 셋 더하기만)
server_change: none
new_dependency: [image_picker, file_picker, path_provider]   # path_provider는 간접 2.1.6 → 직접. 정확한 버전은 run M5에서 고정
platform_change: [app/ios/Runner/Info.plist]   # NSPhotoLibraryUsageDescription, NSCameraUsageDescription. Android 매니페스트는 M5 확인 뒤에만
open_decisions: 0   # OD-1~OD-11 모두 결정(2026-11-30)
owner_decisions_applied: 2026-11-30
version: 0.1.1
plan_audit: not-run
committed: true
```

- 작성: manager-spec, 2026-11-30. 작업 트리 `wt-chat-005`(브랜치 `feat/SPEC-CHAT-005`, base `f5c997b`). CHAT-002의 대화 속 카드 위에 짓기 때문에 그 브랜치 머리에서 나눴다.
- 입력: 소유자 요청(2026-11-30)과 참고 화면 한 장(오케스트레이터 스크래치 경로, 저장소에 넣지 않음). 참고 화면의 캐릭터 그림은 쓰지 않고 Orb로 바꿈.
- 확인한 것: 인용한 줄 번호는 `f5c997b`에서 직접 읽어 맞춤(`research.md` R1). `.create(`는 `presentation/chat/` 안에서 `chat_call_start.dart:38`에만 있음. `ChatCardRegistry(`·`ChatThread(`·`ChatInputArea(`를 직접 만드는 시험 없음. `chat_call_test.dart`·`chat_test.dart`·`chat_approval_test.dart`에 `pumpAndSettle` 0건. 저장소에 `BackdropFilter`·`matchesGoldenFile` 없음. 승인 카드가 그려질 때 이미 진동함(`approval_card.dart:91`). 기존 시험 영향은 시험 파일을 읽어 판정함(`research.md` R5, `acceptance.md` AC-023 표).
- 확인하지 못한 것: 시험 실행(기준선은 run M1에서 잼), 어두운 테마 `surfaceContainerHigh` 위 Periwinkle 칩 글자의 실제 대비, 반투명 흐림 위 `textContrastGuideline` 판정, 웹 `BackdropFilter` 성능, 실제 결과 요약 길이.
- 읽지 않은 것: `server/.env`(규칙대로). 개발 서버는 건드리지 않음.
- 차이 주의: CHAT-002가 sync 감사 중이라 `feat/SPEC-CHAT-002`가 더 바뀌면 run 시작 전에 base를 다시 맞추고 줄 번호를 확인한다(plan §E R10).

## 소유자 결정 반영 (0.1.1, 2026-11-30)

- 적용: OD-5 (A), OD-1 (A)(떠 있는 알약 탭 막대 모양은 CHAT-003 계획 입력으로), OD-2 (A)·OD-8 (A)(따로 답이 없어 권장값), OD-4·OD-6·OD-7·OD-9·OD-10 권장값. OD-3은 소유자가 바꿈: [+]에 사진·동영상, 카메라, 파일, 앱·서비스 연결.
- 첨부(단계로 나눔): 이 SPEC은 고르기·미리보기와 빼기·사용자 첨부 말풍선·기기 안 저장·"AI는 아직 첨부를 읽지 못해요"까지(REQ-024). AI가 첨부를 읽고 통화에 쓰는 일과 서버 올림·보관·이미지 읽기는 SPEC-SRV-002.
- 첨부 저장(OD-11, manager-spec이 정함): 기록에는 `userAttachment` 항목(스키마 1, 이름·크기·종류·MIME·파일 이름)만, 파일은 앱 캐시 폴더 `chat_attachments/`(백업 대상 아님), 웹은 세션 메모리. 기록 항목이 사라지는 모든 길 뒤에 "가리키는 항목이 없는 파일 지우기", 모두 지우기는 폴더 전체, 합계 500MB 넘으면 오래된 파일부터.
- 연결 시트: 기기(연락처·캘린더·메일·위치·지도) / Google(캘린더·Gmail·지도) 여덟 줄. 위치만 기존 위치 포트의 `access()`로 실제 상태(묻지 않음), 나머지 "준비 중". 실제 연결은 새 SPEC-INTG-001(SCHED-001 다음), 연락처는 SCHED-001에서 먼저.
- 에픽 개요 `.moai/specs/EPIC-KOLBI-APP/overview.md`의 CHAT-005 행·§4.6 문단을 0.1.1로 고치고, SPEC-INTG-001·SPEC-SRV-002의 순서 메모를 더함.
- 새로 확인한 것: `research.md` R8(위치 포트와 상태 값, `Info.plist`·매니페스트의 지금 권한, `path_provider` 2.1.6 간접 의존, 의존 경계 시험의 꼴, 기록 변화 길 `ChatHistory`, 모르는 종류 건너뛰기).
- 확인하지 못한 것: `image_picker`·`file_picker`의 지금 안정판과 README(오프라인, pub 캐시에 없음), 병합 Android 매니페스트의 플러그인 권한, iOS `Package.resolved` 변화, 운영체제의 캐시 비우기 빈도, 동영상 첫 장면 그림.
- `pubspec.yaml`은 이 계획 커밋에서 바꾸지 않았다(의존 추가는 run M5).
