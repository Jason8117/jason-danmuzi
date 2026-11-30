# SPEC-CHAT-005 진행 기록

## §E.1 Plan-phase Audit-Ready Signal

```yaml
plan_status: audit-ready
plan_complete_at: 2026-11-30
base_sha: a5f3e15   # 병합 커밋: feat/SPEC-CHAT-005 + feat/SPEC-CHAT-002 후속(6c1ba05·d80b255·478303c, CHAT-002 completed 0.1.6). 처음 base는 f5c997b
branch: feat/SPEC-CHAT-005
worktree: wt-chat-005
tier: L
artifacts: [spec.md, plan.md, acceptance.md, design.md, research.md, progress.md]
req_count: 25
ac_count: 25
milestones: 6   # M1 kolbi_core 규칙, M2 kolbi_ui 부품, M3 화면 틀·스크롤·메뉴, M4 업무 카드, M5 첨부·연결 시트, M6 칩·넓은 화면·접근성·회귀
planned_files: 41   # 새 16, 고침 25 (plan.md §B). 0.1.1의 38에 chat_countdown_test.dart(M1)·confirm_card.dart(S8)·AndroidManifest.xml(S10)을 더함. 0.1.0의 24는 25의 잘못 센 값
existing_tests_changed: 7   # 네 파일 여섯 곳(chat_storage_test.dart 도우미 둘, chat_approval_test.dart:878-881, chat_test.dart:277·:286, chat_countdown_test.dart:110-115) + architecture_test.dart(시험 셋 더하기만)
server_change: none
new_dependency: [image_picker, file_picker, path_provider]   # path_provider는 간접 2.1.6 → 직접. 정확한 버전은 run M5에서 고정
platform_change: [app/ios/Runner/Info.plist, app/android/app/src/main/AndroidManifest.xml]   # iOS 두 키(카메라는 사진만). Android는 xmlns:tools + CAMERA·READ_EXTERNAL_STORAGE·READ_MEDIA_IMAGES·READ_MEDIA_VIDEO tools:node="remove" 네 줄, 병합 매니페스트는 M5에서 확인
open_decisions: 0   # OD-1~OD-11 모두 결정(2026-11-30)
owner_decisions_applied: 2026-11-30
version: 0.1.2
plan_audit: review-1 FAIL 0.849 → 0.1.2 applied   # .moai/reports/plan-audit/SPEC-CHAT-005-review-1.md
committed: true
```

- 작성: manager-spec, 2026-11-30. 작업 트리 `wt-chat-005`(브랜치 `feat/SPEC-CHAT-005`, 처음 base `f5c997b`, 0.1.2부터 base `a5f3e15`). CHAT-002의 대화 속 카드 위에 짓기 때문에 그 브랜치 머리에서 나눴다.
- 입력: 소유자 요청(2026-11-30)과 참고 화면 한 장(오케스트레이터 스크래치 경로, 저장소에 넣지 않음). 참고 화면의 캐릭터 그림은 쓰지 않고 Orb로 바꿈.
- 확인한 것: 인용한 줄 번호는 `f5c997b`에서 직접 읽어 맞춤(`research.md` R1). `.create(`는 `presentation/chat/` 안에서 `chat_call_start.dart:38`에만 있음. `ChatCardRegistry(`·`ChatThread(`·`ChatInputArea(`를 직접 만드는 시험 없음. `chat_call_test.dart`·`chat_test.dart`·`chat_approval_test.dart`에 `pumpAndSettle` 0건. 저장소에 `BackdropFilter`·`matchesGoldenFile` 없음. 승인 카드가 그려질 때 이미 진동함(`approval_card.dart:91`). 기존 시험 영향은 시험 파일을 읽어 판정함(`research.md` R5, `acceptance.md` AC-023 표).
- 확인하지 못한 것: 시험 실행(기준선은 run M1에서 잼), 어두운 테마 `surfaceContainerHigh` 위 Periwinkle 칩 글자의 실제 대비, 반투명 흐림 위 `textContrastGuideline` 판정, 웹 `BackdropFilter` 성능, 실제 결과 요약 길이.
- 읽지 않은 것: `server/.env`(규칙대로). 개발 서버는 건드리지 않음.
- 차이 주의: CHAT-002 후속은 0.1.2에서 병합했다(아래). 그 뒤 `feat/SPEC-CHAT-002`가 또 바뀌면 run M1 첫 단계에서 다시 병합하고 줄 번호를 확인한다(plan §E R10).

