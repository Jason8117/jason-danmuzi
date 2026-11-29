# Sync 감사 보고서: SPEC-AUTOPILOT-001 (2차)

- 감사 대상: 워크트리 `/Users/jason/Documents/Jason-Danmuzi/wt-autopilot-001`, 브랜치 `feat/SPEC-AUTOPILOT-001`, HEAD `d267c63`. 1차 감사 기준은 `f46eef1`이고, 이번에 본 후속 커밋은 `32c226c`(코드·시험)와 `d267c63`(문서)이다. 코드 기준선은 `559af37`이다.
- 범위: 16 REQ / 16 AC, spec `version: "0.1.5"`. 1차 지적(M1, S1~S4)이 풀렸는지 확인하고 새 회귀가 없는지 본다.
- 형식: 1차와 같다. 네 차원(Functionality 40%, Security 25%, Craft 20%, Consistency 15%)으로 보고, Functionality와 Security는 반드시 통과해야 한다. 집계는 비가중 조화 평균이다.
- 감사 방식: 읽기 전용으로 진행했다. 아래 명령은 이번 감사에서 HEAD `d267c63` 트리에 직접 실행했다. `server/.env`는 읽지 않았고 개발 서버는 띄우지 않았다. 소유자의 8797·8790 서버는 건드리지 않았다. 실험 코드는 세션 scratchpad의 path 의존 패키지에 두었다. 저장소에 쓴 파일은 이 보고서 하나다.
- 상태: 완료

## 1. 판정 요약

| 차원 | 점수 | 판정 | 근거 요약 |
|------|------|------|-----------|
| Functionality (40%) | 90 | PASS | M1이 풀렸다. `_startCall`이 안내를 확인하지 않았으면 먼저 안내를 보이고, 기다린 뒤 `_done`을 다시 본다. 시험은 다시 뜬 안내, 닫으면 요청 0, [확인했어요] 뒤 요청 정확히 1, `trustNoticeAcknowledged` 참, settle 뒤에도 1을 단언한다. 표는 30줄로 늘었고 시험 전체가 통과한다. 감점: S3의 돌아온 뒤 고르기 경합(R1, 코드 읽기로 찾은 가설) |
| Security (25%) | 90 | PASS | 1차의 신뢰 안내 건너뜀이 닫혔다. 서버 diff는 비어 있다. 새 표면이 없다 |
| Craft (20%) | 88 | PASS | 고칠 때마다 RED 원문을 기록했고(progress `sync_audit_1_followup`), 지적마다 시험이 붙었다. 감점: S3 경합 가드(다시 검색, 다른 화면)를 직접 확인하는 시험이 없다. S2는 닫힌 목록이라 변형 낱말이 남는다(R2) |
| Consistency (15%) | 88 | PASS | `559af37` 기준 기존 시험 변경은 여전히 `assistant_test.dart` +1줄뿐이다. `test/support`·`kolbi_ui` diff는 비어 있다(`serverHold`는 새 시험 파일 안의 대역). spec 0.1.5·plan·acceptance·README·progress가 코드와 맞고, 산문은 한국어다 |
| **조화 평균** | **89.0** (가중 89.3) | | |

**최종 판정: PASS-with-debt.** 반드시 고칠 것은 없다. 빚은 아래 R1~R3과 1차부터 이어진 실기기·실제 서버 확인이다.

## 2. 기준 측정 (이번 감사, HEAD `d267c63`)

```
$ git diff --stat 559af37 -- server/
(출력 없음)

$ cd server && npm test
 Test Files  23 passed (23)
      Tests  469 passed (469)
EXIT 0

$ cd packages/kolbi_core && dart test && dart analyze
00:00 +54: All tests passed!
No issues found!
EXIT 0

$ cd packages/kolbi_ui && flutter test
00:01 +72: All tests passed!
EXIT 0

$ cd app && flutter test --coverage && flutter analyze
00:25 +201: All tests passed!
   info • Use the null-aware marker '?' rather than a null check via an 'if'. Try using '?' • test/support/fakes.dart:54:5 • use_null_aware_elements
1 issue found. (ran in 2.3s)
EXIT 1        (기준선 info 1건뿐)

$ git diff --stat 559af37 -- app/test/support packages/kolbi_ui
(출력 없음)
```

## 3. 1차 지적별 확인

