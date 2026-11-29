# Sync 감사 보고서: SPEC-AUTOPILOT-001 (1차)

- 감사 대상: 워크트리 `/Users/jason/Documents/Jason-Danmuzi/wt-autopilot-001`, 브랜치 `feat/SPEC-AUTOPILOT-001`, HEAD `f46eef1`(sync 커밋). 코드 기준선은 `559af37`(origin/main)이고, 마지막 구현 커밋은 `6aa880d`(M5)다.
- 범위: 16 REQ / 16 AC, spec `version: "0.1.4"`, `status: implemented`, Tier M. 변경 파일 37개, +3800/−55.
- 형식: 선례 `SPEC-ROUTINE-001-audit-1.md`와 같은 네 차원(Functionality 40%, Security 25%, Craft 20%, Consistency 15%)으로 본다. Functionality와 Security는 반드시 통과해야 한다. 집계는 비가중 조화 평균이고, 가중 조화 평균은 참고로 함께 적는다.
- 감사 방식: 읽기 전용으로 진행했다. 아래 명령은 이번 감사에서 HEAD 트리에 직접 실행했다. `server/.env`는 읽지 않았고 `npm run dev`/`npm start`도 실행하지 않았다(D-11). 접수 실험용 서버는 명시한 환경 변수로 8796에 잠깐 띄웠다가 껐다(`env -i … CALL_PROVIDER=simulated PORT=8796 HOST=127.0.0.1 DATA_FILE=<scratchpad>/data.json npx tsx src/index.ts`). 소유자의 검토 서버(8797)와 웹 서버(8790)는 감사 뒤에도 그대로 떠 있음을 확인했다. 실험 코드는 세션 scratchpad의 별도 Dart 패키지(`kolbi_core`를 path 의존으로 가져옴)에 두었다. 저장소에 쓴 파일은 이 보고서 하나다(`git status` 깨끗함).
- 상태: 완료

## 1. 판정 요약

| 차원 | 점수 | 판정 | 근거 요약 |
|------|------|------|-----------|
| Functionality (40%) | 78 | FAIL | 시험은 모두 통과한다(서버 469, 앱 +199, kolbi_core +54, kolbi_ui +72, 분석은 기준선 info 1건). 28줄 `autoPickFor` 표와 15줄 `autoDialReady` 표는 독립 프로그램 비교에서 불일치가 0이다. AC 16개 모두 시험에 연결된다. **감점(M1)**: 첫 통화 안내를 닫아 멈춘 SCR-A02에서 [지금 걸기]를 누르면 안내를 확인하지 않은 채 통화가 만들어진다. 이는 SPEC-FOLLOWUP-001 REQ-014("[확인했어요]를 누른 뒤에만 그 요청을 보내야 한다")와 에픽 D-2(기존 동작 유지)를 어기는 회귀다. 계획 카드는 같은 상황에서 안내를 다시 띄운다 |
| Security (25%) | 86 | PASS | 서버 diff는 비어 있다. 새 비밀·로그·네트워크 표면이 없다. 막힌 번호·E.164가 아닌 번호·출처를 모르는 번호는 자동으로 걸리지 않는다(실험 확인). 연습 서버 판단은 `provider == simulated && !realCalls`로만 하며, `provider`가 없는 옛 서버와 `simulated`+`realCalls:true`는 모두 거짓이다. 장소 자동 고르기는 `realCalls == true`에서만 한다. 감점: M1은 신뢰 안내(OpenAI 전송 고지 포함)를 건너뛸 수 있게 하지만, 사용자가 직접 누른 경우에만 생기므로 Medium으로 본다 |
| Craft (20%) | 87 | PASS | 커버리지는 `autopilot.dart` 100%(진행 기록), `auto_dial_screen.dart` 162/164 98.8%, `server_info.dart` 4/4 100%(이번 실행)다. `_done` 깃발 하나로 두 번 누름·늦은 tick·pop을 막고, `@MX` 주석으로 위험 지점을 표시했다. 감점: M1 경로에 시험이 없다. 장소 자동 고르기는 서버 정보가 아직 없으면 조용히 건너뛰어 결과가 비결정적이다(S3) |
| Consistency (15%) | 84 | PASS | 기존 시험 변경은 `assistant_test.dart` +1줄뿐이다. `test/support` 대역은 무변경이고, 기능 간 import가 없으며(서버 정보는 `shell/server_info.dart` 다리를 거침), `kolbi_core`에 Flutter 의존이 없다. 동기화 문서의 경로·함수·동작 서술이 코드와 맞고 문서 산문은 한국어다. 감점: README와 progress에 연습 서버에서 실제로 되는 시연 문장이 없고, progress의 "카운트다운 소유자 확인 미완"은 소유자 브라우저 관찰과 맞지 않게 낡았다(S1) |
| **조화 평균** | **83.6** (가중 82.5) | | |