## 소유자 결정 반영 (0.1.1, 2026-11-30)

- 적용: OD-5 (A), OD-1 (A)(떠 있는 알약 탭 막대 모양은 CHAT-003 계획 입력으로), OD-2 (A)·OD-8 (A)(따로 답이 없어 권장값), OD-4·OD-6·OD-7·OD-9·OD-10 권장값. OD-3은 소유자가 바꿈: [+]에 사진·동영상, 카메라, 파일, 앱·서비스 연결.
- 첨부(단계로 나눔): 이 SPEC은 고르기·미리보기와 빼기·사용자 첨부 말풍선·기기 안 저장·"AI는 아직 첨부를 읽지 못해요"까지(REQ-024). AI가 첨부를 읽고 통화에 쓰는 일과 서버 올림·보관·이미지 읽기는 SPEC-SRV-002.
- 첨부 저장(OD-11, manager-spec이 정함): 기록에는 `userAttachment` 항목(스키마 1, 이름·크기·종류·MIME·파일 이름)만, 파일은 앱 캐시 폴더 `chat_attachments/`(백업 대상 아님), 웹은 세션 메모리. 기록 항목이 사라지는 모든 길 뒤에 "가리키는 항목이 없는 파일 지우기", 모두 지우기는 폴더 전체, 합계 500MB 넘으면 오래된 파일부터.
- 연결 시트: 기기(연락처·캘린더·메일·위치·지도) / Google(캘린더·Gmail·지도) 여덟 줄. 위치만 기존 위치 포트의 `access()`로 실제 상태(묻지 않음), 나머지 "준비 중". 실제 연결은 새 SPEC-INTG-001(SCHED-001 다음), 연락처는 SCHED-001에서 먼저.
- 에픽 개요 `.moai/specs/EPIC-KOLBI-APP/overview.md`의 CHAT-005 행·§4.6 문단을 0.1.1로 고치고, SPEC-INTG-001·SPEC-SRV-002의 순서 메모를 더함.
- 새로 확인한 것: `research.md` R8(위치 포트와 상태 값, `Info.plist`·매니페스트의 지금 권한, `path_provider` 2.1.6 간접 의존, 의존 경계 시험의 꼴, 기록 변화 길 `ChatHistory`, 모르는 종류 건너뛰기).
- 확인하지 못한 것: `image_picker`·`file_picker`의 지금 안정판과 README(오프라인, pub 캐시에 없음), 병합 Android 매니페스트의 플러그인 권한, iOS `Package.resolved` 변화, 운영체제의 캐시 비우기 빈도, 동영상 첫 장면 그림.
- `pubspec.yaml`은 이 계획 커밋에서 바꾸지 않았다(의존 추가는 run M5).

## plan 감사 1차 반영 (0.1.2, 2026-11-30)

