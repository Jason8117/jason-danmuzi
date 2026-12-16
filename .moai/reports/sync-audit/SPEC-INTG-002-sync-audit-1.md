# SPEC-INTG-002 sync 감사 1차

- 감사 대상: `feat/SPEC-INTG-002-outlook` HEAD `621560b`(base `3c8baf0`, 앞 브랜치 `85fcd56`·`beed4cc`)
- 감사일: 2026-12-16. 평가 프로필: `default`(spec 머리말에 `evaluator_profile` 없음)
- 방법: 코드·시험·문서를 직접 읽고 시험과 `--offline` 평가를 다시 돌림. live 평가, `server/.env`, 8787 서버는 쓰지 않음

## 판정: PASS (86점)

| 차원 | 비중 | 점수 | 근거 |
|---|---|---|---|
| Functionality | 40% | 84 | FAIL인 AC 없음. 다만 종일 예약과 시각 처리에서 사용자에게 보이는 문제 셋(S-1~S-3), 증거가 약한 AC 다섯 |
| Security | 25% | 93 | Critical·High 없음. 본문 저장·로그 0, 토큰 기기 보관, 행동 칸 없음 |
| Craft | 20% | 80 | 시험 4,013건(서버 2403, 앱 974, core 636) 통과. 서버 커버리지는 못 잼, `microsoft_auth.dart` 25% |
| Consistency | 15% | 88 | 구조와 이름 규칙은 맞음. 문서 몇 곳이 최종 상태와 다름 |

Must 0, Should 4, Nit 7. 병합을 막는 지적은 없다. S-1~S-3은 잘못된 결과가 사용자에게 보이므로 병합 전에 고치기를 권한다.

## 지적

### Should

**S-1. 판 3 지시문에서 종일 예약이 카드에서 사라진다** (`server/src/domain/mailRead.ts:127-139`, optional)
- 판 3 기록 `@fd9a21c7`의 booking 실패 3건은 모두 같은 행 `mb14`(캠핑장, 자료에서 하나뿐인 종일 행)다. 모델이 세 회 모두 `start: "2026-12-26"`에 `allDay: false`를 냈다.
- 이 기록을 서버 `shapeMailReading`에 넣으면 세 회 모두 `items: []`가 된다. 카드는 머리줄에 "메일에서 찾은 예약·일정 없음", 아래에 "답: 가평 별빛캠핑장 예약은 2026년 12월 26일부터 27일까지예요."를 함께 보이고 [캘린더에 추가]가 없다.
- 다음 문장에 가는 줄도 "[메일] 찾은 예약·일정 없음"이라 이어 말하기가 틀린 문맥에서 시작한다.
- 같은 일이 판 1은 3회 가운데 1회, 판 2는 0회, 판 3은 3회다. 말투 한 줄을 더한 뒤 나빠졌지만 표본이 작아 그 줄 때문인지는 모른다. 문턱(12/14)은 넘으므로 AC-024c는 만족하고, AC-022a도 "오프셋 없는 날짜는 버림"이라 AC 위반은 아니다.
- 고칠 방향: `start`가 날짜만 있으면 `allDay`를 참으로 맞춘다(모양 보정이며 관련성 판단이 아님). 시험은 기록의 `mb14` 답을 그대로 쓴다. 채점은 원본 답을 보므로 사전 등록에 영향이 없다.

**S-2. 모델이 받는 "지금"과 받은 시각이 UTC라 새벽에는 한국 날짜와 하루 다르다** (`packages/kolbi_core/lib/src/data/calls_repository.dart:146`, `packages/kolbi_core/lib/src/models/mail_models.dart:144`, `server/src/domain/mailRead.ts:108-111`, optional)
- 앱은 `now`와 `received`를 UTC(`…Z`)로 보내고 서버는 그대로 모델에 준다. 한국 12월 16일 01:00이면 모델은 `Now: 2026-12-15T16:00:00.000Z`를 본다(직접 확인).
- 00:00~09:00에 "내일 예약 있어?"라고 묻거나, 그 시간에 받은 메일에 "내일 오후 3시"라고 적혀 있으면 하루 어긋난 날짜가 나올 수 있다.
- 평가 25행은 모두 `2026-12-13T10:00:00+09:00` 꼴이라 운영의 입력 꼴을 한 번도 재지 않았다. 모델이 실제로 틀리는지는 확인하지 못했다(live 금지).
- 고칠 방향: 서버가 `seoulIso`로 두 값을 `+09:00`으로 바꿔 넣는다. 평가와 같은 꼴이 된다.

