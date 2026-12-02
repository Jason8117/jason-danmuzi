# SPEC-SCHED-001 진행 기록

## §E.1 Plan-phase Audit-Ready Signal

```yaml
plan_status: audit-ready
plan_audit: review-1 FAIL 0.81 → 0.1.1; review-2 PASS 0.87, conditions applied → 0.1.2
spec_version: "0.1.2"
plan_complete_at: 2026-12-02
base_sha: 44f4e64   # main, Merge pull request #12 (SRV-001 completed)
branch: feat/SPEC-SCHED-001
worktree: wt-sched-001
tier: L
artifacts: [spec.md, plan.md, acceptance.md, design.md, research.md, progress.md]
req_count: 25
ac_count: 25   # AC 번호 = REQ 번호. 연습 서버 전체 확인은 plan §D 완료 확인(번호 없음)
milestones: 6   # M1 서버 도메인, M2 서버 서비스·HTTP·실행기, M3 서버 AI, M4 kolbi_core, M5 앱 연락처, M6 앱 예약 화면과 회귀
planned_files:
  server_new: 5        # 소스 2 + 시험 3
  server_changed: 15   # 평가 자료 2, config.ts 포함
  kolbi_core_new: 5    # 소스 2 + 시험 3
  kolbi_core_ui_changed: 13   # kolbi_ui status_chip, autopilot.dart 포함
  app_new: 7           # 소스 5 + 시험 2
  app_changed: 18      # iOS 권한 빌드 설정 파일은 plan §A.3 결과에 따라
server_change: additive (/v1 더하기, 새 상태 값 scheduled는 OD-9)
new_dependency: flutter_contacts (앱, 버전은 run M5에서 확인·고정, OD-7)
open_decisions: 0   # OD-1~OD-10 모두 2026-12-02 소유자가 권장값 (A)로 결정
dev_server_coordination: required (D-11) — run은 따로 띄운 시뮬레이터 서버만, 병합하면 예약이 실제로 걸림
committed: true
```

- 작성: manager-spec, 2026-12-02. 작업 트리 `wt-sched-001`(브랜치 `feat/SPEC-SCHED-001`, base `44f4e64`).
- 입력: `docs/product/12_IMPLEMENTATION_PLAN.md` §1.2, §2.11, §5; `11_ARCHITECTURE.md` §4.6; `.moai/specs/SPEC-SRV-001/{spec,design,progress}.md`; 에픽 overview §4.6(CHAT-002의 넘긴 일); 서버 `callService.ts`·`stateMachine.ts`·`types.ts`·`seoulTime.ts`·`prompts.ts`·`app.ts`·`schemas.ts`·`index.ts`·`routines/*`; 앱 `assistant_screen.dart`·`chat_call_start.dart`·`confirm_card.dart`·`inbox_screen.dart`·`routines/alarms/*`·`architecture_test.dart`; kolbi_core `call_models.dart`·`intake_models.dart`·`alarm_plan.dart`·`task_groups.dart`.
- 소유자 결정(오케스트레이터가 전달, 2026-12-02 이전): 사람 상대는 "휴대폰 주소록을 찾거나 없으면 전화번호를 물어봐", 서버 수정 허용, AI 우선(걸 시각은 서버 모델 `callAt`), 연락처 읽기는 R1, 통화 규칙은 그대로, 확인은 따로 띄운 시뮬레이터 서버로만(D-11).
- 확인한 것: research.md R1~R8의 줄 번호와 함수 이름(base에서 직접 읽음). 2026-12-03은 목요일(`date`로 확인, 예시 요일에 씀).
- 확인하지 못한 것: 시험 실행(기준선은 run M1에서 잼), `flutter_contacts` 최신 판·플랫폼 요구(네트워크 조회 안 함), Node 긴 타이머 동작(문서 지식, 실행 안 함), 기능 간 import 규칙 아래 알림 계획 합치기 자리(S-4), 사람 상대 AI 전화의 기록 고지 법 해석(S-3).
- 읽지 않은 것: `server/.env`. 개발 서버는 건드리지 않음. 서버를 띄우지 않음.