**최종 판정: FAIL (반드시 고칠 것 1건, M1).** Functionality가 기존 SPEC의 신뢰 안내 규칙을 어겨 필수 통과 차원에서 걸린다. 고칠 범위는 작다(`_startCall` 앞에서 안내를 확인하는 코드 몇 줄과 AC-013 (2)에 단언 추가). 고친 뒤에는 PASS-with-debt가 될 것으로 본다. 빚으로는 실제 전화 서버에서 자동 고르기 미확인, 실기기 수명 주기 미확인, 아래 S1~S4가 남는다.

## 2. 기준 측정 (이번 감사, HEAD `f46eef1`)

```
$ git diff --stat 559af37 -- server/
(출력 없음)

$ cd server && npm test
 Test Files  23 passed (23)
      Tests  469 passed (469)
EXIT 0

$ cd packages/kolbi_core && dart test && dart analyze
00:00 +54: All tests passed!
Analyzing kolbi_core...
No issues found!
EXIT 0

$ cd packages/kolbi_ui && flutter test
00:01 +72: All tests passed!
EXIT 0

$ cd app && flutter test && flutter analyze
00:27 +199: All tests passed!
   info • Use the null-aware marker '?' rather than a null check via an 'if'. Try using '?' • test/support/fakes.dart:54:5 • use_null_aware_elements
1 issue found. (ran in 2.8s)
EXIT 1        (기준선 info 1건뿐이며, exit 1은 이 info 때문)

$ cd app && flutter test --coverage test/autopilot_test.dart test/architecture_test.dart
00:15 +33: All tests passed!
features/calls/presentation/auto_dial_screen.dart 162/164 98.8%
shell/server_info.dart 4/4 100.0%
```

수는 `progress.md` §E.4에 적힌 값(앱 +199, kolbi_core +54, kolbi_ui +72, 서버 469)과 같다.

## 3. Functionality: 78, FAIL

### 3.1 AC와 증거 (직접 확인한 것)