### M1, 첫 통화 안내 건너뜀: 풀림

- `auto_dial_screen.dart:128-134`: 안내를 확인하지 않았으면 `ensureTrustAcknowledged`를 부르고, 거짓이거나 `!mounted`이거나 `_done`이면 돌아간다. 이 검사는 `_done = true` 앞에 있다. 그래서 [취소]·[수정]·dispose가 기다리는 사이에 일어나면 보내지 않고, 두 번 눌러 두 호출이 동시에 기다려도 뒤쪽 호출은 `_done`에서 멈춘다(코드 경로상 요청 1건).
- 0초 tick은 확인 뒤에만 시작되므로(`_begin`) 이 경로를 기다리지 않는다.
- 시험 "the first call waits for the trust notice" (2)는 다음을 단언한다: [지금 걸기] → 안내 다시 보임, 요청 0 → 닫기 → SCR-A02 그대로, 요청 0 → [지금 걸기] → [확인했어요] → 요청 정확히 1, `trustNoticeAcknowledged == true` → settle 뒤에도 1. 요청받은 단언이 모두 들어 있다.
- spec REQ-013에 "보내기 전에도 확인되어 있어야 한다"는 문장이 들어갔다(0.1.5 HISTORY 행).

### S1, 시연 문장: 풀림

README 연습 서버 항목에 휴리스틱의 꼴("<이름>에(에게·한테·께) 전화", "<이름>에 연락")과 되는 문장 "라파스타에 전화해서 금요일 7시 2명 예약해 줘 02-123-4567", 안 되는 예가 함께 적혔다. 1차에 8796 서버로 확인한 결과(`targetName: "라파스타"`, `missing: []`)와 맞는다. progress의 소유자 확인 항목은 "도달·[취소] 확인됨, 끝까지 기다림은 미확인"으로 고쳐졌다. `sync_commit_sha: f46eef1`도 채워졌다.

### S2, 로/길 업종 낱말: 풀림(닫힌 목록이라 잔여 있음)

규칙은 `로`·`길`로 끝나고 앞부분이 `_businessStems`(24개)와 정확히 같으면 지역이 아니라는 것이다. 직접 넣어 본 결과는 다음과 같다.

- 업종으로 바로잡힘: 스시로, 파스타로, 고기로, 마라탕길, 치킨로, 피자길, 빵길, 커피로, 갈비로, 곱창길, 떡볶이길, 돈가스로, 국수길, 김밥로, 타코로, 카레길, 라멘길, 우동로, 버거길, 고기길, 피자로, 빵로
- 실제 길 이름은 계속 지역: 중앙로, 세종로, 종로, 을지로, 테헤란로, 가로수길, 경리단길, 망리단길, 서울숲길, 충무로, 퇴계로, 농협중앙로. 실제 길이 업종으로 잘못 읽힌 예는 찾지 못했다. 그렇게 읽히더라도 지역 낱말이 모자라 고르지 않는 안전한 쪽이다.
- **아직 지역으로 읽힘(R2)**: 돈까스길(목록에는 `돈가스`만 있음), 회전초밥로, 샤브샤브로, 짬뽕로, 순대국길, 삼겹살로.
- 고르기 실험: "스시로 초밥" → 없음(고침). "을지로 파스타로" → 파스타로 을지로점(30줄과 같음). "세종로 커피" → OO커피. "피자로 강남역" → 피자로 강남역점(관련 있음). **"돈까스길 돈까스" → OO돈까스 부산점, "회전초밥로 초밥" → OO초밥**: 1차와 같은 모양의 전국 검색 오고르기가 목록 밖 변형에서는 남는다. 서버 검색어일 것, 관련성, 주소 표시라는 세 겹 완화는 그대로다.

### S3, 서버 정보 늦게 옴: 풀림(돌아온 뒤 경합 가능성 있음)

