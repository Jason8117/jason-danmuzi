# SPEC-AUTH-001 진행 기록

## §E.1 Plan-phase Audit-Ready Signal

- plan_status: audit-ready
- plan_complete_at: 2026-12-16
- 판: 0.2.1, Tier L, REQ 25, AC 25, 결정 13(모두 (A)), 열린 결정 0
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

### PR②b 로그인·토큰(M3)

- 기준 `aad9bd2`(서버 시험 2,604개). 커밋 `457bb94`, `816aa7c`, `b3345cf`와 이 기록을 담은 커밋. 명령은 모두 `server/`에서 돌렸다.
- Node 23.7.0과 24.24.0에서 각각 전체 시험 2,754개 통과, 건너뜀 0, `tsc` 0. `staticGolden` 시험과 파일은 바뀌지 않았다.
- 더한 패키지는 `jose` 6.3.1 하나(판 고정). npm 레지스트리에서 관리자(panva), MIT, 딸린 의존성 0, 설치 스크립트 0, 출처 증명을 확인하고 `--ignore-scripts`로 설치했다. 잠금 파일의 변경도 `jose` 하나뿐이다.
- 시험 순서: 설정·HTTP 부분은 시험을 먼저 썼다. 토큰·검증·저장소의 속 부분은 코드를 먼저 쓰고 바로 시험을 썼으며, 아래의 일부러 빼 보기로 시험이 실제로 잡는지 확인했다.

| AC | 결과 | 확인한 시험(`npx vitest run <파일>`) |
|---|---|---|
| AC-001 c | 통과 | `src/accountsServer.test.ts`(등록된 경로를 모아 네 가지 주소 꼴로 부름), `src/http/isolation.test.ts` |
| AC-002 b~d, f | 통과 | `src/config.test.ts`, `src/accountsServer.test.ts`, `src/store/sqlite/database.test.ts`(Node 판) |
| AC-003 a~e | 통과 | `src/store/sqlite/login.test.ts`, `src/accountsServer.test.ts` |
| AC-004 a~e | 통과 | `src/store/sqlite/login.test.ts`, `src/accountsServer.test.ts`. f는 PR②c |
| AC-005 a, b | 통과 | `src/store/sqlite/sessions.test.ts`, `src/accountsServer.test.ts` |
| AC-006 a~h | 통과 | `src/store/sqlite/sessions.test.ts`. c의 요청과 연결은 `src/accountsServer.test.ts`도 |
| AC-007 a | 통과 | `src/accountsServer.test.ts`, `src/store/sqlite/sessions.test.ts`. b는 PR②c |
| AC-009 d | 통과 | `src/accountsServer.test.ts`, 만료 순간은 `src/store/sqlite/sessions.test.ts` |
| AC-013 a(로그인) | 통과 | `src/accountsServer.test.ts` |
| AC-025 a~c | 통과(②b 범위) | `src/accountsServer.test.ts`(로그를 파일로 받아 찾음). 번호 확인은 PR④, 탈퇴는 PR②c |

`src/auth/**`의 줄 덮임은 100%(문장 99%), 이 PR의 새 서버 파일은 줄 88% 이상이다.

연습 서버: Node 24.24.0, 127.0.0.1의 빈 포트(8787 아님), 임시 데이터베이스와 `AUTH_SECRET`, `accounts` + 가짜 로그인으로 `src/index.ts`를 실제로 켰다. A·B 로그인 → 동의 전 403 → 동의 → A의 작업 만들기 → B에게 404·빈 목록·이벤트 0 → 갱신 → 재시작 뒤 같은 토큰 → 로그아웃 뒤 401과 연결 닫힘(4401)까지 모두 맞았다. 로그와 데이터베이스 파일에 비밀 값 11개가 없었다. `NODE_ENV=production`, 짧은 `AUTH_SECRET`, `API_TOKEN`과 함께인 경우는 시작하지 않고 1로 끝났다. 서버는 멈추고 임시 파일은 지웠다.

일부러 하나씩 바꾸고 전체 시험을 돌린 결과(55가지, 모두 실패가 났고 모두 되돌림). 중요한 것:

| 바꾼 것 | 실패한 시험 수 |
|---|---|
| 만료를 재사용보다 먼저 봄(AC-006 g) / 재사용 검사 빼기 / 폐기하지 않고 거부만 함 | 2 / 12 / 5 |
| 쓰임 표시 빼기: 접근 / 갱신 | 8 / 3 |
| 알고리즘 목록 / `iss` / `aud` / 발급 10분 / `nonce` 빼기 | 3 / 3 / 4 / 5 / 7 |
| 쓴 토큰을 토큰 전체의 해시로 기억 / 기억하지 않음 | 1 / 3 |
| JWKS: 실패 뒤 쉬기 / 모르는 `kid` 쉬기 / 시간 제한 빼기 | 1 / 1 / 2 |
| 다른 경로 하나를 공개로 표시: `GET /v1/tasks` / `GET /v1/account` | 16 / 3 |
| `buildApp`이 인증 객체 없이 시작 | 1 |
| 동의 문 / 14세 확인 빼기 | 1 / 1 |
| 로그아웃 / 도난 판정 / 옛 로그인 폐기 때 연결을 닫지 않음 | 3 / 2 / 1 |
| `accounts` + `kat` 허용 / 짧은 `AUTH_SECRET` 허용 / 출시 설정의 가짜 로그인 허용 | 1 / 2 / 1 |
| 로그에 주소의 물음표 뒤를 남김 / 갱신 토큰 원문 저장 | 1 / 26 |

기대값을 바꾼 기존 시험(모두 조정자의 승인을 받음):

| 시험 | 바꾼 것 | 이유 |
|---|---|---|
| `src/brain/models/routes.test.ts` | 의존성 목록에 `jose` | design §10. AI 제공자 SDK를 막는 뜻은 그대로 |
| `src/config.test.ts` | `accounts`가 시작을 거부하던 시험을 "조건을 갖추면 시작, `AUTH_SECRET`이 없으면 거부"로 | plan §A.0 ②b |
| `src/architecture.test.ts` | `auth/identity/`에만 `jose` 허용. `store/sqlite`는 `index.ts`가 `accounts`일 때만 | design §10, plan §F.3 |
| `src/http/isolation.test.ts` | 경로 표에 `GET /v1/auth/config`, 인증 없는 요청 시험에서 이 경로만 200과 `{"mode":"static"}` | REQ-001, design §2 |

설계에 없어 좁게 정한 것:

- 가짜 로그인의 서명 열쇠는 서버가 켜질 때마다 새로 만들고 밖으로 내보내지 않는다. 그래서 앱이 토큰을 만들 수 없고, `POST /v1/auth/challenge`에 `{"provider":"fake","practiceUser":"A"}`를 보내면 응답의 `idToken`으로 서명한 토큰을 준다. 다른 제공자는 `practiceUser`를 400으로 거부한다. 저장소에 개인 열쇠를 두지 않으려는 것이다.
- 가짜 로그인은 `NODE_ENV=production`, 실제 로그인 제공자, 루프백이 아닌 `HOST`, `PUBLIC_BASE_URL` 가운데 하나라도 있으면 시작을 거부한다.
- `aud`가 여러 개인 ID 토큰은 우리 값이 들어 있어도 거부한다. 앞으로의 발급 시각은 60초까지만 받는다.
- `challenge`는 로그인이 실패해도, 공개키를 못 받아 503이 나도 쓴 것이 된다. 앱은 `challenge`부터 다시 한다.
- JWKS 요청이 실패하면 10초 동안 다시 부르지 않고 바로 503을 준다. 라이브러리는 성공한 뒤에만 30초를 쉬기 때문이다.
- IP 한도는 IPv6에서 `/64` 단위로 센다. 설정 이름은 `AUTH_IP_PER_MINUTE`와 `AUTH_REFRESH_PER_MINUTE`이고, 접근 토큰 수명과 갱신 기간도 설계에 적힌 이름으로 설정할 수 있다.
- `TRUST_PROXY`는 IP 주소와 대역만 받는다. `true`나 단계 수는 거부한다.
- 동의 요청은 `{termsVersion, privacyVersion, over14: true}`이고, 판이 지금 것과 다르면 409 `consent_outdated`다. 지금 판은 계정 응답의 `consent`에 있다. 판의 기본값은 둘 다 `1`이다.
- `next`의 `name`은 늘 들어간다. 서버는 이름을 저장하지 않으므로 이미 이름이 있는 앱은 건너뛴다.
- 교체로 무효가 된 접근 토큰에는 `token_expired`를 준다. 앱이 만료와 같은 길로 갱신하면 된다.
- 닫힌 실시간 연결의 코드는 4401이고 이유는 `token_expired` 또는 `session_revoked`다.
- 버려진 쌍의 갱신 토큰은 design §3.2 표의 마지막 줄을 따른다(뒤의 쌍이 쓰이지 않았으면 다시 줌). AC-006 b의 문구를 이에 맞게 고쳤다.
- `accounts`의 요청 로그에는 주소의 물음표 뒤를 남기지 않고, 없는 주소의 404는 주소를 되풀이하지 않는다.
- `accounts`의 실행 증거 파일은 `DATABASE_FILE` 옆의 `accounts-run-evidence`에 둔다. 처음에는 이름이 `static`과 같은 `run-evidence`여서 기본 경로에서는 두 방식이 같은 폴더를 썼다. 검토에서 지적받아 이름을 나눴다.
- 옮기기 명령은 지금 판(`TERMS_VERSION`·`PRIVACY_VERSION`)에 둘 다 동의한 계정에만 옮긴다.

PR②c와 ③이 이어서 할 일은 plan §F.3에 옮겼다.

확인하지 못한 것: 실제 카카오·Apple·Google 토큰과 공개키 주소(부르지 않음), 실제 토큰의 `aud`(plan §C의 1·2), Apple 코드 교환의 실제 응답, 실제 프록시 뒤의 주소.

독립 검토(병합해도 됨, Must 0)의 지적을 반영함. 두 Node 버전에서 각각 2,775개 통과, 건너뜀 0, `tsc` 0. 시험을 먼저 쓰고 고쳤다:

| 항목 | 한 일 | 일부러 바꿨을 때 실패한 시험 수 |
|---|---|---|
| S-1 | AC-006 b의 문구를 design §3.2에 맞추고 P1~P4 시험을 더함. 동작은 그대로 | 버려진 갱신 토큰을 `session_expired`로 1 |
| S-2 | 넘긴 일을 plan §F.3의 ②c와 ③으로 옮김. `practiceUser`는 design §11에도 | 문서 |
| S-3 | `.env.example`에 이유를 적고, `PUBLIC_BASE_URL`만 있고 `TRUST_PROXY`가 없으면 시작할 때 경고(설정 이름만) | 경고 빼기 1, 로그에 적지 않기 1 |
| S-4 | `accounts`의 증거 폴더를 `accounts-run-evidence`로 나눔 | 같은 이름으로 1 |
| N-1 | 가짜 로그인은 루프백 `HOST`에서만, `PUBLIC_BASE_URL`과 함께면 거부, `NODE_ENV`는 대소문자 무시 | 4, 1, 1. `127.`로 시작하는 이름 허용 1 |
| N-2 | REQ-002와 AC-002 b를 `accounts`로 좁힘 | 문서 |
| N-3 | 모양이 틀린 `previousRefreshToken`은 무시. 본문 64KB 제한은 그대로(413) | 1 |
| N-4 | 제공자 응답을 받은 양으로 세어 1MB에서 끊음 | 제한 빼기 3, `content-length`만 믿기 3 |
| N-5 | `nbf`는 60초까지 앞선 것을 받고, `exp`는 여유 없이 다시 봄 | 여유 빼기 1, `exp`에도 여유 4 |
| N-6 | 실제 경로의 `/64`, 열쇠 나누기, 다른 주소로 넘기는 응답, 200이 아닌 응답, 닫힌 연결, `sub` 255자 | 1, 1, 1, 2, 1(목록에서 빼지 않기 2), 1(254자 1) |

### PR②c 탈퇴·제공자 알림(M4)

- 기준 `9d65eed`(서버 시험 142개 파일, 2,775개). 커밋 `e22a34a`, `a8770ee`, `f0ce902`, `4f02b5f`, `456baf6`, `b298b9f`와 이 기록을 담은 커밋. 명령은 모두 `server/`에서 돌렸다.
- Node 23.7.0과 24.24.0에서 각각 146개 파일, 전체 시험 2,842개 통과, 건너뜀 0, `tsc` 0. `staticGolden` 시험과 파일은 바뀌지 않았고, `static`은 `node:sqlite`를 읽지 않는다(`src/architecture.test.ts`). 새 의존성은 없다.
- 시험 순서: 묶음마다 실패하는 시험을 먼저 쓰고 실패 출력을 남긴 뒤 구현했다(스키마 3판, 늦은 저장 거부, 탈퇴 단계, KAT 끊기 결과, 제공자 알림, 옮기기의 증거 복사). 탈퇴 경로의 HTTP 시험만 경로를 먼저 썼고, 경로를 잠시 빼서 그 시험 3개가 404로 실패하는 것을 확인했다. AC-018 d는 이미 맞던 동작을 확인하는 시험이다.

| AC | 결과 | 확인한 시험(`npx vitest run <파일>`) |
|---|---|---|
| AC-004 f | 통과 | `src/store/sqlite/withdraw.test.ts`(24시간, 예전 판 동의, 연결 끊기 1회, 토큰 해시 없음) |
| AC-007 b | 통과 | `src/store/sqlite/withdraw.test.ts`, `src/accountsServer.test.ts`(두 휴대폰의 연결이 4401 `account_withdrawn`으로 닫힘) |
| AC-011 e | 통과 | `src/store/sqlite/withdraw.test.ts` |
| AC-017 a~k | 통과 | `src/store/sqlite/withdraw.test.ts`, `src/store/sqlite/lateSaves.test.ts`, `src/store/sqlite/withdrawal.test.ts`, `src/accountsServer.test.ts`(b의 HTTP), `src/providers/kat/katProvider.test.ts`(h의 끊기 실패) |
| AC-018 a, b, f, g | 통과 | `src/store/sqlite/withdraw.test.ts` |
| AC-018 c, d, e, h, i, j | 통과 | `src/store/sqlite/notices.test.ts`. i의 HTTP 경로가 `/v1` 밖인 것은 `src/accountsServer.test.ts`도 |
| 옮기기의 증거 복사(plan §F.3) | 통과 | `src/store/sqlite/moveRecords.test.ts` |

새 파일의 줄 덮임(Node 24.24.0, `--coverage`): `auth/withdrawal.ts` 94%, `auth/identity/notices.ts` 98%, `http/noticeRoutes.ts` 100%, `withdrawalWiring.ts` 86%, `store/sqlite/moveRecords.ts` 98%. `src/auth/**` 전체는 줄 97%다.

연습 서버: Node 23.7.0과 24.24.0 각각에서 `env -i`로 PATH와 HOME만 넘기고, 127.0.0.1의 빈 포트(8787 아님), `CALL_PROVIDER=simulated`, `accounts` + 가짜 로그인, 임시 폴더의 데이터베이스로 `src/index.ts`를 켰다. A가 두 휴대폰에 로그인하고 B도 로그인 → A의 통화가 거는 중일 때 `hangUp: false`면 409 `call_in_progress`이고 바로 다음 요청은 200 → `hangUp: true`면 200 `{}`, A의 두 연결이 4401 `account_withdrawn`으로 닫히고 B의 연결은 그대로 → A의 두 갱신 토큰 모두 401 `account_withdrawn` → A가 옛 갱신 토큰을 보내며 다시 로그인하면 새 계정, `previousLogin: "withdrawn"`, 작업 0 → B의 작업은 그대로 → 동의하지 않은 C의 탈퇴 200 → 재시작 뒤에도 A의 옛 토큰은 `account_withdrawn`. 데이터베이스 파일에 A의 옛 계정 ID와 작업 글이 없었고, 로그와 데이터베이스에 비밀 값 21개가 없었다. 지우기가 두 번째 로그인보다 먼저 끝나서, 지우는 중의 409는 연습 서버에서는 보지 못했다(시험에서 확인). 서버는 멈추고 임시 파일은 지웠다.

일부러 하나씩 바꾸고 전체 시험을 돌린 결과(15가지, 14가지는 실패가 났고 모두 되돌림):

| 바꾼 것 | 실패한 시험 수 |
|---|---|
| 저장소의 거부 빼기: 작업 / 실행 / 증거 쓰기 전(AC-017 f, plan §F.1) | 3 / 1 / 1 |
| 알림을 저장하기 전에 답하기(AC-018 i, plan §F.1) | 4 |
| 갱신의 첫 줄(`withdrawn_tokens`) 빼기 | 4 |
| 통화 확인 빼기 / 실시간 연결 닫기 빼기 | 3 / 3 |
| 늦은 알림 규칙 / Apple 우리 폐기 구간 / `jti` 중복 확인 빼기 | 2 / 1 / 1 |
| 파일을 새로 쓰지 못해도 제공자에 알림 | 1 |
| 예약 시각의 탈퇴 확인 빼기 | 1 |
| 재가입 때 남은 폐기 지우기 빼기 / 지우는 중 로그인 409 빼기 | 1 / 1 |
| 청소 직전 같은 트랜잭션의 동의 재확인 빼기 | **0(살아남음)** |

마지막 것은 찾기와 지우기 사이에 동의가 들어오는 경쟁만 막으므로 지금 시험으로는 그 틈을 만들 수 없다. 찾는 질의가 이미 동의한 계정을 빼므로 보통의 경우는 다른 시험이 지킨다.

