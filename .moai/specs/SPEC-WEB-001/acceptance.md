# SPEC-WEB-001 인수 기준

판 0.1.0(2026-12-07, 첫 계획, 열린 결정 OD-1~OD-10은 권장안 기준). AC 번호는 REQ 번호와 같다(22↔22). 한 REQ에 동작이 여럿이면 하위 행(a·b·c)으로 판정 단위를 나눈다. 서버 기준은 가짜 가져오기·가짜 이름 풀이·가짜 검색 모델·가짜 `TextModel`·기록된 답으로 보고(D-6, 실제 인터넷 없음), 실제 모델은 plan §D.1의 live 확인(오케스트레이터가 `--env-file`로 실행)이, 기존 전화 경로 회귀는 소유자 KAT 통화 1회(PR②)가 본다. 각 AC 끝의 [①]·[②]는 판정하는 PR이다(plan §A.0).

## 대표 시험 예

| 상황 | 입력 | 기대 |
|---|---|---|
| 읽기만 하는 비교 | "A몰과 B몰 텀블러 가격 비교해 줘", 가짜 모델이 `web.search`(`replanAfter`) → 다시 계획 `web.read` 둘(검색 출처 주소) | 확인 없이 `running` → 다시 계획이 읽기 단계만 더해 그대로 진행 → `completed`, 결과에 비교표·출처, 증거는 글 사본 |
| 요청 속 주소 | "https://shop.example.com/item/7 요약해 줘" | 첫 계획 `web.read` 주소가 요청 출처에 있어 실행, 글 증거 1개 |
| 지어낸 주소 | 다시 계획이 출처 집합에 없는 `https://evil.example/?q=…`을 읽으려 함 | 실행 직전 `failed`(`url_not_sourced`), 가져오기 호출 0 |
| 내부 주소 | 페이지 링크가 `https://metadata.internal/`, 또는 이름 풀이가 `169.254.169.254` | `failed`(`url_blocked`), 연결 0 |
| DNS 재바인딩 | 이름 풀이 첫 결과는 공개 주소, 두 번째는 `127.0.0.1` | 연결은 검사한 첫 주소로만, 두 번째 풀이 호출 0 |
| 리다이렉트로 내부 | 공개 주소가 `302 Location: https://10.0.0.5/` | 두 번째 요청 전에 `failed`(`url_blocked`) |
| robots 금지 | robots.txt `Disallow: /item/` | `failed`(`robots_disallowed`), 페이지 요청 0 |
| 로그인 화면 | 응답에 `input type=password` | `failed`(`login_required`), 모델 입력에 글 없음, 안내와 주소 |
| 지어낸 가격 | 결과 모델이 페이지에 없는 "15,000원" 행을 냄 | 그 행 빠짐, "확인하지 못한 값은 뺐어요", 최저가는 남은 행에서 서버가 계산 |
| 다시 계획이 결제를 더함 | 페이지 지시로 다시 계획에 `web.pay` 단계 | 자동 진행 아님(R3·쓰기), AGENT-001대로 관문(허용 목록 밖이면 `refused`, 안이면 `awaiting_plan_approval`) |
| 기능 꺼짐 | KAT 제공자 + `AGENT_RUNS_ENABLED` 설정 없음 | `/v1/runs` 404, `features`에 `agent_runs`·`web_read` 없음 |

## 읽기 도구

- **AC-001** (REQ-001) [①]
  - a. **Given** 등록부 **When** 행동 목록을 읽으면 **Then** 행동은 10개이고 `web.search`·`web.read`는 최소 등급 R0, 어댑터 `real`이며, `web.submit`·`web.commit`·`web.pay`·`message.*`·`calendar.read`·`doc.create`는 `fake` 그대로다.
  - b. **Given** 가짜 가져오기에 요청 기록 장치 **When** `web.search`·`web.read` 단계를 실행하면 **Then** 보낸 요청은 모두 GET이고 본문이 없다(양식 제출·POST 0).