## 소유자 결정 (2026-12-02, 모두 권장값 (A))

| OD | 결정 |
|---|---|
| OD-1 실행 위치 | (A) 서버 예약 실행기 |
| OD-2 늦은 창 | (A) 10분, 넘으면 `missed` |
| OD-3 걸기 전 확인·알림 | (A) 예약할 때 확인 한 번 + 거는 시각 기기 알림(정보만) |
| OD-4 한도 | (A) 1분~30일, 걸지 않은 예약 20개 |
| OD-5 늦은 밤·이른 아침 | (A) 22~07시 안내 줄만, 막지 않음 |
| OD-6 연락처 맞추기 | (A) 서버 AI `contactQueries` + 기기 얕은 비교, 주소록은 기기 밖으로 나가지 않음 |
| OD-7 패키지 | (A) `flutter_contacts` + 기존 `permission_handler` |
| OD-8 사람 상대 통화 내용 | (A) 말 전하기만, AI임을 밝힘, 녹음 안내 없음 |
| OD-9 옛 앱 호환 | (A) 옛 앱이 `scheduled`를 실패로 읽는 것을 받아들임 |
| OD-10 거는 시각의 시작 실패 | (A) 자리 없음은 늦은 창 안에서 다시 봄, 그 밖의 실패는 `failed`·`schedule_blocked`와 이유 문장 |

spec 0.1.3에 기록(§5 상태 "결정됨", HISTORY 행), 상태 draft → in-progress.

## plan-audit 1회차 반영 (2026-12-02, spec 0.1.1)

