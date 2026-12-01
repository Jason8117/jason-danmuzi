# SPEC-SRV-001 진행 기록

## §E.1 Plan-phase Audit-Ready Signal

```yaml
plan_status: audit-ready
plan_audit: review-1 FAIL 0.79 → 0.1.2; review-2 PASS 0.87 → 0.1.3 applied
spec_version: "0.1.3"
plan_complete_at: 2026-12-01
base_sha: 3e75e5c   # main, Merge pull request #11 (CHAT-005 completed 뒤)
branch: feat/SPEC-SRV-001
worktree: wt-srv-001
tier: L
artifacts: [spec.md, plan.md, acceptance.md, design.md, research.md, progress.md]
req_count: 25
ac_count: 25
milestones: 6   # M1 모델 계층, M2 업무 만들기 경로, M3 해석·장소·승인·개체·서버 정보, M4 평가 세트, M5 kolbi_core, M6 앱 화면과 회귀
planned_files:
  server_new_source: 13
  server_new_tests: 11
  server_eval_data: 10
  server_changed: 19   # heuristicBrain.ts 빠짐, domain/scenario.ts 들어옴
  kolbi_core_new: 2   # + 시험 3
  kolbi_core_changed: 11
  app_changed: 13     # + 새 시험 1 (조건 표시 화면 넷 더함)
existing_tests_changed: "plan.md §D (서버 14행 바뀜 + 7행 바뀌지 않음 확인, kolbi_core 6행, app 10행 + 가짜 지원 파일 2)"
server_change: additive (/v1 더하기만, D-1)
new_dependency: none   # 세 제공자 모두 fetch (OD-8)
open_decisions: 0   # OD-1~OD-9 모두 2026-12-01 소유자 결정(권장값), spec v0.1.1
dev_server_coordination: required (D-11) — run은 따로 띄운 시뮬레이터 서버만, 기본 체크아웃 병합 시각은 소유자와 맞춤
committed: true
```

- 작성: manager-spec, 2026-12-01. 작업 트리 `wt-srv-001`(브랜치 `feat/SPEC-SRV-001`, base `3e75e5c`).
- 입력: `docs/product/12_IMPLEMENTATION_PLAN.md` §1.2(소유자 원문 두 문장과 "AI로 옮길 직접 구현 규칙" 표), §2.10, §2.11, §2.14, §4 R-15~R-21, §5; `10_PRODUCT_PLAN.md` P-9·F-APPR-04; 에픽 overview(순서, D-1, D-6, D-11).
- 확인한 것: 인용한 줄 번호는 base에서 직접 읽어 맞춤(`research.md`). `.create(`는 대화 폴더에서 `chat_call_start.dart`에만 있음(`chat_test.dart:806-816`). 가짜 서버 정보에 새 필드가 없어 기능 알림으로 켜는 동작은 기존 시험을 바꾸지 않음(`fakes.dart:146`). KAT 상태 처리가 실패 상태보다 미디어 여부를 먼저 봄(`katProvider.ts:258-276`, R9).
- 확인하지 못한 것: 시험 실행(기준선은 CHAT-005 기록값, run M1에서 잼), Anthropic·Gemini 실제 응답 꼴, `@fastify/cors`의 `Idempotency-Key` 허용, KAT의 받지 않은 전화 알림 꼴, 시뮬레이터 실패 번호와 시뮬레이터 장소 번호의 겹침.
- 읽지 않은 것: `server/.env`. 개발 서버는 건드리지 않음.

## 소유자 결정 반영 (2026-12-01, spec v0.1.1)

- OD-1~OD-9 모두 권장값으로 결정: OD-1 (B) 돈 종류(`payment`·`fee`·`contract`) 승인은 버튼만, 말 승인 안내 줄 "돈이 걸린 승인은 [승인] 버튼으로 확정해 주세요"(CHAT-002 OD-1 (C)를 좁힘). OD-2 (A) 평가 전까지 모든 작업 OpenAI. OD-3 (B) 통화 글 구간은 통화 뒤 한 번. OD-4 (A) 규칙 계획으로 바로 걸고 AI 계획은 준비되면 뒤에서 교체. OD-5 (A) 업무에 키·지문 24시간. OD-6 (A) `callAt`이면 자동 시작을 막고 안내 줄과 확인 카드. OD-7 (A) 시뮬레이터 번호 끝 `0486`·`0487`·`0488`. OD-8 (A) 세 제공자 모두 `fetch`. OD-9 (A) 승인 `options`는 금액 칩 뒤 칩, 최대 3개.
- 바꾼 곳: spec.md(HISTORY, §1.1, §2.1, REQ-001·004·008·012·016·017·019·022, §5 표, §6 표), acceptance.md(AC-008·012·017·019), plan.md(§A 안내, §D.1 뒤 문단, R9), design.md §4.4.
- 다음: plan-auditor 1회차.

## plan-audit 1회차 반영 (2026-12-01, spec v0.1.2)