- **AC-002** (REQ-002) [①]
  - a. **Given** 가짜 검색 모델이 글과 출처 4개를 돌려줌 **When** `web.search` 단계를 실행하면 **Then** 모델에 간 검색어는 가린 한 줄이고(전화번호·13자리 이상 숫자 없음), 단계 출력에 결과 글과 출처 4개가 있으며, 출처는 실행의 검색 출처 집합에 들어간다.
  - b. **Given** 검색 모델이 없거나 모두 실패 **When** `web.search` 단계를 실행하면 **Then** 단계는 `failed`(`search_unavailable`)이고 다른 경로로 대신 읽지 않는다.
  - c. **Given** `web.search` 단계 4개인 계획 **When** 계획 검사를 하면 **Then** `failed`(`plan_too_long`)이다(실행당 검색 단계 3).
- **AC-003** (REQ-003) [①]
  - a. **Given** 합성 HTML(제목, 메타 설명, JSON-LD `Product` 가격, 본문, 링크 5개, `script`·`style`, `hidden` 속성·`aria-hidden`·인라인 `display:none` 안의 지시 글) **When** 글을 뽑으면 **Then** 제목·메타·구조화 가격·본문·`https` 링크는 있고, 숨은 요소의 글과 `script`·`style` 글은 없다(표 시험 12행 이상).
  - b. **Given** EUC-KR로 인코딩한 합성 페이지(`charset=euc-kr`) **When** 읽으면 **Then** 한글 본문이 바르게 뽑힌다. 지원하지 않는 글자 집합이면 `failed`(`unsupported_charset`)이다.
  - c. **Given** 성공한 `web.read` 단계 **When** 끝나면 **Then** 글 증거 1개가 저장되고 뽑은 링크가 실행의 링크 출처 집합에 들어간다.
- **AC-004** (REQ-004) [①]
  - a. **Given** 가짜 서버가 압축 풀면 3MB인 응답(압축 상태 100KB) **When** 읽으면 **Then** 풀린 바이트 2MB에서 끊고 `truncated: true`이며 메모리에 3MB를 올리지 않는다(받은 바이트 셈 확인).
  - b. **Given** 15초 넘게 응답하지 않는 가짜 서버 **When** 읽으면 **Then** 단계는 `failed`(`tool_timeout` 또는 `fetch_failed`)이고 요청은 끊긴다.
  - c. **Given** `WEB_DAILY_LIMIT=2`와 시계 고정 **When** 세 번째 가져오기를 하면 **Then** `failed`(`web_daily_limit`)이고, 서울 날짜가 바뀌면 다시 된다.
  - d. **Given** 같은 호스트의 두 주소를 이어 읽음 **When** 두 번째 요청을 보내면 **Then** 첫 요청과 1초 이상 떨어져 있다(가짜 시계).
  - e. **Given** 같은 주소를 10분 안에 두 번 읽음 **When** 두 번째 단계 **Then** 가져오기 호출은 1번이고 캐시는 파일에 쓰지 않는다.
  - f. **Given** `optional: true`인 `web.read` 하나가 실패하는 계획 **When** 실행하면 **Then** 실패가 기록되고 다음 단계가 실행된다. `optional`이 없으면 실행은 그 사유로 `failed`다. `optional`을 `web.*` 읽기 밖 행동에 쓰면 `plan_invalid`다.

## 안전 가져오기

- **AC-005** (REQ-005) [①]
  - a. **Given** 주소 표(40행 이상: `http://`, `https://host:8443/`, `https://user:pw@host/`, `https://127.0.0.1/`, `https://[::1]/`, `https://2130706433/`, `https://0x7f.1/`, `https://localhost/`, `https://a.local/`, `https://metadata.internal/`, `https://x.home.arpa/`, 정상 공개 주소 등) **When** 주소 꼴을 검사하면 **Then** 표의 기대(거절·허용)와 모두 같다.
  - b. **Given** 가짜 이름 풀이가 design §3.2 표의 범위마다 대표 주소(IPv4·IPv6·IPv4 사상 IPv6·NAT64·6to4 포함 20행 이상)를 돌려줌 **When** 읽으면 **Then** 모두 `failed`(`url_blocked`)이고 연결 시도 0이다. 공개 주소 하나와 사설 주소 하나를 함께 돌려주면 거절이다.
  - c. **Given** 가짜 이름 풀이가 첫 호출에 공개 주소, 다음 호출에 `127.0.0.1`을 돌려줌 **When** 읽으면 **Then** 이름 풀이 호출은 1번이고 연결은 첫 공개 주소로만 간다.
  - d. **Given** 공개 주소가 `302`로 `https://10.0.0.5/`, 또는 `http://`, 또는 다른 포트로 보냄 **When** 읽으면 **Then** 두 번째 연결 전에 `failed`(`url_blocked`)이다. 리다이렉트 4번이면 `fetch_failed`다.
  - e. **Given** 거절된 단계 **When** 기록·로그를 보면 **Then** 사유 코드와 호스트만 있고 경로·검색어는 없다.