기대값을 바꾼 기존 시험(모두 조정자의 승인을 받음):

| 시험 | 바꾼 것 | 이유 |
|---|---|---|
| `src/store/sqlite/database.test.ts` | 1판 파일을 올린 뒤의 `user_version` 기대값을 `SCHEMA_VERSION`으로. 1판을 흉내 내는 준비에서 지우는 표 목록에 3판의 네 표를 더함 | plan §F.3의 스키마 3판. 나머지 확인은 그대로. 새 시험은 `src/store/sqlite/withdrawal.test.ts`(2판→3판, `SCHEMA_VERSION`이 3) |
| `src/accountsServer.test.ts` | 404 목록에서 `POST /v1/account/withdraw`만 빼고 제목의 "withdrawing is not there yet"를 지움. 시험 준비가 탈퇴 서비스를 함께 만들고 닫을 때 끝나기를 기다림 | 탈퇴 경로가 ②c에 들어옴. 토큰 없이 401, 동의 전 탈퇴 200, 400, 409를 새 시험으로 확인 |

설계에 없어 좁게 정한 것:

- 계정 상태 `withdrawing`은 열을 더하지 않고 `withdrawals` 줄에 `user_id`가 있는 것으로 나타낸다. 5단계에서 `user_id`를 지우고 `stage`를 `rewrite`로, 파일을 새로 쓰면 `notify`로 바꾼다. 새로 쓰지 못하면 `rewrite`에 머물고 1분마다 다시 쓰며, 그때까지 제공자에 알리지 않는다.
- 저장 포트의 `save`는 `boolean | void`를 돌려주고 `false`만 거부로 본다. `void`를 돌려주는 기존 구현은 거부가 아니다(`src/store/sqlite/lateSaves.test.ts`).
- 끊기 결과는 `CallProvider`의 선택 메서드 `tryHangup`·`tryTerminate`로 받는다. 기존 `hangup`은 그대로 던지지 않는다. 통화 ID를 아직 받지 못한 통화는 끊을 것이 없는 것으로 본다(나중에 들어오는 모르는 통화는 이미 바로 끊김).
- 오늘 사용량은 5단계에서 `HMAC(AUTH_SECRET에서 나눈 열쇠, [provider, sub])`의 16진 값으로 옮기고, 같은 날 재가입하면 새 사용자 ID로 되돌린다.
- 탈퇴 응답은 `{}` 또는 `{manualRevoke: ["apple"]}`이다. 본문은 `{confirm: true, hangUp: boolean}`만 받고 나머지는 400이다. 동의 전에도 부를 수 있다(AC-021 f).
- 제공자 알림 경로는 Apple 설정이 있으면 `POST /webhooks/apple`(본문 `{payload}`, 성공 200), 카카오 서버 설정이 있으면 `POST /webhooks/kakao/account`(`application/secevent+jwt`, 성공 202)다. 서명이 틀리면 400 `invalid_notice`이고 아무것도 저장하지 않는다. 공개키를 받지 못하면 503, 저장에 실패하면 500이다.
- 카카오 알림은 사건 종류 이름에 `unlink`가 들어 있는 것만 탈퇴로 본다. 회원번호는 사건의 `subject.sub`나 최상위 `sub`, `app_id`는 최상위나 사건 안에서 읽는다. Apple의 `events`는 문자열과 객체를 모두 받고, `account-delete`와 `account-deleted`를 모두 탈퇴로 본다. 사건 시각이 없으면 아무것도 하지 않는다.
- 옮기기 명령은 옮긴 실행 가운데 지금 데이터베이스에 남은 것의 증거만, UUID 이름의 일반 파일만 복사한다. 링크와 폴더는 따라가지 않는다. 출력에 `evidence: N files copied` 줄이 더해졌다.

확인하지 못한 것: 카카오 계정 상태 변경 웹훅의 실제 사건 이름·`reason`·회원번호 위치와 `aud` 값, Apple 서버 알림의 실제 `events` 모양과 `account-delete` 이름, 두 제공자의 사건 시각 단위(크기로 가림), 실제 카카오 연결 끊기와 Apple 폐기 응답(가짜 HTTP로만 확인), 실제 KAT 끊기 실패. `StreamEnd`의 `account_withdrawn`(4401)은 앱(③)이 새로 다뤄야 한다.

### PR②c 독립 검토 반영

- 기준 `92f819a`(146개 파일, 2,842개). 반영은 이 기록을 담은 커밋 하나다.
- Node 23.7.0과 24.24.0에서 각각 146개 파일, 시험 2,864개 통과(새 시험 22개), 건너뜀 0, `tsc` 0. 새 의존성은 없고 기존 시험의 기대값은 바꾸지 않았다.
- 항목마다 실패하는 시험을 먼저 쓰고 실패 출력을 남긴 뒤 구현했다. S-4는 지금 코드가 이미 맞으므로, 재확인을 빼는 변이로 새 시험이 실패하는 것을 확인했다.

| 항목 | 바꾼 것 | 시험 |
|---|---|---|
| S-1, N-3 | 진행 중인 탈퇴 ID를 메모리에 두고 한 탈퇴는 한 번만 돈다. 1분마다 도는 확인이 `erase` 단계에 머문 줄을 다시 돌린다. `closing`은 3~5단계 전체의 `finally`에서 풀되, 줄이 아직 `erase`이면 남긴다. 6단계 첫 시도는 같은 진행 안에서 기다린다 | `src/store/sqlite/withdraw.test.ts`(디스크 가득 참, 멈추기 실패, 두 번 돌지 않음, 6단계 시작과 겹친 확인) |
| S-2 | KAT 전화 만들기 요청이 끝나기 전에 끊으면 그 응답을 기다려 통화 ID를 받아 끊고, 실패하면 그 ID를 돌려준다. 응답이 온 뒤 세션이 이미 끝났으면 바로 끊는다. 한 통화는 한 번만 끊는다 | `src/providers/kat/katProvider.test.ts`(4개), `src/store/sqlite/withdraw.test.ts`(요청이 늦는 중의 탈퇴 → 끊기 실패한 ID가 다시 끊기 목록에 남음) |
| S-3 | 바꾸지 않음. 아래 막힌 점 참고 | — |
| S-4 | 코드는 그대로. 찾기와 지우기 사이에 동의가 들어오는 틈을 시험으로 만듦 | `src/store/sqlite/withdraw.test.ts` |
| S-5 | 6단계가 줄을 읽는 트랜잭션 안에서 `revoking` 표시, 값 꺼내기, Apple 폐기 시작 시각 기록을 함께 한다 | `src/store/sqlite/withdraw.test.ts`(트랜잭션 끝에서 `revoking` 확인) |
| N-1 | 재시작 때 남은 탈퇴를 모두 잠근 뒤 나란히 돌린다 | `src/store/sqlite/withdraw.test.ts` |
| N-2 | 제공자 값을 지운 뒤 파일을 새로 쓰지 못하면 줄을 `rewrite`로 되돌리고, 새로 쓴 뒤에야 줄을 지운다 | `src/store/sqlite/withdraw.test.ts` |
| N-4 | 반복 알림 저장소가 지운 사용자의 남은 알림(저장소가 잊은 그대로의 것)은 빼고 저장한다. 지운 사용자의 새 알림이나 바뀐 알림이 있으면 전처럼 거부한다. 탈퇴의 메모리 정리는 반복 알림을 먼저 한다 | `src/store/sqlite/lateSaves.test.ts`, `src/store/sqlite/withdraw.test.ts` |
| N-5 | 동의 없는 계정 청소는 연결을 `session_revoked`로 닫는다(design §9.2: 로그인 화면, 동의 전이면 문구 없음). 실시간 연결의 닫는 이유에는 `session_expired`가 없다 | `src/store/sqlite/withdraw.test.ts` |
| N-6 | 증거 파일은 처음부터 0600(`wx`, 이미 있는 링크는 따라가지 않음), 폴더는 0700이고 링크면 거부한다. 옮기기는 대상의 파일이나 링크를 먼저 지우고 새로 만든다 | `src/agent/evidenceStore.test.ts`, `src/store/sqlite/moveRecords.test.ts`(기존 0600 시험도 통과) |
| N-7 | 카카오 회원번호가 JSON 숫자이면 안전한 0 이상 정수만 받는다 | `src/store/sqlite/notices.test.ts` |

일부러 하나씩 바꾸고 전체 시험을 돌린 결과(16가지, 모두 실패가 났고 모두 되돌림): 진행 중 ID 무시 1, `closing` 항상 풀기 1, 확인이 `erase` 줄 건너뜀 2, 값 지운 뒤 새로 쓰기 결과 무시 1, `revoking` 표시를 트랜잭션 밖으로 1, 동의 없는 계정을 `account_withdrawn`으로 1, 재시작 탈퇴 차례로 1, KAT 끊기가 요청을 기다리지 않음 4, 요청 뒤 끝난 세션 확인 빼기 1, 한 번만 끊기 표시 무시 1, 반복 알림 남은 것도 거부 1, 지운 사용자의 바뀐 알림 허용 3, 숫자 회원번호 거부 1, 증거 파일 모드 빼기 3, 증거 폴더 링크 확인 빼기 2, 옮기기 대상 링크 먼저 안 지움 2. 청소 직전 동의 재확인을 빼면 새 시험 1개가 실패한다.

막힌 점(S-3): 제공자 알림으로 시작한 탈퇴에서 그 제공자의 폐기·연결 끊기를 부르지 않게 하는 것은 SPEC 본문과 맞지 않아 바꾸지 않았다. REQ-018은 "탈퇴가 끝나면 서버는 Apple 토큰 폐기와 카카오 연결 끊기를 부르고"라고 조건 없이 적고, design §7.2는 알림을 받으면 "§7.1의 2단계"를 적고 "통화를 끊고 자료를 지우는 3단계부터는 답한 뒤에 한다"고 해 6단계("제공자에 알린다")까지 같은 길로 보낸다. 예외를 두려면 SPEC 본문을 먼저 고쳐야 한다.

남은 위험: 재시작 때 남은 탈퇴가 많으면 그중 가장 오래 걸리는 것만큼 `listen`이 늦어진다(재시작 직후에는 기다릴 일이 거의 없음). KAT 끊기는 전화 만들기 요청을 기다리므로 3단계가 그 요청 제한 시간만큼 길어질 수 있다. 반복 알림 저장소는 잊은 알림을 그 사용자 것이 목록에서 사라질 때까지 메모리에 둔다.

### PR②c S-3 결정 반영(SPEC 0.2.2, AC-018 k)

- 소유자 결정(B)과 SPEC 0.2.2(`3f2f630`, `be0b715`)대로, 제공자 알림으로 시작한 탈퇴는 2단계에서 그 제공자의 `revoke_sub`·`revoke_token`을 처음부터 비운다. 6단계가 부를 것이 없으므로 줄은 5단계 뒤 바로 지워지고, 다시 시도와 `provider_revocations` 기록도 없다. 다른 제공자의 값은 지금 규칙을 따른다. 앱의 탈퇴와 동의 없는 계정 청소는 그대로 1회 부른다.
- 시험: `src/store/sqlite/notices.test.ts`(카카오 연결 해제, Apple `account-delete`, Apple `consent-revoked`에서 호출 0회, 2단계 직후와 6단계 시작 때 값 없음, 8일 뒤까지 다시 시도 0회, `provider_revocations` 0개. 같은 두 계정을 앱에서 탈퇴하거나 청소하면 각 1회). 새 시험 3개는 먼저 실패했다. 기존 시험은 바꾸지 않았다.
- 변이: 알림 출처를 넘기지 않거나 출처 처리를 빼면 새 시험 3개가 실패한다. 모든 탈퇴에서 생략하면 14개가 실패한다.
- Node 23.7.0과 24.24.0에서 각각 146개 파일, 2,868개 통과, `tsc` 0.
- S-3의 막힌 점은 이것으로 풀렸다.

### PR③a 앱 토큰·화면(M5, M6 화면)

#### 새 패키지 확인

design §10의 세 패키지를 판 고정(`^` 없음)으로 `app/pubspec.yaml`에 더했다. pub 저장소 접속은 이 세 패키지와 딸린 패키지를 받는 `flutter pub get` 한 번에만 썼다(종료 0, "Changed 24 dependencies"). 세 판 모두 Dart 3.14.0·Flutter 3.50.1의 조건을 맞춘다.

| 패키지 | 게시자(pub.dev, 도메인 확인됨) | 라이선스 | 직접 의존성 | 요구하는 SDK |
|---|---|---|---|---|
| `flutter_secure_storage` 11.2.0 | steenbakker.dev | BSD-3-Clause | 플랫폼별 구현 5개(`_darwin` 0.4.3, `_linux` 3.0.3, `_platform_interface` 2.1.1, `_web` 2.1.1, `_windows` 4.2.2) | Dart ≥3.8, Flutter ≥3.19 |
| `kakao_flutter_sdk_user` 2.1.0 | developers.kakao.com | Apache-2.0 | `kakao_flutter_sdk_auth`·`_common` 2.1.0, `dio`, `flutter_svg`, `json_annotation`, `web` | Dart ^3.9, Flutter ≥3.38 |
| `sign_in_with_apple` 8.2.0 | aboutyou.com | MIT 계열 | `_platform_interface` 2.0.0, `_web` 3.0.0 | Dart ^3.12, Flutter ≥3.44 |

딸린 패키지의 라이선스: `dio`·`dio_web_adapter` MIT, `encrypt` BSD-3, `pointycastle` MIT 계열(Bouncy Castle), `asn1lib` BSD-2, `flutter_svg`·`vector_graphics*`·`path_parsing` BSD/MIT 계열, `js` BSD.

`pubspec.lock`(저장소 루트)의 바뀐 줄: 새로 들어온 패키지 23개는 모두 위 세 패키지와 그 딸린 패키지다(`asn1lib`, `dio`, `dio_web_adapter`, `encrypt`, `flutter_secure_storage`과 구현 5개, `flutter_svg`, `js`, `kakao_flutter_sdk_auth`·`_common`·`_user`, `path_parsing`, `pointycastle`, `sign_in_with_apple`과 구현 2개, `vector_graphics`·`_codec`·`_compiler`). 기존 패키지 중 바뀐 것은 `xml` 하나로 **7.1.0 → 7.0.1로 내려갔다.** 카카오 SDK → `flutter_svg` → `vector_graphics_compiler` 1.3.8이 `xml: ">=6.3.0 <=7.0.1"`을 요구하기 때문이다. `xml`은 기존의 `dbus`, `flutter_local_notifications_windows`, `image`도 쓴다. 내린 뒤 앱 전체 시험 974개가 그대로 통과했다(아래 기준).

알아 둘 점: 카카오 SDK(`kakao_flutter_sdk_auth` 2.1.0 `TokenManager`)는 자기 토큰을 `SharedPreferencesAsync`(Android에서는 DataStore)에 둔다. 앱은 카카오에서 ID 토큰을 받은 뒤 `finally`에서 카카오 SDK의 토큰을 곧바로 지운다(아래 카카오 어댑터).

#### 만든 것

- `packages/kolbi_core`: 로그인 토큰 제공자(`SessionTokenProvider`), 보안 저장소 포트(`SecretStore`), 인증 API(`AuthClient`), `ApiClient`의 401 뒤 한 번 다시 보내기, 실시간 연결의 헤더 인증과 4401 처리(`LiveChannel.withTarget`).
- `app`: 소개·로그인·동의·이름 화면(`features/account/presentation/login_screens.dart`), 계정·로그아웃·탈퇴 화면(`account_screen.dart`), 로그인 상태와 기기 자료 주인 관리(`shell/account_session.dart`), 카카오·Apple·Google 로그인 어댑터, 보안 저장소 어댑터(`device_secret_store.dart`), 라우터 관문.
- 플랫폼 설정: iOS Info.plist에 카카오 주소 스킴(`kakao$(KAKAO_NATIVE_APP_KEY)`)과 카카오톡 조회 스킴, `Debug`·`Release.xcconfig`에 빈 `KAKAO_NATIVE_APP_KEY`와 추적하지 않는 `Kakao.xcconfig` 포함, `Runner.entitlements`에 앱 자체 Keychain 묶음(첫째)과 Sign in with Apple. Android 매니페스트에 백업 제외 규칙 두 개(`FlutterSecureStorage.xml`, `FlutterSharedPreferences.xml`)와 카카오 돌아오는 주소(값은 `-PKOLBI_KAKAO_NATIVE_APP_KEY`, 기본 빈 값). 실제 앱 키·서비스 ID는 넣지 않았다.
- 개발 빌드는 서버 설정이 `static`이면 예전처럼 고정 토큰으로 붙는다(관문 없음, 시험 `the development server is unchanged`).

#### 수락 기준