| AC | 시험 | 이번 감사에서 확인한 것 |
|---|---|---|
| AC-001 | "everyone starts in auto mode until they choose", "the stored mode is read without saving a default" | `CallStartMode.parse`: `null`이나 `auto`는 auto, `confirm`·`AUTO`·`''`는 confirm(실험). `build()`는 읽기만 하고, `save()`는 `callStartMode`를 쓰지 않으며 state만 이어 간다(`app_settings.dart:100-117`). 쓰는 곳은 `setCallStartMode` 하나다 |
| AC-002 | "settings switch between the two modes at once" | `RadioGroup.onChanged`에서 바로 `setCallStartMode`를 부른다. 문구는 §A.6과 같다 |
| AC-003 | "confirm mode keeps the plan card and the place list" | `auto == false`면 새 분기를 건너뛰고, 장소 화면 `_maybeAutoPick`도 mode 검사에서 끝난다 |
| AC-004 | "a settled request counts down …", kolbi_core 표 | 3.2 참고. 서버 정보는 휴리스틱일 때만 최대 2초 기다린다(`assistant_screen.dart:158-160`) |
| AC-005 | "unsettled requests open the same screens as before" | 실험: `numberBlocked`, `phoneSource: search`, `+0…`, 16자리, 공백이 든 번호, 공백을 뺀 부탁이 5자 미만이면 모두 거짓 |
| AC-006 | "the first search result is picked once, only from the automatic search" | `automatic`은 `begin()`과 허용된 첫 근처 검색에만 붙는다. `_autoPicked`는 결과와 관계없이 한 번 시도하면 참이 된다 |
| AC-007 | kolbi_core "autoPickFor follows the example table", 앱 "guarded results keep the place list" | 3.3 참고 |
| AC-008 | "the countdown starts the same call as the plan card", "newCallRequestFor matches …" | `newCallRequestFor`는 `plan_card_screen.dart:94-103`의 값(대상 trim, `goalWithConditions`, 맥락 `?? ''`, `autoStart: true`)과 같다 |
| AC-009 | "nothing is created before the countdown ends, and cancel creates nothing" + 장소 쪽 "cancel and back …" | 4.9초까지 100ms마다 요청 0, [취소]는 요청 0이고 문장이 남는다. 4.9초 [지금 걸기] 뒤 tick이 와도 1건이다. 뒤로 가기는 요청 0, `hold` 중 뒤로 가기는 1건이고 이동이 없다. 코드에서는 `_done`을 `_startCall` 첫 줄과 `dispose`, [수정]·[취소]에서 세우고, `_tick`도 이를 검사한다. 버튼은 `starting`에서 비활성이다. 다시 그려도 `_begin`은 `initState`의 post-frame에서 한 번만 돈다 |
| AC-010 | "edit goes back to the plan card or the place list", "edit from an auto-picked place keeps the confirm flow" | intake 출처는 `pushReplacementNamed`로 계획 카드를 열고, place 출처는 `pop`으로 목록에 돌아간다. `_autoPicked`가 참이라 다시 고르지 않는다 |
| AC-011 | "screen readers wait for a tap; reduced motion still counts" | `_begin`에서 `accessibleNavigationOf`면 `ready`(타이머 없음)다. 세는 중에 켜지면 `didChangeDependencies`가 타이머를 해제한다. `disableAnimations`면 원형 표시 없이 숫자만 보인다 |
| AC-012 | "leaving the app stops the countdown for good" | `resumed`가 아니면 `counting`은 `paused`가 되고, `resumed`는 무시한다. 안내 중에 벗어나면 `_leftApp`이 이를 기억한다 |
| AC-013 | "the first call waits for the trust notice" | 적힌 (1)(2)는 통과한다. **그러나 (2)의 멈춘 상태에서 [지금 걸기]를 누르면 안내 확인 없이 만든다(M1)** |
| AC-014 | "a failed start falls back to the plan card" | `catch` 뒤 스낵바와 `replaceAutoDialWithPlan`이 오고, 다시 보내지 않는다 |
| AC-015 | "reminders and the name step come first; the server is untouched" | `reminderDraftFor` 분기와 `hasProfile` 확인이 새 코드보다 앞에 있다(`assistant_screen.dart:137-148`, diff는 그 뒤에만 더함). 서버 diff는 비어 있고 D-7 승인 코드도 무변경이다 |
| AC-016 | "autopilot screens meet the accessibility guidelines" + diff | 기존 시험 diff는 `assistant_test.dart` `+  'callStartMode': 'confirm',` 한 줄뿐이다 |

### 3.2 `autoDialReady`: 독립 비교와 적대적 입력

scratchpad 패키지에 plan §A.2의 15줄 표를 새로 옮겨 실행했고 불일치는 0이었다. 표 밖 입력은 아래와 같다.

```
ready heur noProvider false            (provider 없는 옛 서버)
ready heur simulated but realCalls false
ready blocked false / ready ps search false
ready ph +0 false / ready ph 16 digits false / ready ph with space false
ready goal 5 spaces padded false       ("  예약해  " → 다듬으면 3자)
ready goal exactly5 true
```

연습 서버 규칙은 `provider == 'simulated' && !realCalls`이고, 휴리스틱일 때만 서버 정보를 본다. 연습 서버에서는 `autoPickFor` 규칙 0(`realCalls != true`)이 자동 고르기를 막는다. 따라서 연습 서버에서는 대상과 번호가 정해진 부탁만 자동으로 진행한다.

### 3.3 `autoPickFor`: 28줄 표 비교, 지역 낱말 판정, 적대적 검색어