- `place_search_screen.dart:95-115`: `_autoPicked = true`를 먼저 세우고(시도 1회), 서버 정보가 없으면 `serverInfoWithin(2초)`를 기다린다. 기다린 뒤 `!mounted`이거나, `_controller.value`가 같은 결과가 아니거나(다시 검색하면 `PlaceLoading`·새 `PlaceResults`로 바뀌므로 걸러짐), 이 경로가 맨 위가 아니면(계획 카드·상세 시트·다른 화면) 고르지 않는다. 늦은 답으로 다시 고르는 일은 없다(`_autoPicked`).
- 시험 "a late server answer is waited for, at most 2 s and once"는 200ms 뒤 답이 오면 고르는 경우와, 2초 넘게 답이 없으면 목록을 두고 검색이 한 번뿐인 경우를 단언한다.
- **R1(가설, 실행으로 확인하지 않음)**: 가드는 기다림이 끝난 순간에만 상태를 본다. 그래서 기다리는 2초 안에 사용자가 후보를 눌러 상세 시트나 계획 카드를 열었다가 다시 목록으로 돌아오면, 값은 같은 결과 그대로이고 경로도 다시 맨 위다. 그 경우 자동 고르기가 열릴 수 있다. 코드 주석("Meanwhile the user may have … chosen a place: then the list is theirs")의 의도와 어긋난다. 위젯 시험을 쓰지 못해(읽기 전용) 재현하지 못했으므로, 코드 읽기로 찾은 가설로 둔다.

### S4, 나가는 화면의 세는 문장: 풀림(잔여는 진행 기록에 적힘)

`_leave()`가 `_done`, 타이머 해제, `paused` 문장을 한 번에 처리한다. 시험은 [취소]·[수정] 바로 다음 프레임의 상태 문장과 요청 0을 단언한다. 잔여는 이동이 실패한 드문 경우다. 이때 화면은 "걸려면 [지금 걸기]를 눌러 주세요"를 보이지만 `_done` 때문에 [지금 걸기]가 아무 일도 하지 않는다(R3). 걸지 않는 안전한 쪽이고, progress `residual`에 적혀 있다.

## 4. 새 회귀 확인

- 앱 +201(1차 +199에서 새 시험 2개 추가), kolbi_core +54(표 확장은 기존 시험 안), kolbi_ui +72, 서버 469. 줄어든 수가 없다.
- `559af37` 기준 기존 시험 diff는 1차와 같다(`assistant_test.dart` +1줄). 후속 커밋은 이 SPEC의 새 시험 두 파일만 바꿨다.
- `_maybeAutoPick`이 `Future`가 되었지만 `_onState`는 기다리지 않고 부른다. 이후 상태 변화는 `_autoPicked`로 막혀 다시 들어오지 않는다.
- 분석은 기준선 info 1건뿐이다.

## 5. 남은 것 (모두 고치면 좋은 것, 반드시 고칠 것은 없음)

- **R1** (`app/lib/features/places/place_search_screen.dart:95-115`): 기다리는 동안 사용자가 목록을 만졌다면 결과와 관계없이 고르지 않게 한다. 예를 들어 후보 누름이나 시트 열기 때 세우는 `_userActed` 깃발을 두거나, 기다리기 전 `ModalRoute` 상태를 기억해 두고 기다리는 동안 한 번이라도 가려졌으면 건너뛴다. "누르고 돌아옴 → 고르지 않음" 위젯 시험을 하나 더한다. 실행으로 확인하지 않은 가설이다.
- **R2** (`packages/kolbi_core/lib/src/autopilot/autopilot.dart` `_businessStems`): 맞춤법 변형(`돈까스`)과 목록 밖 음식 낱말(회전초밥·샤브샤브·짬뽕·순대국·삼겹살)이 남는다. 변형을 더하거나 acceptance 잔여 위험에 "닫힌 목록, 변형은 남음, 예: 돈까스길"을 적는다. 지금 progress `residual`의 예 "농협중앙로"는 실제 길 이름이라 상호형 예로 맞지 않는다. 바꾸는 것이 좋다.
- **R3** (`auto_dial_screen.dart` `_leave`): 이동이 실패한 경우 멈춘 문장이 [지금 걸기]를 안내하지만 동작하지 않는다. 문구를 그 경우에 맞게 하거나 버튼을 비활성으로 한다(정보).
- 1차부터 이어진 빚: 실제 전화 서버의 장소 자동 고르기 미확인, 실기기 수명 주기 미확인, 연습 서버에서 카운트다운을 끝까지 기다리는 흐름의 소유자 확인 미완.

## 6. 실험 기록

- `…/scratchpad/probe/bin/r2.dart`: 낱말 40개(업종·실제 길 이름 양방향)와 고르기 7건을 실행했다. 결과는 3장 S2에 적었다.