| AC | 결과 | 시험 |
|---|---|---|
| AC-019 a, b, c, d, f, g | 통과 | `packages/kolbi_core/test/auth_session_test.dart` |
| AC-019 e | 통과 | `app/test/account_test.dart` "e: a new install drops a login left in the Keychain" |
| AC-020 a | 통과 | `auth_session_test.dart` |
| AC-020 b | 통과 | `account_test.dart` "b: session_expired → login screen ..." |
| AC-020 c | 통과 | `account_test.dart` "c: session_expired during a call → ..." (보충 시험에서 결함을 찾아 고침, 아래) |
| AC-020 d | 통과 | `live_channel_auth_test.dart`, `account_test.dart` "d: 4401 token_expired on the live channel → ..."(실제 `LiveChannel`에 가짜 소켓) |
| AC-021 a, b, e, f, g | 통과 | `account_test.dart` (세 버튼 순서는 `loginMethodsFor` 단위 시험) |
| AC-021 c, d | 통과 | `account_test.dart` "every login and account screen at 320×568 with 2× text" (`androidTapTargetGuideline`, `labeledTapTargetGuideline`, 머리글 semantics). 보충 시험에서 결함을 찾아 고침, 아래 |
| AC-021 h | 대상 아님 | [④] |
| AC-022 a, b, c, d, e, f, g, h, i, k, l | 통과 | `account_test.dart` |
| AC-022 j | 서버 쪽 | 앱에서는 i와 같은 길(`account_withdrawn`)이다. 앱 시험은 i로 대신한다 |
| AC-022 m | 통과 | `account_test.dart` "AC-022 m" 묶음 2개. 지우기 시작 때 `auth.wiping` 표시를 남기고 첨부까지 다 지워진 뒤에만 표시를 지운다. 앱 시작 때 남은 표시의 계정을 다시 지운다(보충 시험에서 결함을 찾아 고침, 아래) |
| AC-022 l (토큰에 묶인 계정 ID가 없음 → 0) | 통과 | `auth_session_test.dart` l 시험 3개 |
| AC-023 | ③b로 넘김 | 판단 함수 `showFakeLogin`의 단위 시험만 여기 있다 |
| AC-024 b, c | 통과 | `account_test.dart` AC-024 묶음 |
| AC-024 a, d | 통과 | `account_test.dart` AC-024 a·d 묶음. a는 `PlatformGoogleSignIn.withSignIn`으로 SDK 대신 받은 범위 힌트가 비어 있는지 본다(실제 SDK 시험은 아님) |

#### 일부러 고장 내 본 것

각 변경을 넣고 시험을 돌린 뒤 바로 되돌렸다(스크립트 `/private/tmp/claude-501/s/646338418165/scratchpad/p3a/mut/mut.py`, 되돌린 뒤 `git status`로 원래대로임을 확인).

| 고장 | 결과 |
|---|---|
| 앱 `ended()`가 지울 계정을 `state.account`(지금 로그인한 계정)로 바꿈 | `account_test.dart` "l: A's late account_withdrawn after B logged in wipes A only" 실패 |
| 코어 `_withdrawn`이 지금 저장된 로그인의 계정을 알림 | `auth_session_test.dart` "l: a late answer for A after B logged in → only A ends; B stays logged in" 실패 |
| 앱 시작 때 다른 프로필 기록 지우기를 되살림 | "c, f: B never sees A ..." 실패 |
| [대화 모두 지우기]가 모든 기록을 지움 | "c, f: ..." 실패 |
| 관문이 `starting` 밖에서는 아무 데로도 안 보냄 | 시험 8개 실패(그때 이 파일의 시험 23개 중) |
| 설치 표시 검사를 끔 | "e: a new install drops a login ..." 실패 |
| 다른 계정이 들어올 때 앞 계정 설정을 지우지 않음 | "c: A's login expires and B logs in → ..." 실패 |
| 첨부 저장소를 계정마다 나누지 않음 | "c, f: ..."와 "l: A withdrawn while B's record is kept ..." 실패 |

#### 바꾼 기존 시험

- `app/test/chat_storage_test.dart` "AC-009": 앱 시작 때 다른 프로필의 기록을 지우던 동작을 design §9.4에 따라 "숨겨서 보관"으로 바꿨다. 기대값을 '지워짐'에서 '남아 있음'으로 바꾸고 이름도 "keeps other profiles' records hidden"으로 바꿨다(SPEC-CHAT-004 REQ-010 동작의 변경).
- 같은 파일 "AC-010": [대화 모두 지우기]가 이 프로필의 기록만 지우도록 바꿨다(AC-022 f). 다른 프로필의 기록 두 개가 남는지 확인하게 바꿨다.
- `app/test/support/fake_connections.dart`: `GoogleAuth`에 `accountId`가 생겨 시험용 가짜에 값을 더했다.

#### 확인 명령과 결과

- `flutter test`(app): `+1002: All tests passed!` (974 + 새 시험 28). 보충 뒤 `+1009: All tests passed!`(아래)
- `dart test`(kolbi_core): `+666: All tests passed!` (640 + 26)
- `flutter test`(kolbi_ui): `+131: All tests passed!`
- `flutter analyze`(app): `1 issue found` — 원래 있던 `test/support/fakes.dart:74` 하나. `dart analyze`(kolbi_core): `No issues found!`
- 서버는 건드리지 않았다.
- `flutter build ios --no-codesign --debug`: `✓ Built build/ios/iphoneos/Runner.app`. 만든 앱의 Info.plist에 `msauth.com.callmate.callmate`와 `kakao` 스킴이 함께 있고, Google 주소 스킴은 원래 없어 겹치지 않는다(plan §C 3).
- `Runner.entitlements`: `plutil -lint` OK, Keychain 묶음은 `$(AppIdentifierPrefix)$(PRODUCT_BUNDLE_IDENTIFIER)`가 첫째, MSAL 묶음이 둘째(plan §C 4). 서명하지 않은 빌드라 실제 Keychain 공유는 확인하지 못했다.
- `flutter build apk --debug`: **실패.** `:permission_handler_android`가 compileSdk 37을 요구하는데 앱은 36이다. 이 패키지는 이번에 바뀌지 않았다(`pubspec.lock` 차이에 없음). 같은 오류가 main에서도 나는지는 직접 빌드해 보지 않았다. 대신 `./gradlew :app:processDebugMainManifest`(종료 0)와 `:app:mergeDebugResources`(종료 0)로 매니페스트 합치기와 백업 규칙 리소스를 확인했다. 합친 매니페스트에 `fullBackupContent`, `dataExtractionRules`, 카카오 `AuthCodeHandlerActivity`가 있다.
- plan §D: `grep -rn "setString" app/lib | grep -i "token"` → `app/lib/core/config/app_settings.dart:145` 하나(개발용 API 토큰). 로그인 토큰은 보안 저장소에만 있다.
- `grep -rn "서버 주소\|API 토큰" app/lib packages/*/lib` → 설정 화면 2줄과 `api_client.dart` 오류 문구 2줄. 출시 문구 정리는 ③b에서 한다.

#### 화면 사진 찍는 법(찍지 않음)

iOS 시뮬레이터(iPhone SE 3세대, 320×568에 가까운 작은 화면)에서 개발 빌드를 `--dart-define=KOLBI_FAKE_LOGIN=true`와 연습 서버(plan §A.1, 8787이 아닌 포트, `CALL_PROVIDER=simulated`)로 띄운다. 설정 → 손쉬운 사용 → 디스플레이 및 텍스트 크기 → 더 큰 텍스트에서 기본(1배)과 가장 큰 단계(약 2배)로 바꿔 가며 소개 2장, 로그인, 동의, 이름, 계정, 로그아웃 창, 탈퇴 화면을 `xcrun simctl io booted screenshot <파일>`로 찍는다.

#### 남은 위험

- `xml` 7.1.0 → 7.0.1로 내려감(위 패키지 확인).
- 카카오 SDK는 자기 토큰을 `SharedPreferencesAsync`(Android에서는 DataStore)에 둔다. ID 토큰을 받은 뒤 `finally`에서 곧바로 지우지만, 그 사이 앱이 꺼지면 남을 수 있다. 이 DataStore 파일은 Android 백업 제외 목록에 없다.
- Google 계정의 `sub`(`connections.google.accountId`)를 `shared_preferences`에 둔다. design.md §9.4의 계정 ID와 같은 식별자로 보고 그대로 둔다. 자격 증명이 아니다(검토 N3).
- 웹의 실시간 연결(검토 N6): 브라우저는 WebSocket에 머리글을 실을 수 없어 로그인 토큰으로는 붙지 못한다. 웹은 개발 전용이라 그대로 둔다.
- static 서버의 옛 프로필 기록(검토 N7): 개발 서버에서만 생기는 일이라 그대로 둔다.
- Keychain 묶음 순서를 바꿔 기본 묶음이 앱 자체 묶음이 됐다. MSAL은 자기 묶음을 이름으로 쓰지만, 예전 빌드에서 기본 묶음에 들어간 다른 Keychain 값(Google 로그인 등)은 묶음이 바뀌어 다시 로그인해야 할 수 있다.
- Google로 콜비에 로그인한 뒤 메일·캘린더를 연결한 계정과 다르면 조용한 로그인이 거절되고 "다시 연결"이 필요하다(AC-024 b 의도대로).
- 연결 어댑터의 서버 연결 확인 GET은 여전히 인증 없이 부른다.
- 로그아웃 때 Microsoft는 연결 표시만 지우고 MSAL 로그인 자체는 끊지 않는다.
- ~~첫 로그인 응답에는 서버 시각이 없어 토큰 만료 시각을 휴대폰 시계로만 판단한다.~~ 검토 S1에서 고침: 로그인 응답의 `Date` 머리글로 센다.
- Android 빌드 실패(compileSdk 37)는 원인이 이번 변경 밖이라고 보지만 main에서 확인하지 않았다.

#### 보충 시험(검토 전 요청)

빠졌던 AC-020 c·d, AC-021 c·d, AC-022 m, AC-024 a·d에 시험 7개를 더했다. 시험을 쓰다가 찾은 결함 세 개는 고쳤다.

| 결함 | 증상 | 고친 것 |
|---|---|---|
| 돌아갈 주소를 잃음 | 통화 화면처럼 위에 쌓은(push) 화면에서 로그인이 끝나면, 관문이 쌓인 화면 대신 바닥 주소(`/`)를 기억했다. 다시 로그인하면 통화 화면이 아니라 홈으로 갔다(AC-020 b·c) | `app_router.dart`: 새로고침 때는 맨 위 `ImperativeRouteMatch`의 주소를 관문에 넘긴다 |
| 탭 막대가 버튼을 가림 | 계정·탈퇴 화면 목록이 아래 여백을 직접 정해, 탭 막대 자리(`MediaQuery` 아래 여백)를 비우지 않았다. 320×568·글자 2배에서 [탈퇴하고 모두 지우기]가 탭 막대 밑에 깔려 눌리지 않았다(AC-021 c) | `account_screen.dart`, `login_screens.dart`: 목록 아래 여백에 `MediaQuery.paddingOf(context).bottom`을 더한다 |
| 반쯤 지운 채로 남음 | 첨부 지우기가 실패해도 오류를 삼켜 지우기가 끝난 것처럼 되고 토큰도 지워졌다. 그 계정의 첨부가 다시 지워질 길이 없었다(AC-022 m) | `account_session.dart`: `auth.wiping` 표시, 첨부가 비었을 때만 표시를 지움, 앱 시작 때 `resumeWipes()`. `AttachmentFileStore.isEmpty()` 추가 |

시험을 위해 바꾼 곳:

- `LiveChannel.withTarget`에 소켓을 여는 함수(`connector`)를 넘길 수 있게 했다. 기본값은 지금과 같다.
- `PlatformGoogleSignIn.withSignIn`(시험 전용 생성자)과 `loginScopes` 상수를 두었다.
- `MemoryAttachmentFileStore.failRemoves`를 두었다.
- 시험 도우미: `CountingCallsRepository.openLive`를 더했다.

일부러 고장 내 본 것(모두 해당 시험이 실패한 뒤 되돌림, 출력 `/private/tmp/claude-501/s/646338418165/scratchpad/p3a/mut2.txt`):

| 고장 | 실패한 시험 |
|---|---|
| 만료 때 "전화는 계속되고 있어요"를 끔 | AC-020 c |
| 관문에 다시 바닥 주소(`state.uri`)를 넘김 | AC-020 c |
| 4401 갱신을 시작하자마자 "끊김"을 알림 | AC-020 d |
| 로그인 화면 제목의 `header`를 끔 | AC-021 c·d |
| 탈퇴 화면 아래 여백을 원래대로 되돌림 | AC-021 c·d |
| 소개 화면 [다음] 버튼을 48보다 작게 | AC-021 c·d |
| Google 로그인이 메일 범위를 요청 | AC-024 a |
| Google 연결에 계정 ID를 묶지 않음 | AC-024 d, AC-024 b |
| 앱 시작 때 남은 지우기를 이어 하지 않음 | AC-022 m 두 개 |

확인 명령과 결과(보충 뒤):

- `flutter test`(app): `+1009: All tests passed!`
- `dart test`(kolbi_core): `+666: All tests passed!`
- `flutter test`(kolbi_ui): `+131: All tests passed!`
- `flutter analyze`(app): `1 issue found`(원래 있던 `test/support/fakes.dart:74`)
- `dart analyze`(kolbi_core): `No issues found!`

남은 한계: AC-024 a는 SDK 호출 자리를 가짜로 바꿔 범위 힌트만 본다. 실제 google_sign_in이 따로 범위를 더하는지는 확인하지 않았다. 화면 크기 시험은 위젯 시험의 글꼴로 그렸다. 실제 기기의 글꼴과 시스템 글자 크기에서는 확인하지 않았다.

### PR③a 독립 검토 반영

검토 결과(Must 3, Should 4, Nit 9)를 같은 브랜치에 반영했다. 고칠 때마다 먼저 실패하는 재현 시험을 쓰고 출력을 남긴 뒤 고쳤다.

RED 출력(`/private/tmp/claude-501/s/646338418165/scratchpad/p3a/review/`):

- `red-app.txt`: 앱 재현 시험 13개 중 11개 실패. 나머지 2개는 지금 동작을 지키는 시험(S3 저장된 로그인 없음 → static, S4 같은 계정은 보던 화면으로)이다.
- `red-app-m2.txt`: M2 두 개가 "다시 켠 뒤 기록 0개"로 실패.
- `red-app-n1.txt`: N1 백업 제외 시험 실패.
- `red-core-session.txt`: 핵심 패키지 S1(로그인 Date), S2 두 개, S3, N8 실패.
- `red-core.txt`: 실시간 연결 S1 두 개, N5 실패(N5는 연결 1001번).

| 항목 | 고친 것 | 시험 |
|---|---|---|
| M1 | static 서버에서 `/start`에 멈춤. 관문이 static일 때 로그인 단계 경로(`AuthPaths.all`)에 있으면 `returnTo ?? '/'`로 보낸다 | `begin()` → `start()` 순서로 앱과 같게 거친다 |
| M2 | 로그인 중인 계정 기록을 30일로 지움. `purgeKept`가 지금 로그인한 계정을 건너뛰고, 보관 기간이 바뀔 때마다 `auth.retention.<지금 계정>`에도 적는다(설정 주인이 지금 계정일 때만) | "지울 때까지"·90일 각각 41일 된 기록이 다시 켠 뒤 남음. 키가 없던 예전 빌드의 경우도 따로 |
| M3 | 탈퇴 뒤 늦게 온 `account_withdrawn`이 완료 문구와 Apple 안내를 지움. `withdraw()`가 시작 때 그 계정을 표시하고, 표시된 계정의 `ended()`는 상태와 지우기를 건드리지 않는다. 답을 잃어 확인으로 탈퇴를 안 경우(AC-022 k)는 `withdraw()`가 직접 지우고 "탈퇴가 끝났어요"를 보인다. 실패하면 표시를 푼다. `AuthState.copyWith`에 `appleUnlink`를 넣었다. 문구를 지우는 `clearNotice`일 때만 같이 지운다 | 서버가 탈퇴 2단계 직후 갱신을 받는 순서를 흉내 냄. 다른 상태 변화 뒤에도 Apple 안내가 남음 |
| S1 | 실시간 연결이 열리기 전에 실패하면(HTTP 401 등) 실패 한 번마다 토큰을 한 번 무효로 하고, 다시 붙기는 기존 대기(1, 2, 4 … 30초)를 따른다. 로그인 응답도 `Date` 머리글로 만료 시각을 센다(`ApiClient.postWithResponse`, `pairOf`) | 실제 loopback 서버. 계속 거절하면 3.5초에 3번 이하 |
| S2 | JSON이 아닌 200 응답을 `ApiException('network')`로 바꾼다(`ApiClient`, 토큰 갱신). `start()`는 무엇이 실패해도 로그인 화면(`offline` 문구)으로 나간다. 저장된 로그인은 다음 시도를 위해 남는다 | 공용 와이파이 로그인 페이지, 필드가 빠진 갱신 응답 |
| S3 | `AuthConfig.reachable`을 더해 "닿지 않음"과 "static이라고 답함"을 나눈다. 닿지 않으면 저장된 로그인(또는 이전 로그인)이 있을 때만 accounts로 본다 | 오프라인 + 저장된 로그인 → accounts·ready. 로그인 없음 → static |
| S4 | 관문이 `returnTo`와 함께 그 주소를 보던 계정을 기억한다. 다른 계정으로 로그인하면 `/`로 간다 | B로 로그인 → `/`. 같은 계정은 보던 화면으로 |
| N1 | Android 백업 제외에 `FlutterSecureKeyStorage.xml`, `FlutterSecureStorageConfiguration.xml`, `FlutterSecureStorageConfiguration:FlutterSecureStorage.xml`을 더했다. 백업 규칙은 `*`를 받지 않아 flutter_secure_storage 11.2.0 소스에서 기본 설정의 실제 이름을 찾아 적었다 | 플랫폼 파일 시험 |
| N2 | 위 "남은 위험"과 패키지 확인의 카카오 SDK 설명을 고쳤다 | — |
| N4 | `_resume`의 문구 조건을 바로잡았다. 통신 실패면 `offline` | 오프라인으로 시작 |
| N5 | 서버가 계속 4401을 주면 두 번째부터 1, 2, 4 … 30초를 기다린다. 메시지를 하나 받으면 다시 0부터 센다 | 3.5초에 연결 5번 이하 |
| N8 | 갱신이 끝났을 때 다른 계정으로 바뀌었으면 `login_changed`로 끝낸다(`session.dart`). `_exchange`도 다음 토큰의 계정이 다르면 다시 보내지 않는다(`SessionTokens.accountId`). 실시간 연결은 `login_changed`면 멈추지 않고 다시 붙는다 | 갱신 중 B 로그인, 가짜 토큰으로 계정만 바뀜 |
| N9 | 로그아웃 중 갱신이 `account_withdrawn`을 받으면 `logout()`이 `leave()`와 상태 변경을 건너뛴다. 보관 기간 키를 다시 쓰지 않고 "탈퇴가 끝났어요"가 남는다 | 갱신을 잡아 둔 채 로그아웃 |
| N3, N6, N7 | 그대로 둔다. 위 "남은 위험"에 적었다 | — |

