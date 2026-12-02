# SPEC-INTG-001 진행 기록

## §E.1 Plan-phase Audit-Ready Signal

```yaml
plan_status: audit-ready
plan_audit: review-1 FAIL 0.84 → 0.1.1; review-2 PASS 0.89, conditions applied → 0.1.2
spec_version: "0.1.2"
plan_complete_at: 2026-12-02
base_sha: d1c2344   # main, Merge pull request #13 (SCHED-001 completed)
branch: feat/SPEC-INTG-001
worktree: wt-intg-001
tier: L
artifacts: [spec.md, plan.md, acceptance.md, design.md, research.md, progress.md]
req_count: 25
ac_count: 25   # AC 번호 = REQ 번호. 연습 서버·가짜 모드 끝까지 확인은 plan §D 완료 확인(번호 없음)
milestones: 6   # M1 kolbi_core 순수 계산, M2 서버 바쁜 구간, M3 앱 포트·어댑터·관문, M4 연결 화면, M5 첫 쓰임, M6 회귀·개인 정보·검토
planned_files:
  kolbi_core_new: 8       # 소스 4 + 시험 4
  kolbi_core_changed: 3
  server_new: 3           # 소스 1 + 시험 2
  server_changed: 8       # + features 단언 시험 여러 개(plan §B.4), 0.1.1: schedule.ts 더함
  app_new: 15             # 소스 11(가짜 띠 더함) + 시험 4
  app_changed: 19         # 예상, plan §B.6(0.1.1: chat_call_start·plan_card_screen·place_search_screen·app.dart 더함, calls_repository 뺌)
scope_split: INTG-001 (연결 화면·기기·Google 캘린더·지도·첫 쓰임) / INTG-002 (Gmail 읽기·Outlook 메일·캘린더) — OD-1 (A), 결정 대기
server_change: additive (POST /v1/tasks busyTimes, 지시문 칸, features busy_times)
token_location: device (OD-2 (A), 결정 대기) — 서버 토큰 보관 없음
new_dependency: app device_calendar_plus(OD-5), google_sign_in — 판은 run M3 §A.3에서 확인·고정. 서버 없음
open_decisions: 11   # OD-1~OD-11 모두 권장값 (A), 소유자 결정 대기
dev_server_coordination: required (D-11) — run은 따로 띄운 연습 서버만, 병합 뒤 새 앱 + 캘린더 연결 시 업체 통화 지시문이 바뀜
owner_setup_before_real_google_check: Google Cloud 프로젝트·동의 화면(테스트)·iOS/Android 클라이언트 ID (plan §A.4)
committed: true
```

- 작성: manager-spec, 2026-12-02. 작업 트리 `wt-intg-001`(브랜치 `feat/SPEC-INTG-001`, base `d1c2344`).
- 입력: `docs/product/12_IMPLEMENTATION_PLAN.md` §1.2, §2.12, §2.13, §2.17, §4(R-16·R-19·R-20), §5; `docs/product/10_PRODUCT_PLAN.md` §3.2·§3.7(F-INTG-01~09, F-SET-03); 에픽 overview(CHAT-005 행과 §4.6, 실행 순서, D-1·D-6·D-11); SCHED-001 spec·plan·acceptance·design·progress(모양과 연락처 포트); 앱 `chat_menus.dart`·`chat_cards.dart`·`me_screen.dart`·`contacts/*`·`follow_up_actions.dart`·`architecture_test.dart`·`pubspec.yaml`; kolbi_core `follow_up.dart`·`place_models.dart`·`call_models.dart`·`calls_repository.dart`; 서버 `app.ts`·`schemas.ts`·`config.ts`·`prompts.ts`·`schedule.ts`·`types.ts`.
- 소유자 의도(오케스트레이터가 전달): "기기 설정 메일, 캘린더, 연락처, 구글캘린더, gmail, 위치, 지도, 구글맵 등 연결가능한 서비스 연결", 결정 4(메일·캘린더는 Google·Outlook·기기 함께), AI 우선, 서버 변경 허용, 실제 OAuth는 시험에 쓰지 않음(D-6), 확인은 따로 띄운 연습 서버로만(D-11).
- 확인한 것: research.md R1의 줄 번호·이름(이 작업 트리에서 직접 읽음), research.md R2~R6의 외부 페이지(2026-12-02 WebFetch로 읽음), 2026-12-05가 토요일(`date`).
- 확인하지 못한 것: 시험 실행(기준선은 run에서 잼), 캘린더 범위의 민감도 분류, 테스트 상태 OAuth의 갱신 토큰 만료, `google_sign_in`의 `disconnect()`가 권한을 거두는지, Google Calendar API 주소·매개 변수 원문, `device_calendar_plus` 빌드 요구, Apple 지도·`geo:` 링크 꼴, Microsoft `Mail.Read` 동의 요구와 계정 유형 설정, 기기 메일 읽기 API가 없다는 것의 문서 근거.
- 하지 않은 것: `server/.env` 읽기, 서버 시작, 패키지 받기(`pub get`·`npm install`), `.moai/config/gate.yaml` 수정, 기본 체크아웃 접근.