- 입력: `.moai/reports/plan-audit/SPEC-SRV-001-review-1.md`(FAIL 0.79, must-fix M1~M4, should-fix S1~S12, nit N1~N12).
- M1: 서버 시험의 `toEqual`·`toHaveBeenCalledWith`·키 목록·`/v1/config`·`/v1/intake` 단언을 grep으로 다시 대조해 plan §D.1을 다시 씀(바뀜 14행, 바뀌지 않음 확인 7행). 해석 새 필드는 해석기가 값이 있을 때만 내고 기본값은 서비스가 채움(`openaiBrain.test.ts:311`·`:522`, `heuristicBrain.test.ts:120` 그대로). 작업 이름 = 로그 `op` = `AI_ROUTE_*` 꼬리, 요약은 `summarize`. app §D.3도 `fakes.dart` 차례별 오류, 같은 요청 비교 시험을 더해 다시 씀.
- M2: REQ-015 필드별 관대한 읽기, AC-015 (f)(g)(h).
- M3: `callAtRequested`(서버가 읽지 못한 걸 시각도 신호로), `PlaceSearchStart.scheduled`, 장소 직접 고르기 뒤 확인 카드, 걸 시각 신호가 모든 자동 시작보다 앞섬(design §2.6 분기 표), REQ-011·012·AC-011·012.
- M4: 키 찾기와 만들기를 `await` 없는 한 동기 구간에, 지문은 `createHash` 동기, 자동 시작은 `store.flush()` 뒤에만 발신, 저장 실패면 `store_unavailable`로 막음. AC-004에 동시 요청·저장 전 종료·저장 실패 행.
- S1~S12, N1~N8, N10~N12 반영(spec HISTORY 0.1.2). N9는 spec §5 아래 소유자 확인 사항으로만 남김(OD-1 결정 그대로).
- 확인하지 못한 것: 시험 실행(대조는 단언문 읽기), KAT 미디어 소켓 시점, `env -i` 형식이 run 도구 가드를 지나는지(막히면 plan §A.1의 `unset` 형식).
- 다음: plan-auditor 2회차.

## plan-audit 2회차 반영 (2026-12-01, spec v0.1.3)

- 입력: `.moai/reports/plan-audit/SPEC-SRV-001-review-2.md`(PASS 0.87, must-fix 없음, should-fix S-1~S-6, nit N-1~N-8). REQ 25 / AC 25 그대로.
- S-1: 해석 프롬프트 `callAt` 규칙 문장 고정(이 전화를 걸 때만, 부탁할 일의 시각·"지금"은 null, design §2.3), 평가 두 방향 행 각 5개 이상과 오탐·놓침 따로 채점(design §9), AC-009·AC-024 행, plan R5 남는 위험.
- S-2: 터널 단서의 KAT `answered`/`in-progress` 의존을 design §8.2·research R9·R11에 적음. 받지 않은 `completed`+미디어 없음은 KAT 제공자가 `DIAL_UNCONFIRMED`(터널 단서를 남긴 문장)+`dial_failed`로 끝냄. AC-022 (d), plan §D.1 katProvider (c) 행, plan R2·R13, spec §5 소유자 확인 사항.
- S-3: 금액 경계 규칙 = 앞 글자가 숫자·쉼표·`.`·`만`·`천`·`백`·`억`이 아니고, 꼴 바로 뒤가 `원`/`won`일 때만 인정(design §4.3), AC-015 행. 감사 표의 "1인당 … 1만 원"의 1은 뒤 단위만 막아서는 통과하므로(앞뒤가 비숫자) `원` 꼬리 조건을 더함. 스크래치 폴더에서 node로 규칙을 옮겨 21행을 돌려 모두 기대와 같음을 확인하고 파일을 지움.
- S-4: 시뮬레이터 요금제 승인 = "할인 뒤 월 요금은 44,000원이고 12개월 약정이 붙습니다. 진행할까요?"(`contract`, 44000), 상대 답 줄도 맞춤(design §8.3, AC-015).
- S-5: plan §D.2에 `autopilot_test.dart:520-528` 행과 표 밖 단언 정지 규칙.
- S-6: plan §D.1 "(1) 계획 중 취소" 행 = 바뀌지 않음(`flush` 전 취소, 발신 0번), design §7 설명, AC-008 행.
- N-1 `callService.ts:612`, N-2 plan §E R1~R13 차례, N-3 출구 여덟과 `publicTask`(design §2.2, AC-004), N-4 `flush`~`dialing` 저장 창은 남는 위험으로 기록(design §2.2, plan R11), N-5 앱은 `intakeRoute`를 읽지 않음(AC-021, plan §B.3), N-6 plan §D.3 `:319`·`:324`, N-7 `Random.secure()` UUID v4(plan §B.3), N-8 `Idempotent-Replayed`는 앱이 읽지 않음(design §2.2). design 인용 `place_candidates_card.dart:129-151`.
- 다음: run(M1부터).