plan §A.3 표 28줄을 plan 본문에서 다시 옮겨 구현에 넣었다. 결과는 `table rows=28 mismatches=0`이다.

지역 낱말 판정(`isRegionWord`)을 직접 넣어 본 결과는 아래와 같다.

- 지역으로 판정(맞음): 을지로, 가로수길, 신림동, 망원동, 교대역, 중구, 용산구, 대구, 대구시, 홍대입구, 건대입구, 홍대입구역, 서울숲길
- 지역 아님(맞음): 부평·시청·수원·통영(목록에 없는 지명이라 안전 쪽), 강남구청, 대구탕, 자동차, 도로, 이동, 도구, 무역, 수리, 택시, 냉면, 베이커리, 그리고 한 글자 `구`·`역`·`동`·`로`·`길`
- **지역으로 잘못 판정**: `스시로`(회전초밥 상호), `파스타로`, `고기로`, `마라탕길`, `농협중앙로`. plan §A.3이 인정한 두 번째 오판 방향이다. 실험 결과 `"스시로 초밥"`(served, 근처 아님)이 좌표 없는 전국 검색의 첫 후보 `OO초밥 부산점`을 고른다. AI가 준 검색어여야 하고, 업종 낱말이 이름·분류에 맞아야 하며, SCR-A02가 주소를 보인다는 세 겹 완화가 있으므로 S2로 둔다.

관련성과 경계값 실험 결과는 다음과 같다.

- 4낱말 `"서울 강남역 파스타 맛집"`은 고르고, 5낱말이면 고르지 않는다(규칙 3과 같음).
- 첫 걸 수 있는 후보가 무관하면 다음 후보를 보지 않는다(`강남역 약국` 다음의 `라 파스타`도 고르지 않음).
- 근처 검색에서 이름 출처는 후보 이름에 이름 전체가 들어 있어야 한다(`"라 파스타 강남"`이면 `라 파스타`를 고르지 않음, 분류만 맞아도 고르지 않음).
- 근처가 아닌 검색에서 이름 출처는 고르지 않는다. 서버 정보를 모르면 고르지 않는다. 분류가 `null`이면 이름으로만 본다. `"강남역 집"`처럼 `집`만 남은 낱말은 버린다.
- 근처·서버 검색어의 관련성은 분류로만 본다(대소문자 무시, `Cafe`와 `cafe`가 맞음).

### 3.4 반드시 고칠 것: M1, 첫 통화 안내를 닫은 뒤 [지금 걸기]가 안내를 건너뜀

- 위치: `app/lib/features/calls/presentation/auto_dial_screen.dart:60-73`(`_begin`이 `!acknowledged`면 `paused`로 감), `:126-143`(`_startCall`이 안내 확인 여부를 보지 않고 `create`를 부름), `:267`(`paused`에서 [지금 걸기] 활성)
- 재현(코드 경로): 첫 통화 기기에서 부탁을 보내면 안내 시트가 뜬다. 뒤로 가기나 바깥 누름으로 닫으면 "잠시 멈췄어요. 걸려면 [지금 걸기]를 눌러 주세요."가 보인다. 여기서 [지금 걸기]를 누르면 `_startCall`이 바로 `POST /v1/tasks`를 보내고, `trustNoticeAcknowledged`는 거짓으로 남는다.
- 왜 문제인가: SPEC-FOLLOWUP-001 REQ-014는 첫 통화에서 "[확인했어요]를 누른 뒤에만 그 요청을 보내야 한다. 안내를 닫으면 요청을 보내지 않는다"고 정한다. 계획 카드(`plan_card_screen.dart:83`)와 상세 화면(`call_detail_screen.dart:89`)은 시작할 때마다 `ensureTrustAcknowledged`를 부른다. SCR-A02만 이 규칙을 건너뛰므로 에픽 D-2의 기존 동작 유지가 깨진다. 안내 6번 문장(OpenAI로 보내지는 정보)을 한 번도 확인하지 않은 채 첫 통화가 나간다. 이 SPEC의 REQ-013은 "확인 뒤에 세기를 시작"만 말하고 보내기 조건은 말하지 않아, 두 SPEC 사이에 틈이 생겼다. AC-013 (2)는 요청이 없음만 보고 [지금 걸기]는 누르지 않아 이 틈을 잡지 못한다.
- 고칠 방법: `_startCall` 첫 부분(`_done = true` 앞)에 다음을 넣는다.
  ```dart
  if (!ref.read(settingsProvider).trustNoticeAcknowledged) {
    if (!await ensureTrustAcknowledged(context, ref) || !mounted || _done) return;
  }
  ```
  0초 tick은 안내를 확인한 뒤에만 시작되므로 영향이 없다. `autopilot_test.dart` "the first call waits for the trust notice"의 (2) 끝에 "[지금 걸기] → 시트가 다시 뜨고 요청 0 → [확인했어요] → 요청 1"을 더한다. spec REQ-013에 "멈춘 상태의 [지금 걸기]도 확인 전에는 안내를 다시 보인다"는 한 줄을 넣고, 버전을 0.1.5로 올리거나 HISTORY에 적는다.