## plan-audit 1회차 반영 (2026-12-02, spec 0.1.1)

보고서: `.moai/reports/plan-audit/SPEC-INTG-001-audit-1.md`(FAIL 0.84, MP-S 실패). 코디네이터 지시대로 모두 반영했다. 새 OD는 두지 않았다(구간 오류 처리·예약 창·가짜와 실제 서버는 지시에 따라 요구사항에서 바로 정함).

| 지적 | 반영 |
|---|---|
| M1 끝나 가는 구간 하나로 400 | 400은 모양 오류만(REQ-019, design §7.2 `busyTimesShapeOk`), 시계 처리는 같은 키 찾기 뒤 `create` 안에서 조용히 버림(`keepBusyTimes`), 앱은 400이면 구간 없이 새 키로 한 번(REQ-018, design §7.1), AC-019 표에 "보내는 사이 끝난 구간 → 201·저장 없음", "같은 키 재전송 → 200 재생" 행, AC-018에 400 다시 보내기 행 |
| M2 가짜 일정이 실제 지시문에 | 가짜 캘린더는 바쁜 구간을 만들지 않음, 가짜 넣기는 메모리만, 앱 바탕에 늘 띠(REQ-024, design §9, AC-024 행 넷, plan §D 3·3b) |
| S1 다시 보내기와 같은 키 | 키 붙이기 전 한 번 계산, 같은 객체 재전송, `withIdempotencyKey`·`toJson` 복사(REQ-018, design §7.1, plan §B.2·§B.6, AC-018 행) |
| S2 재시작 복구 경로 | 지우기를 `persist` 한 곳으로, 끝난 구간도 저장 때 뺌(REQ-019, design §7.2, AC-019 지우기 행) |
| S3 예약 통화 창 | 창 기준은 걸 시각(`callAt ?? 지금`), 서버 버리기도 같은 기준, 지시문은 만드는 시각에 끝난 구간 뺌(REQ-018·019·020, AC-018·019·020 행) |
| S4 범위·반복·중복 | `calendarList` 가능 여부 run 첫 확인·`primary` 대안(REQ-015, design §4.2, plan §A.3-5, OD-4 대가), 반복 회차 펼치기 계약(REQ-009, plan §A.3-6, AC-009), 기기·Google 중복 합치기(REQ-017, `dedupeEvents`, AC-017) |
| S5 끊기·`needsReauth` | 기기 → `off`, Google → `notConnected`(REQ-001·004, design §3.1 표 둘, AC-004), `lastCheck`로 `needsReauth`(REQ-014, AC-014), 목록은 네트워크 없음, REQ-004의 해제는 "시도"로 낮춤 |
| S6 로드맵 | 12 §1 표 INTG-001 행 고침·INTG-002 예정 행·MSG-001 앞선 조건, §2.17, 실행 순서 줄, overview 행·MSG-001·실행 순서(모두 OD-1 결정 대기 표시), spec §2.1 문장 |
| S7 행선지 | 동의 시트·REQ-003·REQ-023에 서버·외부 AI 통화 모델 제공자·상대 업체, `consentVersion`(REQ-003, AC-003·023), 위험 I-11 |
| S8 파일 목록 | 셸 `openCalendarAddSheet`, `PlaceDetailSheet.show` 출처 인자와 호출처 둘, `chat_call_start.dart`, `plan_card_screen.dart`, `app.dart`, 가짜 띠 파일(plan §B.5·§B.6·§B.7, design §2·§3.3) |
| N1 병합 시점 | plan §A.1, spec §4 |
| N2 가짜 배선 | AC-024 배선 행(provider 하나, grep) |
| N3 `targetKind` 없음 | REQ-018 "없는 요청도 업체", OD-11 대가, AC-018 행 |
| N4 서울 고정 종일 | spec §4 시각 줄, design §3.2, AC-018 행 |
| N5 순환 import | design §2에 의도로 적음 |
| N6 기기 지도 링크 | design §3.3, plan M5 끝나는 조건 |