일부러 고장 내 본 것(출력 `/private/tmp/claude-501/s/646338418165/scratchpad/p3a/review/mut.txt`, 모두 되돌림):

| 고장 | 실패한 시험 |
|---|---|
| static 관문이 늘 null | M1 |
| `purgeKept`가 지금 계정도 지움 | M2(키가 없던 예전 빌드). 보관 기간을 적는 쪽이 살아 있으면 나머지 M2 두 개는 통과한다 |
| 보관 기간을 바꿀 때 적지 않음 | M2 두 개 |
| `ended()`가 탈퇴 표시를 보지 않음 | M3 늦은 응답 |
| `copyWith`가 `appleUnlink`를 버림 | M3 상태 변화 |
| `start()` 전체 잡기를 뺌 | S2 다른 실패 |
| 닿지 않으면 다시 static | S3(앱) |
| `config()`가 통신 실패를 static으로 | S3(핵심) |
| 계정 비교를 뺌 | S4 |
| 문구 조건을 예전대로 | N4 |
| 로그아웃이 탈퇴를 보지 않음 | N9 |
| 연결 실패 때 토큰을 무효로 하지 않음 | S1 두 개 |
| 로그인이 `Date`를 쓰지 않음 | S1 로그인 |
| JSON 아닌 본문, JSON 아닌 갱신 응답을 network로 바꾸지 않음 | S2 두 개(각각) |
| 4401 사이 대기를 뺌 | N5 |
| `_exchange`의 계정 비교를 뺌 | N8 가짜 토큰 시험 |
| 갱신이 다른 계정의 토큰을 돌려줌 | `_exchange` 비교가 막아 통과. 두 곳을 함께 빼면 N8 갱신 시험 실패 |

확인 명령과 결과:

- `flutter test`(app): `+1023: All tests passed!`
- `dart test`(kolbi_core): `+675: All tests passed!`
- `flutter test`(kolbi_ui): `+131: All tests passed!`
- `flutter analyze`(app): `1 issue found`(원래 있던 `test/support/fakes.dart:74`)
- `dart analyze`(kolbi_core): `No issues found!`

남은 한계:

- S1은 연결이 열리기 전 실패를 모두 토큰 탓일 수 있다고 본다. 오프라인에서도 실패 한 번마다 갱신을 한 번 시도한다(갱신도 통신 실패로 끝나고 대기는 그대로).
- S2의 전체 잡기는 저장된 로그인이 멀쩡해도 로그인 화면을 보인다. 다시 로그인하면 새 로그인으로 바뀐다.
- M3의 탈퇴 표시는 앱이 켜져 있는 동안만 기억한다. 앱을 다시 켜면 남은 일은 시작 때 다시 지우기(AC-022 m)와 갱신이 맡는다.

### PR③a 재검토 반영

재검토 결과(Must 1, Should 3, Nit 3)를 같은 브랜치에 반영했다. 고치기 전에 실패하는 재현 시험을 먼저 쓰고 출력을 남겼다.

RED 출력(`/private/tmp/claude-501/s/646338418165/scratchpad/p3a/review2/`):

- `red-app.txt`: 앱 재현 시험 5개(M-new A, S-a, S-b, N-1, N-2)가 모두 실패. M-new A는 로그아웃 직후 A의 통화 `pa`, `pb`가 목록에 남아 실패했다.
- `red-core.txt`: 실시간 연결 S-c 두 개 실패(갱신 3번, 2번).
- M-new B(데이터 주인만 바뀌는 경우)는 고친 뒤에 더한 시험이라 RED 출력이 따로 없다. 대신 아래 고장 실험에서 감시를 뺐을 때 실패하는 것을 확인했다.

#### 사용자별 상태를 가진 provider 목록

앱의 최상위 provider 84개를 훑어 사용자별 상태를 가진 것을 골랐다. 계정이 바뀌면 다시 만들어지는 기준은 새 `accountDataOwnerProvider`(메모리에 둔 서버 자료의 주인)다. 로그인·로그아웃·탈퇴·다른 계정에서 바뀌고, 로그인이 만료됐을 때는 그대로 둔다(같은 로그인이 통화로 돌아오는 AC-020 c 때문).

| provider | 담는 것 | 처리 |
|---|---|---|
| `apiClientProvider` | 서버 연결(accounts일 때 토큰 묶음) | 주인을 감시. 계정마다 새 객체라 `callsRepositoryProvider`, `runsRepositoryProvider`, `routinesRepositoryProvider`, `serverInfoProvider`, `placesRepositoryProvider`도 새로 만들어진다 |
| `callsControllerProvider` | 통화 목록, 실시간 연결 | 주인을 직접 감시. 주인이 바뀌면 이전 값을 비우고(이전 값과 합치지 않음) 다시 읽는다. 바뀌기 전에 보낸 요청의 답은 버린다 |
| `liveStatusProvider`, `liveMessagesProvider` | 실시간 연결 상태, 메시지 | 통화 컨트롤러가 다시 만들어지며 새 연결을 연다 |
| `pendingApprovalsProvider`, `taskProvider`, `sortedTasksProvider`, `chatTaskListProvider`, `historyDaysProvider`, `recentPlacesProvider`, `openTasksProvider`, `runTaskStatusProvider`, `chatPinnedStatusProvider`, `chatEntitySourceProvider` | 통화 목록에서 나온 값 | 통화 목록을 따라간다 |
| `runsControllerProvider` | 실행 기록 | 주인을 감시해 빈 목록에서 다시 시작 |
| `routinesControllerProvider` | 루틴 목록 | 주인을 감시. 이전 값을 비우고 다시 읽는다. 바뀌기 전 요청의 답은 버린다 |
| 승인 배너(`ApprovalListener`, 화면 위젯 상태) | 떠 있는 승인 알림 | 주인이 바뀌면 떠 있는 배너를 닫고 알린 목록을 비운다. 재현 시험에서 B 화면에 A의 승인 배너가 남는 것을 찾았다 |
| `chatApprovalFocusProvider`, `chatUnseenResultsProvider`, `chatResultDotProvider`, `chatScrollRequestProvider`, `chatIntakeEntitiesProvider` | 대화의 승인 초점, 안 본 결과, 스크롤 요청, 요청에서 나온 이름·번호 | 주인을 감시해 비운다 |
| `contactsConsentDeclinedProvider`, `assistantMemoryProvider` | 연락처 거절 표시, 음성 인식 실패 횟수 | 주인을 감시해 비운다 |
| `conversationProvider`, `conversationStoreProvider`, `attachmentFileStoreProvider` | 대화 기록, 첨부 파일 | 이미 계정별(`activeAccountProvider`)이고, 바뀌면 기록 변경 신호로 대기 카드까지 비운다(그대로) |
| `connectionsProvider`, `connectedCalendarsProvider` | 메일·캘린더 연결 | 이미 `_forgetSettings`가 `connections.*`를 지우고 다시 읽게 한다(그대로) |
| `settingsProvider` | 이름, 콜백 번호 등 | 이미 `_forgetSettings`가 지운다(그대로) |
| `attachmentReadConsentProvider` | 첨부 읽기 동의 | 이 반영에서는 바꾸지 않았다. 뒤에 소유자 결정(2026-12-26)으로 계정별로 바꿨다(아래 "첨부 읽기 동의를 계정별로") |
| `notificationAskedProvider`, `notificationStatusProvider` | 알림 권한을 물었는지 | 기기의 OS 권한이라 그대로 |

| 항목 | 고친 것 | 시험 |
|---|---|---|
| M-new | 위 표대로. `CallsController`, `RoutinesController`는 이전 값이 다시 만들어지는 동안 남는 Riverpod 동작 때문에 주인이 바뀌면 빈 값을 먼저 넣는다. `ended()`와 답을 잃은 탈퇴 확인은 통화 중인지(`_callLive`)를 지우기 전에 읽는다 | A: A로그아웃 → B로그인. 목록 응답을 잡아 둔 채 A의 통화·승인·실행·루틴이 0인지, B의 홈·업무함·기록·통화·통화 중·루틴 화면에 A 글자가 없는지. B: 설정·토큰 객체는 그대로 두고 주인만 바꿔 새 API 객체, 다시 읽기, 이전 값 없음 |
| S-a | `ended()`의 탈퇴 표시 건너뛰기를 `LoginEndKind.withdrawn`에만 쓴다. `withdraw()`가 실패한 뒤 로그인이 없으면 `ended(expired)`와 같이 로그인 화면으로 간다 | `session_revoked` 뒤 탈퇴 → `loggedOut`, 로그인 화면 |
| S-b | 서버가 이 휴대폰의 탈퇴를 `account_withdrawn`으로 알리면(토큰을 지우기 전에 `ended()`를 기다린다) 건너뛰기 전에 기기 지우기를 한다. `wipe()`는 시작할 때 `auth.wiping`을 적는다. 탈퇴 응답이 오면 다시 지우지만 같은 일이라 괜찮다 | 탈퇴 응답을 잡아 둔 채 갱신이 `account_withdrawn`을 받아 토큰이 지워진 순간 "기록이 남았는데 지우기 표시도 없음"이 아닌지 |
| S-c | 연결이 열리기 전 실패로 토큰을 갱신하는 것은 연결이 한 번 열릴 때까지 한 번만 한다(`_renewedBeforeOpen`). 열리면 다시 한 번 할 수 있다. 4401 갱신(N5)은 그대로 | 502만 주는 서버에서 3.5초에 갱신 1번. 열린 뒤 끊기고 401 → 한 번 더 갱신하고 a3로 붙음. S1(401 → 한 번 갱신 → 붙음) 그대로 |
| N-1 | `start()` 전체 잡기에서 저장된 로그인이 있으면 `_resume`의 오프라인 처리와 같이 `ready` + `offline`(기기 기록도 그 계정으로) | 갱신이 필드 없는 JSON을 주는 시작 → `ready`, `offline` |
| N-2 | `login_changed`의 `userMessage`를 빈 문자열로 했다. 대화는 빈 줄을 남기지 않고, 계획 카드는 스낵바를 띄우지 않는다 | 대화에 `describeError(login_changed)`를 말해도 줄이 늘지 않음. 핵심 패키지 `userMessage` 시험 |
| N-3 | 개발 빌드에서 static으로 바뀔 때 옛 로그인이 남는 것은 그대로 둔다. 개발 빌드에서만 생기고 다음 accounts 시작 때 다시 쓰인다 | — |

바뀐 기존 시험의 기대:

- `live_channel_auth_test.dart` "S1: a server that keeps refusing …": 갱신 횟수 기대를 "연결 시도 수와 같음"에서 1로 바꿨다. S-c가 요구한 동작이다.

일부러 고장 내 본 것(출력 `/private/tmp/claude-501/s/646338418165/scratchpad/p3a/review2/mut.txt`, 모두 되돌림):

| 고장 | 실패한 시험 |
|---|---|
| 통화 목록이 이전 값을 비우지 않음 | M-new A |
| 통화 컨트롤러가 주인을 `read`로만 읽음 | 처음엔 통과(설정이 바뀌며 다시 만들어짐). M-new B를 더한 뒤 실패 |
| API 객체가 주인을 감시하지 않음 | 처음엔 통과(컨트롤러가 직접 감시). M-new B를 더한 뒤 실패 |
| 실행 기록이 주인을 감시하지 않음 | M-new A |
| 루틴이 이전 값을 비우지 않음 | M-new A |
| 승인 배너를 닫지 않음 | M-new A |
| 로그아웃이 주인을 지우지 않음 | M-new A |
| 만료 때도 주인을 지움 | AC-020 c(같은 로그인이 통화로 돌아옴) |
| 건너뛰기를 모든 종류에 | S-b. S-a는 `withdraw()` 뒤처리가 막아 통과. 두 곳을 함께 빼면 S-a도 실패 |
| 자기 탈퇴면 지우기도 건너뜀 | S-b |
| 전체 잡기가 저장된 로그인을 보지 않음 | N-1 |
| 빈 줄을 남김 | N-2(앱) |
| `userMessage`가 원래 문구로 | N-2(핵심) |
| 열리기 전 실패마다 갱신 | S-c 두 개, S1 계속 거절 |
| 열린 뒤 표시를 풀지 않음 | 처음엔 통과. 둘째 S-c 시험을 "처음 거절 → 열림 → 다시 거절"로 바꾼 뒤 실패 |
| 열리기 전 실패에 갱신하지 않음 | S-c 두 개, S1 두 개 |

확인 명령과 결과:

- `flutter test`(app): `+1029: All tests passed!`
- `dart test`(kolbi_core): `+678: All tests passed!`
- `flutter test`(kolbi_ui): `+131: All tests passed!`
- `flutter analyze`(app): `1 issue found`(원래 있던 `test/support/fakes.dart:74`)
- `dart analyze`(kolbi_core): `No issues found!`

남은 한계:

- 로그인이 만료된 동안에는 메모리의 A 자료가 로그인 화면 뒤에 남는다(화면에는 안 보임). 다른 계정이 로그인하는 순간 비운다.
- `attachmentReadConsentProvider`(첨부 읽기 동의)는 기기 설정이라 B가 A의 동의를 물려받는다. SRV-002 결정이라 바꾸지 않았다. 계정별로 할지는 따로 정해야 한다.
- 화면을 직접 `go`로 통화 중 화면(`/calls/:id/live`)에 보내면 없는 통화일 때 GlobalKey 중복이 난다(이 브랜치 전부터). 앱은 늘 `push`로 열어 생기지 않고, 시험도 `push`로 바꿨다.
- 실시간 연결이 열린 적 없이 토큰이 정말 만료되면, 첫 갱신 뒤로는 연결을 위한 갱신을 더 하지 않는다. HTTP 요청의 401 갱신과 토큰 제공자의 만료 전 갱신이 남는다.

### PR③a 세 번째 검토 반영

세 번째 검토 결과(Must 1, Should 1, Nit 3)를 같은 브랜치에 반영했다. 고치기 전에 실패하는 재현 시험을 먼저 쓰고 출력을 남겼다.

RED 출력(`/private/tmp/claude-501/s/646338418165/scratchpad/p3a/review3/`):

- `red-real-shell.txt`: 실제 provider 그래프 시험 3개 중 2개(만료, 다른 휴대폰 탈퇴)가 `CircularDependencyError`(`AsyncNotifierProvider<CallsController, …>`)로 실패. 로그아웃 → 다른 계정 흐름은 `_callLive()`를 거치지 않아 통과했다.
- `red-n1-banner.txt`: M-A를 고친 뒤 만료 시험이 로그인 화면 위에 남은 승인 배너(`피자 하우스 통화:`)로 실패.
- `red-sa.txt`: 탈퇴 요청이 `account_withdrawn`을 받으면 안내가 `expired`로 나와 실패.
- `red-n2-n3.txt`: 늦은 통화 시작 답 2개(로그아웃 뒤, B 로그인 뒤)가 그 순간의 대화에 `ChatTaskStatus`를 남겨 실패. 첨부는 B 로그인 뒤에도 `UserAttachment`가 저장돼 실패.

#### 고친 것

- M-A(순환): `accountsModeProvider`(로그인 모드만 가진 provider)를 새로 두었다. `AuthController`가 `listenSelf`로 모드가 바뀔 때만 이 값을 바꾸고, 처음 상태는 기본값(false)과 같아 build 중에는 바꾸지 않는다. `apiClientProvider`는 `authControllerProvider` 대신 이 값과 `accountDataOwnerProvider`만 지켜본다. 이제 `authControllerProvider`를 지켜보는 하위 provider가 없어서(`grep`으로 남은 곳은 화면 위젯과 router의 `listen`뿐) `_callLive()`가 통화 목록을 읽어도 순환이 생기지 않는다.
- 실제 그래프 시험 기반: `CallsRepository`가 실시간 연결용 socket connector를 받을 수 있게 했고(`liveSocketConnectorProvider`, 기본은 플랫폼 WebSocket), `pumpShell(realCalls: true)`은 통화 저장소를 바꿔 끼우지 않는다. 시험에서는 HTTP(`AccountsServer`의 `/v1/tasks`, `/v1/routines` 추가)와 socket만 가짜다.
- S-A: `withdraw()`에서 오류 코드가 `account_withdrawn`이면 k 경로와 같은 `_withdrawnElsewhere()`(기록·토큰 지움, `AuthNotice.withdrawn`)로 끝낸다. 오류를 다시 던지지 않는다.
- N1: 승인 배너가 `activeAccountProvider`도 듣는다. 만료로 null이 되면 배너를 닫고, 로그인이 끊긴 동안(accounts 모드이고 활성 계정 없음)에는 새 배너를 띄우지 않는다. 다시 로그인하면 재확인해서 카드·배너가 돌아온다.
- N2: 대화 카드의 `beginStart`가 그때의 대화 주인(활성 계정, 없으면 기기 프로필)을 기억한다. 늦은 `finishStart`가 다른 주인 앞으로 오면 적지 않고, 보내는 중 표시만 푼다. 같은 로그인으로 돌아온 뒤의 답은 적는다.
- N3: `addAttachments`도 시작 때 대화 주인을 기억해 바뀌었으면 항목을 적지 않는다(`clearGeneration` 확인과 함께).
- 첨부 읽기 동의(`attachmentReadConsentProvider`)는 소유자 결정을 기다리는 중이라 건드리지 않았다.

