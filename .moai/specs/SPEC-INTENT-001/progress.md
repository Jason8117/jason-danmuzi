# SPEC-INTENT-001 진행 기록

## §E.1 Plan-phase Audit-Ready Signal

```yaml
plan_status: audit-ready
plan_audit: review-1 FAIL 0.80 → 0.1.1 전부 반영; review-2 조건부 PASS 0.87 (C1·C2, N-A~N-E) → 0.1.2 반영
spec_version: "0.1.3"   # run 시작: 소유자 결정 기록
plan_complete_at: 2026-12-03
base_sha: 98ea493   # origin/feat/SPEC-CHAT-003 끝(CHAT-003 PR #15 병합 대기)
branch: feat/SPEC-INTENT-001
worktree: wt-intent-001
tier: L
artifacts: [spec.md, plan.md, acceptance.md, design.md, research.md, progress.md]
req_count: 25   # Tier L 상한과 같음
ac_count: 25    # AC 번호 = REQ 번호. 연습 서버·웹 검토는 plan §D 완료 확인(번호 없음)
milestones: 6   # M1 서버 목적 판단, M2 서버 알아보기, M3 kolbi_core, M4 앱 갈래, M5 답 블록, M6 낱말 규칙 지우기·회귀·문서
planned_files:  # 예상, run에서 확정
  server_new: 8 + 평가 자료 3
  server_changed: 12
  core_new: 5
  core_changed: 6
  app_new: 6
  app_changed: 8
scope_split: 한 SPEC 권장(OD-1 (A)). OD-1이 (B)면 INTENT-001 / INTENT-002로 나눔
server_change: additive (/v1/intake 선택 필드·응답 필드, POST /v1/lookup, 모델 작업 lookup, features intent·lookup)
new_dependency: none
open_decisions: 10   # OD-1~OD-10, 모두 권장 (A), 소유자 결정 대기
run_blockers: []   # OD-1 (A) 결정(2026-12-03)으로 풀림. OD-6 기본 모델은 run 첫 확인에서 정함
merge_gate: 소유자 --live --task intent 통과(plan §D.1). 오케스트레이터·run 에이전트는 키를 다루지 않음
dev_server_coordination: required (D-11) — run은 따로 띄운 연습 서버만, 병합 때 소유자 tsx watch 재시작
```

## 작성 기록

- 2026-12-03: 앞선 작성자가 `spec.md`만 쓰고 멈춤. 이어받아 spec을 보완(OD-10 Gemini 검색 추천, 위험 I-11, OD-4·OD-6 문서 근거와 비용 계산 고침, REQ-014 OpenAI Responses 새 호출 명시, REQ-018 제공자 표시 요구, REQ-010 줄 번호)하고 나머지 다섯 문서를 썼다. 제공자 웹 검색 문서는 research R2에 출처 URL과 함께 적었다.
- 로드맵: EPIC-KOLBI-APP overview 표·실행 순서와 12 §1 표·§1.2 표·§2.13a·§2.14·개정 이력을 고쳤다.

## 계획 감사 1회차 반영(0.1.1, 2026-12-03)

보고서 `.moai/reports/plan-audit/SPEC-INTENT-001-audit-1.md`(FAIL 0.80, 기본 체크아웃 쪽).