처리하지 않은 것: 없음. 감사의 "보관 기간 상한(예: 15일)" 검토 제안은 별도 상한 대신 `persist` 때 끝난 구간을 빼는 규칙으로 대신했다(구간은 걸 시각 + 15일 안에서만 저장되므로 남는 기간이 그만큼으로 묶임).

## 계획 감사 2회차 PASS 0.89, 조건 반영 (2026-12-02, spec 0.1.2)

보고서: `.moai/reports/plan-audit/SPEC-INTG-001-audit-2.md`(PASS 0.89). 남은 지적을 모두 반영했다.

| 지적 | 반영 |
|---|---|
| S1 업무 화면 직접 만들기 | `new_call_screen.dart:57-76`도 `createWithOneResend`를 거쳐 바쁜 구간을 보냄(같은 키 한 번 다시 보내기도 얻음). REQ-018, design §7.1(코드에 맞게 고침), plan §B.6·§B.7, AC-018 행 |
| S2 시간 바꾸기 | `reschedule`(`callService.ts:385`)이 `busyTimes`를 지움. REQ-019, design §7.2, plan §B.4, AC-019 행 |
| S3 오프라인과 `needsReauth` | `lastCheck`는 권한 실패(null·401·403)일 때만 `failed`, 네트워크·시간 초과·5xx는 그대로. REQ-014, design §3.1·§4.2, plan §A.3-2(오프라인 `authorizationForScopes` 동작 확인), AC-014 (d) 행 |
| N1 종일 일정 합치기 차례 | 서울 날짜로 바꾼 뒤 합침. REQ-017, design §3.2, AC-017 행 |
| N2 `persist` 시계 | `this.clock()` 기준. REQ-019, design §7.2 |
| N3 모양 검사 자리 | 같은 키 찾기 뒤 `create` 안 맨 앞. REQ-019, design §7.2, plan §B.4, AC-019 문장과 행 |
| N4 끊기 때 `lastCheck` | 지움. REQ-004, design §4.2, AC-004 |

## 소유자 결정

2026-12-02: OD-1~OD-11 모두 권장값 (A). spec 0.1.3 HISTORY와 §5 표에 적음. 상태 draft → in-progress.

| OD | 결정 |
|---|---|
| OD-1 | (A) 둘로 나눔. 이 SPEC = 연결 화면 + 기기(연락처·캘린더·위치·지도) + Google 캘린더 + 지도 + 첫 쓰임. Gmail·Outlook은 INTG-002 |
| OD-2 | (A) 토큰은 기기에만(`google_sign_in`이 관리, 서버로 보내지 않음) |
| OD-3 | (A) 일정 넣기 미리 보기 → [추가], 겹침, 업체 통화에 바쁜 구간, 지도 열기, 연결 화면 |
| OD-4 | (A) `calendar.events.owned` 하나 |
| OD-5 | (A) `device_calendar_plus` |
| OD-6 | (A) 웹은 Google 캘린더 없음 |
| OD-7 | (A) 연결 때 동의 한 번, 넣기는 매번 [추가] |
| OD-8 | (A) 지도 앱 고르기, 기본 카카오맵 |
| OD-9 | (A) 기기 끊기는 앱 안 스위치 + [설정 열기] |
| OD-10 | (A) 가짜 검토 모드(`KOLBI_FAKE_CONNECTIONS`, 릴리스 아닐 때만, 모든 화면에 띠, 바쁜 구간 절대 만들지 않음) |
| OD-11 | (A) 바쁜 구간은 업체 통화만, 걸 시각부터 14일, 30개, 제목 없이 |

## §E.2 Run-phase Evidence

### 진행 표

| M | 상태 | 커밋 |
|---|---|---|
| 결정 기록 | 끝남 | (이 커밋) |
| M1 kolbi_core 순수 계산 | 대기 | |
| M2 서버 바쁜 구간 | 대기 | |
| M3 앱 포트·어댑터·관문 | 대기 | |
| M4 연결 화면 | 대기 | |
| M5 첫 쓰임 | 대기 | |
| M6 회귀·개인 정보·검토 | 대기 | |