#### 다른 순환 찾기

실제 그래프로 모든 탭과 화면(`/`, `/inbox`, `/history`, `/me`, `/settings`, `/connections`, `/chat/settings`, `/account`, `/calls/p`)을 열고, 기록을 지우는 로그아웃, 다시 로그인, 이 휴대폰의 탈퇴까지 돌리는 시험을 더했다. 매 화면에서 `takeException()`이 null이고 통과했다. 이 범위에서 다른 순환은 나오지 않았다.

#### 새 시험(`app/test/account_test.dart`, 그룹 'PR③a third review: the real provider graph', 8개)

- 로그인 → 통화 중 만료 → 로그인 화면(배너 없음, 통화 계속) → 같은 로그인으로 통화 화면과 질문 카드 복귀. 실시간 연결이 앱 것(가짜 socket, `Bearer` 헤더)인지도 확인한다.
- 로그인 → 다른 휴대폰에서 탈퇴 → 기록·토큰 지움, "탈퇴가 끝났어요".
- S-A: 탈퇴 화면에서 확인 → 서버가 이미 탈퇴됨 → "탈퇴가 끝났어요", "기록은 그대로" 없음, 로그인 화면.
- 모든 화면 + 지우는 로그아웃 + 이 휴대폰 탈퇴(순환 찾기).
- N2 두 개(로그아웃 뒤, B 뒤), N3 하나.
- 로그인 A → 로그아웃 → B: B의 화면에 A의 통화 이름이 없다.

바뀐 기존 시험의 기대: 없다.

일부러 고장 내 본 것(출력 `/private/tmp/claude-501/s/646338418165/scratchpad/p3a/review3/mut.txt`, 모두 되돌림):

| 고장 | 실패한 시험 |
|---|---|
| API 객체가 다시 로그인 컨트롤러를 지켜봄 | 실제 그래프 만료, 다른 휴대폰 탈퇴, S-A(순환 오류) |
| 모드 값을 바꾸지 않음 | 실제 그래프 3개, M-new A, M-new B |
| S-A 분기를 뺌 | S-A |
| 만료 때 배너를 닫지 않음 | 실제 그래프 만료 |
| 로그인이 끊긴 동안 배너를 막지 않음 | 실제 그래프 만료 |
| 늦은 시작 답의 주인 확인을 뺌 | N2 두 개 |
| 같은 로그인일 때도 답을 버림 | N2 두 개(같은 로그인 복귀 부분) |
| 첨부의 주인 확인을 뺌 | N3 |
| socket connector를 넘기지 않음 | 처음엔 통과(실제 WebSocket이 조용히 실패). 가짜 socket 확인을 더한 뒤 실제 그래프 만료 실패 |

확인 명령과 결과:

- `flutter test`(app): `+1037: All tests passed!`
- `dart test`(kolbi_core): `+678: All tests passed!`
- `flutter test`(kolbi_ui): `+131: All tests passed!`
- `flutter analyze`(app): `1 issue found`(원래 있던 `test/support/fakes.dart:74`)
- `dart analyze`(kolbi_core): `No issues found!`

남은 한계:

- 늦은 답을 버릴 때 A의 보관된 기록에 따로 적어 두지는 않는다. A가 같은 로그인으로 돌아오기 전에 답이 오면 대화에 상태 줄이 남지 않고, 통화 자체는 업무 목록에서 보인다.
- 첨부를 버리면 A의 첨부 폴더에 파일이 남을 수 있다. 다음 정리(sweep)에서 지워진다.
- 실제 그래프 시험은 개발(debug) 모드 순환 검사를 거친다. 출시 빌드에는 이 검사가 없어서 원래 영향이 없었다.
- 대화에서 건 통화의 답이 로그아웃·만료 상태(주인 없음)일 때 도착하면 버린다. 통화 작업은 서버에 만들어지지만 대화에는 상태 줄이 남지 않는다. 다른 계정 기록에 섞이는 것보다 낫다고 보고 그대로 둔다(마지막 재검토 Nit 1).

### 첨부 읽기 동의를 계정별로(소유자 결정 2026-12-26)

소유자가 2026-12-26에 첨부 읽기 동의를 "계정마다 따로" 두기로 결정했다. SPEC-SRV-002 REQ-017(OD-8 (A))에서는 이 동의를 기기 설정으로 정했는데, 이 SPEC에서 그 결정을 바꾼다. spec·plan·acceptance 본문은 고치지 않았다.

바뀐 동작(`app/lib/core/chat/attachment_read_consent.dart`, `app/lib/shell/account_session.dart`):

- 동의는 지금 대화 주인(`activeAccountProvider`) 기준으로 저장하고 읽는다. 로그인한 계정은 `attachmentReadConsent.<계정 ID>`, 기기 프로필(개발 서버, 로그인 전)은 예전 키 `attachmentReadConsent`를 그대로 쓴다. 계정 ID는 다른 계정별 키(`auth.retention.<계정 ID>`, `chatHistory.<계정 ID>`)와 같은 평문 식별자로 다룬다.
- 주인이 바뀌면 다시 읽는다. B는 A의 동의를 물려받지 않고, 처음 읽을 수 있는 첨부를 보낼 때 다시 묻는다. A로 돌아오면 A의 선택이 그대로다.
- 예전 기기 단위 값은 static 개발 빌드(기기 프로필)에서 그대로 이어 쓰고, 로그인한 계정에는 물려주지 않는다. 기기 프로필 기록을 처음 계정이 물려받을 때(`inheritDeviceProfile`)도 동의는 넘어가지 않는다.
- 탈퇴(`wipe`), 기록을 지우는 로그아웃(`leave(wipeRecords: true)`), 로그인 화면의 [이 휴대폰에 보관된 기록 지우기](`wipeAllKept`) 때 그 계정의 동의 값도 지운다. 기록을 남기는 로그아웃은 동의 값을 남긴다.

RED 출력: `/private/tmp/claude-501/s/646338418165/scratchpad/p3a/consent/red.txt`. 두 시험이 실패했다. B가 로그인했는데 A의 동의(`agreed`)를 받았고, 계정 키에 값이 없었다(`null`).

새 시험(`app/test/account_test.dart`, 그룹 'attachment-read consent per account', 실제 provider 그래프 `realCalls: true`, 3개):

- A 동의 → B 로그인 시 다시 물음(`unasked`) → A로 돌아오면 `agreed`. 예전 기기 값은 계정에 넘어가지 않고 그대로 남는다.
- 기록을 지우는 로그아웃, 탈퇴, 보관된 기록 지우기에서 그 계정의 값이 지워지고, 다른 계정의 값은 탈퇴 때 남는다.
- 개발 서버(static)는 예전 기기 값을 그대로 읽는다.

순환 확인: 세 시험 모두 실제 provider 그래프에서 돌았고 순환 오류 없이 통과했다. 동의 provider는 `activeAccountProvider`(단순 Notifier)만 지켜본다.

바뀐 기존 시험의 기대: 없다. `attachment_read_test.dart`(14개)는 기기 프로필 키를 그대로 써서 바꾸지 않고 통과한다.

일부러 고장 내 본 것(출력 `/private/tmp/claude-501/s/646338418165/scratchpad/p3a/consent/mut.txt`, 모두 되돌림):

| 고장 | 실패한 시험 |
|---|---|
| 모든 주인이 한 키를 씀(예전 기기 설정) | 계정별 시험 2개 |
| 주인을 `read`로 한 번만 읽음 | 계정별 시험 2개 |
| 계정 기록을 지울 때 동의를 남김 | 지우기 시험 |
| 보관된 기록 지우기가 동의를 남김 | 지우기 시험 |
| 기기 프로필도 새 키를 씀(예전 값 잃음) | `attachment_read_test.dart` 11개 |

확인 명령과 결과:

- `flutter test`(app): `+1040: All tests passed!`
- `flutter analyze`(app): `1 issue found`(원래 있던 `test/support/fakes.dart:74`)
- `dart analyze`(kolbi_core): `No issues found!`
- kolbi_core, kolbi_ui는 이번에 바뀌지 않았다.

### PR③b 출시 빌드와 문구(M6, AC-023)

브랜치 `feat/SPEC-AUTH-001-release`(origin/main `c5b8e1b`에서 시작). spec·plan·acceptance 본문은 고치지 않았다.

바뀐 동작:

- 빌드 판단을 값으로 받는 `BuildMode`(`app/lib/core/config/build_mode.dart`)를 두었다. `showsDevSettings`는 `!release || devSettings`(design §9.5)이고, 기본값은 `kReleaseMode`와 `KOLBI_DEV_SETTINGS`다. 시험은 provider를 바꿔 출시 조건을 만든다.
- 가짜 로그인 버튼은 지금처럼 `if (!kReleaseMode)`로 직접 감싸고, 그 안의 판단 `showFakeLogin`에는 `BuildMode.release`를 넘긴다. `KOLBI_DEV_SETTINGS`는 이 판단에 들어가지 않아 켜도 버튼이 생기지 않는다. 컨트롤러도 출시 조건에서 `LoginMethod.fake` 로그인을 요청 없이 돌려보낸다.
- 출시 조건(개발 설정 꺼짐)에서는 `CALLMATE_SERVER_URL`만 쓴다. 저장돼 있던 `serverUrl`·`apiToken`은 읽지 않고 지우며, [저장]도 이 둘을 쓰지 않는다. `CALLMATE_API_TOKEN`은 읽지 않는다. 시작할 때 `/v1/auth/config`를 묻지 않고 로그인 서버로 본다.
- 주소가 비었거나 `https`가 아니면 화면 전체에 "앱을 최신 버전으로 업데이트해 주세요"만 보인다. 로그인 시작을 하지 않고, API·로그인 클라이언트는 요청을 휴대폰 밖으로 내보내지 않는 `NoServerClient`를 쓴다.
- 출시 조건에서 설정 화면의 서버 카드(서버 주소, API 토큰, 연결 테스트), 내 정보의 "서버 연결(개발용)" 행, 업무·기록 오류 화면의 [서버 설정] 버튼을 뺐다.
- 오류 문구: `apiErrorText(code, message, release:)`(kolbi_core)를 두었다. 출시 빌드(`dart.vm.product`)는 design §9.5 표의 문구를 쓰고, 표에 없는 코드는 서버 문장이 영문·주소·"토큰"·"서버 주소"가 없는 한국어일 때만 그대로, 아니면 "문제가 생겼어요. 잠시 후 다시 시도해 주세요."를 보인다. 개발 빌드는 지금 문구 그대로다(AC-023 d).
- 문구 맞추기: 탈퇴 뒤 Apple 안내를 design §7.1의 "Apple 계정 설정에서 콜비 로그인을 직접 끊어 주세요"로 시작하게 바꿨다(`appleUnlinkLine`). 나머지 로그인·계정·탈퇴 문구는 design §7, §9.2, §9.3, acceptance와 이미 같아 시험으로 고정했다. 앱 이름은 모두 "콜비"다.
- Android `compileSdk`를 37로 올렸다(`app/android/app/build.gradle.kts`). permission_handler_android 14.1.1이 37을 요구한다. API 37 플랫폼(`~/Library/Android/sdk/platforms/android-37.0`, `AndroidVersion.ApiLevel=37.0`)은 이미 설치돼 있어 아무것도 내려받지 않았다.

§D grep(`grep -rn "서버 주소\|API 토큰" app/lib packages/*/lib`) 결과: 개발 설정 화면 두 줄(`settings_screen.dart`의 `labelText`)과 개발 빌드 문구 두 줄(`api_client.dart`의 `_devText`)만 나온다.

결과물 검사(plan §D). 결과물 안의 위치는 실제 빌드로 다시 확인했다. release apk에는 `kernel_blob.bin`이 없고 ABI마다 `lib/<abi>/libapp.so`가 있다. debug apk에는 `libapp.so`가 없고 `assets/flutter_assets/kernel_blob.bin`이 있다.

| 빌드 | 명령 | 결과 |
|---|---|---|
| `flutter build apk --release --dart-define=KOLBI_FAKE_LOGIN=true` | `unzip -p app-release.apk lib/<abi>/libapp.so \| grep -a -c kolbi-fake-login` | arm64-v8a·armeabi-v7a·x86_64 모두 `0` |
| 같은 release, 대조 | `... \| grep -a -c wipe-kept`(출시 빌드에 남는 키) | `2` |
| `flutter build apk --debug --dart-define=KOLBI_FAKE_LOGIN=true` | `unzip -p app-debug.apk assets/flutter_assets/kernel_blob.bin \| grep -a -c kolbi-fake-login` | `2` |
| 일부러 깸: 두 판단을 모두 뺀 release | `... lib/arm64-v8a/libapp.so \| grep -a -c kolbi-fake-login` | `1` |

- `if (!kReleaseMode)` 하나만 뺀 release에서는 여전히 `0`이었다. `BuildMode.release`가 출시 빌드에서 상수로 풀려 안쪽 판단도 그 길을 지운다. 두 판단을 모두 빼야 문자열이 남는다.
- release 바이너리에서 "시험 사용자"는 UTF-16으로 1개 있다. 버튼 문구가 아니라 `LoginMethod.fake`의 이름(`login_port.dart:11`)이다. 버튼 문구 "시험 사용자 A/B"와 버튼 키는 없다.
- 출력: `/private/tmp/claude-501/s/646338418165/scratchpad/p3b/artifact-release.txt`, `/private/tmp/claude-501/s/646338418165/scratchpad/p3b/artifact-debug.txt`, `/private/tmp/claude-501/s/646338418165/scratchpad/p3b/artifact-release-mut.txt`, 빌드 기록 `/private/tmp/claude-501/s/646338418165/scratchpad/p3b/build-*.txt`. 마지막에 원래 코드로 release를 다시 만들어 `0`을 확인했다.

RED 출력(고치기 전):

- `/private/tmp/claude-501/s/646338418165/scratchpad/p3b/red-core.txt`: kolbi_core 시험 3개 중 2개 실패. 출시 문구가 "서버에 연결할 수 없어요. 설정에서 서버 주소를 확인해 주세요."였다.
- `/private/tmp/claude-501/s/646338418165/scratchpad/p3b/red-app.txt`: 앱 구현을 HEAD로 되돌리고 이름만 있는 `BuildMode`를 둔 상태에서 AC-023 시험 8개 중 7개 실패(`/v1/auth/config` 요청, 업데이트 안내 0, [서버 설정] 1, 시험 버튼 1 등). 통과한 1개는 `KOLBI_DEV_SETTINGS`일 때 개발 설정이 보이는 시험이다.
- `/private/tmp/claude-501/s/646338418165/scratchpad/p3b/red-wording.txt`: Apple 안내가 "Apple 연결은 직접 끊어 주세요"로 시작했다.

새 시험:

- `packages/kolbi_core/test/api_error_text_test.dart`(3개): 출시 문구에 "서버 주소"·"API"·"토큰"·주소·영문 0(코드 16개), design §9.5 표 문구, 개발 문구 그대로.
- `app/test/account_test.dart` 그룹 'AC-023: the release build'(9개): a(서버 카드·내 정보 행 0, 저장값 무시·삭제, [저장]이 다시 쓰지 않음, config 요청 0), b(주소 없음·`http`·잘못된 주소 세 경우에 서버 요청 0, 업데이트 안내, 로그인 시작 안 함), c(업무·기록 오류 화면에 [서버 설정] 0, 화면 글자에 금지 문구 0, `realCalls: true`), e(`KOLBI_FAKE_LOGIN`+`KOLBI_DEV_SETTINGS`에도 시험 버튼 0, 가짜 로그인 요청 0), `KOLBI_DEV_SETTINGS`일 때 개발 설정이 보임, 판단 함수, 문구.

바뀐 기존 시험의 기대: 없다.

일부러 고장 내 본 것(출력 `/private/tmp/claude-501/s/646338418165/scratchpad/p3b/mut.txt`, 모두 되돌림):

| 고장 | 실패한 시험 |
|---|---|
| `showsDevSettings`가 늘 참 | a, b 3개, c, 판단 함수 |
| `http` 주소도 받음 | b(`http`), 판단 함수 |
| 저장된 서버 값을 지우지 않음 | a |
| 출시 조건의 [저장]이 서버 값을 씀 | a |
| API 클라이언트를 막지 않음 | b 3개 |
| 로그인 시작을 막지 않음 | b 3개(처음에는 통과해 b에 "시작하지 않음" 확인을 더한 뒤 다시 돌림) |
| 출시 조건에서도 config를 물음 | a |
| 가짜 로그인 요청을 막지 않음 | e |
| 시험 버튼 판단에 `kReleaseMode`만 씀 | e |
| 업데이트 화면을 끔 | b 3개 |
| 업무·기록의 [서버 설정]을 늘 보임 | c(각각) |
| 설정의 서버 카드를 늘 보임 | a |
| 내 정보의 서버 행을 늘 보임 | a |
| 앱이 출시 문구를 쓰지 않음 | c |
| 출시 `network` 문구를 예전 것으로 | kolbi_core c 2개 |
| 서버 문장 거르기를 뺌 | kolbi_core c 2개 |
| 개발 빌드도 출시 문구를 씀 | kolbi_core d |
| Apple 안내를 예전 문구로 | 문구 시험 |

