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

### PR②a 저장소(M2)

- 기준 `6ee07f2`(서버 시험 2,509개). 커밋 `96d16b2`, `2e8bddb`, `6911cf8`, `a75dd76`과 이 기록을 담은 커밋. 명령은 모두 `server/`에서 돌렸다.
- Node 23.7.0과 24.24.0에서 각각 전체 시험 2,583개 통과, 건너뜀 0, `tsc` 0. 23.7에서도 `node:sqlite`가 경고만 내고 불러와져 SQLite 시험을 건너뛰지 않았다.
- 되풀이 실행 18번 중 한 번(Node 24.24) `src/brain/models/router.test.ts`의 시간 한도 시험 하나가 5초를 넘겨 실패했다. 이 PR이 고치지 않은 파일이고 다시 일어나지 않았다.
- `accounts`는 여전히 시작을 거부한다. 새 저장소를 여는 곳은 시험과 옮기기 명령뿐이다.

| AC | 결과 | 확인한 시험(`npx vitest run <파일>`) |
|---|---|---|
| AC-002 d | 통과(②a 범위) | `src/config.test.ts`(`accounts` 시작 거부) |
| AC-002 f | 통과(검사만) | `src/store/sqlite/database.test.ts`, `src/accountsContainer.test.ts`. 실제 시작에 잇는 것은 PR②b |
| AC-012 a, b, d~g | 통과 | `src/accountsContainer.test.ts`(`createContainer`로 만든 서버), `src/http/userLimits.test.ts` |
| AC-012 c | 통과 | `src/accountsContainer.test.ts`, `src/store/sqlite/usage.test.ts` |
| AC-013 a | 통과(기록·사용량) | `src/accountsContainer.test.ts`, `src/store/sqlite/recordStores.test.ts`. 로그인 부분은 PR②b |
| AC-013 b | 통과 | `src/store/taskStore.test.ts`의 쓰기 시험 10개를 두 저장소에 똑같이 돌림. 파일을 바꿔치기하는 방식·손상된 JSON·읽기 전용 폴더 시험은 JSON 전용이고, 실행과 반복 알림은 `src/store/sqlite/recordStores.test.ts`에 같은 뜻의 시험을 따로 씀 |
| AC-013 c~e | 통과 | `src/store/sqlite/database.test.ts`(다른 프로세스에서 열기 포함), `src/accountsContainer.test.ts` |
| AC-014 b | 통과 | `src/accountsContainer.test.ts` |
| AC-014 c | 통과 | `src/store/sqlite/moveRecords.test.ts` |

일부러 하나씩 빼고 전체 시험을 돌린 결과(모두 되돌림):

| 뺀 것 | 실패한 시험 수 |
|---|---|
| 한 서버 잠금 | 4 |
| 주인 없는 기록 거부 | 3 |
| 주인 거르기: 작업 목록 / 작업 ID / 실행 목록 | 22 / 11 / 7 |
| 한도 연결: `CallService` / `RunService` / `WebReadTool` / `WebSearchTool` / `buildApp` | 6 / 1 / 2 / 1 / 5 |
| 서버 전체 세기: 통화 / 웹 | 1 / 1(처음에는 0이라 시험을 고침) |
| `secure_delete`(켜졌는지 보는 검사까지 뺌) / 지운 뒤 WAL 비우기 | 2 / 1 |
| 옮기기: 실패하면 되돌리기 / 동의 확인 | 1 / 1 |
| Node 판 검사 / `static`이 `node:sqlite`를 불러오지 않음 | 1 / 2 |

새 파일을 만들 때의 0600만 0644로 바꾸면 실패하는 시험이 없다. 바로 뒤에서 다시 0600으로 맞추기 때문이다.

설계와 다르게 정한 것:

- 표는 ②a가 쓰는 것만 만들었다: `accounts`(ID, 만든 때), `consents`, `usage`, `tasks`, `runs`, `routines`. 로그인·탈퇴 표와 계정의 나머지 칸은 쓰는 PR이 다음 스키마 판으로 더한다.
- `UsageStore`의 `Promise` 포트는 만들지 않았다. 지금 부르는 곳이 모두 기다릴 수 없는 구간이라 동기 포트(`DailyUsage`)만 있다. 문자 횟수 등은 PR④가 정한다.
- 사용량은 300ms를 모으지 않고 다음 차례에 바로 쓴다. 어제보다 오래된 날짜의 줄은 지운다.
- 서버 전체 웹·조회·첨부·메일 횟수도 같은 표에 센다. 메모리에만 세면 서버를 다시 켤 때 0이 된다.
- 주인이 `owner`인 기록도 거부한다. 빈 주인과 같은 뜻이기 때문이다.
- 끝나지 않은 실행도 작업처럼 옮기지 않고 개수만 알린다. 동의는 판을 가리지 않고 기록이 하나라도 있으면 마친 것으로 본다(`TERMS_VERSION`은 PR②b).
- `JsonFileTaskStore`의 모아 쓰기·다시 쓰기 부분을 `store/writeQueue.ts`로 옮겨 두 저장소가 함께 쓴다.
- `index.ts`는 `appDeps(config, container)`로 `buildApp`에 넘긴다. 넘기는 값은 전과 같고, 한도를 빠뜨리지 않게 하려는 것이다.

PR②b·②c가 이어서 할 일(끝나는 조건은 plan §F.3):

- ②b: `index.ts`에서 `openAccountsStorage`를 열고 `createContainer`의 마지막 인자로 넣는다. 종료 처리의 `store`에는 `storage`를 넣는다(작업 저장소만 넣으면 사용량의 마지막 쓰기가 빠진다).
- ②c: `eraseUserRecords`는 줄과 메모리만 지운다. 늦은 저장의 거부, 반복 알림 서비스의 메모리, 사용량 줄(사용자 ID가 들어 있음), 증거 파일은 ②c가 맡는다.

독립 검토(병합해도 됨, Must 0)의 지적을 반영함. 두 Node 버전에서 각각 2,601개 통과, 건너뜀 0, `tsc` 0:

| 항목 | 한 일 | 일부러 바꿨을 때 실패한 시험 수 |
|---|---|---|
| S-1 | 지운 뒤 `VACUUM`하고 WAL을 비움. 고치기 전 23.7에서 씨앗 120개 중 12개에 사용자 ID나 본문이 남는 것을 확인(24.24는 0). 새로 쓰기가 실패하면 지운 것은 유지하고 오류를 냄 | `VACUUM` 빼기 2, WAL 비우기 빼기 3, 실패 숨기기 1 |
| S-2 | 세 표 모두에 남을 사용자의 기록을 두고 다시 연 뒤 내용까지 비교 | 실행 모두 지우기 2, 반복 알림 모두 지우기 1 |
| S-3 | 첨부·메일의 서버 전체 한도(재시작 포함) | 한도를 `Infinity`로 1 / 1, 세는 종류에서 빼기 1 / 1 |
| S-4 | plan §F.3 | 문서 |
| 되살아나는 기록 | 옮긴 종류와 ID를 `moved_records`에 남기고 건너뜀 | 1 |
| N-1 | 읽기 전용으로 먼저 확인하고, 잠근 뒤 다시 확인하고 나서 바꿈 | 먼저 보기 빼기 1, 표 확인 빼기 1 |
| N-2 | 하루 되돌아가면 앞선 날짜 유지, 이틀 이상이면 진짜 날짜(design §6) | 늘 따라가기 1, 늘 유지하기 1, 크게 건너뛸 때 지우기 1(처음에는 0이라 시험을 고침) |
| N-3, N-4, N-5 | `errcode` 기록, 손상된 줄의 내용 숨기기, 원본 파일 없음 안내 | 2, 1, 1 |
| 시험만 더함 | 종료 때 첫 실패 숨기기, 옮길 때 `serializeRun` 빼기, 스키마 트랜잭션 빼기 | 2, 1, 1 |

지우기에 걸린 시간(기록 1만 건, 두 버전이 비슷함): 42MB에서 0.11~0.13초, 103MB에서 0.23~0.28초.

## §E.3 Run-phase Audit-Ready Signal

- PR①(M1): 구현과 시험을 마침. 독립 검토에서 병합해도 됨(Must 0). 지적한 빈틈을 메움.
- PR②a(M2): 구현과 시험을 마침. 독립 검토에서 병합해도 됨(Must 0). 지적을 반영함.
- PR②b~④(M3~M7): 시작하지 않음.

## §E.4 Sync-phase Audit-Ready Signal

_<pending sync-phase>_