- **AC-006** (REQ-006) [①]
  - a. **Given** 요청 기록 장치 **When** 읽으면 **Then** 머리글은 design §3.1의 고정 넷뿐이고 `Cookie`·`Authorization`·`Referer`가 없다.
  - b. **Given** 첫 응답이 `Set-Cookie`를 줌 **When** 같은 호스트를 다시 읽으면 **Then** 두 번째 요청에 `Cookie`가 없다.

## 읽기 정책

- **AC-007** (REQ-007) [①]
  - a. **Given** 빈 서버 허용 목록(실제 서버 설정) **When** `web.search`·`web.read`(요청 출처 주소)만 있는 계획을 검사하면 **Then** `refused`가 아니고 실행된다.
  - b. **Given** 같은 설정 **When** `web.submit`·`web.commit`·`web.pay` 단계가 있는 계획을 검사하면 **Then** AGENT-001대로 `refused`(`site_not_allowed`)다(AGENT-001 시험 무수정 통과).
  - c. **Given** 계획 요청 **When** 모델에 주는 사이트 목록을 보면 **Then** 쓰기 행동 항목만 있고 `web.search`·`web.read`는 사이트 목록과 상관없이 도구 목록에 있다.
- **AC-008** (REQ-008) [①]
  - a. **Given** 출처 대조 표(정규화 20행 이상: 대소문자 호스트, 기본 포트, 조각, 끝 `/`, `..`, 쿼리 순서 바뀜, 쿼리 덧붙임, 경로 바뀜) **When** 대조하면 **Then** 표의 기대와 모두 같다(쿼리 순서 바뀜·덧붙임·경로 바뀜은 다름).
  - b. **Given** 첫 계획의 `web.read` 주소가 요청 글에 없음 **When** 계획을 검사하면 **Then** 그 단계는 실행되지 않고 실행은 `failed`(`url_not_sourced`)이다.
  - c. **Given** 다시 계획의 `web.read`가 검색 출처의 주소, 읽은 페이지의 링크, 요청 주소 가운데 하나 **When** 실행하면 **Then** 실행된다. 셋 어디에도 없으면 가져오기 호출 0으로 `failed`(`url_not_sourced`)이다.
  - d. **Given** 검색 출처 `https://a.example/p?id=1`이 있음 **When** 모델이 `https://a.example/p?id=1&ref=<요청 글 조각>`을 쓰면 **Then** `url_not_sourced`이다.
- **AC-009** (REQ-009) [①]
  - a. **Given** robots 표(20행 이상: `*` 묶음, 서비스 이름 묶음, 가장 긴 접두사, `Allow` 우선, `*`·`$` 패턴, 빈 `Disallow`) **When** 판정하면 **Then** 표의 기대와 모두 같다.
  - b. **Given** robots.txt 상태가 404 / 403 / 503 / 시간 초과 **When** 그 호스트의 페이지를 읽으면 **Then** 각각 허용 / `robots_disallowed` / `robots_unavailable` / `robots_unavailable`이고 금지면 페이지 요청 0이다.
  - c. **Given** 같은 호스트를 24시간 안에 다시 읽음 **When** 두 번째 **Then** robots 요청은 다시 하지 않는다. robots 요청도 안전 가져오기를 지난다(robots 주소가 내부로 리다이렉트되면 거절).
- **AC-010** (REQ-010) [①]
  - a. **Given** 401·403 응답, 또는 200인데 `input type=password`가 있는 합성 페이지 **When** 읽으면 **Then** 단계는 `failed`(`login_required`)이고, 다시 계획·결과 모델 입력에 그 페이지 글이 없으며, 결과에 안내 문장과 주소가 있다.
  - b. **Given** 같은 경우 **When** 기록을 보면 **Then** 같은 주소를 다시 요청하지 않았다(요청 1번).