화면 사진(plan §E): 시뮬레이터에서 로그인 뒤 계정·탈퇴 화면까지 누르며 가려면 연습 서버와 화면 조작 도구(`integration_test` 등 새 의존성)가 필요해 찍지 않았다. 대신 시험 환경에서 앱의 실제 글꼴(Pretendard, MaterialIcons)을 불러 390×844 화면을 그렸다. 시험 파일 `/private/tmp/claude-501/s/646338418165/scratchpad/p3b/shots/shots_test.dart`(저장소에 넣지 않음), 사진 `/private/tmp/claude-501/s/646338418165/scratchpad/p3b/shots/login-1x.png`, `login-2x.png`, `account-1x.png`, `account-2x.png`, `withdraw-1x.png`, `withdraw-2x.png`. 사진은 개발 조건이라 로그인 화면에 시험 사용자 버튼이 보이고, 탈퇴 사진은 첫 화면만 담았다. 기기 사진이 필요하면: 연습 서버(plan §A.1, 8787이 아닌 포트)를 띄우고 `flutter run -d <시뮬레이터> --dart-define=CALLMATE_SERVER_URL=http://127.0.0.1:<포트> --dart-define=KOLBI_FAKE_LOGIN=true`로 연 뒤, [시험 사용자 A] → 동의 → 이름 → 내 정보 → 계정 → 탈퇴하기 순서로 누르며 `xcrun simctl io <기기> screenshot <파일>`로 찍고, 글자 2배는 `xcrun simctl ui <기기> content_size accessibility-extra-extra-extra-large`로 바꿔 다시 찍는다.

남는 위험:

- 출시 빌드에도 개발 문구(`_devText`)는 바이너리에 남는다. `ApiException.releaseText`가 시험에서 바꿀 수 있는 값이라 상수로 지워지지 않는다. 보이는 길은 출시 문구뿐이다.
- 업데이트 안내 화면은 `CALLMATE_SERVER_URL` 하나로만 정한다. 서버가 오래된 앱을 거부하는 길(최소 판)은 이 PR에 없다.
- 시뮬레이터·실기기에서 출시 빌드를 직접 열어 본 확인은 하지 않았다.

확인 명령과 결과:

- `flutter test`(app): `+1049: All tests passed!`
- `flutter analyze`(app): `1 issue found`(원래 있던 `test/support/fakes.dart:74`)
- `dart test`(kolbi_core): `+681: All tests passed!`, `dart analyze`: `No issues found!`
- `flutter test`(kolbi_ui): `+131: All tests passed!`, `flutter analyze`: `No issues found!`

### PR③b 독립 검토 반영

독립 검토 결과는 Must 0, Should 1, Nit 6이에요. 커밋 0af25a5 위에 커밋을 하나 더 얹었어요.

- S1(반영): `CALLMATE_API_TOKEN` 기본값을 상수식 `_buildApiToken`으로 바꿨어요(`kReleaseMode && !devSettingsDefine`이면 `''`). 이제 컴파일러가 이 문자열을 지워요.
  - 고치기 전에도 release apk에서 찾은 횟수가 0이었어요. TFA가 `BuildMode.release`를 접어 없앴기 때문이에요. 그래서 이번 수정은 TFA에 기대지 않으려는 보강이에요.
  - 고친 뒤 결과
    - release apk에 `--dart-define=CALLMATE_API_TOKEN=kolbi-token-probe-123`: 세 ABI 모두 0
    - 대조군(release + `KOLBI_DEV_SETTINGS=true`): 세 ABI 모두 1. 찾기 방법이 제대로 잡아낸다는 확인이에요.
    - debug의 `kernel_blob`: 1
  - 같은 release apk 결과
    - `kolbi-fake-login`: 0
    - `10.0.2.2:8787`: 0
    - `127.0.0.1:8787`: 0
  - 다른 개발용 define 점검
    - `KOLBI_FAKE_LOGIN`, `KOLBI_FAKE_CONNECTIONS`, `KOLBI_DEV_SETTINGS`: bool이라 문자열이 남지 않아요. 앞의 둘은 `kReleaseMode`로 막혀요.
    - `KOLBI_GMAIL_ENABLED`, `KOLBI_OUTLOOK_ENABLED`: bool이라 문자열이 남지 않아요.
    - `KOLBI_MS_*`, `KOLBI_GOOGLE_*`, `KOLBI_KAKAO_NATIVE_APP_KEY`: 출시 설정값이라 바이너리에 들어가는 게 맞아요.
- Nit1(반영): 출시 빌드에서 서버 문장을 그대로 보일 때 아래 경우도 일반 문구로 바꿔요.
  - 거르는 것: 점으로 이은 숫자 주소(`\d+\.\d+\.\d+`), 포트(`:\d{2,5}`), `/`, 전화번호 형태(숫자·공백·`-` 8자 이상)
  - 영문 약어는 허용 목록(`AI`, 단어 단위)에 든 것만 빼고 검사해요.
- Nit2(반영): `authHttpClientProvider`의 `NoServerClient` 분기를 시험으로 덮었어요. 실제 provider를 쓰고, 요청하면 `ClientException`이 나는지 봐요.
- Nit3(기록): `KOLBI_DEV_SETTINGS`를 켠 출시 빌드는 개발 설정 화면만 보여요. 로그인은 여전히 계정 방식(accounts)만 써요. static 토큰 방식으로 돌아가지 않아요.
- Nit4(고침): 전에는 starting(로그인 시작 전) 순간의 요청에 static 토큰 헤더가 실릴 수 있었어요.
  - 이제 출시 빌드에서는 `apiClientProvider`가 처음부터 계정용 클라이언트를 만들어요. 그래서 개발 토큰이 실리지 않아요.
  - debug에서 starting 동안 static 헤더가 실리는 동작은 그대로예요. 개발 서버용이라 남겨 뒀어요.
- Nit5(반영): `plan_card_screen.dart`의 `invalid_phone`·`blocked_number` 문장도 `userMessage`(`apiErrorText`)를 거쳐요.
- Nit6(넘김): `phone_verification_required`일 때 보일 [번호 확인하기] 버튼은 PR④에서 만들어요.

시험과 결과
- 새 시험
  - kolbi_core 2개: 주소·포트·경로·전화번호 거르기, `AI` 허용
  - app 3개: Nit2, Nit4, Nit5
- 기존 시험의 기대값은 바꾸지 않았어요.
- 시험 수: app +1052, kolbi_core +683, kolbi_ui +131. 모두 통과했어요.
- analyze
  - app: 원래 있던 1건만 남아요(`test/support/fakes.dart:74`).
  - kolbi_core: 문제 없음.
- RED 기록: `/private/tmp/claude-501/s/646338418165/scratchpad/p3b/review/`
  - `red-core-nit1.txt`, `red-app.txt`, `red-plan.txt`, `red-token-artifact.txt`
  - 고친 뒤 결과: `apk-pair-after.txt`
- 일부러 깨 보기(`/private/tmp/claude-501/s/646338418165/scratchpad/p3b/review/mutations.txt`): 7개 중 6개는 시험이 잡아냈어요.
  - 잡아낸 것: Nit4 되돌리기, Nit5 되돌리기, Nit2 분기 없애기, Nit1 패턴 전부 빼기, 전화번호 패턴만 빼기, `AI` 허용 목록 비우기
  - 살아남은 것: 허용 목록에서 단어 경계(`\b`)만 빼기. 긴 영문 단어 안에서 `AI`만 지워도 남은 영문 글자 때문에 결국 걸러져요. 그래서 결과가 달라지지 않는 같은 꼴 변형으로 보고 그대로 뒀어요.

### PR④ 휴대폰 번호(M7)

브랜치 `feat/SPEC-AUTH-001-phone`(origin/main `ac263a3`에서 시작). spec·plan·acceptance 본문은 고치지 않았다. 새 의존성은 없다.

#### 만든 것

서버:

- 문자 포트 `PhoneCodeSender`(`server/src/auth/phone/phoneCodeSender.ts`)와 어댑터 두 개. `FakePhoneCodeSender`는 아무것도 보내지 않고 인증번호가 늘 `000000`이다. `SolapiCodeSender`는 업체 계약 전이라 실제 업체에 대 본 적이 없다(`@MX:NOTE`). 세 설정(`SOLAPI_API_KEY`, `SOLAPI_API_SECRET`, `SMS_FROM_NUMBER`)이 다 있을 때만 켜진다.
- 설정(`config.ts`): `FAKE_SMS`는 연습 전화에서만, 업체 설정과 함께는 거절한다. 업체 설정이 일부만 있으면 빠진 이름을 대고 시작하지 않는다. "`accounts`에서는 실제 전화를 못 쓴다"는 거절을 없애고, 대신 `accounts` + 실제 전화인데 문자 업체가 없으면 시작하지 않는다(번호를 확인할 길이 없어 전화를 걸 수 없기 때문). "`kat`이면 `API_TOKEN` 필수"는 `static`에만 남겼다(design §11 표 ④).
- 번호 확인(`phoneVerification.ts`): 010만, E.164로 저장, `010-****-1234`로 보임. 6자리 `randomInt`, 서버 비밀을 넣은 HMAC으로 저장, 3분, 5회. 한도는 번호당 하루 5통·1분 1통, 계정당 하루 5통, IP당 하루 100통, 전체 하루 500통이고 넘으면 429와 `Retry-After`, 발송 0. 횟수는 `usage` 표의 `sms` 종류로 세고(번호·IP는 익명 값), 전체의 80%에서 로그 경고를 한 번 남긴다. 보내지 못하면 인증번호를 지우고 502 `sms_failed`. 로그에는 번호·인증번호를 남기지 않는다.
- 저장(`phones`, `phone_codes` 표, 스키마 4). 확인은 한 트랜잭션에서 같은 번호를 가진 다른 계정의 줄을 지우고 이 계정의 줄을 쓴다(앞 계정만 미확인, 기록은 옮기지 않음). 계정이 지워지면 두 표의 줄도 지워진다.
- 경로 `POST /v1/account/phone/start`, `/phone/verify`: 문자 발송기가 있을 때만 생긴다. 동의가 필요하고, IP 분당 한도와 `no-store`를 둔다. 계정 응답에 `phoneVerification`, 가린 `phone`, `next`의 `phone`(동의 다음, 확인된 번호가 없을 때만)이 들어간다.
- 전화 막기(`CallService`): `accounts` + 실제 전화에서만(`requirePhone`) 확인된 번호가 없으면 바로 걸기·자동 시작·예약·실행의 통화가 모두 403 `phone_verification_required`이고 전화사 호출 0이다. 판단은 다른 한도와 같이 동기다. 회신 번호가 확인된 번호와 다르면 400 `callback_not_verified`. 예약 시각에 번호 확인이 풀려 있으면 걸지 않고 "휴대폰 번호 확인이 풀려 정한 시각에 걸지 못했어요. 번호를 다시 확인해 주세요"로 실패시킨다. 확인된 번호의 통화는 번호의 익명 값에도 세어 같은 번호를 여러 계정이 차례로 확인해도 하루 10통이다(AC-012 h).
- `server/.env.example`에 네 설정을 적었다.

앱:

- `AuthStage.phone`과 `/phone` 화면(`app/lib/features/account/presentation/phone_screen.dart`). `next`에 `phone`이 있고 계정의 `phoneVerification`이 참일 때만 동의 다음에 나온다. [나중에 할게요]는 이번 실행 동안 그 계정의 번호 단계를 건너뛴다.
- 번호 칸, [인증번호 받기], 한 칸짜리 인증번호 칸(`AutofillHints.oneTimeCode`, 숫자 6자리), 남은 시간. 화면 읽기에는 남은 시간을 30초 단위로만 알린다. 제목은 머리글이다.
- 계정 화면: `phoneVerification`이 참일 때만 번호 줄(가린 번호 또는 "확인하지 않았어요")과 [번호 바꾸기]/[번호 확인하기]. 나중 확인은 탭 위에 열리는 `/verify-phone`(`RouteNames.phone`)이고, 확인하면 닫히고 가린 번호가 보인다.
- ③b Nit6: `phone_verification_required`의 문구("전화를 걸려면 휴대폰 번호를 먼저 확인해 주세요.")는 두 빌드에서 같다. 대화에서 이 문구 아래에 [번호 확인하기]가 붙고(`app/lib/shell/phone_check.dart`), 계획 카드의 알림 줄에도 [번호 확인하기]가 붙는다.
- 회신 번호: `phoneVerification`이 참인 서버에는 설정에 적어 둔 회신 번호를 보내지 않는다(확인된 번호와 다르면 400이 되기 때문).
- kolbi_core: `AccountView.phone`, `AuthClient.startPhone`, `verifyPhone`, `callback_not_verified` 문구.

#### 내가 정한 것(SPEC에 이름이 없음)

- 오류 코드: `phone_verification_required`(403), `callback_not_verified`(400), `invalid_phone`·`code_expired`·`code_mismatch`(400), `sms_failed`(502), `too_many_requests`(429). 시도 5회를 넘긴 인증번호와 없는 인증번호도 `code_expired`로 답한다.
- 시작 거절 하나를 더했다: `accounts` + 실제 전화인데 문자 업체 설정이 없음.
- 문자 업체 어댑터는 spec OD-2가 단가를 든 솔라피(Solapi)로 만들었다. 업체는 아직 계약 전(plan 47행)이라, 다른 업체로 정하면 어댑터 하나만 바꾸면 된다.

#### 수락 기준

| 기준 | 상태 | 근거 |
|---|---|---|
| AC-012 h | 통과 | `server/src/services/phoneGate.test.ts`: A와 B가 차례로 같은 번호를 확인해도 둘이 합쳐 10통, 11번째는 누구든 429, 지워도 그대로. 다른 번호는 따로 셈 |
| AC-015 a~d | 통과 | `server/src/accountsPhone.test.ts`: 3분 1초 뒤 실패, 5번 틀린 뒤 맞는 번호 실패(4번은 통과), 새 인증번호면 앞 것은 안 됨, B가 A의 번호를 확인하면 A 미확인·A의 기록 그대로·B에게 0, 1분 1통·하루 5통 넘으면 429와 발송 0 |
| AC-016 a~d | 통과 | `phoneGate.test.ts`: 네 경로 모두 `phone_verification_required`와 전화사 호출 0, 승인 때 다시 확인, 회신 번호 400과 연습 서버는 받음, 예약 뒤 확인이 풀리면 이유와 함께 실패, 연습·`static`은 막지 않음 |
| AC-021 g, h(번호) | 통과 | `app/test/account_test.dart` 그룹 'PR④': 번호 확인이 없는 서버는 단계·번호 줄 0, 있는 서버는 동의 다음에 번호 확인과 [나중에 할게요] |
| AC-021 c, d(번호 화면) | 통과 | 같은 그룹: 320×568·글자 2배에서 넘침 0, 머리글, 48 누름 크기, 버튼 이름 |
| AC-022(번호 줄) | 통과 | 같은 그룹: 계정 화면에서 나중에 확인하고 돌아오면 가린 번호 |
| AC-025 a(번호) | 통과 | `accountsPhone.test.ts`: 보내기·틀림·실패·확인·80% 경고를 돌린 로그에 번호(여러 꼴)와 인증번호 0 |
| AC-025 d | 통과 | `accountsPhone.test.ts`: 계정당 5통, IP당 100통(다른 IP는 됨), 전체 500통, 탈퇴하고 다시 가입해도 그 번호와 계정의 오늘 횟수가 이어짐 |

#### 새 시험

- 서버: `src/accountsPhone.test.ts`(17개), `src/services/phoneGate.test.ts`(9개), `src/store/sqlite/phones.test.ts`(3개, 스키마 4와 저장), `src/auth/phone/phoneCodeSender.test.ts`(3개, 가짜 fetch로 서명·본문), `src/config.phone.test.ts`(8개).
- kolbi_core: `auth_session_test.dart` 그룹 'PR④'(2개), `api_error_text_test.dart`(1개).
- 앱: `account_test.dart` 그룹 'PR④'(9개).

#### 바뀐 기존 시험의 기대

- `server/src/config.test.ts`: `["real calls", …, "AUTH_MODE"]` 줄을 `["real calls without a text-message sender", …, "SOLAPI_API_KEY"]`로 바꿨다. plan §A.0 ④에서 그 거절을 없애기 때문이다.
- `server/src/store/sqlite/withdrawal.test.ts`: "스키마 버전은 3" 시험을 지우고(버전 4 시험은 `phones.test.ts`로 옮김), v2 이전 시험이 새 표도 지우고 `SCHEMA_VERSION`을 기대하게 했다.
- `server/src/store/sqlite/database.test.ts`: v1 이전 시험이 새 표도 지우게 했다.

#### 일부러 고장 내 본 것(모두 되돌림)

결과는 터미널에서 확인했고 파일로 남기지 않았다. 고장 낸 뒤 해당 시험 묶음이 실패했는지를 봤다.