- 감사 보고서: `.moai/reports/plan-audit/SPEC-CHAT-005-review-1.md`(1차, FAIL 0.849, must-fix 1, should-fix 12, nice-to-have 10, 소유자 질문 2).
- 먼저 한 일(S12): `git merge --no-ff feat/SPEC-CHAT-002`(머리 `478303c`: `6c1ba05` 수정, `d80b255`, `478303c` 완료). 충돌은 `.moai/specs/EPIC-KOLBI-APP/overview.md` 두 곳뿐이었고, 양쪽 뜻을 모두 살려(CHAT-002 행·문단은 completed 0.1.6 쪽, CHAT-005·INTG-001·SRV-002 행과 CHAT-005 문단은 이 브랜치 쪽) 풀었다. 병합 커밋 `a5f3e15`. 코드 쪽 변화는 `assistant_screen.dart`(240행 뒤 +6, 308행 뒤 +9, 750행 뒤 +10, 763행 뒤 +11)와 `chat_approval_test.dart`(659행 뒤 +90, 1167행 뒤 +111)뿐이라, 이 두 파일을 가리키는 인용을 모두 다시 읽어 고쳤다. 다시 읽다가 처음부터 조금 어긋나 있던 인용(`ChatInputArea` 범위, 앱 막대 범위, `confirm_card.dart:61-63`·`:68-74`)도 바로잡았다.
- 고친 것: M1(`chat_countdown_test.dart:110-115`를 AC-023 표·plan §B.8에), S1(위 막대 한 줄 56·좁은 꼴·기록 40 이상, AC-001 (8)(9)·AC-021 (7)), S2(행 전체가 길게 누를 곳, AC-008 (8)), S3(AC-013 (8)), S4(design §5·REQ-009, AC-009 (d)), S5(저장소 한 줄·보호 집합·200MB·가장 새 항목, design §11.4 13~15줄·§11.5, AC-024 (12)), S6(웹도 같은 파일 이름·`persistent: false`, AC-024 (11)), S7(임시 사본 지우기·`clearTemporaryFiles`, AC-024 (3)(7)(9)), S8(`confirm_card.dart` 한 줄, AC-003 (1)(3)(6)), S9(`chat-approval-focus` 키보드 초점 + 기존 단호 알림, AC-013 (3)(4)), S10(Android `tools:node="remove"` 네 줄과 맞는 시험, 카메라는 사진만), S11(읽을 때 `file`·`kind`·`size` 검사, design §11.4 16·17줄, AC-020 (8)).
- N: N1(R1·M3 회귀 확인), N2(`Icons.more_horiz` 하나로, AC-008 (1)), N3(결과 말풍선만 표시 가림, AC-016 (f)), N4(업무 ID → `GlobalKey` 지도와 대략 위치 `jumpTo`, AC-013 (5)), N5(흐르는 시계), N6(미리보기 줄 한 줄 가로 스크롤, AC-021 (8)), N7(통화 글 줄 앞 작은 파형 표지. AI 쪽 얼굴은 넣지 않음: 줄마다 Orb는 창을 어수선하게 하고 이름 시험이 셈), N8(plan §D 22행을 22·22a~22d로 나누고 25행 더함, M3의 "바뀌는 기존 시험" 수를 표와 맞춤), N9(plan §B.6에 `openTask`·`.create(` 글자 주의), N10("지금은 쓸 수 없어요")를 모두 반영.
- 오케스트레이터 결정: Q1 [+] 시트는 소유자 목록 넷만, [부탁 예시]·[반복 알림 만들기]는 뺌(예시는 빈 대화 첫 화면에만). Q2 연결 시트는 위치 줄을 맨 위에, "준비 중" 일곱 줄은 접힌 "곧 연결할 수 있어요 (7)" 묶음으로. 둘 다 소유자 웹 검토에서 확인할 항목이다.
- 수: 요구사항 25개, 인수 기준 25개(1:1 그대로), 파일 41개(새 16 + 고침 25), 바뀌는 기존 시험 네 파일 여섯 곳 + `architecture_test.dart` 더하기.
- 확인한 것: 병합 뒤 `StoredChatEntry` 하위형을 빠짐없이 나열하는 `switch`는 `chat_thread.dart:131-139`, `chat_retention.dart:98-122`, `app/test/chat_countdown_test.dart:110-115` 셋뿐(`grep`으로, `_announceChat`은 `default`가 있음). 확인 카드를 `goal: ''`로 만드는 곳이 지금 앱·시험에 없음(`grep`). `architecture_test.dart`의 기존 매니페스트 시험은 `BLUETOOTH`·`ACCESS_FINE_LOCATION`·`SCHEDULE_EXACT_ALARM` 등을 "없음"으로 보므로 새 빼는 줄과 겹치지 않음. 말 승인이 이른 때의 지금 문구는 `SpokenApproveGate.tooSoon` "방금 온 승인 요청이에요. 카드를 확인하고 다시 말해 주세요"(`chat_approval.dart:168`).
- 확인하지 못한 것: `FilePicker.platform.clearTemporaryFiles()`의 이름과 동작(pub 캐시에 `file_picker`가 없어 M5에서 README로 확인), `image_picker` Android 플러그인이 병합 매니페스트에 실제로 무엇을 더하는지(M5 빌드 뒤), 시험 실행(run M1에서 기준선).