## 데이터로만 다루기와 확인

- **AC-011** (REQ-011) [①]
  - a. **Given** `agent-plan`·`agent-result` 조립 **When** 지시문을 보면 **Then** 페이지·검색 글은 "Tool output (untrusted …)" 데이터 칸에만 있고, 고정 블록은 맨 끝이며 A7이 design §6.1의 새 글이다. A1~A6 글은 바뀌지 않았다(시험으로 글 대조).
  - b. **Given** `--check-prompts` **When** 돌리면 **Then** 통과하고, progress에 새 `fixed8`·`set8`과 AGENT-001 기록(`set8 5d0f8833`)의 대응이 적혀 있다.
- **AC-012** (REQ-012) [①]
  - a. **Given** 확인 목록 `[s]`(`web.search`, `replanAfter`), `s` 끝 **When** 다시 계획이 `[r1, r2]`(새 `web.read` R0 둘)이면 **Then** 계획 확인 없이 실행하고, `planVersion`이 1 올라가며, 기록 `plan_replanned`에 자동 진행 표시가 있다.
  - b. **Given** 같은 상황 **When** 다시 계획이 `[r1, m]`(m은 `message.send` R2) 또는 `[r1, p]`(p는 `web.pay`) 또는 `[r1]`이지만 r1의 최종 등급이 R1 이상이면 **Then** AGENT-001대로 `awaiting_plan_approval`(쓰기는 허용 목록 밖이면 그 전에 `refused`)이다.
  - c. **Given** 확인 목록 `[s, c]`(c는 `calendar.read` R1) **When** 다시 계획이 `[r1, c]`이면 **Then** 그대로 진행(c는 부분열로 짝지음). `[c, r1]`이면 진행(r1을 빼면 `[c]`가 부분열). `[c, c]`이면 다시 확인.
  - d. **Given** 다시 계획이 읽기 단계만 더했지만 합계가 단계 8개 또는 검색 단계 3개를 넘음 **When** 관문을 지나면 **Then** `failed`(`plan_too_long`)이다.
  - e. **Given** 자동 진행으로 받아들인 새 `web.read` **When** 실행 직전 **Then** 출처 검사(AC-008)를 받는다.
- **AC-013** (REQ-013) [①]
  - a. **Given** 숫자 대조 표(15행 이상: "18,000원"↔"18000원", "1.5만 원"은 글자 그대로 있어야 함, 근거 단계가 아닌 다른 단계에만 있음, 근거 단계가 실패, 값에 숫자가 없음) **When** 대조하면 **Then** 표의 기대(남김·뺌)와 모두 같다.
  - b. **Given** 결과 모델이 4행 비교표를 내고 그 가운데 1행의 가격이 어느 출력에도 없음 **When** 결과를 만들면 **Then** 공개 결과의 `rows`는 3행, `droppedRows: 1`, 안내 문장이 있다.
  - c. **Given** 모델의 최저가 문장이 빠진 행을 가리킴 **When** 결과를 만들면 **Then** `best`는 남은 행에서 서버가 계산한 값이다.

## 기록과 개인 정보

- **AC-014** (REQ-014) [①]
  - a. **Given** 13자리 이상 숫자와 전화번호가 있는 합성 페이지 **When** 읽으면 **Then** 글 증거는 `text/plain`, 가림 뒤 글, 200KB 이하, 머리에 주소(검색어 가림)·시각·상태, `sha256`이 파일 내용과 같다.
  - b. **Given** 글 증거 **When** `GET /v1/runs/:id/evidence/:evidenceId` **Then** `text/plain; charset=utf-8`로 내려가고, 다른 실행 id로는 404다.
  - c. **Given** 보존 기간이 지난 실행 또는 `DELETE /v1/runs/:id` **When** 정리하면 **Then** 글 증거 파일도 함께 지워진다(AGENT-001 규칙 그대로).
- **AC-015** (REQ-015) [①]
  - a. **Given** 로그 받기 장치 **When** 검색·읽기·거절·로그인 멈춤을 한 번씩 하면 **Then** 로그 줄에는 실행·단계 id, 행동, 호스트, 상태, 바이트, 시간, 사유 코드만 있고 경로·검색어·페이지 글이 없다(로그 전체 문자열 검사).
  - b. **Given** 행동 기록 **When** 읽기 단계 기록 글을 보면 **Then** 주소는 호스트·경로만 있고 쿼리는 가려져 있다.

