# SPEC-INTG-002 진행 기록

## §E.1 Plan-phase Audit-Ready Signal

```yaml
plan_status: audit-ready
plan_audit: not-run   # plan-auditor 1회차 전
spec_version: "0.1.0"
plan_complete_at: 2026-12-13
base_sha: 3c8baf0   # main, Merge pull request #21 (WEB-001)
branch: feat/SPEC-INTG-002
worktree: wt-intg-002
tier: L
artifacts: [spec.md, plan.md, acceptance.md, design.md, research.md, progress.md]
req_count: 25
ac_count: 25   # AC 번호 = REQ 번호
milestones: 6   # M1 kolbi_core 순수 계산, M2 서버 메일 읽기, M3 앱 포트·어댑터·인증, M4 연결 화면, M5 채팅 첫 쓰임, M6 회귀·개인 정보·평가·검토
pr_split: PR① 서버(M2) / PR② 앱(M1·M3~M6), PR②는 PR① 위에 쌓음
server_change: additive (intent mail_lookup + context.mailConnected, POST /v1/mail/read, prompts/mail-read.md, features mail_read, eval task mail_read)
token_location: device (INTG-001 OD-2 유지) — Google은 google_sign_in, Microsoft는 msal_auth(OD-5 (A)) 기기 저장소
mail_content_to_server: 고른 메일 최대 5통 일부, 보관 0, 로그는 수치만 (OD-2 (A), 결정 대기)
new_dependency: app msal_auth(OD-5 (A), 결정 대기). 서버 없음
open_decisions: 13   # OD-1~OD-13 모두 권장값 (A), 소유자 결정 대기
dev_server_coordination: required (D-11) — run은 따로 띄운 연습 서버만, 8787 건드리지 않음
owner_setup_before_real_check: Google Cloud Gmail API·gmail.readonly·테스트 사용자, Entra 앱 등록·권한·리디렉션, 빌드 값 KOLBI_GMAIL_ENABLED·KOLBI_MS_CLIENT_ID (plan §A.3)
committed: true
```

- 작성: manager-spec, 2026-12-13. 작업 트리 `wt-intg-002`(브랜치 `feat/SPEC-INTG-002`, base `3c8baf0`).
- 입력: `docs/product/12_IMPLEMENTATION_PLAN.md` §1(INTG-002·MSG-001 행), §2.12, §2.17, §4 R-19·R-20, §5; `docs/product/10_PRODUCT_PLAN.md` §3.2 F-INTG-06·07·08, §3.7; 에픽 overview(실행 순서, D-1·D-6·D-11); SPEC-INTG-001 spec·plan·progress·research; SPEC-SRV-002 OD 표; SPEC-WEB-001 문서 구조.
- 소유자 원칙(오케스트레이터가 전달): AI 우선(안전·개인 정보·돈 관문만 결정적), 서버 변경 허용(OD-2로 토큰과 메일 내용 흐름을 따로 정함), 확인 한 번·카드 하나(R3는 따로), 보내기는 MSG-001, live 평가는 평가 과정에서만.
- 확인한 것: research.md R1의 줄 번호·이름(이 작업 트리에서 직접 읽음), R2~R8의 외부 쪽(2026-12-13 WebFetch), SPEC ID 꼴 검사(`[[ "SPEC-INTG-002" =~ ^SPEC(-[A-Z][A-Z0-9]*)+-[0-9]{3}$ ]]` → PASS).
- 확인하지 못한 것: research.md R10의 12개 항목(run 첫 확인 plan §F), 시험 기준선(run에서 잼).
- 하지 않은 것: `server/.env` 읽기, 서버 시작, 패키지 받기(`pub get`·`npm install`), 기존 문서(12·10·overview) 수정, 기본 체크아웃 접근, push.

## §E.2 Run-phase Evidence

(run에서 채움)

## §E.3 Run-phase Audit-Ready Signal

(run에서 채움)

## §E.4 Sync-phase Audit-Ready Signal

(sync에서 채움)
