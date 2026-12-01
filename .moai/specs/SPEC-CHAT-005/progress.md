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
platform_change: [app/ios/Runner/Info.plist, app/android/app/src/main/AndroidManifest.xml]   # iOS 두 키(카메라는 사진만). Android는 xmlns:tools + CAMERA·READ_MEDIA_IMAGES·READ_MEDIA_VIDEO tools:node="remove" 세 줄 + READ_EXTERNAL_STORAGE 한 줄(M5가 file_picker를 확인해 꼴 A 빼기 / 꼴 B maxSdkVersion="32"), 병합 매니페스트는 M5에서 확인
open_decisions: 0   # OD-1~OD-11 모두 결정(2026-11-30)
owner_decisions_applied: 2026-11-30
version: 0.1.3
plan_audit: review-1 FAIL 0.849 → 0.1.2; review-2 FAIL 0.856 (M2) → 0.1.3; review-3 PASS-with-debt 0.889 → 0.1.4 S-A·S-B 반영, N1~N5는 run으로 넘김(4차 감사 불요)   # .moai/reports/plan-audit/SPEC-CHAT-005-review-{1,2}.md
committed: true
```

- 작성: manager-spec, 2026-11-30. 작업 트리 `wt-chat-005`(브랜치 `feat/SPEC-CHAT-005`, 처음 base `f5c997b`, 0.1.2부터 base `a5f3e15`). CHAT-002의 대화 속 카드 위에 짓기 때문에 그 브랜치 머리에서 나눴다.
- 입력: 소유자 요청(2026-11-30)과 참고 화면 한 장(오케스트레이터 스크래치 경로, 저장소에 넣지 않음). 참고 화면의 캐릭터 그림은 쓰지 않고 Orb로 바꿈.
- 확인한 것: 인용한 줄 번호는 처음(0.1.0~0.1.1)에는 `f5c997b`에서, 0.1.2부터는 병합 커밋 `a5f3e15`에서 직접 읽어 맞춤(`research.md` R1). `.create(`는 `presentation/chat/` 안에서 `chat_call_start.dart:38`에만 있음. `ChatCardRegistry(`·`ChatThread(`·`ChatInputArea(`를 직접 만드는 시험 없음. `chat_call_test.dart`·`chat_test.dart`·`chat_approval_test.dart`에 `pumpAndSettle` 0건. 저장소에 `BackdropFilter`·`matchesGoldenFile` 없음. 승인 카드가 그려질 때 이미 진동함(`approval_card.dart:91`). 기존 시험 영향은 시험 파일을 읽어 판정함(`research.md` R5, `acceptance.md` AC-023 표).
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
- 고친 것: M1(`chat_countdown_test.dart:110-115`를 AC-023 표·plan §B.8에), S1(위 막대 한 줄 56·좁은 꼴·기록 40 이상, AC-001 (8)(9)·AC-021 (7)), S2(행 전체가 길게 누를 곳, AC-008 (8)), S3(AC-013 (8)), S4(design §5·REQ-009, AC-009 (d)), S5(저장소 한 줄·보호 집합·200MB·가장 새 항목, design §11.4 13~15줄·§11.5, AC-024 (12)), S6(웹도 같은 파일 이름·`persistent: false`, AC-024 (11)), S7(임시 사본 지우기·`clearTemporaryFiles`, AC-024 (3)(7)(9)), S8(`confirm_card.dart` 한 줄, AC-003 (1)(3)과 0.1.3 번호로 (4)), S9(`chat-approval-focus` 키보드 초점 + 기존 단호 알림, AC-013 (3)(4)), S10(Android `tools:node="remove"` 네 줄과 맞는 시험, 카메라는 사진만), S11(읽을 때 `file`·`kind`·`size` 검사, design §11.4 16·17줄, AC-020 (8)).
- N: N1(R1·M3 회귀 확인), N2(`Icons.more_horiz` 하나로, AC-008 (1)), N3(결과 말풍선만 표시 가림, AC-016 (f)), N4(업무 ID → `GlobalKey` 지도와 대략 위치 `jumpTo`, AC-013 (5)), N5(흐르는 시계), N6(미리보기 줄 한 줄 가로 스크롤, AC-021 (8)), N7(통화 글 줄 앞 작은 파형 표지. AI 쪽 얼굴은 넣지 않음: 줄마다 Orb는 창을 어수선하게 하고 이름 시험이 셈), N8(plan §D 22행을 22·22a~22d로 나누고 25행 더함, M3의 "바뀌는 기존 시험" 수를 표와 맞춤), N9(plan §B.6에 `openTask`·`.create(` 글자 주의), N10("지금은 쓸 수 없어요")를 모두 반영.
- 오케스트레이터 결정: Q1 [+] 시트는 소유자 목록 넷만, [부탁 예시]·[반복 알림 만들기]는 뺌(예시는 빈 대화 첫 화면에만). Q2 연결 시트는 위치 줄을 맨 위에, "준비 중" 일곱 줄은 접힌 "곧 연결할 수 있어요 (7)" 묶음으로. 둘 다 소유자 웹 검토에서 확인할 항목이다.
- 수: 요구사항 25개, 인수 기준 25개(1:1 그대로), 파일 41개(새 16 + 고침 25), 바뀌는 기존 시험 네 파일 여섯 곳 + `architecture_test.dart` 더하기.
- 확인한 것: 병합 뒤 `StoredChatEntry` 하위형을 빠짐없이 나열하는 `switch`는 `chat_thread.dart:131-139`, `chat_retention.dart:98-122`, `app/test/chat_countdown_test.dart:110-115` 셋뿐(`grep`으로, `_announceChat`은 `default`가 있음). 확인 카드를 `goal: ''`로 만드는 곳이 지금 앱·시험에 없음(`grep`). `architecture_test.dart`의 기존 매니페스트 시험은 `BLUETOOTH`·`ACCESS_FINE_LOCATION`·`SCHEDULE_EXACT_ALARM` 등을 "없음"으로 보므로 새 빼는 줄과 겹치지 않음. 말 승인이 이른 때의 지금 문구는 `SpokenApproveGate.tooSoon` "방금 온 승인 요청이에요. 카드를 확인하고 다시 말해 주세요"(`chat_approval.dart:168`).
- 확인하지 못한 것: `FilePicker.platform.clearTemporaryFiles()`의 이름과 동작(pub 캐시에 `file_picker`가 없어 M5에서 README로 확인), `image_picker` Android 플러그인이 병합 매니페스트에 실제로 무엇을 더하는지(M5 빌드 뒤), 시험 실행(run M1에서 기준선).

## plan 감사 2차 반영 (0.1.3, 2026-11-30)

- 감사 보고서: `.moai/reports/plan-audit/SPEC-CHAT-005-review-2.md`(2차, FAIL 0.856, must-fix 1(M2), should-fix 6, nice-to-have 8). 3차가 마지막 감사다.
- M2: AC-013 (8)을 CHAT-002 말 승인 규칙에 맞춰 다시 썼다. (a) 승인이 둘인 동안은 [승인하러 가기] 뒤 1초·2.1초 모두 `tooMany` 문구와 결정 0개, (b) task-1 승인을 만료시켜 대기열이 하나가 되면 누른 때부터 1초 `tooSoon`·결정 0개, 2.1초 결정 1개(task-2). REQ-013, plan §A.5·§D 13행, design §4.5를 같은 뜻으로 맞췄다.
- S1: 위 막대 글자 배율 1.3 묶음(`withClampedTextScaling`), 이름 알약·상태 칩은 높이 32 고정 알약(`Chip`을 쓰지 않음), 높이는 `labelLarge` 15 × 1.3 × 줄 높이 1.25 ≈ 24.4로 다시 계산. 자리·입력 상한 `min(0.85 × H, H − 96)`, 상한이 320 미만이면 입력칸 최대 2줄. AC-001 (8)에 배율, AC-021 (7)에 키보드 280 경우. plan R18.
- S2: 막대에서 누름을 받는 것은 닫기·메뉴 단추 둘뿐(Orb·알약 `IgnorePointer`, 바탕은 길게 누르기만 받아 버리는 `translucent` 인식기). REQ-001 "단추 셋" → 둘, AC-001 (9)(10), 길게 누르는 도우미 셋은 항목을 목록 가운데로 옮긴 뒤 누름(AC-023 표), plan R1·M3.
- S3: `sweep(Future<Set<String>> Function() referenced, cap)`, `release`도 저장소 줄 안, 실패는 삼키고 줄을 이음. AC-024 (12)에 보내기 둘 사이 지우기와 줄 실패 경우.
- S4: 쓰는 쪽 확장자 다듬기(소문자 `[a-z0-9]{1,8}`, 아니면 `bin`), design §11.4 18~20줄(표 20줄), 읽는 쪽은 저장 항목 하나 전체를 버리는 안전 쪽으로 명시.
- S5: 화면 닫기의 `clearTemporaryFiles()`는 `whenIdle()` 뒤. AC-024 (9).
- S6: M5 첫 단계에서 `file_picker`의 Android 12 이하 동작(README·그 버전 Android 소스)을 확인해 `READ_EXTERNAL_STORAGE`를 꼴 A(`tools:node="remove"`) 또는 꼴 B(`android:maxSdkVersion="32"`)로 정하고, 매니페스트 시험은 정한 꼴 하나만 단언. Android 12 이하 에뮬레이터 손 확인 추가. 꼴 B면 [파일] 권한 거절 문구 하나(design §10, §11.1).
- N1~N8: 목록 위 여백 56(몸통이 `SafeArea` 안), 가장 새 첨부 항목 정의와 `{항목 ID}-` 접두어 보호, 웹 메모리 저장소도 같은 정리(AC-024 (11)), 임시 사본 판정은 실제 경로로 푼 접두어 비교(`path` 패키지는 직접 의존이 아니어서 들이지 않음), AC-003 항 번호 차례, 이 파일 30행의 기준 커밋, 보내는 중 모두 지우기에 빈 말풍선 없음(세대 번호), AC-001 긴 기록 전제.
- 확인한 것(읽기): `chat_approval.dart:163-191`(`spokenApproveGate` 순서와 문구), `assistant_screen.dart:162-179`(`_syncSettle`: 머리 ID가 같으면 다시 시작하지 않음), `:229-236`(`_markSeenApproval`), `:271-300`, `:686-690`. 다른 승인 만료 뒤 `tooSoon`·2.1초 결정 1개를 보는 기존 시험 꼴(`chat_approval_test.dart:1100-1116` 근처, `approval(..., status: 'expired')`). `app_theme.dart:24` `labelLarge` 15(줄 높이 지정 없음). 탭 막대의 1.3 묶음 `tab_scaffold.dart:143`, `:191`과 시험 `accessibility_test.dart:718`. 85%를 단언하는 기존 시험은 `chat_approval_test.dart:533-563`(1456×839, 800×2400) 하나이고 360×640 글자 2배 시험(`:1913`)은 넘침·누름·입력 위치를 본다. `min(0.85H, H − 96)`은 H ≥ 640에서 0.85H와 같으므로 이 시험들의 화면과 기대값은 바뀌지 않는다(읽기 판정, 실행은 run). `assistant-status-chip`을 찾는 시험은 키와 그 안의 `Text`로 찾고(`assistant_test.dart:97-99`, `chat_approval_test.dart:571`) `Chip` 종류로 찾는 시험은 없다. `app/pubspec.yaml`에 `path`는 직접 의존이 아니다.
- CHAT-001·002 시험 변경: 없음(S1의 상한은 640 이상에서 같은 값, 상태 칩은 키로 찾음).
- 확인하지 못한 것: 시험 실행(run M1 기준선), Pretendard 기본 줄 높이(알약에 1.25를 명시해 기대지 않음), `file_picker`의 Android 12 이하 권한 동작(M5), 막대 바탕 `translucent` 길게 누르기 인식기가 그 밑 행의 인식기보다 먼저 이기는지(제스처 경기장 순서에 따른 설계 판단, AC-001 (10)이 run에서 확인).
- 수: 요구사항 25개, 인수 기준 25개(1:1 그대로), 파일 41개(새 16 + 고침 25) 그대로, 바뀌는 기존 시험 네 파일 여섯 곳 + `architecture_test.dart` 더하기 그대로(도우미 셋은 같은 자리에서 누르는 방식만 바뀜).

## §E.2 Run-phase Evidence

### 사전 확인과 기준선(2026-12-01, HEAD `3a1026c`)

출력 전문은 `.moai/state/verify/SPEC-CHAT-005/baseline/`에 있다.

| 명령 | 결과 |
|---|---|
| `git rev-parse HEAD` | `3a1026c5e297589b0cf0753a6fbec9d13de518d8`, 작업 트리 깨끗함 |
| `cd app && flutter --suppress-analytics test` | `00:30 +357: All tests passed!` |
| `cd app && flutter --suppress-analytics analyze` | `1 issue found.` (기존 info `test/support/fakes.dart:54:5` use_null_aware_elements) |
| `cd packages/kolbi_core && dart test` | `00:01 +286: All tests passed!` |
| `cd packages/kolbi_ui && flutter --suppress-analytics test` | `00:01 +75: All tests passed!` |
| `npm --prefix server test` | `Test Files 23 passed (23)`, `Tests 469 passed (469)` |

### 마일스톤과 커밋(브랜치 `feat/SPEC-CHAT-005`, 푸시하지 않음)

| 커밋 | 마일스톤 | 내용 |
|---|---|---|
| `d96e170` | M1 | `chat_layout.dart`(표시 항목·업무 카드 모델), 칩 찾기 `chatTokensFor`(M2에서 지움), spec 상태 draft → in-progress |
| `f2a2576` | M2 | `KolbiChatTopBar`, `KolbiCoveredListView`, 점 세 개·파형·맨 아래 단추, `KolbiLinkedText`, 묶음 말풍선, `TranscriptView.lineBuilder`. 소유자 원칙에 따라 `chatTokensFor`를 지우고 `ChatEntity` 모델로 바꿈, `chat_approval.dart`는 기준 그대로 되돌림 |
| `c0ea739` | M3 | 위 막대·알약 입력 막대·전화 단추(`openConfirm`)·[+] 시트 틀·메뉴(복사)·똑똑한 스크롤, 확인 카드 한 줄, 바뀌는 기존 시험 세 파일 다섯 곳 |
| `a36cfad` | M4 | 업무 카드 생애, 카드 안 통화 글 창, 승인 연결(양방향·초점 노드), [다시 걸기], 결과 말풍선, 통화 끝 알림, `chatEntitySourceProvider` |
| `5215416` | M5 | 첨부(고르기 포트·파일 저장소·`UserAttachment`·정리 줄), 연결 시트, 의존 셋, `Info.plist`·매니페스트, `architecture_test.dart` 시험 셋, `chat_countdown_test.dart` 한 갈래 |
| `0a61a76` | M6 | 읽는 순서(정렬 키), 넓은 화면의 맨 아래 단추 자리, 좁은 꼴에서 목록을 막대 아래에서 시작, 세 크기 배치·지침 단언 |

### RED 증거(`.moai/state/verify/SPEC-CHAT-005/red/`)

| 마일스톤 | 파일 | 어떤 RED였나 |
|---|---|---|
| M1 | `m1_core_red.txt` | 새 시험 둘이 컴파일 실패(`Type 'ChatThreadItem' not found` 등), 구현 전 |
| M2 | `m2_ui_red.txt` | `chat_chrome_test.dart` 컴파일 실패(`Method not found: 'KolbiChatTopBar'`), 구현 전 |
| M2 | `m2_entities_absent_at_m1.txt` | `chat_entities_test.dart`는 소유자 지시(2026-12-01) 뒤 구현과 함께 썼다(test-after). M1 커밋 `d96e170`의 `kolbi_core.dart`에 `ChatEntity`가 0번 나와(`grep -c` 결과 `0`) 그 커밋에서는 이 시험이 컴파일되지 않는다 |
| M3 | `m3_app_red.txt` | `chat_design_test.dart` 29개 가운데 23개 실패(행동 실패, 컴파일은 됨), 구현 전 |
| M4 | `m4_app_red.txt` | `chat_task_card_test.dart` 18개 실패. 시험이 컴파일되도록 `chatEntitySourceProvider` 한 줄만 먼저 둔 상태(카드·화면 코드는 `c0ea739` 그대로) |
| M5 | `m5_core_red.txt`, `m5_ui_red.txt`, `m5_app_red.txt`, `m5_arch_red.txt` | 코어·UI 시험 컴파일 실패(타입 없음), 앱 시험은 `UserAttachment`를 다루지 않는 `chat_thread.dart` 나열 `switch`에서 컴파일 실패(포트·저장소 파일은 있었고 화면 연결 전), 매니페스트 시험은 행동 실패(`platform files … (form A) [E]`) |
| M6 | `m6_app_red.txt` | 배치 시험 9개 가운데 6개 실패(글자 대비·누를 곳·넓은 화면 너비·읽는 순서·키보드 경우), 구현 전 |

각 마일스톤 끝의 전체 회귀: `m3_app_full.txt` +386, `m4_app_full.txt` +408, `m5_deps_only_app.txt` +408(의존만 더한 뒤), `m5_app_full.txt` +428, `m6_app_full.txt` +437, 모두 `All tests passed!`.

### AC 결과표(HEAD `0a61a76`)

| AC | 결과 | 시험(파일: 그룹 / 이름) |
|---|---|---|
| AC-001 | PASS | `chat_design_test.dart`: the top bar (AC-001) 7개(막대 안 키·높이 56·알약 32·1.3 배율·흐림/고대비·메뉴의 비서 설정·첫 화면 앱 막대·가운데 누름과 끌기·길게 누르기 무시), `chat_chrome_test.dart`: KolbiChatTopBar (AC-001) 5개 |
| AC-002 | PASS | `chat_design_test.dart`: the input bar and the call button / plus, field, mic and call in one row; call turns to send |
| AC-003 | PASS | 같은 그룹 / the call button opens an empty confirm card…, filling the three fields starts exactly one call, while another card sends…, a counting countdown moves on… |
| AC-004 | PASS | `chat_design_test.dart`: the [+] sheet (AC-004) 3개, `chat_attachment_test.dart`: the camera row follows canUseCamera; connections opens its sheet |
| AC-005 | PASS | `kolbi_core/test/chat_layout_test.dart`: chatThreadItems 표 1~9줄과 `chat_attachments_test.dart` 10줄, `chat_design_test.dart`: bubbles, groups and times 3개, `chat_chrome_test.dart`: KolbiChatBubble groups and colours 3개 |
| AC-006 | PASS | `chat_design_test.dart`: the started summary is an assistant bubble above its card, 핵심 표 5·6줄 |
| AC-007 | PASS | `chat_design_test.dart`: the typing dots / named dots, no spinner, gone after intake, `chat_chrome_test.dart`: KolbiTypingDots 2개, `chat_test.dart:277`·`:286`(표대로 바꿈) |
| AC-008 | PASS | `chat_design_test.dart`: menus without ⋮ 6개(아이콘 없음·복사와 지우기·카드는 지우기만·하루 머리줄·행 빈 곳·마우스 올림·화면 낭독기 동작) |
| AC-009 | PASS | `chat_design_test.dart`: smart scroll / at the bottom new lines follow…, sending from up the history goes to the bottom, `chat_attachment_test.dart`(첨부만 보내기도 맨 아래) |
| AC-010 | PASS | 같은 그룹 / …wait with a count, half a screen up without new lines shows the chevron, `chat_chrome_test.dart`: KolbiJumpButton |
| AC-011 | PASS | `chat_task_card_test.dart`: the card header and elapsed time 3개, `chat_layout_test.dart`: chatTaskCardOf 5개 |
| AC-012 | PASS | `chat_task_card_test.dart`: the transcript inside the card 2개, 기존 `chat_call_test.dart` 그대로 통과 |
| AC-013 | PASS | `chat_task_card_test.dart`: approvals and cards (AC-013) 6개((1)~(7), (8)(a) tooMany 두 번, (8)(b) 1초 tooSoon·2.1초 결정 1개 `approval-2`) |
| AC-014 | PASS | `chat_task_card_test.dart`: result mark, duration…, other results and no end time, no redial while live or preparing |
| AC-015 | PASS | 같은 그룹 / redial opens the confirm card of the task, even in auto mode; 보내는 중 문구는 AC-003 시험과 같은 `openConfirm` 길 |
| AC-016 | PASS | 같은 그룹 / the result bubble…(요약·실패 문장·취소 없음·가림·길게 누르기 메뉴 없음), deleting the card takes the result bubble with it |
| AC-017 | PASS | `chat_task_card_test.dart`: the end-of-call announcement 2개 |
| AC-018 | PASS(바뀐 범위) | 칩은 주어진 구간에서만 그림(아래 "계획과 다른 점" 1). `chat_entities_test.dart` 4개, `chat_chrome_test.dart`: KolbiLinkedText 2개(이름·48·대비), `chat_task_card_test.dart`: chips from given spans 3개(주입한 구간만 칩, 원천 없으면 칩 없음). CHAT-002 금액 표 `chat_approval_rules_test.dart` 그대로 통과 |
| AC-019 | PASS(바뀐 범위) | `chat_task_card_test.dart`: a span on the result becomes a chip; its sheet copies or calls, time and amount chips only copy |
| AC-020 | PASS | `chat_task_card_test.dart`: deleting the card…(저장 값에 결과·시간 없음), `chat_attachment_test.dart`: only names, sizes, kinds and file names…, `chat_attachments_test.dart`: UserAttachment 3개·표 16~17줄, 기존 `chat_store_test.dart:165` 그대로 |
| AC-021 | PASS | `chat_design_test.dart`: layout at three sizes 9개(세 크기 넘침·네 지침·고대비, [+]·연결 시트, 읽는 순서, 360×640 글자 2배 좁은 꼴·키보드 280·입력칸 2줄·[승인] 누를 수 있음, 미리보기 10개), `chat_chrome_test.dart`: attachment tiles and the preview strip 2개 |
| AC-022 | PASS | `chat_design_test.dart`: 1456 wide: the bar spans the screen… |
| AC-023 | PASS | 전체 회귀(아래), `chat_test.dart` 출입구 시험 통과, `architecture_test.dart` 새 시험 셋(꼴 A), 바뀐 기존 시험은 표의 네 파일 여섯 곳과 `architecture_test.dart` 더하기뿐 |
| AC-024 | PASS | `chat_attachment_test.dart`: picking, previewing and sending 7개, sweeps racing sends 5개, `chat_attachments_test.dart` 표 20줄 |
| AC-025 | PASS | `chat_attachment_test.dart`: the connections sheet 2개 |

### 계획과 다른 점

1. **칩(REQ-018·019, 소유자 원칙 2026-12-01)**: "의도·개체 추출·그림 이해는 AI 모델에 맡기고, 불필요하게 복잡한 기능을 손으로 만들지 않는다"는 소유자 원칙에 따라 기기 안의 규칙 기반 찾기 `chatTokensFor`(design §6.1·§6.2, 예시 표 13줄)를 만들지 않았다. M1에 들어간 것은 M2 커밋에서 지웠고 금액 판정 나누기도 되돌렸다(`chat_approval.dart`는 기준과 같음). 대신 `ChatEntity{kind, start, end, value}`와 `chatEntitiesFor`(구간 다듬기), 구간을 받아 그리는 `KolbiLinkedText`, 칩 시트를 만들었다. 구간의 원천은 셸의 `chatEntitySourceProvider`(지금은 빈 목록)이고, 앱이 필드로 가진 값인 업무 카드의 번호만 자기 자신을 구간으로 칩이 된다. AC-018 (1)(3)(4)의 자유 글 칩과 표 13줄은 넘김: **자유 글 개체 칩 → SPEC-SRV-001(서버 AI 추출, 결과 요약·통화 글 줄)**. 시험은 구간을 주입한다.
2. **위 막대 아래 기록의 화면 낭독기 처리**: 흐린 막대 밑을 지나는 줄이 글자 대비 지침에 걸려, `KolbiCoveredListView`(뷰포트의 의미 구역을 막대 아래부터로)와 스크롤 노드 자체의 구역도 막대 아래부터로 두었다. 그림·누름은 그대로다.
3. **좁은 꼴(기록 영역 160 미만)**: 볼 수 있는 기록이 40뿐이라 막대 밑으로 지나갈 자리가 없어, 이때만 목록을 막대 아래에서 시작한다(막대는 그대로 기록 영역 안 맨 위).
4. **[복사] 동작의 자리**: 화면 낭독기의 "복사"는 말풍선 글 노드에, "이 메시지 지우기"는 행 노드에 둔다. 행 노드에 둘 다 두면 기존 `chat_storage_test.dart`(AC-011·012, 행 노드의 동작이 지우기 하나)를 고쳐야 해서다.
5. **칩의 의미 노드**: 칩을 자기 노드(`container`)로 두었다. 기록 행이 글을 하나로 합쳐 칩 단추가 따로 읽히지 않았다.
6. **첨부 안내 문구의 자리**: 너무 큼·개수·합계·거절 문구는 입력 막대 위 한 줄(`chat-attach-notice`, 공손한 알림)로 보인다. 처음 쓴 SnackBar가 입력 막대를 가렸다.
7. **승인 카드 강조 움직임** — sync 감사 1차 후속(`054bdda`)에서 해소: [승인하러 가기]가 자리 승인 카드에 테두리를 1.5초 한 번 두르고(움직임 줄이기에서는 흐려지는 움직임 없이) 지운다. 아래는 run 때 기록: [승인하러 가기]는 대기열 머리 바꾸기와 키보드 초점(`chat-approval-focus`)만 한다. `AppMotion.slow` 테두리 한 번 밝히기는 넣지 않았다(시험 대상 아님, 웹 검토에서 필요하면 후속).
8. **올림 단추의 초점** — sync 감사 1차 후속(`054bdda`)에서 해소: 기록 행과 하루 머리줄에 키보드 초점이 들어오면 ⋯ 단추가 보이고 Tab 한 번 더로 단추에 닿는다. 아래는 run 때 기록: 항목의 ⋯ 단추는 마우스 올림에만 나타난다. 키보드 초점으로 보이게 하는 부분은 넣지 않았다(키보드 사용자는 화면 낭독기 동작이나 길게 누르기 대체 없음 → 남은 위험).
9. **통화 끝 알림 조건**: "이전 스냅숏에서 live"가 아니라 "이 화면에서 끝나지 않은 상태로 본 대화 업무가 끝나면"으로 셌다(통화 중 → 정리 중 → 완료처럼 중간 단계를 거쳐도 한 번 알림).
10. **카드 안 통화 글 창의 흐림**: 흐림 띠(24) 안에는 글자가 없도록 창 위쪽 여백을 24로 두었다(흐린 글자가 대비 지침에 걸리지 않게).
11. **`file_picker` 13.4.1 API**: plan의 `FilePicker.platform.clearTemporaryFiles()`·`withData: true`는 13에서 없어져 정적 `FilePicker.clearTemporaryFiles()`·`PlatformFile.readAsBytes()`를 썼다.
12. **APK 빌드**: `flutter build apk --debug`는 이 SPEC 밖의 기존 문제로 실패했다(`permission_handler_android`가 compileSdk 37을 요구, 앱은 36). 병합 매니페스트는 `./gradlew :app:processDebugMainManifest`로 만들어 확인했다(아래).
13. 바뀐 파일은 40개다(plan 41개): `chat_tokens.dart`·`chat_tokens_test.dart` 대신 `chat_entities.dart`·`chat_entities_test.dart`, `chat_approval.dart`는 바뀌지 않음.
14. review-3 N1~N5: N1 `chat_storage_test.dart:1108` 직접 길게 누르기는 M3 회귀에서 그대로 통과. N2 키보드 경우 입력칸 `maxLines == 2`를 AC-021 시험에 넣음, `ChatThread`가 높이를 재어 `bottom(tight:)`로 넘김. N3 닫기의 임시 정리는 `dispose` 전에 잡아 둔 포트로, 그 사이 다른 비서 화면이 열려 있으면 하지 않음(`openScreens`). N4 꼴 A로 정해 파일 거절 문구는 쓰지 않음(문구는 코드에 있음). N5 인용 표기는 문서 일이라 sync로 넘김.

### 의존과 플랫폼(M5)

- 고정한 버전: `image_picker: 1.2.4`(`image_picker_android 0.8.13+25`, `image_picker_ios 0.8.13+16`, `image_picker_for_web 3.1.1`), `file_picker: 13.4.1`(연합 플러그인, `android_file_picker 2.2.2`, `file_picker_darwin 2.5.2`, `file_picker_web 4.2.2`), `path_provider: 2.1.6`(간접 → 직접).
- README에서 읽은 것: `image_picker`는 iOS에 `NSPhotoLibraryUsageDescription`·`NSCameraUsageDescription`(동영상 녹화 시 마이크) 필요, Android 13+는 사진 선택기(권한 불필요). `file_picker`의 `clearTemporaryFiles()`는 Android·iOS만, 웹은 바이트로 읽음.
- Android 12 이하 꼴: **꼴 A**. 근거: `android_file_picker-2.2.2/android/src/main/AndroidManifest.xml`에 권한 선언이 없고(`<queries>`의 GET_CONTENT·OPEN_DOCUMENT 인텐트뿐), `FileUtils.kt`가 `ACTION_GET_CONTENT`·`ACTION_OPEN_DOCUMENT`로 고르며 소스에 `READ_EXTERNAL_STORAGE`·`checkSelfPermission`·`requestPermissions`가 없다.
- 병합 매니페스트(`build/app/intermediates/merged_manifest/debug/processDebugMainManifest/AndroidManifest.xml`)의 `uses-permission` 원문(`final/merged_manifest_permissions.txt`):

```
15:    <uses-permission android:name="android.permission.INTERNET" />
17:    <uses-permission android:name="android.permission.RECORD_AUDIO" />
18:    <uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" />
23:    <uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED" />
61:    <uses-permission android:name="android.permission.VIBRATE" />
62:    <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />
68:    <uses-permission android:name="com.callmate.callmate.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION" />
```

  `CAMERA`·`READ_MEDIA_IMAGES`·`READ_MEDIA_VIDEO`·`READ_EXTERNAL_STORAGE` 없음.
- `flutter build web`: `✓ Built build/web`(`final/build_web.txt`).

### 최종 검증(HEAD `0a61a76`, 출력 전문 `.moai/state/verify/SPEC-CHAT-005/final/`)

| 명령 | 결과 |
|---|---|
| `cd app && flutter --suppress-analytics test --coverage` | `00:38 +437: All tests passed!` (기준 +357) |
| `cd app && flutter --suppress-analytics analyze` | `1 issue found.` 기존 info `test/support/fakes.dart:54:5` 하나뿐 |
| `cd packages/kolbi_core && dart test` | `00:01 +323: All tests passed!` (기준 +286), `dart analyze` → `No issues found!` |
| `cd packages/kolbi_ui && flutter --suppress-analytics test` | `00:02 +92: All tests passed!` (기준 +75), `flutter analyze` → `No issues found!` |
| `npm --prefix server test` | `Test Files 23 passed (23)`, `Tests 469 passed (469)` |
| `git diff --stat a5f3e15..HEAD -- server packages/kolbi_ui '*package.json'` | 서버·`package.json` 없음, `packages/kolbi_ui` 7개 파일(plan §B.2의 목록, `chat_text.dart`·`chat_chrome.dart`·`chat_attachments.dart` 새, 나머지 고침) |
| `git diff a5f3e15..HEAD -- app/pubspec.yaml` | 더한 줄 `file_picker: 13.4.1`, `image_picker: 1.2.4`, `path_provider: 2.1.6` 셋뿐 |
| `git diff --name-only a5f3e15..HEAD -- packages/kolbi_core/pubspec.yaml packages/kolbi_ui/pubspec.yaml pubspec.yaml` | 빈 출력 |
| `grep -rn '\.create(' app/lib/features/calls/presentation/chat` | `chat_call_start.dart:38` 하나뿐 |

### 새·고친 파일의 줄 커버리지(`final/coverage.txt`)

앱: `chat_thread.dart` 95.6%, `assistant_screen.dart` 97.1%, `conversation.dart` 97.9%, `chat_menus.dart` 100%, `conversation_store.dart` 100%, `chat_cards.dart` 91.3%, `task_status_card.dart` 100%, `chat_call_transcript.dart` 100%, `chat_approval_card.dart` 100%, `confirm_card.dart` 92.6%, `attachment_files.dart` 53.7%(기기 어댑터는 `path_provider`·`dart:io` 실제 폴더라 위젯 시험에서 돌지 않음, 메모리 어댑터와 줄은 시험됨), `attachment_picker.dart` 19.7%(플러그인 어댑터, 시험은 가짜 포트만 씀). `kolbi_ui`(자기 시험만): `chat_chrome.dart` 90.3%, `chat_text.dart` 97.1%, `chat_attachments.dart` 89.1%, `chat_bubble.dart` 93.5%, `transcript_view.dart` 62.3%(앱 시험이 나머지를 그림). `kolbi_core`는 커버리지를 재지 않았다.

### 확인하지 못한 것

- 실제 기기(iOS·Android 한 대씩)와 웹 Chrome에서의 사진·파일 고르기, 카메라, Android 12 이하 에뮬레이터 [파일], 고르고 닫았을 때 앱 캐시의 플러그인 사본, 웹 세션 안 첨부 보기(M5 손 확인). 이 run은 위젯 시험과 웹 빌드까지만 했다.
- 소유자 웹 검토(1456×839, 휴대폰 너비)와 반투명 흐림의 실제 모양·성능.
- `flutter build apk --debug` 성공(기존 compileSdk 문제로 실패, 매니페스트 병합만 확인).
- iOS Swift 패키지 `Package.resolved` 변화(iOS 빌드를 하지 않아 바뀌지 않음).

### 남은 위험(웹 검토 때 볼 것)

- 브라우저에서 보는 법: `cd app && flutter run -d chrome`(또는 `build/web`) → 비서 화면에서 글 하나를 보내 대화 모드로. 위 막대(✕ · Orb+콜비 · ⋯)와 알약 입력 막대([+] · 입력칸 · 🎤 · 전화/보내기)를 본다. 전화 단추 → 빈 확인 카드. ⋯ → 비서 설정·대화 모두 지우기. 말풍선을 길게 누르거나 마우스를 올려 ⋯ → 복사·지우기. 기록을 위로 올리고 새 비서 말이 오면 "새 메시지 N" 단추. 업무를 하나 만들면 시작 요약이 카드 위에, 연습 서버의 통화 중 카드에 파형·지난 시간·카드 안 통화 글 창, 끝나면 결과 표지·통화 시간·[다시 걸기]·결과 말풍선. 승인이 오면 카드 테두리와 [승인하러 가기], 자리 카드의 "{곳} 통화" 머리줄을 누르면 카드로 이동. [+] → 사진·동영상/파일(웹은 카메라 없음) → 미리보기 줄 → 보내기 → 오른쪽 첨부 말풍선, 새로 고침하면 "파일이 이 기기에 없어요". [+] → 앱·서비스 연결 → 위치 줄과 접힌 일곱 줄.
- 막대 밑을 지나는 기록은 화면 낭독기에서 화면 밖으로 읽힌다(스크롤해야 읽음).
- ~~키보드 사용자는 기록 항목 메뉴를 열 길이 없다~~ → sync 감사 1차 후속에서 해소(Tab으로 ⋯ 단추).
- 업무 카드 번호 칩은 48 높이라 머리줄이 조금 높아진다.
- 자유 글 칩은 SRV-001 전까지 없다.
- 첨부를 고른 직후 아주 큰 동영상 복사가 끝나기 전에 비서 화면을 닫고 다시 열면, 플러그인 임시 정리는 그 다음 닫기로 미뤄진다(`openScreens`).

## §E.3 Run-phase Audit-Ready Signal

```yaml
run_status: audit-ready
run_complete_at: 2026-12-01
base_sha: a5f3e15            # 코드 기준(CHAT-002 후속 병합). 계획 커밋은 3a1026c까지
plan_head_sha: 3a1026c
head_sha: 0a61a76            # 이 문서 커밋 직전의 마지막 코드 커밋
commits: [d96e170, f2a2576, c0ea739, a36cfad, 5215416, 0a61a76]
ac_pass: "25/25 (AC-018·019는 소유자 원칙으로 바뀐 범위: 주어진 구간만 칩, 자유 글 칩은 SRV-001)"
app_tests: "+437 All tests passed"      # 기준 +357
core_tests: "+323 All tests passed"     # 기준 +286
kolbi_ui_tests: "+92 All tests passed"  # 기준 +75
server_tests: "469 passed (23 files)"
analyze: "1 issue (baseline info, test/support/fakes.dart:54:5); kolbi_core·kolbi_ui no issues"
server_diff: empty
dependency_change: "app/pubspec.yaml +3 (image_picker 1.2.4, file_picker 13.4.1, path_provider 2.1.6)"
android_storage_form: A
web_build: ok
apk_debug_build: "failed (pre-existing compileSdk 36 vs permission_handler_android 37); merged manifest checked via processDebugMainManifest"
create_gate: "app/lib/features/calls/presentation/chat/chat_call_start.dart:38 only"
files_changed: 40
evidence: .moai/state/verify/SPEC-CHAT-005/{baseline,red,final}/
deviations: 14
owner_checks_pending: [M5 device and Chrome pick checks, Android 12- emulator file pick, owner web review]
```

## §E.4 Sync-phase Audit-Ready Signal

```yaml
sync_complete_at: 2026-12-01
sync_commit_sha: 389a292   # 뒤 커밋에서 채움
sync_status: implemented   # completed로 올리는 일은 sync 감사 뒤 오케스트레이터(소유자 규칙)
sync_audit: "audit-1 PASS-with-debt 0.874, S1·S2 fixed → completed 0.1.8"
spec_version: 0.1.7   # 0.1.6 sync, 0.1.7 sync 감사 1차 후속
run_start_sha: a5f3e15   # 코드 기준선(CHAT-002 후속 병합). 계획 커밋은 3a1026c까지
run_commit_sha: c56319d   # 칩 요구사항 고침(문서만, spec 0.1.5). 코드는 0a61a76에서 끝남. 이 sync 커밋 직전 HEAD
milestone_commits: [d96e170 (M1), f2a2576 (M2), c0ea739 (M3), a36cfad (M4), 5215416 (M5), 0a61a76 (M6), e136923 (run 증거), c56319d (칩 요구사항 고침)]
route: B   # 작업 폴더 /Users/jason/Documents/Jason-Danmuzi/wt-chat-005의 feat/SPEC-CHAT-005, PR은 아직(병합은 소유자)
pushed_state: not-pushed
measured_by: "run 단계 기록에서 옮김(§E.2 최종 검증, HEAD 0a61a76). manager-docs는 시험을 다시 돌리지 않았고 .moai/state/verify/SPEC-CHAT-005/final/의 출력 끝줄과 git diff만 직접 읽음. 0a61a76 뒤 커밋(e136923·c56319d·sync)은 .moai/specs만 바꿈. sync는 문서만 바꿈"
app_tests_at_sync: "flutter --suppress-analytics test --coverage -> 00:38 +437: All tests passed! (final/app_test.txt, 기준 +357)"
app_analyze_at_sync: "flutter analyze -> 1 issue found. (기존 info test/support/fakes.dart:54:5 use_null_aware_elements, 새 문제 0; final/app_analyze.txt)"
kolbi_core_tests_at_sync: "dart test -> 00:01 +323: All tests passed! (final/core_test.txt, 기준 +286). dart analyze -> No issues found!"
kolbi_ui_tests_at_sync: "flutter test -> 00:02 +92: All tests passed! (final/ui_test.txt, 기준 +75). flutter analyze -> No issues found!"
server_tests_at_sync: "npm --prefix server test -> Test Files 23 passed (23), Tests 469 passed (469) (final/server_test.txt, 기준선과 같음)"
web_build_at_sync: "flutter build web -> ✓ Built build/web (final/build_web.txt)"
apk_build_at_sync: "flutter build apk --debug -> BUILD FAILED (final/build_apk.txt): permission_handler_android가 compileSdk 37을 요구, 앱은 36. 이 SPEC 밖의 기존 문제. 병합 매니페스트는 ./gradlew :app:processDebugMainManifest로 만듦"
ios_build_at_sync: "하지 않음(run·sync 모두). Package.resolved 변화 없음"
create_call_sites: "grep -rn '\\.create(' app/lib/features/calls/presentation/chat -> chat_call_start.dart:38 하나뿐(final/create_grep.txt, 대화의 단일 출입구 그대로)"
acceptance_distinct_ac_ids: 25   # AC-001~AC-025, REQ/AC 25/25
ac_result: "25 / 25 PASS (§E.2 AC 결과표). AC-018·019는 spec 0.1.5에서 고친 범위(주어진 구간만 칩, 자유 글 칩은 SPEC-SRV-001)"
coverage: "새·고친 lib 파일 줄 커버리지(final/coverage.txt, 0a61a76): §E.2 '새·고친 파일의 줄 커버리지' 그대로. 낮은 둘은 플러그인·실제 폴더 어댑터(attachment_files.dart 53.7%, attachment_picker.dart 19.7%). kolbi_core는 재지 않음"
frontmatter_status_transitions:
  spec.md: in-progress -> implemented   # version 0.1.5 -> 0.1.6, updated 2026-12-01, HISTORY 0.1.6 행
spec_body_annotation:   # sync 커밋은 본문 요구사항·인수 기준을 바꾸지 않음. 0.1.5 본문 고침(REQ/AC-018·019)은 그 앞의 manager-spec 커밋 c56319d
  spec.md: "HISTORY 0.1.6 행만(sync 기록, AC 결과, 커밋, 계획과 다른 점 14개 요약, 소유자 웹 검토, 알려진 한계)"
  acceptance.md: "완료 정의 뒤 sync 주석 7줄(AC 결과, AC-018·019의 고친 범위, 계획과 다른 점과 바뀐 기존 시험, 완료 정의 셋째 줄, 웹 검토로 본 AC, 알려진 한계, M5 손 확인 미완)"
changelog_entry_position: not-applicable   # 저장소에 CHANGELOG.md 없음. 사용자에게 보이는 변화는 README「대화로 부탁하기」에 적음
mx_scan: skipped   # 문서만 바꾼 sync. run이 단 @MX 표지는 그대로(chat_cards.dart chatEntitySourceProvider의 @MX:NOTE 포함)
divergence:
  planned_vs_changed_files: "git diff --name-status a5f3e15..HEAD (.moai 제외) -> 40개(추가 16, 고침 24, final/changed_files.txt와 같음), 8263 더함·488 뺌. plan 41개에서 chat_tokens.dart·chat_tokens_test.dart 대신 chat_entities.dart·chat_entities_test.dart, chat_approval.dart는 바뀌지 않음(spec 0.1.5에서 계획도 40개로 맞춤). 영역별: app 23, packages/kolbi_core 9, packages/kolbi_ui 7, pubspec.lock 1"
  protected_paths: "server·package.json 변경 0(git diff --stat a5f3e15..HEAD -- server '*package.json' 빈 출력), 루트·kolbi_core·kolbi_ui pubspec.yaml 변경 0. app/pubspec.yaml은 더한 줄 셋뿐: file_picker: 13.4.1, image_picker: 1.2.4, path_provider: 2.1.6 (final/pubspec_diff.txt)"
  android_permissions: "병합 매니페스트(final/merged_manifest_permissions.txt, 7줄)에 CAMERA·READ_MEDIA_IMAGES·READ_MEDIA_VIDEO·READ_EXTERNAL_STORAGE 없음(꼴 A). sync 때 app/build/.../processDebugMainManifest/AndroidManifest.xml을 grep해 다시 확인"
  plan_deviations: 14   # 전문은 §E.2 "계획과 다른 점" 1~14
  test_notes:
    - "M1~M6 RED는 §E.2 'RED 증거'. chat_entities_test.dart는 소유자 지시 뒤 구현과 함께 쓴 test-after(red/m2_entities_absent_at_m1.txt)"
owner_decisions:
  - "OD-1~OD-11: 2026-11-30 소유자 결정(spec HISTORY 0.1.1), Q1·Q2 오케스트레이터 결정(0.1.2)"
  - "plan-audit: review-1 FAIL 0.849 -> 0.1.2, review-2 FAIL 0.856 -> 0.1.3, review-3 PASS-with-debt 0.889 -> 0.1.4"
  - "칩(2026-12-01): 소유자 원칙 \"AI 모델(Open AI, Claude, Google 등)을 사용하여 필요한 task 수행(의도확인, 엔티티 추출, 이미지/사진 확인 등)하고 최대한 AI가 잘하는 건 AI 모델을 사용하여 서비스 구성. 불필요한 복잡한 기능을 직접 구현하는 건 지양할 것\". 기기 안 찾기 chatTokensFor를 없애고 구조화 개체 구간만 칩(spec 0.1.5, c56319d)"
  - "웹 검토(2026-12-01): 소유자 \"확인했어\", 바꿀 것 없음"
  - "서버 다루기: run·sync는 server/.env를 읽지 않음. sync는 서버를 띄우거나 멈추지 않음. 소유자 웹 검토의 연습 서버는 오케스트레이터가 다룸"
owner_screen_review:   # 2026-12-01, 소유자가 웹 빌드와 연습 서버로 봄, 브라우저 1456x839. 화면 내용은 오케스트레이터가 확인해 전함
  - note: "새 위 막대: 닫기 · Orb + '콜비' · 메뉴"
    decision: "확인(REQ-001, AC-001)"
  - note: "시각이 붙은 Periwinkle 사용자 말풍선, 알약 입력 막대(+, 입력칸, 마이크, 전화 단추)"
    decision: "확인(REQ-002, REQ-005, AC-002, AC-005)"
  - note: "통화 중 업무 카드: 번호, 파형, 지난 시간, 카드 안 통화 글 창"
    decision: "확인(REQ-011, REQ-012, AC-011, AC-012)"
  - note: "승인: 업무 카드의 노란 테두리, '승인 대기', [승인하러 가기], 입력 막대 바로 위의 승인 카드"
    decision: "확인(REQ-013, AC-013)"
  - note: "통화 뒤 카드가 접힘: 완료 · 통화 26초 · '통화 글 보기 (14줄)' · [다시 걸기]·[자세히 보기]. 결과 말풍선은 서버 요약(연습 서버는 '자동 요약(검증되지 않음)')"
    decision: "확인(REQ-014, REQ-016, AC-014, AC-016)"
  - note: "[+] 시트: 사진·동영상, 파일, 앱·서비스 연결(웹이라 카메라 숨김)"
    decision: "확인(REQ-004, AC-004 (1)(2))"
  - note: "연결 시트: 위치 '지금은 쓸 수 없어요'(웹), 접힌 '곧 연결할 수 있어요 (7)'"
    decision: "확인(REQ-025, AC-025). 0.1.2의 오케스트레이터 결정 Q1·Q2를 소유자가 화면으로 받아들임"
  - note: "데스크톱에서 마우스 올림 '⋯' 단추가 사용자 말풍선 글 끝과 겹침"
    decision: "알려진 한계로 기록(소유자 바꿀 것 없음)"
known_limits:
  - "데스크톱에서 마우스 올림 '⋯' 단추가 사용자 말풍선 글 끝과 겹침"
  - "첨부(사진·파일 고르기)와 카메라를 실제 기기에서 확인하지 않음"
  - "Android 12 이하 에뮬레이터의 [파일]을 돌리지 않음(꼴 A는 플러그인 소스와 병합 매니페스트로만 정함)"
  - "flutter build apk 실패: permission_handler_android가 compileSdk 37 요구, 앱은 36(이 SPEC 밖의 기존 문제)"
  - "자유 글(비서 말·결과 요약·통화 글 줄)의 칩은 SPEC-SRV-001의 서버 AI 추출을 기다림. 지금 칩은 업무 카드의 번호뿐"
  - "§E.2 남은 위험: 막대 밑 기록은 화면 낭독기에서 스크롤해야 읽힘, 업무 카드 번호 칩 48 높이로 머리줄이 조금 높아짐, 큰 동영상 복사 중 화면을 다시 열면 플러그인 임시 정리가 다음 닫기로 미뤄짐"
debt_carried:
  - "M5 손 확인(iOS·Android 실제 기기 한 대씩, 웹 Chrome의 실제 고르기) 미완. 완료 정의 넷째 줄"
  - "휴대폰 너비의 소유자 검토 기록 없음(1456x839만)"
  - "kolbi_core 커버리지를 재지 않음"
handoff:
  - "SPEC-SRV-001: 자유 글 개체 구간을 서버 AI 추출로 내려 주고 chatEntitySourceProvider를 그 값으로 바꿈"
  - "SPEC-SRV-002: 첨부의 서버 올림·보관과 AI 읽기"
  - "SPEC-INTG-001: 연결 시트의 실제 연결. 연락처는 SCHED-001에서 먼저"
  - "SPEC-CHAT-003: 대화를 첫 화면으로, 떠 있는 알약 탭 막대"
  - "앱 compileSdk 36 -> 37(apk 빌드 복구), 이 SPEC 밖"
owner_checks_pending: ["실제 기기(iOS·Android)에서 사진·파일 고르기와 카메라", "Android 12 이하 에뮬레이터의 [파일]", "휴대폰 너비 화면 검토"]
sync_audit_1_followup:   # sync 감사 1차 후속(.moai/reports/sync-audit/SPEC-CHAT-005-audit-1.md, PASS-with-debt 0.874)
  note: "요구사항·인수 기준 본문은 그대로 두고 코드를 본문에 맞춤. 증거는 .moai/state/verify/SPEC-CHAT-005/audit1-fix/, RED는 red/audit1-*.txt"
  code_commit: 054bdda
  S1: "첨부 복사 중 보내기 잠금(_attaching): 끝 단추는 꺼지고 돌기 표시, Enter·마이크도 막히며 끝난 받아쓰기는 입력칸으로 돌아감. 복사·첨부 저장 뒤에 글이 한 번만 접수로 감(AC-024 (4) 순서). 시험 chat_attachment_test.dart 'a second tap or Enter while the copy waits ...'"
  S2: "REQ-008 기록 행·하루 머리줄에 Focus를 두어 키보드 초점이면 ⋯ 단추를 보임(시험 chat_design_test.dart 'Tab onto an entry or a day header ...'). REQ-013 ChatApprovalLink.highlights로 자리 승인 카드에 테두리 1.5초 한 번, 움직임 줄이기면 duration 0(시험 chat_task_card_test.dart '... highlights the slot card once' 두 경우). §E.2 계획과 다른 점 7·8 해소"
  N1: "비서 화면 dispose에서 ChatApprovalLink.dispose()(초점 노드·강조 알림 버림)"
  N3: "spec §1.1·§2 칩 문구를 구조화 개체 구간 기준으로, HISTORY 행 차례(0.1.3 → 0.1.4), acceptance 제목 0.1.7"
  N5: "UserAttachment를 읽을 때 file이 '{항목 ID}-'로 시작하지 않으면 항목 전체를 버림(kolbi_core 시험 17b)"
  N6: "DeviceAttachmentFileStore._folder가 실패하면 _dir을 비워 다음에 다시 시도(시험 없음: path_provider를 위젯 시험에서 돌리지 않음)"
  left: ["N2 웹 고르기가 크기 검사 전에 바이트를 모두 읽음 → SRV-002 때", "N4 이미지 말풍선이 그릴 때마다 원본 바이트를 읽음 → SRV-002 때"]
  tests_after_fix: "app flutter test 00:42 +441: All tests passed! (기존 +437에 4개 더함), flutter analyze 기준선 info 1건만, kolbi_core dart test 00:01 +324: All tests passed!, dart analyze No issues found!, kolbi_ui flutter test 00:01 +92: All tests passed!"
docs_updated: [".moai/project/structure.md", ".moai/project/tech.md", ".moai/project/codemaps/{modules,dependencies,data-flow,entry-points}.md", ".moai/specs/EPIC-KOLBI-APP/overview.md", "docs/product/11_ARCHITECTURE.md", "docs/product/12_IMPLEMENTATION_PLAN.md", "README.md"]
```

## §F Phase 4 Mode Selection

- 입력: Tier L, 파일 40개(계획 41), 영역 셋(`kolbi_core`·`kolbi_ui`·앱)과 플랫폼 설정, 언어는 Dart·플랫폼 XML/plist, 코딩 위주, 동시 진행의 이득 낮음(같은 화면 파일을 여러 마일스톤이 고침).
- 모드 평가: `direct` 아님(작은 수정 아님). `fanout` 아님(연구가 아닌 코딩, 같은 파일 경쟁). `sweep` 아님(기계적 일괄 변환이 아님). `serial` 선택.
- Decision: serial
- 까닭: 마일스톤 여섯이 앞 마일스톤의 결과(표시 항목 → 부품 → 화면 틀 → 카드 → 첨부 → 배치)에 기대고 `chat_thread.dart`·`assistant_screen.dart`를 거의 모든 마일스톤이 고치므로, 한 실행자가 차례로 하는 편이 충돌과 재작업이 적다. 코딩 일은 병렬 이득이 작다는 Anthropic의 지적과도 맞는다.