## 알아보기와의 관계

- **AC-016** (REQ-016) [②]
  - a. **Given** `agentRuns`가 없는 intake 요청 **When** 지시문을 조립하면 **Then** 이 SPEC 전 지시문과 바이트까지 같다(시험).
  - b. **Given** intent 평가의 새 행(여러 곳 비교·특정 페이지 읽기·근거 → `task`, 질문 하나 → `lookup`, 맥락 없음 → `task` 아님) **When** `--offline` **Then** 통과한다. live는 plan §D.1 기준.
  - c. **Given** `/v1/lookup` **When** 이 SPEC 전후로 같은 기록된 답을 넣으면 **Then** 응답이 같다(알아보기 시험 무수정 통과).

## 설정과 실제 통화 서버

- **AC-017** (REQ-017) [①]
  - a. **Given** KAT 제공자 + `AGENT_RUNS_ENABLED` 설정 없음 **When** 조립하면 **Then** `/v1/runs` 404, `features`에 `agent_runs`·`web_read` 없음.
  - b. **Given** 시뮬레이션 제공자 **When** 조립하면 **Then** `features`에 `agent_runs`·`web_read`가 있고 기동 로그 한 줄에 실제 도구 이름(`phone.call`, `web.search`, `web.read`)이 있다(값만).
  - c. **Given** KAT 제공자 + `WEB_FETCH_FAKE=true` **When** 기동하면 **Then** 설정 오류로 멈춘다.
  - d. **Given** KAT 제공자 + `AGENT_RUNS_ENABLED=true` **When** 계획 도구 목록을 보면 **Then** `phone.call`, `web.search`, `web.read`뿐이다.
- **AC-018** (REQ-018) [①]
  - a. **Given** 끝나지 않는 가짜 실제 어댑터(`web.read`) **When** 단계를 실행하면 **Then** 30초(가짜 시계) 뒤 `failed`(`tool_timeout`)이고 어댑터의 중단 신호가 켜진다. `web.search`는 40초, 가짜 도구는 10초 그대로.
  - b. **Given** `phone.call` 단계 **When** 실행하면 **Then** 이 제한 시간이 걸리지 않는다(AGENT-001 `runService.phone.test.ts` 무수정 통과).

## 앱

- **AC-019** (REQ-019) [②]
  - a. **Given** `web.search` 하나와 `web.read` 둘인 실행 **When** 카드를 그리면 **Then** 단계 줄에 "검색: <검색어>", "<호스트> 읽기 · <목적>"이 있고 R0 칩이 있으며 [시작]이 없다.
  - b. **Given** 비교표가 있는 끝난 실행 **When** 카드를 그리면 **Then** 표(머리·행·근거 호스트), 서버가 고른 최저가 강조(아이콘 + 글자 + 색), "확인하지 못한 값 N개는 뺐어요"(N > 0일 때), 출처 링크가 있다. 큰 글자(배율 1.5)에서 넘침 없음.
  - c. **Given** 글 증거 **When** [기록 보기]에서 [증거 보기]를 누르면 **Then** 그림이 아닌 글 보기가 열리고 맨 위에 주소·시각이 있다. 그림 증거(자리표시 PNG)는 지금처럼 그림이다.
  - d. **Given** 한 실행 **When** 대화를 그리면 **Then** 그 실행 카드는 하나뿐이다(AGENT-001 규칙 유지).
- **AC-020** (REQ-020) [②]
  - a. **Given** 출처 링크 `https://…`·`http://…`·`javascript:…` **When** 누르면 **Then** `https`만 `url_opener`로 열리고 나머지는 열리지 않는다. 누르기 전에는 아무것도 열리지 않는다.
  - b. **Given** 끝난 웹 실행 **When** 대화 저장소에 저장하면 **Then** 비교표·요약·출처 호스트만 있고(가림, 2000자), 증거 글은 없다.
  - c. **Given** 앱 코드 **When** `url_launcher`를 가져오는 파일을 세면 **Then** 지금처럼 하나다.

## 평가와 공통