- 서버(23개, 모두 잡음): 번호당·계정당·IP당·전체 한도 각각, 1분 한도, 보내지 못한 인증번호를 남김, 3분 확인 빼기, 5회 확인 빼기, 새 인증번호가 앞 것을 덮지 않음, 80% 경고에 번호 넣기, 같은 번호의 앞 계정 줄을 지우지 않음, 번호로 통화 세기 빼기, 전화 막기 빼기, 회신 번호 확인 빼기, 연습 서버도 막기, `next`에 늘 `phone`, `FAKE_SMS`+실제 전화 거절 빼기, 실제 전화의 문자 업체 필수 빼기, 업체 서명에서 salt 빼기, 번호 경로를 동의 전에 열기. 처음에는 `FAKE_SMS`+실제 전화와 문자 업체 필수의 두 고장이 살아남아 `config.phone.test.ts`의 거절 줄을 문구까지 보게 고친 뒤 다시 잡았다.
- kolbi_core(4개, 모두 잡음): `phone` 안 읽기, 번호·인증번호 필드 이름, `callback_not_verified` 문구.
- 앱(12개, 모두 잡음): 번호 단계 빼기, [나중에 할게요]가 아무것도 안 함, 남은 시간을 매초 읽기, 자동 채우기 빼기, 확인 뒤 닫지 않음, 오류 문구, 번호 줄을 늘 보임, 대화의 [번호 확인하기] 빼기, 회신 번호를 보냄, 알림 줄의 [번호 확인하기] 빼기, 번호 단계 주소 막기 빼기, 머리글 빼기.

#### 연습 서버로 돌려 본 것

`env -i … CALL_PROVIDER=simulated PORT=18793 HOST=127.0.0.1 DATA_FILE=<scratchpad>/tasks.json AUTH_MODE=accounts FAKE_LOGIN=true FAKE_SMS=true`로 띄우고 `curl`로 확인했다(8787과 `server/data`는 건드리지 않음).

- 로그인 응답: `next` `["consent","phone","name"]`, `phoneVerification` 참.
- 동의 200 → 보내기 200(`expiresAt`) → `111111` 400 `code_mismatch` → `000000` 확인, `phone` `010-****-5678`, `next` `["name"]` → 1분 안에 다시 보내기 429.
- 시작 로그에 `FAKE_SMS` 경고와 `phoneCodes: "fake"`. 로그에 번호 0(경고 문장의 `000000`만 있음).

#### 확인 명령과 결과

| 명령 | 결과 |
|---|---|
| `server`: `npx tsc --noEmit -p .` | 종료 0 |
| `server`: `npx vitest run` | 151 파일, 2907개 통과 |
| `packages/kolbi_core`: `dart test` / `dart analyze` | 686개 통과 / 문제 없음 |
| `packages/kolbi_ui`: `flutter test` / `flutter analyze` | 131개 통과 / 문제 없음 |
| `app`: `flutter test` / `flutter analyze` | 1061개 통과 / 1개(전부터 있던 `test/support/fakes.dart:74` info) |

#### 남은 위험

- Solapi 어댑터는 실제 업체에 대 보지 않았다. 요청 꼴과 서명은 업체 문서를 보고 짠 것이라, 계약 뒤 소유자가 실제 문자 한 통으로 확인해야 한다.
- [나중에 할게요]는 앱을 다시 켜면 다시 묻는다(기기에 남기지 않음).
- 번호를 확인한 계정이라도 회신 번호를 따로 넣는 길이 없다. 확인된 번호를 회신 번호로 자동으로 쓰지는 않는다(설정의 회신 번호는 그런 서버에 보내지 않음).
- 설정 화면의 회신 번호 칸은 그대로 있다. 번호 확인 서버에서는 그 값을 쓰지 않는다는 안내가 아직 없다.

### PR④ 독립 검토 반영

같은 브랜치(`feat/SPEC-AUTH-001-phone`)에 커밋 하나로 더했다. spec·plan·acceptance 본문은 고치지 않았다. 새 의존성은 없다. 검토자의 재현 시험(앱 "REVIEW PROBE" 두 개, 서버 `reviewProbe.test.ts`)은 저장소의 시험으로 옮겨 넣었다.

#### 결정 기록(소유자, 2026-12-26)

- 회신 번호 = "확인된 번호로 자동". 실제 전화 서버(`requirePhone`)는 앱이 회신 번호를 보내지 않으면 그 계정의 확인된 번호를 회신 번호로 쓴다(채우는 때는 아래 "재검토 반영" S-B). 앱이 다른 번호를 보내면 지금처럼 400 `callback_not_verified`. 앱은 실제 전화 서버이면서 번호를 확인하는 서버에는 설정의 회신 번호를 보내지 않고, 설정의 회신 번호 칸에 "확인한 휴대폰 번호를 회신 번호로 써요. 여기 적은 번호는 보내지 않아요."를 보인다. 연습 서버(`requirePhone` 아님)는 `FAKE_SMS`로 번호를 확인하더라도 design §8대로 입력한 회신 번호를 그대로 받고, 아무것도 채우지 않는다. 앱도 연습 서버에는 입력한 번호를 보낸다(검토 Nit4는 재검토 반영 S-A에서 정리됨).
- [나중에 할게요] = "계정별로 기억". 기기의 `auth.phoneLater.<계정>`에 남겨 앱을 다시 켜도 묻지 않는다. 그 계정으로 다시 로그인하면 지우고 다시 묻는다. 지우는 로그아웃과 탈퇴 때도 지운다. 실제 전화가 `phone_verification_required`로 막히면 [번호 확인하기]로 다시 안내한다(대화, 계획 카드, 실행 카드).

#### 고친 것

| 항목 | 고친 것 |
|---|---|
| M1 | 회신 번호 판단을 `app/lib/shell/phone_check.dart`의 `callbackNumberToSend(ref, settings)` 한 곳으로 모았다. 대화 확인 카드의 [지금 걸기]와 [예약하기], 대화 카운트다운, 새 전화 화면, 계획 카드가 모두 이것을 쓴다 |
| S1 | `phones`에 `verified_by`(`fake` 또는 업체 이름)를 두었다(스키마 4 안에서). 실제 인증번호를 보내는 서버는 `fake`로 확인한 줄을 확인된 번호로 치지 않는다(전화 막기, 계정 응답, `next` 모두). `FAKE_SMS`도 `FAKE_LOGIN`처럼 운영(`NODE_ENV=production`), 루프백이 아닌 `HOST`, `PUBLIC_BASE_URL`이면 시작하지 않는다 |
| S2 | 솔라피 발송이 `limitedFetch.ts`의 `fetchStatus`를 쓴다. 10초(`SOLAPI_TIMEOUT_MS`) 제한과 abort, `redirect: "error"`. 시간이 넘으면 보내기 실패라 502 `sms_failed` |
| S5 | `phoneTool.ts`가 `phone_verification_required`를 `tool_failed`로 바꾸지 않고 실행 실패 코드로 그대로 넘긴다. 앱 실행 카드는 이 코드면 [번호 확인하기]를 붙인다 |
| 회신 번호(소유자 결정) | `CallService.create`가 `requirePhone`에서 회신 번호가 없으면 확인된 번호로 채운다. 실행(`phone.call`)의 통화도 같은 길이다 |
| [나중에](소유자 결정) | `AuthController`의 메모리 집합을 없애고 계정별 기기 키로 바꿨다 |
| Nit1 | 솔라피 설정이 일부만 있을 때 "The text-message sender also needs …"라고 말한다(로그인 제공자 문구가 아님) |
| Nit2 | 보내기가 실패하면 자기가 쓴 인증번호(같은 `code_hash`)만 지운다. 그 사이에 새로 보낸 인증번호는 남는다 |
| Nit3 | 확인에 성공하면 `confirm()`의 같은 트랜잭션에서 그 계정의 `phone_codes` 줄을 지운다. 이미 그렇게 되어 있었고, 시험을 더해 고정했다 |
| Nit5 | `withdrawal.test.ts`의 describe 이름을 "the withdrawal tables of schema version 3, under the later versions"로 바꿨다 |

#### RED → GREEN

실패 출력은 `/private/tmp/claude-501/s/646338418165/scratchpad/p4/review-fix/`(red-server.txt, red-gate.txt, red-app.txt)에, 통과 출력은 같은 곳(green-server.txt, green-app.txt)에 있다.

- 서버(고치기 전 실패 9개): S5 1개(`tool_failed`가 옴), S2 1개(5초 시간 초과), `FAKE_SMS` 거절 3개("it started"), Nit1 1개(로그인 제공자 문구), S1 1개(가짜로 확인한 번호가 업체 서버에서도 확인된 번호), Nit2 1개(뒤에 보낸 인증번호가 400), 회신 번호 자동 1개(`undefined`). Nit3 시험은 고치기 전에도 통과했다(위 표).
- 앱(고치기 전 실패 9개): 번호 확인 서버에 회신 번호를 보냄 4개(확인 카드 [지금 걸기]·[예약하기], 카운트다운, 새 전화 화면. 계획 카드는 이미 통과), 실행 카드의 [번호 확인하기] 1개, [나중에] 3개(다시 켜면 키 없음, 다시 로그인해도 묻지 않음, 지운 뒤 다시 [나중에]를 못 누름), 설정 안내 1개. 검토자의 앱 재현 시험 2(대화 시작 실패의 [번호 확인하기])는 고치기 전에도 통과했다. 대화가 같은 문구를 `AssistantSaid`로 남기기 때문이다. 시험으로는 남겼다.

#### 새 시험

- 서버: `phoneTool.test.ts` 1개, `phoneCodeSender.test.ts` 1개, `config.phone.test.ts` 4개, `accountsPhone.test.ts` 그룹 'PR④ review' 3개, `phoneGate.test.ts` 1개, `phones.test.ts` 1개.
- 앱: `account_test.dart` 그룹 'PR④' 안에 M1 그룹(다섯 경로마다 번호 확인 서버와 다른 서버 2개씩, 대화 시작 실패 1개), 실행 카드 1개, [나중에] 그룹 4개, 설정 안내 2개. 모두 18개.

#### 바뀐 기존 시험의 기대

- `server/src/services/phoneGate.test.ts`: "회신 번호가 없으면 받음(`undefined`)"을 빼고, 그 자리를 소유자 결정의 새 시험(확인된 번호로 채움, 실행 통화도)으로 옮겼다. 연습 서버 시험은 "채우지 않음"을 더 본다.
- `server/src/store/sqlite/phones.test.ts`: `phones`의 열에 `verified_by`가 더해지고, `confirm`·`verifiedNumber`가 새 인자를 받는다.
- `server/src/store/sqlite/withdrawal.test.ts`: describe 이름만 바꿨다(Nit5).

#### 일부러 고장 내 본 것(모두 되돌림)

출력은 `/private/tmp/claude-501/s/646338418165/scratchpad/p4/review-fix/mut-server.txt`, `mut-app.txt`.

- 서버(13개, 모두 잡음): 솔라피 시간 제한을 1000배, `FAKE_SMS`의 운영·`HOST`·`PUBLIC_BASE_URL` 거절 각각 빼기, Nit1 문구 되돌리기, S5 그대로 넘기기 빼기, 회신 번호 채우기 빼기, 연습 서버에서도 채우기, `vendorOnly`를 늘 거짓, 저장소의 `fake` 거르기 빼기, Nit2의 해시 조건 빼기(서비스·저장소 각각), 확인 때 인증번호 지우기 빼기.
- 앱(14개 중 13개 잡음): 번호 확인 서버에도 회신 번호 보내기, 다른 서버에도 안 보내기, 카운트다운·새 전화 화면·확인 카드 [예약하기]·[지금 걸기]·계획 카드를 각각 옛 규칙으로, 실행 카드 버튼 빼기, [나중에] 저장 빼기, 다시 로그인 때 지우기 빼기, 지우는 로그아웃·탈퇴 때 지우기 빼기, 설정 안내 문구 되돌리기, 설정 안내 조건 뒤집기. 살아남은 하나(`phoneVerification == true`를 `!= false`로)는 시험이 다루는 상태(번호 확인 서버, 확인 없는 서버)에서 결과가 같은 고장이다.

#### 연습 서버로 돌려 본 것

`env -i … CALL_PROVIDER=simulated PORT=18794 HOST=127.0.0.1 DATA_FILE=<scratchpad>/tasks.json AUTH_MODE=accounts FAKE_LOGIN=true FAKE_SMS=true`(8787과 `server/data`는 건드리지 않음): 동의 200 → 보내기 200 → `000000` 확인에 `010-****-5678`, `next` `["name"]`. 멈춘 뒤 DB를 읽기 전용으로 열어 `phones.verified_by`가 `fake`, `phone_codes`가 0줄임을 봤다. 로그에 `5678` 0번. `HOST=0.0.0.0`으로는 시작하지 않았다(종료 1).

#### 확인 명령과 결과

| 명령 | 결과 |
|---|---|
| `server`: `npx tsc --noEmit -p .` | 종료 0 |
| `server`: `npx vitest run` | 151 파일, 2918개 통과 |
| `packages/kolbi_core`: `dart test` / `dart analyze` | 686개 통과 / 문제 없음 |
| `packages/kolbi_ui`: `flutter test` / `flutter analyze` | 131개 통과 / 문제 없음 |
| `app`: `flutter test` / `flutter analyze` | 1079개 통과 / 1개(전부터 있던 `test/support/fakes.dart:74` info) |

#### 남은 위험

- `verified_by`를 스키마 4 안에서 더했다. 이 브랜치의 앞 커밋으로 이미 버전 4가 된 DB가 있으면 그 `phones` 표에는 열이 없어 번호 확인이 실패한다. main의 버전 4는 이 PR이 처음이라 운영 DB는 없지만, 소유자가 이 브랜치로 만든 연습 DB가 있다면 지우고 다시 만들어야 한다.
- (재검토에서 틀린 설명으로 지적됨, 아래 절에서 고침) 예약 전화의 회신 번호를 예약할 때 채운다고 적었으나, 예약 전화의 계획은 예약 시각에 `fireScheduled`에서 만들어진다.
- 솔라피 어댑터는 여전히 실제 업체에 대 보지 않았다.
- 앞 절 "남은 위험"의 [나중에 할게요]·회신 번호 자동·설정 안내 세 줄은 이 반영으로 정리됐다.

### PR④ 재검토 반영

재검토(`8451173` 대상) 결과 Must는 0건, Should는 2건이었다. 둘 다 소유자 결정 (1)과 어긋나는 것이라 고쳤고, Nit-B도 넣었다. 커밋 하나로 더했고, spec·plan·acceptance 본문은 고치지 않았다.

#### 고친 것

| 항목 | 고친 것 |
|---|---|
| S-A | 앱의 규칙이 `phoneVerification && 연습 서버가 아님`이 되었다(`confirmedNumberIsCallback`, `app/lib/shell/phone_check.dart`). `/v1/config`를 아직 모르면 실제 전화로 친다. 그러면 입력한 번호를 보내지 않으므로 400이 나지 않는다. 설정 안내 문구도 같은 조건이다. 그래서 `FAKE_SMS` 연습 서버의 통화도 입력한 회신 번호를 갖는다 |
| S-B | 자동으로 쓰는 회신 번호를 과제에 저장하지 않는다. `requirePhone`일 때만 채우고, 채우는 곳은 세 군데다. (1) 바로 만드는 과제의 계획 입력(`create`). (2) 예약 시각의 계획 입력(`fireScheduled`의 `inputOf`). (3) `startCall`에서 한도 확인을 지난 직전에 그때 확인된 번호. 대조(`phoneProblem`)는 사용자가 직접 보낸 번호만 한다. 그래서 번호를 바꾼 뒤에도 예약 전화와 승인 대기 계획은 새 번호로 걸린다. 확인이 풀렸으면 지금처럼 `phone_verification_required`로 막힌다(기존 AC-016 a, c 시험) |
| Nit-B | DB를 열 때 `phones`가 있는데 `verified_by` 열이 없으면 "…phones table is from an early test build (no verified_by); delete this practice database and start again"로 시작을 거절한다 |

#### RED → GREEN

출력은 `/private/tmp/claude-501/s/646338418165/scratchpad/p4/review-fix2/`에 있다. 서버는 `8451173`의 `callService.ts`로 돌린 red-server.txt와 green-server.txt, 앱은 red-app.txt와 green-app.txt다.

- 서버(고치기 전 실패 3개): 자동 번호를 저장함(`create`가 돌려준 `callbackNumber`가 `undefined`가 아님), 승인 대기 계획을 번호 바꾼 뒤 승인하면 400 `callback_not_verified`, 예약을 번호 바꾼 뒤 시각에 `blocked`. 검토자 재현 시험(`reviewProbe2.test.ts`)의 두 경우를 그대로 담았다.
- 앱(고치기 전 실패 6개): 다섯 경로 모두 "연습 서버+번호 확인에는 입력한 번호를 보냄"이 실패했다(빠져 있었음). 설정 안내도 연습 서버에서 확인된 번호 문구를 보였다.

#### 새 시험과 바뀐 기대

- 서버 `phoneGate.test.ts`:
  - 앞 커밋의 "회신 번호 없이 만들면 확인된 번호가 저장됨"을 다음 다섯 개로 바꿨다. (1) 저장하지 않고 계획과 통화가 확인된 번호를 받음. (2) 승인 대기 중 번호를 바꾸면 새 번호로 걸림. (3) 예약 중 번호를 바꾸면 시각에 새 계획과 새 번호로 걸림. (4) 실행 통화가 확인된 번호를 말함. (5) 사용자가 보낸 옛 번호는 번호를 바꾼 뒤 400.
  - 연습 서버 시험은 통화 때도 회신 번호가 없음을 본다.
  - `Dialer`는 걸 때 과제의 회신 번호를 기록한다.
