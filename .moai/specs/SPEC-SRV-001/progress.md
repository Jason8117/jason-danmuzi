# SPEC-SRV-001 진행 기록

## §E.1 Plan-phase Audit-Ready Signal

```yaml
plan_status: audit-ready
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
  server_changed: 19
  kolbi_core_new: 2   # + 시험 2
  kolbi_core_changed: 11
  app_changed: 9      # + 새 시험 1
existing_tests_changed: "plan.md §D (서버 6묶음, kolbi_core 3묶음, app 5묶음 + 가짜 지원 파일 2)"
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
