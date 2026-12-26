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

알아 둘 점: 카카오 SDK는 자기 토큰을 `shared_preferences`에 둔다. 앱은 카카오에서 ID 토큰을 받은 뒤 카카오 SDK의 토큰을 바로 지운다(아래 카카오 어댑터).

## §E.3 Run-phase Audit-Ready Signal

- PR①(M1): 구현과 시험을 마침. 독립 검토에서 병합해도 됨(Must 0). 지적한 빈틈을 메움.
- PR②a(M2): 구현과 시험을 마침. 독립 검토에서 병합해도 됨(Must 0). 지적을 반영함.
- PR②b(M3): 구현과 시험을 마침. 독립 검토에서 병합해도 됨(Must 0). 지적을 반영함.
- PR②c(M4): 구현과 시험을 마침. 독립 검토(Must 0)의 Should·Nit을 반영함. S-3은 소유자 결정과 SPEC 0.2.2대로 반영함.
- PR③~④(M5~M7): 시작하지 않음.

## §E.4 Sync-phase Audit-Ready Signal

_<pending sync-phase>_