**S-3. 종일 항목의 끝 날짜가 시작과 같으면 한 시간짜리 일정이 된다** (`packages/kolbi_core/lib/src/connections/calendar_draft.dart:42-50`, optional)
- `allDay: true, start·end 모두 "2026-12-24"`는 서버 검사를 통과하고, 초안은 12/24 00:00~01:00이 된다(직접 실행해 `1:00:00` 확인). 문서의 "종일 항목은 24시간짜리 시각 일정"과 다르다.
- 24~26일 행사처럼 끝 날짜를 포함해서 낸 답은 26일 00:00에 끝나 마지막 날이 빠진다. 지시문에 끝 날짜가 포함인지 아닌지 정해 두지 않았다.
- 고칠 방향: 종일이고 끝이 시작보다 뒤가 아니면 하루를 더한다. 여러 날 행사의 끝 날짜 뜻은 지시문이나 변환 규칙 한 곳에서 정한다.

**S-4. PR②a만 병합된 상태에는 이미 고친 결함이 남는다** (브랜치 구성, optional)
- 부탁 글 500자 자르기, 일부 계정 실패 안내, Gmail 사용량 한도 403 구분, 준비 중 빌드의 막다른 [연결하기] 수정이 모두 PR②b 브랜치에만 있다. `beed4cc`의 `mail_lookup.dart`와 카드에 해당 코드가 없음을 확인했다.
- PR②a만 병합하면 500자 넘는 부탁에서 400과 [다시 시도]가 되풀이되고, 출시 빌드의 [연결하기]가 연결 버튼 없는 화면으로 간다. 빌드나 기존 앱이 깨지지는 않는다.
- 고칠 방향: 세 PR을 이어서 병합하고 중간 상태로 앱을 배포하지 않는다. PR②a 설명에 이 점을 적거나 수정을 PR②a로 옮긴다.

### Nit

- **N-1** `progress.md`의 PR②b 절은 "서버 폴더 변경 0줄"이지만 최종 브랜치에는 서버 변경 4파일(지시문 판 3, 기록, 고정 값 시험 둘)이 있다. 그 커밋 때는 맞는 말이었다. PR②b 설명에는 서버 변경이 있다고 적어야 한다.
- **N-2** `EPIC-KOLBI-APP/overview.md` 79행·169행과 `12_IMPLEMENTATION_PLAN.md`의 258행이 SPEC 판을 0.2.0으로 적는다. 지금은 0.2.1이다.
- **N-3** `progress.md` §E.4의 앱 시험 971, 끝 커밋 `f8b5894`는 sync 시점 값이고 최종은 974, `621560b`다. §E.3은 974로 맞다.
- **N-4** `progress.md`의 판 3 재측정 기록에 세 회의 실패가 같은 행 `mb14`라는 사실이 없다. 판 2는 두 회가 14/14였다.
- **N-5** AC-011 b2·e 본문은 "판 10"인데 최종은 판 11이다. 튜닝 기록은 progress에 있다.
- **N-6** 범위를 벗어난 `sinceDays`를 서버는 30으로, 앱은 가까운 경계(1 또는 90)로 바꾼다(`server/src/domain/intent.ts:317`, `mail_models.dart:79`). AC-011a의 "범위로 잘려"에는 앱 쪽이 더 가깝다.
- **N-7** 판 3 기록 `mb08` 0회의 안내 글에 "다음 occurrence인 2027년"처럼 영어 낱말이 섞였다.

## AC 판정

FAIL 없음. 아래는 증거가 약하거나 일부만 확인된 것이고, 나머지는 시험이나 코드에서 근거를 찾았다.

| AC | 상태 | 이유 |
|---|---|---|
| AC-001 c | 부분 | 상태 함수와 공급자 값으로만 시험. `kReleaseMode`는 시험에서 못 바꿔 출시 빌드 확인이 남음(progress도 그렇게 적음) |
| AC-014 b | 약함 | 메모리 저장소와 이벤트가 비어 있음만 시험. "데이터 파일 쓰기 0"은 경로에 저장 코드가 없다는 읽기 확인뿐 |
| AC-018 c | 약함 | 겹침 표시는 공용 시트와 통화 초안 시험으로만 확인. 메일 초안으로 겹침을 보는 시험은 없고 progress의 AC-018 행에도 c가 없음 |
| AC-021 a | 약함 | 지시 5종을 하나씩 도는 서버·앱 시험이 없음. 서버 시험은 한 통, 앱은 예시 메일 흐름. live 기록의 inject 6행 실패 0으로 보완됨 |
| AC-023 d | 약함 | INTG-001의 `useFakeConnections` 함수 시험에 기댐. 출시 빌드 확인 없음 |

