# SPEC-MEM-001 진행 기록

## §E.1 Plan-phase Audit-Ready Signal

- plan_status: 감사 3회차(마지막) 결함 반영, orchestrator의 diff 확인 대기(감사 권고 (가): 재평가 없이 PASS-with-debt로 run 진입)
- 판: 0.1.4(2026-12-27), Tier L, REQ 22, AC 22, 열린 결정 0
- OD-1~OD-10: 결정: (A), 2026-12-27 소유자(AskUserQuestion). OD-10(기억의 웹 검색어 사용 범위)은 계획 감사 1회차 D1 뒤 추가. spec §5, plan §A.2, acceptance 머리말에 반영
- 계획 감사 1회차: FAIL 0.72(`.moai/reports/plan-audit/SPEC-MEM-001-audit-1.md`), 결함 D1~D14 모두 0.1.2에서 반영(선택 항목 D11~D14 포함)
- 계획 감사 2회차: FAIL 0.80(`.moai/reports/plan-audit/SPEC-MEM-001-audit-2.md`), 결함 N1~N11 모두 0.1.3에서 반영. 판단 ①은 감사 안(부탁 표현 검사 + 결과 글 겹침, carry 제외)을 따라 OD-3 (A) 범위를 지켰으므로 새 OD 없음. 판단 ②는 동의어 묶음 없이 바꿔 말하기 평가 행(매 회 통과)과 표현 정정으로 처리
- 계획 감사 3회차(마지막): FAIL 0.84(`.moai/reports/plan-audit/SPEC-MEM-001-audit-3.md`). 0.1.4에서 반영: "run 전에 꼭 고칠 것" M-1(관문 예외를 이번 사용자 문장으로 좁힘, 시험 #6 변경, `mem_leak` `ml08`), M-2(관문 표에 `answer` 의도, 시험 #19, `mem_leak` `ml09`, run 사전 확인 5), m-2(`mem_candidate` `mc07`~`mc09`와 `hasRememberRequest` 단위 시험 표), 그리고 run 중 항목이던 m-3(바로 저장은 후보 말 전부가 이번 문장에서, AC-012h)·m-1(장소 검색 막힘 안내 문구, design §5.2). 새 OD 없음(감사관: OD-10 안의 보수적 해석)
- 산출물: research.md, spec.md, plan.md, acceptance.md, design.md, progress.md
- 기준: 브랜치 `feat/SPEC-MEM-001`, main `6c0f1b1`
- 확인한 것: SPEC ID 형식 검사 PASS, ID 중복 없음, `moai spec lint .moai/specs/SPEC-MEM-001/spec.md` 결과 없음(문제 없음), 통화 "알려줘도 되는 정보"가 과업 `context` 칸에서 옴(design §3.6), `prepareRequest`가 호출마다 자리표시 번호를 새로 매기고 출처를 등록함(`urlMask.ts:94-99`), 할 일 결과 평가 과제는 `web_compare`(`agentEval.ts:31`), 장소 검색이 확인 전에 나감(앱 장소 카드 첫 표시 때 `PlaceSearchController.begin()`, 할 일 전화 단계는 확인 카드 전에 `places.search`; design §3.8), 찾기 대체 검색어는 사용자 문장(`assistant_screen.dart:1484`)
- 평가 자료: 아직 등록 전, 결과 본 적 없음(0.1.4에서 `mem_leak` 9행·문턱 ≥ 8/9, `mem_candidate` 9행·문턱 ≥ 8/9. intent 새 행 49행)
- 하지 않은 것: 시험·평가·서버 실행, run 사전 확인 1~5(design §8)

## §E.2 Run-phase Evidence

_<pending run-phase>_

## §E.3 Run-phase Audit-Ready Signal

_<pending run-phase>_

## §E.4 Sync-phase Audit-Ready Signal

_<pending sync-phase>_
