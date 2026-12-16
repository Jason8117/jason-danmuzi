# SPEC-AUTH-001 진행 기록

## §E.1 Plan-phase Audit-Ready Signal

- plan_status: audit-ready
- plan_complete_at: 2026-12-16
- 판: 0.2.0, Tier L, REQ 25, AC 25, 결정 13(모두 (A)), 열린 결정 0
- 감사 1차: FAIL 0.81(기준 0.85). Must 6, Should 13, Nit 7, 분리에서 빠진 길 11을 0.1.1에 반영
- 감사 2차: FAIL 0.88. Must 1, Should 7(1차에서 남은 S-12 포함), Nit 7, OD-9·10·13 보강을 0.1.2에 반영.
- 감사 3차: PASS 0.92(`688a490`). 지적 7건(Should 1)을 0.1.3에 반영
- 기준: 브랜치 `feat/SPEC-AUTH-001`. 코드 줄 번호는 `a3dc402`, 0.1.0 문서는 `69075ee`, 0.1.1 문서는 `b89e871`
- 확인한 것: SPEC ID 형식 검사 PASS. 인증 우회 재현(research §2). 공식 문서 확인(research §3~§8).
- 하지 않은 것: 기존 시험 실행, 새 패키지를 넣은 빌드, 실제 로그인.
- 실행 승인: 2026-12-16 소유자가 OD-1~OD-13을 모두 권장안으로 정하고 구현 시작을 승인. PR⓪은 PR #27로 병합(`be59d91`).

## §E.2 Run-phase Evidence

### PR① 사용자별 분리(M1)

- 기준 `f7faea7`(서버 시험 2,409개, `tsc` 0). 코드 끝 `ef78d23`(2,505개 통과, `tsc` 0). 명령은 모두 `server/`에서 돌렸다.
- 순서: 고치기 전 코드의 응답 45개와 실시간 메시지 33개를 먼저 저장(`6129d33`)한 뒤, 시험을 쓰고 실패를 확인하고 구현했다. 예외로 `http/isolation.test.ts`와 구조 시험의 규칙은 구현 뒤에 썼고, 거르기를 빼서 실패하는 것으로 확인했다.

| AC | 결과 | 확인한 시험(`npx vitest run <파일>`) |
|---|---|---|
| AC-002 a | 통과 | `src/config.test.ts`, `src/auth/staticToken.test.ts` |
| AC-002 d | 일부 | `accounts`는 시작 거부(`src/config.test.ts`). `accounts` + `kat`은 PR②b 뒤의 일 |
| AC-008 a~d | 통과 | `src/http/isolation.test.ts`(등록된 `/v1` 경로 전부를 표와 비교), `src/http/publicEvent.test.ts` |
| AC-008 e | 통과 | `src/architecture.test.ts`(파일과 메서드 이름까지 비교) |
| AC-008 f | 통과 | `src/services/callOwnership.test.ts`, `src/http/isolation.test.ts` |
| AC-009 a~c | 통과 | `src/http/isolation.test.ts`. c는 가짜 전화사의 통화 세션으로 확인했고 KAT 웹훅 HTTP 경로로는 확인하지 않음 |
| AC-009 d | 미완 | 토큰 만료는 PR②b |
| AC-010 a~c | 통과 | `src/http/isolation.test.ts`, `src/agent/runOwnership.test.ts`, `src/services/callOwnership.test.ts` |
| AC-011 a~d | 통과 | `src/services/callOwnership.test.ts`(재시작 포함), `src/agent/runOwnership.test.ts`, `src/http/isolation.test.ts` |
| AC-011 e | 미완 | 탈퇴 중은 PR②c |
| AC-012 a, b, d~g | 통과(틀) | `src/http/userLimits.test.ts`, `src/domain/userQuota.test.ts`, `src/agent/tools/webUserQuota.test.ts`. 한도 객체를 넣은 시험에서 확인. 서버에는 아직 연결하지 않음 |
| AC-012 c, h | 미완 | 저장하는 사용량은 PR②a, 번호로 세기는 PR④ |
| AC-014 a | 통과 | `src/http/staticGolden.test.ts`, 전체 시험. 기대값을 고친 기존 시험은 이름이 적힌 넷뿐 |
| AC-014 b, c | 미완 | PR②a |