| 지적 | 반영 |
|---|---|
| M1 AI `start`가 통화를 엶 | REQ-006·011: AI `start`는 카운트다운을 5초부터 (다시) 열기까지만, 통화 시작은 사람 단추·정확한 명령·카운트다운 만료뿐. AC-006c(그 순간 `create` 0, 멈춘 카운트다운은 처음부터), AC-011 표 시험(모든 intent×cardAction×카드에서 `create`·승인 0) |
| M2 앱 20초 < 예산 40초 | REQ-012: `/v1/lookup`만 50초, "찾는 중이에요"·10초 뒤 "조금 더 걸리고 있어요"·[그만 찾기]. REQ-016·021: 끊기면 서버가 `AbortSignal`로 멈추고 요청 수에 넣지 않음, 검색 수만 기록. plan §B.4 `api_client.dart`, AC-012b·016b·021 |
| M3 검색으로 나가는 맥락 | REQ-001: `history`는 말풍선 글만, 저장 가리기를 지남, 목적 판단 호출에만. REQ-002 `lookupQuery`. REQ-017: 검색 호출은 가린 `query` 한 문장 + 나라·시간대, `person` 이름이 들면 버림. design §2.5 호출별 표. AC-017a~c(요청 본문 전체 확인). research R4 고침 |
| M4 실제 모델 확인 | plan §D.1: 병합 전 소유자 `--live --task intent`, 40행 이상(소유자 두 문장·대표 20개 이상·갈래당 3·부정 3), 통과 기준(소유자 문장 `call` 아님, 전화 오판 0, 정답률 0.85, `call` 재현율 0.9), OD-7 기준값을 결과로 다시 정함, 키는 소유자만. REQ-025·AC-025 |
| S1 | `intentSource: fallback`과 "지금 AI가 답하지 않아요"+[다시 시도](REQ-022, AC-022b) |
| S2 | 규칙 해석기는 가린 글의 `[전화번호]` 자리표시, `call` 확신도 0.7, 자동 진행 없음(REQ-022, design §2.4) |
| S3 | 옛 서버에서 줄어드는 동작 표(design §7.1), REQ-009, AC-009b |
| S4 | 출처 셋까지 접지 않은 링크, 후보 줄에 첫 출처(REQ-018·024, AC-018) |
| S5 | OD-1을 run 전 결정 필수로(spec §5, plan §A.2·A.3-6, 위 `run_blockers`), REQ-010 지울 목록에 `_approval`·`_start` 축소·꼬리 집합, AC-010 맞춤 |
| S6 | `pending.lookupCandidates`·`candidateIndex`(REQ-001·002, AC-015b) |
| S7 | 근처 되묻기는 `lookup`+`clarify`(칩 없음), 다음 문장은 `history`로(REQ-002·004, AC-004b) |
| S8 | OD-6에 검색 결과 토큰 청구와 기본 모델 미확인, 결정 때 함께 알림 |
| S9 | 두 단계와 라우터: `runSearch`, 정리 실패는 검색 다시 안 함, 검색 수는 모두 기록(design §4, AC-014b) |
| N1 | AC를 하위 행 a·b·c·d로 나눔(REQ 수는 25 그대로) |
| N2 | `architecture_test.dart` `RegExp(` 금지 목록에 새 파일 넷(plan §B.7) |
| N3 | spec §1.2 `_intake` 호출 `:760`·정의 `:764` |
| N4 | 저장 출처 URL의 `utm_` 값만 지움(REQ-024, design §5.3) |
| N5 | 평가 세트 40행·갈래당 3행·부정 표현 3행(REQ-025) |
| N6 | "전화 좀 하지 마" 행(AC-022a, 알려진 한계) |

REQ 25·AC 25 그대로(상한 안). 새 OD 없음. OD-6·7·8 문구를 고침.

## 계획 감사 2회차 조건부 PASS 0.87, C1·C2 반영(0.1.2, 2026-12-03)

보고서 `.moai/reports/plan-audit/SPEC-INTENT-001-audit-2.md`(기본 체크아웃 쪽).

| 지적 | 반영 |
|---|---|
| C1 끊기와 비용 | 하루 한도는 시작한 알아보기 수(끊겨도 셈)(REQ-021, AC-021). 끊긴 호출은 제공자 청구가 이미 났을 수 있고 사용량을 받지 못함 → 검색 수 "알 수 없음, 추정 3"(REQ-016, design §3.2-2a·2b·§4, 위험 I-6·I-12). 끊김 감지는 `reply.raw` `close` + `!writableFinished`(Node 문서 근거 research R2.5). AC-016b |
| C2 이름 검사 자리 | `/v1/intake`가 `person` 상대 이름이 든 `lookupQuery`를 `null`로, 앱은 지금 문장을 보냄, `/v1/lookup`은 가림만(REQ-017, design §2.1·§2.5, AC-017b). 지난 말에만 나온 이름은 남은 위험(I-4) |
| N-A | AI가 다시 연 카운트다운은 "응 걸어"와 같은 길 `fromCommand: true`(코디네이터 권장, REQ-006, AC-006c). 감사 보고서의 다른 권장(화면 읽기면 세지 않음)은 따르지 않음: 같은 문장 의도를 명령과 다르게 다루면 행동이 갈리고, 카운트다운은 보이고 취소할 수 있음 |
| N-B | 카운트다운 중 문장 3행 이상, `start` 오판 0건(REQ-025, plan §D.1, AC-025a) |
| N-C | `call` 기대 10행 이상(같은 곳) |
| N-D | REQ-012: 앱은 지금 문장을 그대로, 가림은 서버 |
| N-E | 끊지 못하면 결과만 버림(plan §A.3-5, research R7-8) |

REQ 25·AC 25 그대로. 새 OD 없음.

## 소유자 결정 반영(0.1.3, run 시작, 2026-12-03)

- OD-1~OD-10 모두 (A), N-A는 `fromCommand: true`. spec §5.1 표에 기록하고 spec status를 in-progress로.
- OD-1 (A)에 맞춘 문구 조정: REQ-009(옛 서버에서 지운 명령 목록의 "승인 안내" → "확인 안내"), REQ-010(지울 목록에서 `_approval` 집합을 빼고, 승인 카드가 없을 때의 "승인해" 안내는 기기에 그대로, `chatApprovalCommandFor`와 함께 SRV-002가 맡음), AC-010a(남는 기기 명령 = 취소 9·걸기 2·끊기 3 + 승인 안내 4, grep 0 목록에서 `_approval` 뺌), AC-010b("승인해"는 서버로 가지 않음), design §7.1 표의 "승인해" 행.