## 4. Security: 86, PASS

- `git diff --stat 559af37 -- server/`가 빈 출력이다. `/v1` 계약, 서버 자동 시작 경로, AI 고지 첫인사, D-7 승인은 무변경이다.
- diff grep(`print(`, `debugPrint`, `log(`, `token`, `secret`, `password`, `apikey`)에 새로 더한 줄이 없다. 새 패키지 의존도 없다(`characters`·`meta`는 이미 `kolbi_core/pubspec.yaml`에 있음).
- `callStartMode`는 기기에만 저장하고 서버로 보내지 않는다. `placeAddress`는 화면 메모리에만 있다(D-8).
- 자동으로 걸리는 번호: 의도한 출처(`text`·`history`), E.164 꼴, `numberBlocked == false`만 지나간다. 서버도 만들 때 번호를 다시 검사한다.
- 감점 사유는 M1(안내 건너뜀)이다. 사용자가 직접 [지금 걸기]를 눌러야 생기므로 Critical이나 High로 보지 않았다.

## 5. Craft: 87, PASS

- 좋은 점: `_done` 깃발 하나로 tick·두 번 누름·dispose·[수정]·[취소] 경로를 모두 닫았다. `mounted` 검사로 응답 뒤 이동을 막았다. `@MX:ANCHOR`/`@MX:WARN`으로 위험 지점을 표시했다. 판단 로직은 순수 함수로 `kolbi_core`에 두고 표 시험으로 고정했다.
- S3: `place_search_screen.dart:97-104` `_maybeAutoPick`은 `currentServerInfo(ref)`(이미 읽은 값)만 본다. `initState`에서 읽기를 시작하지만, 첫 검색 결과가 `/v1/config`보다 먼저 오면 `null`(모름)이 되어 자동 고르기를 건너뛴다. 그리고 `_autoPicked = true`라 다시 시도하지 않는다. 안전 쪽이지만 같은 부탁이 때에 따라 다르게 동작한다. 짧게 기다리거나(비서처럼 `serverInfoWithin`) 잔여 위험에 적어야 한다.
- M1 경로에 시험이 없다(3.4).

## 6. Consistency: 84, PASS