- 서버 `phones.test.ts`: Nit-B 1개.
- 앱 `account_test.dart`:
  - M1 그룹의 두 갈래를 "실제 전화+번호 확인(빼기)"과 "연습 서버+번호 확인(보내기)"으로 바꿨다. 앞 커밋에서는 "번호 확인 서버"와 "번호 확인이 없는 서버"였다.
  - 설정 안내 시험은 실제 전화와 연습 두 갈래로 바꿨다.
  - PR④ 앞 커밋의 계획 카드 시험(`AC-016 b, design §9.5 …`)은 `/v1/config`가 `realCalls: true`라고 답하게 바꿨다. 연습 서버에는 이제 입력한 번호를 보내기 때문이다.

#### 일부러 고장 내 본 것(모두 되돌림, 7개 모두 잡음)

출력은 같은 폴더의 mut-server.txt와 mut-app.txt다.

- `startCall`에서 채우지 않기, 예약 시각의 계획 입력에 채우지 않기, 바로 만드는 계획 입력에 채우지 않기, 연습 서버에서도 채우기, Nit-B 거절 빼기.
- 앱 규칙에서 연습 서버 조건 빼기, 설정 안내에서 연습 서버 조건 빼기.

#### 확인 명령과 결과

| 명령 | 결과 |
|---|---|
| `server`: `npx tsc --noEmit -p .` | 종료 0 |
| `server`: `npx vitest run` | 151 파일, 2923개 통과 |
| `packages/kolbi_core`: `dart test` / `dart analyze` | 686개 통과 / 문제 없음 |
| `packages/kolbi_ui`: `flutter test` / `flutter analyze` | 131개 통과 / 문제 없음 |
| `app`: `flutter test` / `flutter analyze` | 1080개 통과 / 1개(전부터 있던 `test/support/fakes.dart:74` info) |

#### 남은 위험

- 통화를 건 뒤에는 그때 말한 번호가 과제에 남는다. 걸 때 확인한 번호이므로 그 뒤로는 대조하지 않는다.
- 앱이 `/v1/config`를 아직 읽지 못한 짧은 동안에는 연습 서버에서도 입력한 회신 번호를 보내지 않는다(안전한 쪽).
- 솔라피 어댑터는 여전히 실제 업체로 확인하지 않았다.

## §E.3 Run-phase Audit-Ready Signal

- PR①(M1): 구현과 시험을 마침. 독립 검토에서 병합해도 됨(Must 0). 지적한 빈틈을 메움.
- PR②a(M2): 구현과 시험을 마침. 독립 검토에서 병합해도 됨(Must 0). 지적을 반영함.
- PR②b(M3): 구현과 시험을 마침. 독립 검토에서 병합해도 됨(Must 0). 지적을 반영함.
- PR②c(M4): 구현과 시험을 마침. 독립 검토(Must 0)의 Should·Nit을 반영함. S-3은 소유자 결정과 SPEC 0.2.2대로 반영함.
- PR③a(M5, M6 화면): 구현과 시험을 마침. 독립 검토 네 차례(Must 3 → 1 → 1 → 0)의 지적을 모두 반영함. 마지막 재검토에서 병합해도 됨(Must 0, Should 0). 첨부 읽기 동의는 소유자 결정(2026-12-26)으로 계정별로 바꿈.
- PR③b(M6 출시 빌드·문구): 구현과 시험을 마침. 독립 검토(Must 0, Should 1, Nit 6)를 반영함. Nit6은 PR④로 넘김.
- PR④(M7 휴대폰 번호): 구현과 시험을 마침. ③b Nit6([번호 확인하기])을 반영함. 독립 검토(M1, S1, S2, S5, Nit1~5)와 소유자 결정 두 가지(회신 번호 자동, [나중에] 계정별 기억, 2026-12-26)를 반영함. 재검토(Must 0, Should 2)의 S-A, S-B와 Nit-B를 반영함.

## §G Sync 기록(2026-12-26)

브랜치 `feat/SPEC-AUTH-001-sync`(origin/main `1d29e70`에서 만듦)에 문서만 고친 커밋 셋을 더했다. `d86f21a`는 제품 문서·README·`.moai/project`·에픽·이 절, `c308fc4`는 SPEC 본문 0.2.3(아래 "SPEC 본문 0.2.3 반영"), `a8673cc`는 `server/.env.example` 주석이다. spec 머리말의 `status`는 sync 감사 뒤에 바꿨다(아래 "sync 감사 1차와 완료"). 문서에 적은 사실은 `1d29e70`의 코드에서 확인했다.

| 문서 | 고친 것 |
|---|---|
| `.moai/project/codemaps/entry-points.md` | 기동 추가분(계정 저장소·인증 조립·탈퇴 재개), `onRequest`의 `Authenticator`·공개 길·동의 전 길, 인증·계정·알림 길 7행, 빌드 정의 `KOLBI_*`, 출시 빌드, `main.dart`의 `startAuth`, 앱 라우트와 `AuthGate` |
| `.moai/project/codemaps/modules.md` | 서버 `auth/`·`identity`·`phone`·탈퇴·조립·길·`userQuota`·`store/sqlite` 표와 데이터베이스 표, 앱 `features/account` 표, `kolbi_core` 인증 표 |
| `.moai/project/codemaps/data-flow.md` | 「계정·로그인·탈퇴·번호 확인」 9단계, 기기 대화 기록 키 `chatHistory.<계정 ID>` |
| `.moai/project/codemaps/dependencies.md` | 서버 `jose`·`node:sqlite`, 앱 `flutter_secure_storage`·`kakao_flutter_sdk_user`·`sign_in_with_apple`, Google 로그인 위치, `xml` 7.1.0 → 7.0.1과 compileSdk 37 |
| `.moai/project/codemaps/overview.md` | 인증 요약(두 방식), "OAuth·JWT 없음" 문장을 구현에 맞게 |
| `.moai/project/structure.md` | 서버 파일 배치, 인증 방식, 길 표, 앱 라우트 표, 목표 방향 문장 |
| `.moai/project/tech.md` | 의존성 4개, Node 22.13·24.15, 계정 변수 표, `move-records`, 빌드 정의, 제약(저장소·번호 확인·로그), 표준 문장 |
| `.moai/specs/EPIC-KOLBI-APP/overview.md` | 상태 줄, §2 AUTH-001 행(implemented)·PUSH-001 행(다음 차례), §4 요약, §5 넘긴 일 |
| `README.md` | 「계정과 로그인」(변수 표, 제공자 알림, 기록 옮기기, 카카오 키, 연습), `API_TOKEN` 행, Node 판, 출시 빌드 안내. 실제 값은 적지 않음 |
| `docs/product/10_PRODUCT_PLAN.md` | F-ACCT-01·02·05·06 구현 상태, §4.1 Phase 0, OD-9 결정됨 |
| `docs/product/11_ARCHITECTURE.md` | §4.16 새 절, §4.2 `auth/` 줄, §6.1·§6.2(무작위 토큰, `via`), §8 S-1 고침과 S-13 |
| `docs/product/12_IMPLEMENTATION_PLAN.md` | §1 출시 1 행과 실행 순서 줄, §2.8a 새 절(1차 출시까지 남은 PUSH-001 → MSG-001 → SAFE-001 → REL-001 포함), §2.8, §4 R-19, §5 |

### SPEC 본문과 다른 곳(`d86f21a` 때 오케스트레이터에 보고, `c308fc4`에서 반영)

1. 2026-12-26 소유자 결정 셋이 spec 본문에 없다: 첨부 읽기 동의는 계정별(SRV-002 REQ-017·OD-8을 바꿈), 실제 전화 서버의 회신 번호는 확인된 번호로 자동(REQ-016과 design §8은 앱이 `callbackNumber`를 보내고 다르면 400으로 적음), [나중에 할게요]는 계정별로 기억.
2. 시작 거절 하나가 더해졌다(`accounts` + 실제 전화인데 문자 업체 설정 없음). spec·plan에 "accounts는 연습 전화만"으로 읽히는 문장이 남았는지 확인이 필요하다. `server/.env.example` 123행의 주석("For now accounts works with simulated calls only")은 코드와 맞지 않는다.
3. PR④에서 정한 오류 코드가 spec에 없다: `callback_not_verified`, `invalid_phone`, `code_expired`, `code_mismatch`, `sms_failed`, `too_many_requests`.
4. 문자 업체를 솔라피로 만들었으나 계약 전이고 실제로 보내 보지 않았다(plan 47행 "계약 전").
5. `phones.verified_by` 열을 스키마 4 안에서 더했다(새 판을 올리지 않음).
6. spec 머리말 `updated`가 2026-12-17이다.
7. 이름이 SPEC에 없는 설계 선택: 가짜 로그인의 연습 사용자, 실시간 연결 종료 이유 3가지, `accounts-run-evidence` 폴더.
8. Google 로그인 코드는 `features/account`가 아니라 `features/connections/calendar/google_calendar_adapter.dart`의 `PlatformGoogleSignIn`에 있다(`google_sign_in`을 한 곳에서만 쓰는 규칙).
9. 출시 빌드는 `/v1/auth/config`를 묻지 않고 서버를 늘 `accounts`로 본다.

### SPEC 본문 0.2.3 반영(2026-12-26, manager-spec)

위 1~9를 spec·design·plan·acceptance 본문에 반영했다(spec HISTORY 0.2.3). 사실은 `1d29e70`의 코드(`server/src/services/callService.ts`, `server/src/config.ts`, `server/src/auth/phone/`, `app/lib/shell/phone_check.dart`, `app/lib/shell/account_session.dart`)에서 다시 확인했다. 시험은 다시 돌리지 않았고, 근거 시험은 §E.2의 PR④·③a 절에 있다.

수락 기준의 뜻을 바꾼 곳:

- AC-002 g(새로, 넓힘. 처음에 e로 적어 기존 e와 겹쳤던 것을 sync 감사 S-2로 g로 옮김): PR④의 시작 거절(솔라피 설정 없음·일부만 있음, `FAKE_SMS`와 솔라피·운영·루프백이 아닌 `HOST`·`PUBLIC_BASE_URL`)을 기준에 올렸다. 구현에 있던 거절이 기준에 없었기 때문이다. 근거 `config.phone.test.ts`.
- AC-015 e(새로, 넓힘): PR④에서 정한 오류 코드를 기준에 올렸다. design §8 표와 맞춘다. 근거 `accountsPhone.test.ts`.
- AC-015 f(새로, 넓힘): 가짜 발송기로 확인한 번호를 실제 서버가 인정하지 않는 것(PR④ 검토 S1)을 기준에 올렸다. 근거 `accountsPhone.test.ts` 'PR④ review', `phones.test.ts`.
- AC-016 b(좁힘): 400에 코드 `callback_not_verified`를 적었다. 구현의 응답 그대로다.
- AC-016 e·f(새로, 넓힘): 회신 번호 자동(소유자 결정 2026-12-26)을 서버와 앱 쪽 기준으로 올렸다. 근거 `phoneGate.test.ts`, `app/test/account_test.dart` 그룹 'PR④'의 M1 그룹과 설정 안내 시험.
- AC-021 i(새로, 넓힘): [나중에 할게요] 계정별 기억(소유자 결정 2026-12-26). h는 그대로 두었다. 근거 `account_test.dart` 그룹 'PR④'의 [나중에] 그룹과 실행 카드 시험.
- AC-022 n(새로, 넓힘): 첨부 읽기 동의 계정별(소유자 결정 2026-12-26). 근거 `account_test.dart` 그룹 'attachment-read consent per account'.

본문만 바꾼 곳(수락 기준의 뜻은 그대로): spec §1.1·§1.3·REQ-002·015·016·021·022·§4 병합 시점·I-5, design §6 표·§7 표·§8·§9.3·§9.4·§12 표·§13(새 구현 메모), plan §A.0 ④ 행과 병합 문단·§A.3 설정 이름·§A.4 문자 업체 행. `server/.env.example`의 주석은 오케스트레이터가 따로 고친다.

### 확인

- 문서에 개인 정보(이메일, 사용자 폴더 경로)가 없는지 `git diff`를 grep으로 확인했다.
- 시험은 sync에서 다시 돌리지 않았다. 시험 수는 §E.2 PR④ 재검토 반영의 값이다.

### sync 감사 1차와 완료(2026-12-26)

sync 감사 1차는 PASS 87점이었다(Must 0, Should 5, Nit 7). 보고서는 `.moai/reports/sync-audit/SPEC-AUTH-001-sync-audit-1.md`다. 감사자는 서버 전체 시험(151파일 2,923개)·`tsc --noEmit`·앱 `account_test.dart`(105개)를 다시 돌려 통과를 확인했다. 지적은 모두 문서로 반영했다.

| 지적 | 반영 |
|---|---|
| S-1 | `12_IMPLEMENTATION_PLAN.md` §1 표·§2.8a, 에픽 상태 줄·§2 표·§4, `11_ARCHITECTURE.md` §4.16 머리의 "sync 감사 대기·0.2.2"를 completed 0.2.3으로 |
| S-2 | AC-002의 새 항목을 e에서 g로 옮기고 위 "수락 기준의 뜻을 바꾼 곳"을 맞춤 |
| S-3 | `10_PRODUCT_PLAN.md` Phase 0 행의 "뒤로 미루는 것"에서 이미 만든 항목을 빼고 푸시·법률 고지·다중 인스턴스 저장소만 남김 |
| S-4 | README `FAKE_SMS` 행에 운영·`PUBLIC_BASE_URL`·이 컴퓨터 밖 `HOST` 거절을 더함(`config.ts`의 `FAKE_SMS` 검사) |
| S-5 | 11 §4.16과 12 §2.8a의 회신 번호 문장에 "거는 순간의 번호, 작업에 저장하지 않음, 연습 서버는 입력값 그대로"를 더하고, 12 §2.8a 소유자 몫에 실계정 확인(6)과 실기기 확인(7)을 더함 |
| N-1 | 이 절 첫 문단을 커밋 셋으로 고치고 §E.4를 채움 |
| N-2 | README·`tech.md`·design §6의 Node 하한을 "22.13 이상(23 줄은 23.4 이상)"으로(`store/sqlite/nodeVersion.ts`의 `checkNodeVersion`) |
| N-3 | 11 §6.2의 `onRequest` 줄 번호를 `app.ts:328`로 |
| N-4 | SPEC-SRV-002 HISTORY에 표시 행, REQ-017 옆에 주석. 본문 문장은 그대로 |
| N-5 | `codemaps/modules.md`의 `shell/phone_check.dart` 행에 `callbackNumberToSend`·`confirmedNumberIsCallback` |
| N-6 | `server/.env.example`의 긴 주석 한 줄을 두 줄로 |
| N-7 | plan §A.0 ②b 행에 "(그 PR 시점. ④부터 문자 업체가 있으면 실제 통화도)" |

완료: spec 머리말 `status`를 `completed`로 바꿨다(판 0.2.3, `updated` 2026-12-26). 남은 일(제공자 등록 뒤 실계정 확인, 솔라피 계약과 실제 문자, 실기기 확인, 여러 서버 운영)은 가짜 제공자로 정한 AC 범위 밖이고, 에픽 §5와 12 §2.8a에 소유자 몫·REL-001 몫으로 남겼다.

## §E.4 Sync-phase Audit-Ready Signal

```yaml
sync_complete_at: 2026-12-26
sync_commit_sha: d86f21a   # 문서 sync 커밋. SPEC 본문 0.2.3은 c308fc4, .env.example 주석은 a8673cc, 감사 반영·완료는 그 다음 커밋
sync_status: audit-passed   # sync 감사 1차 PASS 87(Must 0, Should 5, Nit 7 모두 반영), .moai/reports/sync-audit/SPEC-AUTH-001-sync-audit-1.md
spec_version: "0.2.3"   # 2026-12-26 SPEC 본문 반영(§G)
run_start_sha: 31fcc50   # PR #27 직전 main
run_commit_sha: 1d29e70   # PR #35 병합, 이 sync의 바탕
merged_prs: "#27 be59d91, #28 6ee07f2, #30 aad9bd2, #31 9d65eed, #32 ffe8cd2, #33 c5b8e1b, #34 ac263a3, #35 1d29e70"
pushed_state: not-pushed
measured_by: "시험 수는 §E.2(PR④ 재검토 반영)에서 옮김. sync에서는 다시 돌리지 않음"
tests: "서버 vitest 151파일 2923, kolbi_core 686, kolbi_ui 131, 앱 1080 통과. flutter analyze는 기존 info 1건"
acceptance_distinct_ac_ids: 25
changed_files: "git diff --name-status 31fcc50 1d29e70(.moai·docs 제외) -> 215개(추가 93, 고침 122). PR #29(fix/ai-timeout, 5개)가 함께 들어 있음"
new_dependency: "서버 jose 6.3.1. 앱 flutter_secure_storage 11.2.0, kakao_flutter_sdk_user 2.1.0, sign_in_with_apple 8.2.0"
frontmatter_status_transitions: "in-progress -> completed"   # sync 감사 1차 PASS 뒤, 2026-12-26
changelog_entry_position: not-applicable   # 저장소에 CHANGELOG.md 없음. 사용자에게 보이는 변화는 README 「계정과 로그인」
mx_scan: skipped   # 문서만 바꾼 sync
```