- 보고서: `/Users/jason/Documents/Jason-Danmuzi/Jason-Danmuzi/.moai/reports/plan-audit/SPEC-SCHED-001-audit-1.md`(FAIL 0.81, must-pass MP-S 실패).
- M1: 시각·예약 한도 검사를 같은 키 찾기 뒤(`create` 안, 번호 검사 다음)로 옮김. REQ-002·003·004, design §3.1 차례를 코드(`app.ts:220-241`, `callService.ts:262-296`)에 맞춤. AC-004 4행(1분 5초 예약 → 10초 뒤 같은 키 재전송 → 200 재생)·5행.
- M2: OD-10 더함. REQ-005 자리 확인(발신 전 자동 시작 업무 포함), REQ-025·AC-025(시작 실패 다섯 경우, `awaiting_approval`에 남지 않음). `awaiting_approval → failed` 전이를 예약에서 온 업무만 씀.
- S1: REQ-015 (2)(3), AC-015 (a)(e)(h). `callAt` 요청은 `autoStart` 없음, `scheduled_calls`가 있을 때만 `callAt`, 응답이 `scheduled`가 아니면 취소.
- S2: REQ-005·006·008·009·016, design §4(한 번에 하나, id 다시 읽기, 한 동기 구간), AC-005 (e)(f)(g), AC-008·009 실행기가 먼저 건 행, AC-016 409·네트워크 문구.
- S3: REQ-015 (1), AC-015 (f)(g), AC-012 끝 문장. 지금 바로 거는 사람 상대 통화에도 `targetKind`.
- S4: REQ-011 한 규칙, REQ-020 옛 서버 앱 기본값, design §3.4, AC-011 표.
- S5: REQ-019 맞추기 계기, design §7(`AlarmRequest.taskId`, `scheduledCallNoticesProvider`, `routine_feed.dart` `_taskIdOf`), AC-019 취소·바꾸기 뒤 다시 맞춤, spec §7 S-4 고침(`approval_listener.dart:7-8`).
- S6: plan §B.5·§B.7·§B.8에 `chat_layout`·`task_steps`·`chat_approval`(바뀌지 않음 확인)·`status_chip`·`call_detail_screen`·`history_screen`·`home_screen`(감사가 짚은 `:112`는 `LiveStatus` `switch`라 바뀌지 않을 것으로 봄), design §6.5, REQ-017, AC-017.
- S7: REQ-007 `SCHEDULER_ENABLED`·시작 로그, spec §4 "`DATA_FILE` 하나에 서버 하나", S-1 서술 고침, AC-007·010.
- S8: REQ-014 범위 밖이면 [예약하기] 꺼짐과 안내 줄, AC-014 (d)(e).
- S9: plan §A.3 M5 첫 확인(버전, iOS 권한 빌드 설정, 기기 수동 확인), spec §7 S-7. 사실로 적지 않고 가설로 둠.
- S10: REQ-025·design §4, `assertWithinLimits` 하루 한도를 `this.clock()`으로, AC-025 (e).
- 사소: EARS 라벨(REQ-007 Event-driven, REQ-018 State-driven, REQ-022 Ubiquitous "shall not"), 달력 왕복 검사(AC-002 행 둘), 예약 만들기·취소·바꾸기 응답 전 `flush()`(spec §4·S-6, AC-002·008·009), 서울 도우미 다시 씀(REQ-013, plan §B.4, grep), 짧은·긴 표시 두 꼴(REQ-013, AC-013 표), 알림 문장 "…전화를 걸 시각이에요"(REQ-019, OD-3 대가).
- 옛 AC-025(연습 서버 전체 확인)는 plan §D 완료 확인으로 옮기고 AC-025는 REQ-025에 씀.
- 이번에도 시험·서버는 돌리지 않았다. 새로 확인한 것: 인용 줄(`autopilot.dart:112-127`, `approval_listener.dart:7-8`, `routine_feed.dart:64`, `taskStore.ts:91`, `callService.ts:508-515`·`:594`, `routines_controller.dart:174-181`, `follow_up.dart:8`, `reminder_text.dart:71`·`:76`, `chat_layout.dart:58`·`:213`, `task_steps.dart:68`, `call_detail_screen.dart:193`·`:281`, `history_screen.dart:14`, `status_chip.dart:32-40`, `home_screen.dart:112`), `app/ios` 목록, 2027-01-01 금요일(`date`).

## plan-audit 2회차 (2026-12-02, spec 0.1.2)

- plan audit 2 PASS 0.87, conditions applied. 보고서 `/Users/jason/Documents/Jason-Danmuzi/Jason-Danmuzi/.moai/reports/plan-audit/SPEC-SCHED-001-audit-2.md`.
- S-A: 자리 세기 = 통화 중 업무 + 이 프로세스의 메모리 `starting` 집합(실행기가 `planning`으로 바꿀 때 넣고 `dialing`·끝남·막힘·되돌림 때 뺌). 오래 남은 `awaiting_approval`·`autoStartBlocked`·재시작 전 업무는 세지 않음(REQ-005, design §4, AC-005 (h)(i)).
- S-B: REQ-002 달력 왕복 검사를 "원문의 오프셋으로"로 고침(`Z`는 오프셋 0, `…T01:00:00Z` 유효).
- 사소: 예약 알림은 따로 맞추는 길(`replaceCallNotices`, id 10000 이상, 8개), 반복 알림은 자기 범위·56개로(REQ-019, design §7, AC-019). `scheduled_calls`는 `SCHEDULER_ENABLED`일 때만 알리고, 앱은 꺼진 서버의 예약 카드에 "이 서버는 지금 예약 전화를 걸지 않아요"(REQ-010·016, AC-010·016). 종료 중 503과 재시작 때 발신 전 예약 업무는 `scheduled`로 되돌림(REQ-007·025, AC-007). 예약 분기 전용 전이 세 개의 사용처 시험(AC-025 (f)).
- 시험·서버는 돌리지 않았다.