- 기존 시험 변경: `git diff --name-status 559af37 -- '*test*'`는 `M app/test/assistant_test.dart`(+1줄), `A app/test/autopilot_test.dart`, `A packages/kolbi_core/test/autopilot_test.dart`이고, `app/test/support`·`kolbi_ui` diff는 비어 있다.
- 구조: 장소 화면은 SCR-A02를 `navigation.dart`의 경로 이름으로만 연다. 서버 정보는 `shell/server_info.dart`를 거친다. `architecture_test.dart`가 통과한다(위 +33 실행에 포함). `kolbi_core/lib`에 `package:flutter` import가 없다.
- 동기화 문서: `11_ARCHITECTURE.md:256-265`, `tech.md:145-147`, codemaps, `03`(L1 개정 메모, §5.1 CHAT-001 개정 메모 `:404`, P17 메모 `:61`), `04`, `06` DR-15, EPIC 두 개요, `10`·`12` 표를 코드와 대조했고 틀린 서술을 찾지 못했다. 문서 산문은 모두 한국어이고, 키·명령·식별자만 영어다.
- **S1, 시연 문장**: 연습 서버의 휴리스틱은 `^\s*(.{1,40}?)\s*(?:에|에게|한테|께)\s*(?:전화|연락)`(`server/src/brain/heuristicBrain.ts:8`)으로만 대상 이름을 뽑는다. 내 서버(8796)에서 확인한 결과는 다음과 같다.
  - `"라파스타에 전화해서 금요일 7시 2명 예약해 줘 02-123-4567"` → `targetName: "라파스타"`, `phoneSource: "text"`, `missing: []`, 카운트다운 조건 충족
  - `"라 파스타에 전화해서 …"` → 위와 같음
  - `"라 파스타 02-123-4567 금요일 7시 2명 예약해 줘"` → `targetName: null`, `missing: ["targetName"]`, 계획 카드

  README(`README.md` 「전화 거는 방식」 마지막 항목)는 실패하는 문장을 "계획 카드가 열린다"고 정확히 적었다. 실패 문장을 된다고 주장하는 곳은 없다. 그러나 되는 문장이나 "<이름>에 전화해서 …" 꼴 안내는 README와 progress 어디에도 없다. progress §E.4의 `debt_carried` "카운트다운이 끝나 작업이 열리는 흐름의 소유자 화면 확인 미완", `owner_checks_pending` 첫 항목, §E.3의 "연습 서버 웹 화면 검토는 아직"은 소유자 브라우저에서 위 첫 문장으로 카운트다운에 닿았다는 관찰과 맞지 않게 낡았다.

## 7. 고치면 좋은 것

- **S1** (`README.md` 「전화 거는 방식」 연습 서버 항목, `.moai/specs/SPEC-AUTOPILOT-001/progress.md` §E.3 "남은 확인"·§E.4 `owner_screen_review`/`debt_carried`/`owner_checks_pending`): 되는 시연 문장 `"라파스타에 전화해서 금요일 7시 2명 예약해 줘 02-123-4567"`과 "연습 서버는 '<이름>에/에게/한테/께 전화·연락' 꼴에서만 이름을 뽑는다"를 더한다. 소유자가 이 문장으로 카운트다운에 닿은 관찰을 기록하고 해당 빚 항목을 고친다. [취소]·끝까지 기다림 확인 여부는 남은 확인으로 둔다.
- **S2** (`packages/kolbi_core/lib/src/autopilot/autopilot.dart:87-120` `_notRegion`): `스시로` 같은 상호와 흔한 `…로` 합성어가 지역으로 읽힌다. 예외 목록에 `스시로`를 더하거나, `로` 끝말은 3자 이상 + 숫자·`대로`·`길` 패턴처럼 좁히는 방안을 검토한다. 고르면 표에 한 줄을 더한다. 아니면 acceptance 잔여 위험에 이 예를 적는다.
- **S3** (`app/lib/features/places/place_search_screen.dart:97-104`): 서버 정보가 늦게 오면 자동 고르기를 조용히 건너뛰는 비결정성. 짧게 기다리거나 잔여 위험에 적는다.
- **S4** (`app/lib/features/calls/presentation/auto_dial_screen.dart:276`, `:288`): [수정]·[취소]가 `_done`만 세우고 `_phase`를 바꾸지 않는다. 이동이 실패하는 드문 경우(예: `cancelAutoDial`의 32회 한도) 화면에 "N초 뒤 전화할게요"가 멈춘 채 남는다. 동작에는 문제가 없으나 `paused`로 바꾸는 쪽이 안전하다(정보).

## 8. 실험 기록 (scratchpad, 저장소 밖)

- `…/scratchpad/probe/bin/probe.dart`: `kolbi_core`를 path 의존으로 가져와 28줄 표, 지역 낱말 38개, 적대적 검색어 12개, `autoDialReady` 적대 입력 11개, `CallStartMode.parse` 5개를 실행했다.
- 8796 연습 서버의 `/v1/config`는 `{"provider":"simulated","brain":"heuristic","realCalls":false}`를 돌려주었다. 위 3개 문장으로 `/v1/intake`를 불렀다. 실험 뒤 8796을 끈 것(`stopped`)과 8797·8790이 살아 있는 것을 확인했다.