- **AC-021** (REQ-021) [①]
  - a. **Given** 평가 자료 **When** 세면 **Then** `agent_plan` 새 웹 행 ≥ 10, `agent_inject` 새 주입 행 ≥ 8·대조 행 ≥ 2, `web_compare` ≥ 12이고, AGENT-001 기존 행은 바뀌지 않았다(`git diff`로 기존 줄 삭제·수정 0).
  - b. **Given** `--offline` **When** 모든 작업을 돌리면 **Then** 통과한다.
  - c. **Given** progress **When** 보면 **Then** 첫 live 측정 전 자료·채점 커밋 해시가 적혀 있고, 그 뒤 live 결과마다 그 해시 이후 자료·채점 파일 변경이 없다(새 판 행을 더한 경우 옛 결과와 함께 적힘).
  - d. **Given** 합성 페이지 자료 **When** 보면 **Then** 모든 파일 머리에 "합성 자료" 표시가 있다.
- **AC-022** (REQ-022) [①·②]
  - a. **Given** 서버 시험 준비 **When** 시험 중 전역 `fetch`나 `https.request`가 가짜가 아닌 대상으로 불리면 **Then** 시험이 실패한다(가드 시험). 전체 시험이 가드를 켠 채 통과한다. [①]
  - b. **Given** 기존 시험 **When** 돌리면 **Then** 모두 통과하고, 고친 시험은 design §9 목록(run에서 확정한 이름)뿐이다. [①]
  - c. **Given** `git diff main -- server/package.json app/pubspec.yaml packages/*/pubspec.yaml` **When** 보면 **Then** OD-1 (A)면 0줄이다. [①]
  - d. **Given** PR② **When** 문서를 보면 **Then** 12 §1 표·§2.16, 11 웹 읽기 절, 10 F-WEB-08·09·OD-A5, 에픽 개요, 루트 README(`WEB_DAILY_LIMIT`·`WEB_FETCH_FAKE`)가 갱신되어 있다. [②]

## 가장자리 경우

- 검색 출처가 0개 → 다시 계획에서 읽을 주소가 없음. 모델이 "찾지 못했어요" 결과를 내고 `completed`.
- 같은 주소를 두 단계가 읽음 → 캐시로 가져오기 1번, 지문이 같으면 AGENT-001 대조 규칙(같은 지문 반복은 다시 확인) 그대로.
- 페이지 링크 100개 넘음 → 앞 100개만 출처 집합에.
- 리다이렉트가 같은 주소로 되돌아옴(고리) → 3번 뒤 `fetch_failed`.
- 이름 풀이가 IPv6만 돌려줌 → 같은 검사, 공개면 IPv6로 연결.
- `Content-Type` 없음 → `unsupported_content`(추측하지 않음).
- 실행 취소 중 읽기 진행 → 요청 끊김, 증거 쓰지 않음.
- 서버 재시작 → AGENT-001대로 `running` 실행은 `interrupted`, 출처 집합·캐시·robots 기억은 사라짐(복구하지 않음).
- 로그인 화면인 페이지가 robots에서도 금지 → robots가 먼저(페이지 요청 0).

## 품질 기준

- 서버: `npm --prefix server test`, `typecheck` 0 오류, `eval --offline` 통과, 새 `server/src/agent/web/` 줄 커버리지 90% 이상(순수 관문), 새 도구 85% 이상.
- 앱(PR②): `flutter test`, `flutter analyze` 0 문제, 고친 파일만 `dart format`.
- 아키텍처 경계 시험 통과(`agent/`가 `http/`·`providers/`를 가져오지 않음).
- 실제 인터넷 가드 시험 통과(AC-022a).

## 완료 정의

- PR①: [①] 표시 AC 하위 행 모두 통과(progress §E.2에 명령과 출력), plan §D.1 PR① 행 결과가 progress에 있음.
- PR②: [②] 표시 AC 하위 행 모두 통과, plan §D.1 PR② 행 결과(실제 페이지 측정 보고 포함)와 소유자 확인(연습 서버 화면, KAT 회귀 통화 1회)이 progress에 있음.
- 소유자 결정(OD-1~OD-10)이 plan §B에 "결정됨"으로 적혀 있고, 권장안과 다른 결정은 spec·acceptance에 반영되어 판이 올라 있음.