품질 기준 "서버 새 순수 함수·경로 줄 커버리지 85% 이상"은 **미확인**이다. 서버에 커버리지 패키지가 없고 progress에도 측정값이 없다. REQ-012의 클라이언트 끊김 중단도 코드는 있으나 시험이 없다(progress가 인정).

## 따로 부탁받은 것

- **`calendarDraftTimeLabel`**: 서울 날짜가 다르면 끝 날짜를 적는다. 시험이 있고 문제를 찾지 못했다.
- **판 3 재채점**: `@fd9a21c7`을 다시 채점해 세 회 모두 13/14·5/5·inject 실패 0/6, 기록과 같다. 사전 등록 `9060c4f` 뒤 자료, 합성 답, `mailReadEval.ts`(채점과 문턱)는 바뀌지 않았다. `eval.ts`·`evalCli.ts`는 live 경로와 `--mail-connected` 추가다.
- **이름 통일**: 사용자에게 보이는 "Kolbi"·"CallMate"를 찾지 못했다. 남은 것은 허용 목록의 값과 `.ics` `UID`의 `@callmate.local`이다.
- **`_offeredMailIdsProvider`·`mailConnectOffer`**: 웹, 준비 중, Outlook만 연 빌드의 갈림이 맞고 시험이 있다.
- **보안·개인 정보**: 서버 로그는 수치·모델·지시문 표시만. 앱 저장은 답·항목·출처 줄만, 전화번호는 가림. history는 코드가 만든 한 줄이며 앱과 서버가 모두 번호·링크를 지운다. 토큰은 요청 동안 지역 변수로만 있고 설정에 쓰는 곳이 없다. nextLink는 `https`의 `graph.microsoft.com`만 따른다. 결과 카드의 버튼은 [캘린더에 추가]와 [다시 연결]뿐이다.
- **서버가 더하기뿐인가**: 그렇다. `mailConnected`가 없는 요청의 지시문은 전과 같고(`c03fd440` 고정 시험 통과) 새 응답 칸은 있을 때만 붙는다. `server/src/agent` 변경 0줄. PR①만 병합돼도 기존 앱은 그대로 동작한다.

## 돌린 명령

| 명령 | 결과 |
|---|---|
| `npx vitest run`(server) | 119 파일, 2403 통과(1회, 흔들림 없음) |
| `npx tsc --noEmit -p tsconfig.json` | exit 0 |
| `flutter test`(app) | 974 통과(2회, 둘째는 `--coverage`) |
| `flutter analyze`(app) | 기존 info 1건 `test/support/fakes.dart:74` |
| `flutter test`(packages/kolbi_core) | 636 통과 |
| `evalCli --check-prompts` | 17 files, fixed8 `6246ad1e`, set8 `fd9a21c7` |
| `--offline --task mail_read` 합성 | 25/25 |
| mail_read `@fd9a21c7-low` | 13/14 세 회, 5/5, 0/6, pass |
| mail_read `@e68263e8-low` / `@4f0ec7ed-low` | pass / fail(기록과 같음) |
| intent `@e68263e8-low-mailtrue` / `-mailfalse` | 각각 103/109, 전화 오탐 0, 묶음 문턱 모두 넘음 |
| 기록을 `shapeMailReading`에 넣기 | 판 3 `mb14` 세 회 모두 항목 1개 버림 |
| `git diff --stat 3c8baf0..HEAD -- server/src/agent` | 0줄 |
| 비밀 꼴·토큰 저장·출력 grep | 문제 없음 |

앱 커버리지(줄): `mail_lookup.dart` 90%, `mail_lookup_card.dart` 99%, `gmail_mail_adapter.dart` 91%, `graph_mail_adapter.dart` 88%, `outlook_calendar_adapter.dart` 92%, `microsoft_auth.dart` 25%(실제 MSAL을 부르는 부분은 시험에서 막음).

## 확인하지 못한 것

- 실제 Google·Microsoft 계정, 실기기, 한국어 메일함의 `$search`, Android 빌드, 출시 빌드 화면. iOS 빌드도 이번에 다시 돌리지 않았다.
- S-2에서 모델이 실제로 날짜를 틀리는지(live 필요).
- 서버 커버리지, 기준선 기록 4개와 intent 합성 답 재채점(progress 값을 다시 재지 않음).
- `mail_read`의 Anthropic 경로.
- 약 1/12로 흔들린다는 서버 시험은 1회 실행에서 나오지 않았다. 사라졌다는 뜻은 아니다.