거르기를 하나씩 빼고 전체 시험을 돌린 결과(모두 되돌림):

| 뺀 것 | 실패한 시험 수 |
|---|---|
| 목록: 작업 / 실행 / 반복 알림 | 12 / 7 / 3 |
| ID로 찾기: 작업 / 실행 / 반복 알림 | 10 / 10 / 5 |
| 이벤트: `publicEvent` / `RunCallStarter` | 7 / 1 |
| 멱등 키: 작업 / 실행 | 3 / 2 |
| 과거 통화 찾기 | 3 |
| 주인 칸 빼기: `publicRoutine` / `publicTask` / `publicRun` | 9 / 11 / 10 |
| 한도: 통화 하루 / 동시 통화 / 작업 / `intake` / 실행 / 실행 안 장소 / 조회·첨부·메일 | 3 / 2 / 1 / 1 / 1 / 1 / 3 |

- `git diff --stat f7faea7 -- server/prompts server/eval app`: 0줄.
- 시험 파일까지 넣은 임시 형 검사: 빠진 `userId` 인자 0. 예전 시험의 기록 자료에 `userId` 칸이 없다는 오류는 남아 있다(자료는 고치지 않음).
- 전체 시험을 이어서 8번 더 돌려 모두 2,505개 통과.

설계와 다르게 정한 것:

- 반복 알림 모듈은 구조 시험 때문에 `auth`를 불러올 수 없어 `OWNERLESS_ROUTINE_USER_ID`를 따로 두고, 두 값이 같은지 시험한다.
- 메모리 저장소의 `save`도 주인 없는 기록에 `owner`를 채운다. 기존 시험 자료를 고치지 않기 위해서다. `accounts`의 저장소(PR②a)는 이렇게 하면 안 된다.
- 한도는 선택으로 넣는 `UserQuota`다. 지금 구현은 메모리에만 세고 `container.ts`가 연결하지 않는다. `USER_*` 설정도 아직 읽지 않는다. PR②a에서 저장과 함께 연결한다.
- 전체 하루 통화 수는 한도 객체가 있어도 지금처럼 저장된 작업의 최근 24시간으로 센다. PR②a에서 사용량 표로 바꾼다.
- 시작 기록의 실행 개수는 최대 50이 아니라 전체 개수다.

독립 검토(병합해도 됨, Must 0)의 빈틈을 메움. 서버 시험 2,509개 통과, `tsc` 0:

| 항목 | 한 일 | 일부러 바꿨을 때 실패한 시험 |
|---|---|---|
| S-1 | 주인이 `owner`가 아닌 실행의 취소와 시작 시간 초과가 그 통화를 취소하는 시험 | `src/services/callOwnership.test.ts`. `runService.ts` 두 곳, `phoneTool.ts` 네 곳의 사용자 ID를 하나씩 `"owner"`로 바꾸면 모두 실패(`phoneTool.ts`의 구독은 `src/http/isolation.test.ts`에서 실패) |
| S-2 | 실시간 연결 밖의 `?token=`은 401 | `src/http/queryToken.test.ts` |
| N-1 | `intake`는 종료 확인을 한도보다 먼저(시험이 429로 실패한 뒤 고침) | `src/http/userLimits.test.ts` |
| N-2 | 다른 사용자의 대기 자리를 세지 않음 | `src/http/userLimits.test.ts` |
| S-3, N-3 | plan §F·§F.2, acceptance AC-012에 ②a·②b의 끝나는 조건을 적음 | 문서 |

## §E.3 Run-phase Audit-Ready Signal

- PR①(M1): 구현과 시험을 마침. 독립 검토에서 병합해도 됨(Must 0). 지적한 빈틈을 메움.
- PR②a~④(M2~M7): 시작하지 않음.

## §E.4 Sync-phase Audit-Ready Signal

_<pending sync-phase>_
