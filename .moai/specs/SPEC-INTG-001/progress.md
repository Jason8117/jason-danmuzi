# SPEC-INTG-001 진행 기록

## §E.1 Plan-phase Audit-Ready Signal

```yaml
plan_status: audit-ready
plan_audit: not-run   # plan-auditor 1회차 전
spec_version: "0.1.0"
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
  server_changed: 7       # + features 단언 시험 여러 개(plan §B.4)
  app_new: 14             # 소스 10 + 시험 4
  app_changed: 14         # 예상, plan §B.6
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

## 소유자 결정

대기. OD-1~OD-11(spec §5). 결정이 나오면 이 절에 날짜와 값을 적고 spec HISTORY에 판을 더한다.
