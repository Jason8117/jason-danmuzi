# SPEC-ROUTINE-001 설계 (0.1.2)

`spec.md`의 요구사항을 실제 모양으로 옮긴 계약·표·규칙이다. 근거와 줄 번호는 `research.md`, 변경 파일은 `plan.md` §B다. 아래 D1~D12는 이 문서의 절 번호이며, 에픽 결정(D-1~D-15)이나 OD(열린 결정)와 다르다.

## D1. 서버 계약 — `/v1/routines`

모든 경로는 지금의 `/v1/` 토큰 규칙을 그대로 탄다(토큰이 없거나 틀리면 401, `server/src/http/app.ts:162-167`). 메서드는 `GET`·`POST`·`DELETE`만 쓴다. 웹 화면 검토에 쓰는 CORS 허용 목록이 이 셋뿐이고(`app.ts:132`), 앱 `ApiClient`도 이 셋만 있기 때문이다(`api_client.dart:48-54`). 그래서 고치기·멈추기·다시 켜기는 `POST`로 둔다.

| 경로 | 본문 | 성공 | 실패 |
|---|---|---|---|
| `GET /v1/routines` | — | 200 `{routines: Routine[]}`, 만든 순(오래된 것 먼저) | — |
| `POST /v1/routines` | `RoutineInput` | 201 `Routine` | 400 `invalid_request`, 409 `routine_limit`, 500 `routine_save_failed` |
| `POST /v1/routines/:id` | `RoutinePatch`(바꿀 칸만) | 200 `Routine` | 400, 404 `routine_not_found`, 500 |
| `POST /v1/routines/:id/pause` | — | 200 `Routine`(`enabled: false`) | 404, 500 |
| `POST /v1/routines/:id/resume` | — | 200 `Routine`(`enabled: true`) | 404, 500(한도는 멈춘 것까지 세므로 다시 켜기에서는 409가 나지 않음, D1.2) |
| `DELETE /v1/routines/:id` | — | 204 | 404, 500 |

`:id`는 `z.uuid()`로 검사한다(`TaskParams`와 같은 방식, `server/src/http/schemas.ts:73`). 형식이 틀리면 400이다.

조립에 반복이 없을 때: `AppDeps.routines`는 선택값이다. 값이 없으면 `buildApp`은 `/v1/routines` 경로 여섯을 등록하지 않으므로 Fastify 기본 404가 난다(`app.ts`에는 따로 둔 404 처리기가 없다). 앱은 이 404를 옛 서버와 똑같이 읽는다. `routines`를 넘기지 않는 기존 시험(`app.test.ts` 등)은 그대로 돈다. `createContainer(config, store, log, routineStore?)`의 넷째 인자도 선택값이고 기본값은 `new InMemoryRoutineStore()`다. 그래서 세 인자로 부르는 기존 시험(`server/src/places/placeSearch.test.ts:194`)이 바뀌지 않는다. 실제 기동(`index.ts`)만 `JsonFileRoutineStore`를 넘긴다.

### D1.1 모양

```ts
type RoutineFreq = "daily" | "weekly" | "monthly";
interface RoutineSchedule {
  freq: RoutineFreq;
  time: string;            // "HH:mm", 00:00~23:59, 서울 벽시계 시각
  weekdays?: number[];     // weekly만: ISO 요일 1(월)~7(일), 겹침 없이 오름차순으로 정리해 저장
  dayOfMonth?: number;     // monthly만: 1~31
  tz: "Asia/Seoul";        // 이번 SPEC에서는 이 값만(OD-6)
}
interface Routine {
  id: string;              // uuid
  kind: "reminder";        // 설계서 §4.4. 이번 SPEC의 유일한 값
  title: string;           // 1~40자(공백 정리 뒤)
  schedule: RoutineSchedule;
  openUrl: string | null;  // D7 규칙을 지난 주소, 없으면 null
  enabled: boolean;
  createdAt: string;       // ISO
  updatedAt: string;
  version: number;         // 만들 때 1, 바뀔 때마다 +1
}
```

`RoutineInput`: `{title, schedule, openUrl?}`(`enabled`는 늘 `true`로 시작). `RoutinePatch`: `{title?, schedule?, openUrl?}` 가운데 하나 이상, `openUrl: null`은 지우기. `openUrl`이 앞뒤 공백을 다듬은 뒤 빈 문자열(`""`, `"   "`)이면 `null`(주소 없음)로 바꿔 저장한다. 만들기에서는 주소 없는 반복이 되고, 고치기에서는 지우기와 같다. 앱도 H06의 빈 여는 곳 칸을 `null`로 보낸다. 모르는 칸은 버린다(zod 기본). `schedule`은 통째로 바꾼다(부분 병합 없음).

검증(zod `superRefine`, 메시지는 고정 문구만 쓰고 입력 값을 되풀이하지 않는다):

- `weekly`인데 `weekdays`가 없거나 비면 400. `daily`·`monthly`에 온 `weekdays`는 버린다.
- `monthly`인데 `dayOfMonth`가 없으면 400. 다른 `freq`의 `dayOfMonth`는 버린다.
- `time`은 `^([01]\d|2[0-3]):[0-5]\d$`.
- `tz`가 없으면 `"Asia/Seoul"`로 채우고, 다른 값이면 400.

### D1.2 판·멈춤의 뜻

- 멈춤·다시 켜기·고치기·만들기는 모두 `version`을 1 올리고 `updatedAt`을 바꾼다. 이미 멈춘 것을 다시 멈추면 바뀐 것이 없으므로 `version`을 올리지 않고 200으로 같은 값을 준다(이벤트도 없음). 다시 켜기도 같다.
- 개수 한도(OD-11): 모든 반복(켜짐·멈춤 합계) 10개. 11번째 만들기는 409 `routine_limit`. 멈춘 것도 세므로 다시 켜기가 한도를 넘는 일은 없다. 한도 검사는 D2의 직렬 구간 안에서 하므로, 9개에서 만들기 둘이 동시에 와도 하나만 201이다.

## D2. 서버 모듈 `routines`와 저장

```
server/src/routines/
├── types.ts           Routine, RoutineSchedule, RoutineInput, RoutinePatch, RoutineError
├── openUrl.ts         checkOpenUrl(value) → {ok: true, url} | {ok: false}   (D7)
├── routineStore.ts    RoutineStore 포트, InMemoryRoutineStore, JsonFileRoutineStore
└── routineService.ts  RoutineService: list/create/update/pause/resume/delete, 버스 발행
```

의존 규칙(설계서 §4.2 표 "routines: domain, store 포트 / providers 금지"를 구체화, 구조 시험으로 고정):

1. `routines/`의 비시험 파일은 같은 폴더(`./`), `../events/eventBus.js`(타입·발행), `../logger.js`(타입), `node:fs/promises`·`node:path`(저장소 파일만), `node:crypto`(`randomUUID`), `zod`만 가져온다. `providers/`, `brain/`, `services/`, `http/`, `places/`, `store/taskStore`는 가져오지 않는다.
2. `http/app.ts`는 `routines/routineService.js`의 타입과 `routines/types.js`의 `RoutineError`만 알고, `JsonFileRoutineStore`를 모른다(조립은 `container.ts`).
3. `routines/`에 `any`가 없다.

저장(OD-4):

- 파일 하나, JSON 배열 `Routine[]`. 실제 경로는 `loadConfig`가 한 번만 계산해 config의 `routinesFile`에 싣는다: `ROUTINES_FILE` 환경 변수가 있으면 그 값, 없으면 `DATA_FILE`과 같은 폴더의 `routines.json`(`dirname(DATA_FILE)/routines.json`). `index.ts`는 이 `routinesFile`만 쓰고 경로를 다시 계산하지 않는다. 그래서 따로 띄운 시험 서버가 임시 `DATA_FILE`을 쓰면 반복도 그 임시 폴더에 쓰이고, 개발 서버의 `data/`를 건드리지 않는다(에픽 D-11).
- 작업 저장소(`tasks.json`)의 형식·코드는 바꾸지 않는다.
- 같은 파일 방어: `loadConfig`가 계산한 실제 반복 경로(`routinesFile`)와 `DATA_FILE`을 `path.resolve`로 풀어 같으면 기동을 거절한다(오류 메시지는 "the routines file must differ from DATA_FILE"이며 경로 값은 싣지 않음). 명시한 `ROUTINES_FILE`뿐 아니라 기본 경로도 같은 검사를 받으므로, `DATA_FILE=…/routines.json`에 `ROUTINES_FILE`이 없는 설정도 거절된다. 두 저장소가 같은 파일과 같은 `${path}.tmp`를 번갈아 덮어써 작업 기록을 잃는 일을 막는다. 같은 파일을 가리키는 다른 표기(`./data/../data/tasks.json` 등)도 `resolve` 뒤 같으므로 거절된다. 심볼릭 링크까지 따라가 비교하지는 않는다(잔여 위험).
- 즉시 저장(write-through)과 직렬 구간: 서비스의 변경 연산(만들기·고치기·멈추기·다시 켜기·지우기)은 저장소 하나당 Promise 사슬 하나로 한 줄로 세운다. 한 연산은 사슬 안에서 "지금 목록 읽기 → 검사(존재·한도·바뀐 것 있음) → 새 목록 만들기 → `await store.save(새 목록)`(임시 파일 쓰기 + `rename`) → 성공하면 메모리 목록을 새 목록으로 바꿈 → 이벤트 발행"을 모두 마친 뒤 다음 연산에 넘긴다. 메모리 목록은 저장이 성공한 뒤에만 바뀌므로 따로 되돌릴 일이 없다. 저장이 실패하면 메모리는 그 연산 전 그대로이고 500 `routine_save_failed`, 이벤트를 보내지 않는다. 앞 연산이 실패해도 사슬은 끊기지 않고 다음 연산이 실패 전 상태 위에서 돈다. 목록 읽기(`GET`)는 사슬을 기다리지 않고 메모리 목록을 바로 준다. 반복 변경은 사용자가 누를 때만 생기므로 늦춰 쓰기가 필요 없고, 그래서 종료 절차(`shutdown.ts`)에 저장 단계를 더하지 않는다.
- 파일이 없으면 빈 목록. JSON이 깨졌으면 기동을 실패시킨다(작업 저장소와 같은 태도, `taskStore.ts:103-105`). 읽은 항목 가운데 모양이 틀린 것은 건너뛰고 개수만 경고로 남긴다(제목·주소는 남기지 않음).
- 로그: 서비스·저장소·경로는 `title`, `openUrl`, `schedule`을 로그에 쓰지 않는다. 저장 실패 경고는 `{path, code}`만(`taskStore.ts:167`과 같은 모양).

## D3. 실시간 이벤트와 옛 앱 호환 (OD-10)

`ServerEvent`(`server/src/events/eventBus.ts:8-10`)에 둘을 더한다:

```ts
| { type: "routine.updated"; routine: Routine }   // 만들기·고치기·멈춤·다시 켜기
| { type: "routine.deleted"; routineId: string }
```

- 스트림 연결 때의 `{type: "snapshot", tasks}`는 바꾸지 않는다(`app.ts:230`). 반복 목록을 스냅숏에 싣지 않는 대신, 앱은 앱 시작·실시간 채널이 다시 이어질 때·당겨서 새로 고칠 때 `GET /v1/routines`를 다시 읽는다.
- 이벤트는 저장이 끝난 뒤에만 보낸다. 바뀐 것이 없는 멈춤·다시 켜기는 보내지 않는다.
- 옛 앱: `CallsRepository.parseEvent`는 모르는 `type`을 `null`로 버리고(`calls_repository.dart:83`), 컨트롤러는 `null`을 적용하지 않는다(`calls_controller.dart:32-35`). 이 SPEC은 이 코드를 바꾸지 않고, 반복 이벤트 두 종류를 넣었을 때 `null`이 나오는 시험을 `kolbi_core`에 더해 고정한다.
- 새 앱: `kolbi_core`의 `RoutinesRepository.parseEvent(json)`가 두 종류만 읽고 나머지는 `null`. 작업 이벤트 해석과 따로 둔다.
- 판 병합: 같은 `id`면 `version`이 큰 쪽을 남긴다(작업과 같은 규칙, `calls_controller.dart:49-50`).

## D4. 다음 알림 시각 — `kolbi_core` 순수 함수

```dart
/// 첫 회차는 [after]보다 엄격히 뒤. 서울 고정 +09:00(1988년 이후 일광 절약 없음). UTC로 돌려준다.
DateTime nextOccurrence(RoutineSchedule schedule, {required DateTime after});
/// [count]개를 이어서. 알림 예약(D5)과 T07 "다음 알림"이 쓴다.
List<DateTime> nextOccurrences(RoutineSchedule schedule, {required DateTime after, required int count});
```

규칙:

1. `after`를 UTC로 바꾸고 `seoulOffset`(`follow_up.dart:8`)을 더해 서울 벽시계 날짜·시각을 얻는다. 계산은 이 벽시계에서 하고, 끝에 9시간을 빼 UTC로 돌린다. `timezone` 패키지를 쓰지 않는다(`kolbi_core`는 순수 Dart, 의존을 늘리지 않음).
2. 같은 시각이면 다음 회차다(엄격히 뒤).
3. 매일: 오늘 그 시각이 뒤면 오늘, 아니면 내일.
4. 매주: 서울 날짜로 오늘(0일)부터 7일 뒤(7일)까지 여덟 날을 차례로 보고, 요일이 목록에 있으면서 그날 그 시각이 `after`보다 엄격히 뒤인 첫 날을 고른다. 7일 뒤를 넣는 까닭은 오늘이 유일한 요일이고 그 시각이 이미 지난 경우(표 7행) 다음 주 같은 요일이 답이기 때문이다. 요일이 하나 이상이면 여덟 날 안에 늘 답이 있다. 7요일을 모두 고르면 매일과 같다.
5. 매월: 그 달의 실제 날 = `min(dayOfMonth, 그 달 마지막 날)`(OD-6, 짧은 달은 말일). 이번 달 그 날 그 시각이 뒤면 이번 달, 아니면 다음 달에서 같은 규칙. 윤년 2월은 29일.

공유 예시 표(시험 고정값, 모든 시각은 서울. `after`는 서울 시각을 UTC로 바꿔 넣는다):

| # | 일정 | `after`(서울) | 기대(서울) | 기대(UTC) |
|---|---|---|---|---|
| 1 | 매일 21:00 | 2026-11-29 20:59 | 2026-11-29 21:00 | 2026-11-29T12:00Z |
| 2 | 매일 21:00 | 2026-11-29 21:00:00 | 2026-11-30 21:00 | 2026-11-30T12:00Z |
| 3 | 매일 00:00 | 2026-11-29 23:59:30 | 2026-11-30 00:00 | 2026-11-29T15:00Z |
| 4 | 매일 09:00 | 2026-12-31 10:00 | 2027-01-01 09:00 | 2027-01-01T00:00Z |
| 5 | 매일 08:00 | 2026-11-30 08:30(= 2026-11-29T23:30Z) | 2026-12-01 08:00 | 2026-11-30T23:00Z |
| 6 | 매주 월·수·금 09:00 | 2026-11-29(일) 10:00 | 2026-11-30(월) 09:00 | 2026-11-30T00:00Z |
| 7 | 매주 금 18:00 | 2026-12-04(금) 18:00:01 | 2026-12-11(금) 18:00 | 2026-12-11T09:00Z |
| 8 | 매주 금 18:00 | 2026-12-04(금) 17:59 | 2026-12-04(금) 18:00 | 2026-12-04T09:00Z |
| 9 | 매주 월~일 07:30 | 2026-12-05(토) 08:00 | 2026-12-06(일) 07:30 | 2026-12-05T22:30Z |
| 10 | 매월 31일 09:00 | 2026-11-29 10:00 | 2026-11-30 09:00(11월 말일) | 2026-11-30T00:00Z |
| 11 | 매월 31일 09:00 | 2026-11-30 10:00 | 2026-12-31 09:00 | 2026-12-31T00:00Z |
| 12 | 매월 29일 09:00 | 2027-02-01 00:00 | 2027-02-28 09:00(평년) | 2027-02-28T00:00Z |
| 13 | 매월 29일 09:00 | 2028-02-01 00:00 | 2028-02-29 09:00(윤년) | 2028-02-29T00:00Z |
| 14 | 매월 30일 09:00 | 2028-02-29 10:00 | 2028-03-30 09:00 | 2028-03-30T00:00Z |
| 15 | 매월 1일 00:00 | 2026-12-31 23:59 | 2027-01-01 00:00 | 2026-12-31T15:00Z |
| 16 | 매월 15일 10:00 | 2026-11-15 09:59 | 2026-11-15 10:00 | 2026-11-15T01:00Z |

`nextOccurrences`: 매월 31일 09:00, `after` 2027-01-31 10:00, `count` 3 → 2027-02-28 09:00, 2027-03-31 09:00, 2027-04-30 09:00.

## D5. 알림 예약 계획 — `kolbi_core` 순수 함수

앱은 "서버 목록 → 예약할 알림 목록"을 순수 함수로 만들고, 플랫폼 예약기는 그 목록을 그대로 건다.

```dart
class AlarmRequest {
  final int id;                 // 1부터 차례로(전체를 지우고 다시 거므로 고정 번호가 필요 없음)
  final String routineId;
  final AlarmRepeat repeat;     // daily(time) | weekly(weekday, time) | monthly(day, time) | once(atUtc)
  final ReminderText text;      // D6
  final String payload;         // jsonEncode({"routineId": ..., "openUrl": ... | null})
}
List<AlarmRequest> alarmPlanFor(Iterable<Routine> routines, {required DateTime now});
```

규칙:

1. `enabled == false`인 반복은 넣지 않는다(멈춤 = 예약 없음).
2. 매일 → `daily` 1개. 매주 → 고른 요일마다 `weekly` 1개(7요일이면 `daily` 1개). 매월 1~28일 → `monthly` 1개. 매월 29~31일 → `once` 2개(`nextOccurrences(count: 2)`), 짧은 달 동작을 플랫폼 반복 일치에 맡기지 않기 위함이다(R7).
3. 반복 하나가 만드는 요청은 많아야 6개(매주 6요일), 반복은 많아야 10개(OD-11)이므로 전체는 60개를 넘지 않는다. iOS의 64개 한도(R1.1) 안이다. 혹시 60을 넘는 입력이 오면(옛 서버, 손으로 고친 파일 등) 번호를 매기기 전에 요청마다 "첫 울림 시각"(반복 요청은 `now`보다 엄격히 뒤의 첫 회차, `once`는 `atUtc`)을 구해 다음 기준으로 정렬하고 앞의 60개만 남긴다: ① 첫 울림 시각이 이른 순 ② 반복의 `createdAt`이 이른 순 ③ 반복 `id`의 문자열 순 ④ 같은 반복 안에서는 규칙 4의 순서. 그래서 시각이 같아도 결과가 하나로 정해진다.
4. 순서와 번호: 남은 요청을 반복의 `createdAt` 순(같으면 `id` 순), 그 안에서 요일(ISO 1~7)·시각 순으로 늘어놓고 `id`를 1부터 매긴다. 같은 입력이면 같은 결과다.

앱의 맞추기(reconcile, 설계 D8): 예약기에 "모두 지우기 → 계획 전부 걸기"를 한다. 그래서 일시정지·삭제·시각 변경·다른 기기에서의 변경이 모두 같은 길로 반영되고, 예약을 따로 기억하는 저장소가 필요 없다. 이 앱은 반복 알림 밖의 로컬 알림을 쓰지 않으므로 전부 지우기가 다른 예약을 해치지 않는다(앞으로 다른 로컬 알림이 생기면 그 SPEC이 이 규칙을 다시 정한다).

"모두 지우기"의 구현은 M6 첫 작업에서 정한다. Android에서 `cancelAll()`이 예약만이 아니라 이미 알림 창에 떠 있는 알림까지 지우는지 확인하지 않았다. 지운다면 21:00 알림이 온 뒤 사용자가 아이콘으로 앱을 열 때 시작 맞추기가 아직 누르지 않은 알림을 지우게 된다. 그 경우 `pendingNotificationRequests()`로 걸린 예약의 id만 얻어 id마다 `cancel`하는 방식으로 바꾼다(떠 있는 알림은 건드리지 않음). 포트 `replaceAll`의 뜻("예약을 이 목록으로 바꾼다")은 어느 쪽이든 같으므로 시험과 화면 코드는 바뀌지 않는다.

## D6. 알림 문구와 잠금 화면 (OD-8)

```dart
class ReminderText { final String title; final String body; }
ReminderText reminderTextFor(String routineTitle);
```

- 제목: `"{가린 제목} 시간이에요"`. 본문: 고정 문장 `"눌러서 바로 열고, 처리는 직접 해 주세요."`(04 §9.1 반복 마감 행을 출석 밖 용도에도 맞게 일반화).
- 가리기: 제목에서 (a) 금액 꼴(`\d[\d,.]*\s*(천|만|억)?\s*원`, `₩\s*\d[\d,]*` — 둘 다 숫자로 시작해야 하므로 `확인.원두`의 `.원`은 금액이 아님), (b) 숫자 사슬(앞에 붙은 `+` 하나와, 숫자와 숫자 사이의 `-`·`.`·공백) 가운데 숫자가 4개 이상인 것을 앞의 `+`까지 함께 지운다(`\+?\d(?:[-. ]?\d)*`로 찾은 뒤 숫자 수를 셈). 공백을 하나로 줄이고 앞뒤를 다듬는다. 비면 `"반복 알림"`. 시각(`9시`), 짧은 숫자(`3일`)는 남는다.
- 본문·제목에 `openUrl`, 전화번호, 금액, 작업 이름·대화 내용은 들어가지 않는다. 반복은 작업과 이어지지 않으므로 대화 내용이 들어갈 길 자체가 없다.
- 알림 채널(Android): id `routine_deadline`, 이름 "마감 알림", 중요도 기본(04 §9.1). iOS 중요도: 기본(Active).

시험 예시 표(입력 제목 → 알림 제목):

| 입력 | 알림 제목 |
|---|---|
| `○○앱 출석` | `○○앱 출석 시간이에요` |
| `쿠폰 마감 010-1234-5678` | `쿠폰 마감 시간이에요` |
| `관리비 5만원 확인` | `관리비 확인 시간이에요` |
| `₩30,000 결제일` | `결제일 시간이에요` |
| `회원번호 1234 5678 출석` | `회원번호 출석 시간이에요` |
| `밤 9시 출석` | `밤 9시 출석 시간이에요` |
| `02.555.0142` | `반복 알림 시간이에요` |
| `확인.원두` | `확인.원두 시간이에요` |
| `+82 10 1234 5678 출석` | `출석 시간이에요` |
| `０１０-１２３４-５６７８ 출석` | `출석 시간이에요` |
| `회비 1,234,567 납부` | `회비 납부 시간이에요` |
| `쿠폰 30,000 사용` | `쿠폰 사용 시간이에요` |
| `5만 3천원 결제` | `결제 시간이에요` |

> sync 감사 1차 후속(S2, 2026-11-29): 위 표의 마지막 네 줄을 더했다. 구현은 숫자로 ASCII 숫자와 전각 숫자(`０`~`９`)를 함께 보고, 숫자 사슬의 구분자에 `,`와 전각 하이픈(`－`)을 더했으며, `원`이 없는 `\d+\s*(천|만|억)` 꼴도 금액으로 지운다. 위 (a)·(b)의 정규식은 처음 설계이고, 실제 꼴은 `packages/kolbi_core/lib/src/routines/reminder_text.dart`가 기준이다. 표의 원래 아홉 줄과 고정 입력 20줄은 그대로 통과한다.

확인 규칙(04 §13.3 잠금 화면 문구 검사): 위 표 아홉 줄과 무작위가 아닌 고정 입력 20줄(번호·금액 섞음)을 넣은 모든 결과의 `title + body`에 정규식 `\d{2,4}[-. ]?\d{3,4}[-. ]?\d{4}`(전화번호 꼴)와 `\d[\d,]*\s*(만|천|억)?\s*원`(금액 꼴), 그리고 입력의 `openUrl`이 없다. 전화번호 꼴의 결과에는 앞의 `+`도 남지 않는다.

### D6.1 일정 글자 `scheduleLabel`

카드(D9.1)·T07(D9.4)·의미 라벨이 함께 쓰는 `kolbi_core`의 순수 함수 `scheduleLabel(RoutineSchedule) → String`이다. 시각은 H06 표시(D9.2 "오후 9:00")와 같은 꼴로 쓴다: 0시는 `오전 12:MM`, 1~11시는 `오전 H:MM`, 12시는 `오후 12:MM`, 13~23시는 `오후 (H-12):MM`이며 분은 늘 두 자리다(`intl`의 `ko` `a h:mm`과 같은 결과지만 `kolbi_core`는 직접 계산한다). 매주 요일은 월→일 순으로 `·`로 잇고, 7요일이면 매일과 같은 글자다.

| 일정 | `scheduleLabel` |
|---|---|
| 매일 21:00 | `매일 오후 9:00` |
| 매일 00:30 | `매일 오전 12:30` |
| 매일 12:00 | `매일 오후 12:00` |
| 매주 [1, 3, 5] 07:30 | `매주 월·수·금 오전 7:30` |
| 매주 [6, 7] 10:00 | `매주 토·일 오전 10:00` |
| 매주 [1..7] 07:30 | `매일 오전 7:30` |
| 매월 25일 09:00 | `매월 25일 오전 9:00` |
| 매월 31일 09:00 | `매월 31일 오전 9:00` |
| 매월 1일 00:00 | `매월 1일 오전 12:00` |

## D7. 여는 주소 규칙 (OD-5)

서버(`routines/openUrl.ts`)와 앱(`kolbi_core` `openUrlCheck`)이 같은 규칙과 같은 예시 표를 쓴다. 서버는 저장 전에, 앱은 열기 직전에 다시 본다(옛 데이터나 손으로 고친 파일 대비).

규칙(허용 목록 방식: 아래 두 꼴만 허용하고 나머지는 모두 거절):

1. 앞뒤 공백을 다듬는다. 다듬은 값이 빈 문자열이면 주소 없음(`null`, D1.1)이고 거절이 아니다. 그 밖에는 1~2,048자여야 하고, 제어 문자·공백·`\`가 있으면 거절.
2. 해석: 서버는 `new URL`, 앱은 `Uri.parse`로 읽는다. 해석 중 나는 예외(`ERR_INVALID_URL`, `FormatException` 등)는 그 자리에서 잡아 거절로 처리한다. 서버는 이 예외를 오류 처리기로 넘기지 않으므로 500이 나지 않고, 예외 객체(입력 주소를 `input` 속성에 담음)가 `request.log.error`에 남지 않는다. 거절 판정 어디에서도 입력 값을 로그에 쓰지 않는다.
3. 사이트 주소: 대소문자를 무시하고 글자 그대로 `https://`로 시작해야 한다. 그 바로 뒤의 권한 부분(다음 `/`·`?`·`#` 전까지)이 비어 있지 않아야 하고 `@`가 없어야 한다(사용자 정보 거절). 그래서 `https:example.com`, `https:/example.com`, `https:///example.com`처럼 WHATWG `new URL`은 바로잡아 주지만 Dart `Uri`는 호스트를 비워 읽는 입력이 두 쪽 모두 같은 글자 검사로 거절된다. 해석한 호스트도 비어 있지 않아야 한다.
4. 앱 주소: `scheme://`로 시작하고 scheme(소문자로 바꾼 값)이 `^[a-z][a-z0-9+.-]{1,31}$` 꼴이며 아래 거절 목록에 없어야 한다. `://`가 없는 꼴(`kakaotalk:open`, `tel:112`)은 거절한다. 실제 앱 딥링크는 거의 모두 `scheme://` 꼴이고, 전화·문자·메일·스크립트 주소는 흔히 `//` 없이 쓰이므로 이 조건만으로도 한 겹이 더 생긴다.
5. 거절 목록(소문자 비교). `http`는 목록으로 거절하고, `https`는 목록에 넣지 않는다. `https`는 규칙 3으로만 허용되며, 규칙 3을 지나지 못한 `https` 꼴(`https:example.com` 등)은 규칙 3·4 어느 쪽도 지나지 못해 거절된다(규칙 4는 `https` scheme을 앱 주소로 보지 않는다).
   - 웹·스크립트·로컬 자원: `http`, `javascript`, `vbscript`, `data`, `blob`, `file`, `filesystem`, `content`, `about`, `chrome`, `chrome-extension`, `view-source`, `ws`, `wss`, `ftp`
   - Android 의도 주소: `intent`, `android-app`
   - 전화·문자·메일·영상 통화: `tel`, `telprompt`, `sms`, `smsto`, `mms`, `mmsto`, `imessage`, `mailto`, `facetime`, `facetime-audio`, `facetime-group`, `facetime-prompt`, `facetime-audio-prompt`, `sip`, `sips`, `callto`, `wtai`
   - 앱 설치·설정·단축어: `itms`, `itmss`, `itms-apps`, `itms-appss`, `itms-services`, `market`, `shortcuts`, `prefs`, `app-prefs`, `app-settings`
6. 거절이면 서버는 400 `invalid_request`(메시지 "openUrl is not allowed", 값은 되풀이하지 않음), 앱은 열지 않고 반복 상세(T07)를 연다(D9).

거절 목록을 이렇게 정한 이유: 이 앱은 긴급·특수 번호를 막는 전화 앱이라, `tel:`만 막고 `telprompt:`·`facetime:`·`sip:`·`callto:`를 열어 두면 같은 동작(OS 전화·통화 화면 열기)을 이름만 바꿔 우회할 수 있다(OD-5의 "전화·문자·메일 등"). 앱 설치·설정 화면·단축어 실행은 "이미 있는 앱이나 사이트를 바로 연다"는 목적 밖이고, 단축어(`shortcuts://run-shortcut`)는 사용자가 만든 임의 동작을 실행할 수 있어 막는다. 반면 카카오톡·스카이프처럼 OS가 아닌 개별 앱의 주소는 그 앱이 자기 화면을 열고 사용자가 직접 처리하므로 허용한다(목록에 없는 scheme은 모두 앱 주소로 본다). 쓰는 사람이 공유 `API_TOKEN`을 가진 소유자 쪽이라 위험은 중간이지만, 설계가 밝힌 기준과 맞춘다.

서버와 앱의 같은 판정: 해석기가 다르므로(WHATWG `new URL`과 Dart `Uri`) 규칙 3·4의 글자 검사를 해석보다 먼저 하고, 아래 표를 두 언어 시험(`openUrl.test.ts`, `kolbi_core` `routines_test.dart`)이 같은 줄 그대로 고정해 판정이 갈리지 않게 한다. 표에 없는 입력의 차이는 잔여 위험으로 둔다.

예시 표:

| 입력 | 결과 |
|---|---|
| `https://m.example.com/attend?x=1` | 허용 |
| ` https://example.com ` | 허용(다듬은 값으로 저장) |
| `kakaotalk://open` | 허용 |
| `myapp://event/123` | 허용 |
| `http://example.com` | 거절 |
| `javascript:alert(1)` | 거절 |
| `JavaScript:alert(1)` | 거절 |
| `data:text/html,x` | 거절 |
| `file:///etc/passwd` | 거절 |
| `intent://scan/#Intent;scheme=zxing;end` | 거절 |
| `tel:01012345678` | 거절 |
| `https://user:pw@example.com` | 거절 |
| `https://exa mple.com` | 거절 |
| `example.com` | 거절(scheme 없음) |
| `https://` | 거절(호스트 없음) |
| 2,049자 `https://…` | 거절 |
| `HTTPS://Example.com/a` | 허용(대소문자 무시, 다듬은 값 그대로 저장) |
| `https:example.com` | 거절(`https://`로 시작하지 않음) |
| `https:///example.com` | 거절(권한 부분 빔) |
| `telprompt:112` | 거절 |
| `TelPrompt:119` | 거절 |
| `telprompt://01012345678` | 거절(거절 목록) |
| `facetime://x` | 거절 |
| `facetime-prompt://01012345678` | 거절 |
| `sip://user@example.com` | 거절 |
| `itms-services://?action=download-manifest` | 거절 |
| `shortcuts://run-shortcut?name=x` | 거절 |
| `kakaotalk:open` | 거절(`://` 없음) |
| `https://a.com:99999/` | 거절(포트가 65535를 넘음) |
| `https://a%20b.com` | 거절(호스트에 `%`) |
| `https://a%00.com` | 거절(호스트에 `%`) |
| `https://ex%2Fample.com` | 거절(호스트에 `%`) |
| `""`, `"   "` | 주소 없음(`null`, 거절 아님) |

> sync 감사 1차 후속(S3, 2026-11-29): 표 밖 입력에서 서버는 거절하고 앱은 허용하던 네 줄을 표에 더했다(이제 33줄, 입력 34개). 두 구현 모두 규칙 3의 권한 부분에 `%`가 있거나 포트가 65535를 넘으면 해석 전에 글자 검사로 거절한다. 그래서 `https://a%41.com`처럼 다른 퍼센트 인코딩 호스트도 두 쪽 모두 거절된다(전에는 둘 다 허용).

## D8. 앱 구조

### D8.1 파일과 경계

```
app/lib/features/routines/
├── routines_controller.dart          목록 상태(불러오는 중·있음·없음·옛 서버·오류), 판 병합, 맞추기 호출
├── routine_group.dart                업무 "반복" 묶음 몸통과 CMP-24 반복 작업 카드
├── routine_sheet.dart                SCR-H06·CMP-25 반복 설정 시트
├── routine_detail_screen.dart        SCR-T07 반복 상세·편집
├── notification_consent_sheet.dart   CMP-23 알림 사전 안내
└── alarms/
    ├── notification_scheduler.dart           포트: permission() · request() · replaceAll(List<AlarmRequest>) · launchPayload() · taps
    ├── platform_notification_scheduler.dart  flutter_local_notifications + timezone 감싸기
    ├── url_opener.dart                       포트: open(String url) → bool
    └── platform_url_opener.dart              url_launcher 감싸기
app/lib/shell/routine_feed.dart        routinesRepositoryProvider, notificationSchedulerProvider, urlOpenerProvider,
                                       showRoutineSheet(), 실시간 이벤트 다리, 알림 누름 처리
```

- `flutter_local_notifications`·`timezone`은 `features/routines/alarms/platform_notification_scheduler.dart`에서만, `url_launcher`는 `features/routines/alarms/platform_url_opener.dart`에서만 가져온다. `kolbi_core`·`kolbi_ui`는 셋을 가져오지 않는다(구조 시험).
- 기능 간 import 금지(`architecture_test.dart:75-101`)를 지킨다: 비서·업무 탭은 `shell/routine_feed.dart`를 거쳐 반복 기능을 쓴다. 허용 목록은 비운 채로 둔다.
- 플러그인이 없을 때(위젯 시험, `MissingPluginException`)와 웹(`kIsWeb`)에서 플랫폼 예약기는 `unsupported`를 알리고 아무것도 하지 않는다. 예외를 밖으로 내지 않는다.
- 자동 재시도 끄기: Riverpod 3(`app/pubspec.yaml:14` `flutter_riverpod: ^3.5.0`)은 실패한 로드를 스스로 다시 시도한다(`inbox_screen.dart:25`의 주석이 이를 전제로 쓰였다). 반복 컨트롤러의 공급자는 늘 `null`을 돌려주는 `retry` 함수를 줘서 이 재시도를 끈다. 그래서 옛 서버 404나 시험의 HTTP 400 대역에서 쓸모없는 재요청이 거듭되지 않고, 위젯 시험에 재시도 타이머가 남지 않는다. 다시 읽기는 앱 시작·실시간 채널 다시 이어짐·당겨서 새로 고침·T07 열기 때만 한다. 정확한 API 모양은 M4 첫 작업에서 Riverpod 3.5 소스로 확인한다.
- 시험 도우미: 새 시험(`app/test/routines_test.dart`)은 자기 파일이나 새 `app/test/support/fake_*.dart` 안에 `ProviderScope` 도우미를 따로 둔다. 기존 `app/test/support/shell_support.dart`(`pumpShell`, `:149`)는 고치지 않는다(기존 시험 파일 금지, `plan.md` §B.4).

### D8.2 실시간 다리

작업 컨트롤러가 이미 실시간 채널 하나를 연다(`calls_controller.dart:27-46`). 두 번째 WebSocket을 열지 않기 위해, 작업 컨트롤러가 받은 원문 메시지를 방송 스트림 하나로 내놓고(`liveMessages`), 셸의 `routine_feed.dart`가 이를 듣고 `RoutinesRepository.parseEvent`로 읽어 반복 컨트롤러에 넘긴다. 상태가 `connected`로 바뀔 때마다 목록을 다시 읽는다. 작업 이벤트 처리 코드는 바꾸지 않는다.

### D8.3 기존 시험을 지키는 장치

시험은 `CallMateApp`만 띄우고 `main.dart`를 거치지 않는다(R4). 그래서:

- 앱 시작 때의 첫 맞추기와 알림 누름 처리 등록은 `main.dart`에서만 켠다. 기존 위젯 시험에는 플러그인 호출이 생기지 않는다.
- 업무 탭 "반복" 묶음은 목록을 받지 못했을 때(불러오는 중·오류·옛 서버 404·빈 목록) 지금 문장 "반복할 일을 만들면 여기에 모여요"를 그대로 보인다(`inbox_test.dart:136`). 대체 저장소를 넣지 않은 기존 시험에서는 `flutter_test`의 HTTP 대역이 400을 주므로 오류 상태가 되고, 같은 문장이 보인다(M4 첫 작업에서 확인, R7). 자동 재시도를 껐으므로(D8.1) 오류 상태에서 타이머가 남지 않는다.
- [반복 알림 만들기] 버튼은 목록을 실제로 받았을 때(빈 목록 포함)만 보인다. 기존 시험의 화면 구성은 그대로다.
- 작업이 하나도 없어도 반복이 하나 이상 있으면 업무 탭은 빈 상태 대신 묶음 화면을 보인다. 작업도 반복도 없으면 지금 빈 상태 그대로다(`inbox_test.dart` "empty and error states" 블록 유지).

### D8.4 작업 종류 `reminder` (OD-9)

- `kolbi_core`에 `ReminderTaskKind`(`id` `reminder`, 상태 글자는 작업 상태 그대로, 단계 없음)를 더하고, 셸이 `call`과 함께 등록한다. `kolbi_ui` 쪽은 셸의 `ReminderKindPresenter`(종 아이콘 `Icons.notifications_outlined`, 행은 이름·상태 글자, 상세는 "반복 알림은 업무 탭의 반복에서 볼 수 있어요" 안내)다.
- 서버의 `CallTask`에는 `kind`를 더하지 않는다. 이번 SPEC에서 `kind: "reminder"` 작업을 만드는 서버 경로가 없으므로, 이 등록은 앞으로 회차 작업(F-ROUT-04)이 생겼을 때 "알 수 없는 작업" 대신 종 아이콘 행으로 보이게 하는 자리다. 작업 응답·스냅숏은 한 글자도 바뀌지 않는다(D-1 증명이 쉬워짐).
- `TaskGroups.routines`(`task_groups.dart:21-22`)는 그대로 둔다(늘 빈 `List<CallTask>`). 반복 묶음은 `Routine` 목록에서 따로 계산한다(`routineGroupOrder`, 다음 알림 시각 순, 멈춘 것은 뒤). 시험 `task_groups_test.dart:49`가 그대로 통과한다.

## D9. 화면과 흐름

### D9.1 업무 탭 "반복" 묶음 (CMP-24)

- 머리글 "반복"(지금 `Key('tasks-group-routines')` 그대로) 아래: 반복 카드들(켜진 것은 다음 알림 시각 순, 멈춘 것은 뒤에 만든 순) → [반복 알림 만들기](`OutlinedButton`, 화면의 채운 버튼 수를 늘리지 않음).
- 카드: 종 아이콘 · 제목 · 일정 글자(`scheduleLabel`, D6.1: "매일 오후 9:00", "매주 월·수·금 오전 7:30", "매월 31일 오전 9:00") · 오른쪽 상태 글자("켜짐" / "일시정지"). 멈춘 카드는 흐린 글자. 누르면 T07. 읽기 단위 라벨: "{제목} 알림, {일정}, {켜짐|일시정지}".
- 서버가 404면(옛 서버) 묶음에 지금 문장만 두고 버튼을 숨긴다.

### D9.2 SCR-H06 반복 설정 시트 (CMP-25)

- 진입: 업무 탭 [반복 알림 만들기](빈 칸), 비서의 알림 부탁(D10, 채운 칸), T07의 [시각 바꾸기]·[반복 바꾸기]·[여는 곳 바꾸기](그 반복의 값).
- 위에서 아래: 제목 칸("무엇을 알려 드릴까요", 1~40자) → 반복 칩(매일·매주·매월, 단일 선택 그룹) → 매주면 요일 칩 7개(여러 개), 매월이면 날짜 고르기(1~31, 29~31을 고르면 "짧은 달은 마지막 날에 알려 드려요" 한 줄) → 시각(OS 기본 시각 선택기, 표시는 "오후 9:00". 빈 시트로 열면 기본값 09:00, 표시 "오전 9:00") → 여는 곳 칸(선택, "누르면 열 주소(https:// 또는 앱 주소)", D7 규칙을 앱에서 먼저 확인해 틀리면 "이 주소는 열 수 없어요") → L0 안내 상자(무채색, 종 아이콘: "알림을 드리고, 처리는 직접 해 주세요. 누르면 정한 곳을 바로 열어요." 여는 곳이 비면 둘째 문장은 "누르면 콜비의 반복 화면이 열려요.") → [저장](`FilledButton`).
- 저장 중: 버튼 비활성 + 진행 표시. 저장됨: 시트를 닫고 토스트 "업무의 반복에 넣었어요". 실패: 시트를 두고 "저장하지 못했어요. 잠시 뒤 다시 시도해 주세요"(409면 "반복 알림은 10개까지 만들 수 있어요").
- 이 기기에서 알림을 예약할 수 없으면(웹·플러그인 없음) L0 안내 아래 "이 기기에서는 알림을 받을 수 없어요. 휴대폰 앱에서 받을 수 있어요."를 한 줄 더 둔다. 저장은 된다.

### D9.3 알림 권한 (OD-7)

"물었음"은 OS가 아니라 앱이 기억한다. Android 13 이상의 알림 API는 "아직 안 물음"과 "거부"를 구별해 주지 않고(확인 못 함), 구별하는 흔한 방법인 `permission_handler`는 구조 시험이 `features/assistant/speech/` 안에만 두게 묶어 두었다(`app/test/architecture_test.dart:190-206`). 그래서 `permission_handler`를 쓰지 않는다.

- 앱 값: `SharedPreferences`의 불(bool) 키 `routines.notificationAsked`(기본 없음 = `false`). 사전 안내에서 [계속]을 누른 순간 `true`로 쓰고, 지우지 않는다. 앱은 이미 `SharedPreferences`를 쓴다(`app/lib/core/config/app_settings.dart:6`, `main.dart:13`).
- OS 값: 포트의 `permission()`은 `enabled` / `disabled` / `unsupported` 셋만 돌려준다. Android는 알림 켜짐 여부(`areNotificationsEnabled` 계열), iOS는 권한 확인 API의 켜짐 여부만 읽는다. Android 12 이하는 알림이 기본으로 켜져 있어 `enabled`가 나온다. iOS의 "아직 정하지 않음"은 `disabled`로 읽는다. 22.3.3의 실제 API 이름은 M6 첫 작업에서 확인한다. `request()`는 OS 요청을 하고 그 뒤의 `permission()` 값을 돌려준다.
- 판단(서버 저장이 성공한 뒤): `unsupported`면 아무것도 하지 않는다(D9.2의 안내 줄, REQ-022). `enabled`면 맞추기. `disabled`이고 앱 값이 `false`면 사전 안내(CMP-23): "정한 시각에 알려 드리려면 알림 허용이 필요해요. 알림에는 제목만 보이고 금액이나 번호는 보이지 않아요." + [계속] → 앱 값 `true` → `request()`. `disabled`이고 앱 값이 `true`면 사전 안내 없이 아래 안내 줄만 둔다.
- 처음 설치했는데 사용자가 이미 OS 설정에서 알림을 꺼 둔 경우에도 앱 값이 `false`이므로 한 번은 사전 안내와 요청이 나간다. Android가 창을 띄우지 않고 곧바로 `disabled`를 돌려줄 수 있으며, 그때도 안내 줄로 끝난다.
- 요청 결과 `enabled`: 맞추기. `disabled`: 반복은 저장된 채로 두고, 업무 탭 반복 묶음 위와 T07 위에 "알림이 꺼져 있어 알려 드릴 수 없어요. 설정에서 콜비 알림을 켜 주세요."를 둔다. [설정 열기]는 패키지가 앱 알림 설정 열기를 지원할 때만 둔다(R7, M6 첫 작업에서 확인). 다시 묻지 않는다.
- 앱 시작·T07 열기 때 `permission()`이 `enabled`로 바뀌어 있으면 안내를 거두고 맞춘다. 앱 값은 그대로 `true`다.

### D9.4 SCR-T07 반복 상세·편집

- 경로 `/routines/:id`(`RouteNames.routine`, 업무 갈래). 위에서 아래: 앱 바 제목(반복 제목) → 종 아이콘 + 일정 글자(`scheduleLabel`, D6.1) + 켜짐 스위치(라벨 "{제목} 알림, 켜짐|일시정지") → "다음 알림 {날짜·시각}"(켜졌을 때, `nextOccurrence`, 예: "오늘 오후 9:00", "12월 31일(목) 오전 9:00") 또는 "일시정지 중이에요" → 여는 곳 한 줄(주소의 호스트만, 앱 주소면 "앱 주소", 없으면 "콜비 반복 화면") → [시각 바꾸기] → [반복 바꾸기] → [여는 곳 바꾸기] → [반복 작업 지우기](critical 글자색, `TextButton`).
- 스위치: 끄면 `pause`, 켜면 `resume`. 성공 뒤 맞추기. 실패하면 스위치를 되돌리고 스낵바.
- 지우기: 확인 시트 "이 반복 알림을 지울까요? 지우면 되돌릴 수 없어요." [지우기]/[취소] → `DELETE` → 맞추기 → 업무 탭으로 돌아감.
- 없는 `id`(지워짐): "이 반복 알림은 지워졌어요" 빈 상태.
- 범위 밖: 지난 회차, 연속 일수, 3회 무반응 확인(OD-12).

### D9.5 알림을 눌렀을 때

1. 예약기가 누른 알림의 `payload`(`{routineId, openUrl}`)를 준다(앱이 떠 있을 때 `onDidReceiveNotificationResponse`, 앱이 알림으로 켜졌을 때 `getNotificationAppLaunchDetails`).
2. 반복 목록이 있으면 그 반복을 찾는다. 없거나 멈춤이면 열지 않고 T07(없으면 "지워졌어요" 상태)을 열며 맞춘다. 주소는 늘 목록의 값을 쓰고 페이로드의 `openUrl`은 쓰지 않는다.
3. `openUrl`이 D7을 지나면 `UrlOpener.open`(외부 앱으로). `false`나 예외면 T07을 열고 스낵바 "정한 곳을 열지 못했어요".
4. `openUrl`이 없거나 거절이면 T07을 연다.
5. 목록이 아직 없으면(앱이 막 켜짐) 2초까지 목록을 기다린다. 그 안에 오면 2~4를 따른다. 2초 안에 오지 않거나 목록 읽기가 실패하면 주소를 열지 않고 페이로드의 `routineId`로 T07을 연다. T07은 목록이 오면 그 반복을 보이고(지워졌으면 "이 반복 알림은 지워졌어요"), 사용자는 T07의 여는 곳을 보고 다시 알림을 누르거나 직접 열 수 있다. 지워졌거나 멈춘 반복의 주소가 확인 없이 열리는 일을 막기 위해서다(REQ-021). 대신 망이 느린 기기에서는 알림을 눌러도 곧바로 열리지 않을 수 있다(잔여 위험).

## D10. 비서에서 알림 부탁 알아보기 (OD-3)

`kolbi_core`의 순수 함수 `reminderDraftFor(String text) → RoutineDraft?`. 값이 나오면 비서는 프로필 확인과 `/v1/intake` 호출 없이 바로 H06을 비서 위에 연다(문장은 서버로 가지 않음). 값이 없으면 지금 흐름 그대로다.

판단(둘 다 맞아야 함):

- (a) 알림 요청 말: `알려 줘`, `알려줘`, `알려 주세요`, `알려주세요`, `알림`, `깨워 줘`, `챙겨 줘` 가운데 하나.
- (b) 반복 말: `매일`, `날마다`, `매주`, `매달`, `매월`, `평일`, `주말`, 요일 낱말 가운데 하나. 요일 낱말은 다음 셋이다.
  - 온전한 요일: `월요일`~`일요일`(뒤에 `마다`·`에`가 붙어도 됨).
  - 요일 글자 묶음: 띄어쓰기로 나뉜 한 낱말(뒤에 붙은 `마다`·`에`를 떼고 본 것)이 요일 글자(`월화수목금토일`)로만 되어 있고, 글자가 3~7개이며, 겹침 없이 월→일 순인 것. 글자 사이에 `·`나 `,`가 있으면 빼고 센다. 예: `월수금`, `월화수목금`, `월·수·금마다`.
  - 예외 하나: 두 글자 `토일`도 요일 묶음으로 본다(주말과 같음).
  - 두 글자 묶음(`수금`, `금일`, `월화` 등)과 한 글자(`금`, `일`)는 요일 낱말이 아니다. `수금`(돈 걷기), `금일`(오늘)처럼 흔한 낱말과 겹치기 때문이다. 이런 경우 사용자는 `수요일`처럼 온전히 쓰거나 시트에서 고친다.
- 전화 말(`전화`, `통화`, `걸어`, `물어봐`, `예약`, `문의`)이 있으면 값 없음(반복 전화는 F-ROUT-04, 범위 밖).

채우기(시트에서 모두 고칠 수 있다):

- 반복: `매일`·`날마다` → 매일, `평일` → 매주 월~금, `주말`·`토일` → 매주 토·일, 요일 낱말 → 매주 그 요일들, `매달`·`매월` + `N일` → 매월 N일(1~31, 날이 없으면 매월 1일). 요일 낱말 없이 `매주`만 있으면 매주 월요일. 여러 말이 함께 있으면 요일 낱말 > `평일`·`주말` > `매주` > `매달`·`매월` > `매일` 순으로 하나만 쓴다.
- 시각: (`오전`|`아침`|`새벽`|`낮`|`오후`|`저녁`|`밤`)? + `N시`(0~23) + (`M분`|`반`)?. `반`은 `N시` 바로 뒤에 붙이거나 띄어 쓴 독립 낱말일 때만 30분이다(`7시반`, `7시 반`, `7시 반에`). `반찬`·`반납`처럼 다른 낱말의 첫 글자면 시각이 아니고 제목에 남는다. 시각이 없으면 09:00. 시(N)는 앞말에 따라 다음과 같이 바꾼다.
  - `오전`·`아침`·`새벽`: 12시 → 0시, 그 밖은 그대로.
  - `낮`: 12시 → 12시, 1~6시 → N+12, 7~11시 → 그대로.
  - `오후`·`저녁`: 12시 → 12시, 1~11시 → N+12.
  - `밤`: 12시 → 0시(자정), 1~4시 → 그대로(새벽), 5~11시 → N+12.
  - 앞말 없음: N 그대로(12시는 정오).
- 제목: 문장에서 알림 요청 말, 반복 말, 요일 낱말, 매월의 날 말(`N일`), 시각 말을 지운다. 조사 `에`·`마다`·`까지`는 그렇게 지운 말(시각·날·반복·요일 낱말) 바로 뒤에 붙어 있을 때만 함께 지운다(`9시에`, `25일에`, `주말마다`, `월수금에`). 다른 낱말 안이나 뒤의 같은 글자(`관리사무소에`, `바다`)는 남긴다. 남은 낱말 사이 공백을 하나로 줄이고 앞뒤를 다듬는다. 40자 상한, 비면 "반복 알림".

예시 표(시험 고정값):

| 문장 | 결과 |
|---|---|
| `○○앱 출석체크 매일 밤 9시에 알려 줘` | 매일 21:00, 제목 `○○앱 출석체크` |
| `매주 월수금 아침 7시 반에 운동 알려줘` | 매주 월·수·금 07:30, 제목 `운동` |
| `매달 25일 관리비 확인 알림` | 매월 25일 09:00, 제목 `관리비 확인` |
| `평일 오후 6시에 퇴근 알려 주세요` | 매주 월~금 18:00, 제목 `퇴근` |
| `주말마다 10시에 분리수거 챙겨 줘` | 매주 토·일 10:00, 제목 `분리수거` |
| `매일 쿠폰 확인 알려 줘` | 매일 09:00, 제목 `쿠폰 확인` |
| `매달 25일에 관리사무소에 전화해서 관리비 물어봐 줘` | 값 없음(전화 말) |
| `내일 오후 3시에 알려 줘` | 값 없음(반복 말 없음, 한 번 알림은 범위 밖) |
| `강남역 근처 파스타집, 금요일 7시 2명 예약해 줘` | 값 없음(알림 말 없음, 예약) |
| `매일 밤 9시` | 값 없음(알림 말 없음) |
| `매일 밤 12시에 일기 알려 줘` | 매일 00:00, 제목 `일기` |
| `매일 낮 12시 약 챙겨 줘` | 매일 12:00, 제목 `약` |
| `매주 토일 아침 8시에 산책 알려 줘` | 매주 토·일 08:00, 제목 `산책` |
| `매주 수금 정리 알려 줘` | 매주 월 09:00, 제목 `수금 정리`(두 글자 `수금`은 요일 낱말이 아님) |
| `매일 저녁 7시 반찬 만들기 알려 줘` | 매일 19:00, 제목 `반찬 만들기`(`반찬`은 30분이 아님) |
| `매일 밤 2시에 약 알려 줘` | 매일 02:00, 제목 `약`(밤 1~4시는 새벽) |

## D11. 플랫폼 설정

- Android `AndroidManifest.xml`: `RECEIVE_BOOT_COMPLETED`, `ScheduledNotificationReceiver`·`ScheduledNotificationBootReceiver` 선언(R1.1). `POST_NOTIFICATIONS`는 플러그인이 선언. `SCHEDULE_EXACT_ALARM`·`USE_EXACT_ALARM`은 넣지 않는다(OD-2 권장값). 예약 방식은 `AndroidScheduleMode.inexactAllowWhileIdle`.
- Android `app/build.gradle.kts`: `isCoreLibraryDesugaringEnabled = true`와 `coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")`. `compileSdk`는 그대로(36, OD-1 권장 22.3.3 기준). AGP 9.3.1(`app/android/settings.gradle.kts:22`) 위에서 22.3.3이 빌드되는지는 확인하지 않았으며 M6 첫 작업의 debug 빌드로 확인한다.
- iOS `AppDelegate.swift`: 알림 센터 위임 한 줄(R1.1). 이 앱은 UIScene 생명주기(`FlutterImplicitEngineDelegate`, `SceneDelegate.swift`)라, 앞에서 누름(`onDidReceiveNotificationResponse`)과 알림으로 켜짐(`getNotificationAppLaunchDetails`)이 실제로 오는지 M6에서 확인한다. `Info.plist`에는 알림용 키가 필요 없다(권한 문구는 사전 안내가 맡음). `canLaunchUrl`을 쓰지 않으므로 `LSApplicationQueriesSchemes`를 넣지 않는다.
- SwiftPM 산출 파일(`project.pbxproj`, `Package.resolved` 둘)은 도구가 갱신하는 것을 허용하고 손으로 고치지 않는다(PLACE-001 §B.3과 같은 규칙).
- 웹: 플러그인을 부르지 않는다(D8.1).

## D12. 문구 모음

| 자리 | 문구 |
|---|---|
| 업무 탭 빈 반복 | 반복할 일을 만들면 여기에 모여요 |
| 만들기 버튼 | 반복 알림 만들기 |
| 카드 상태 | 켜짐 / 일시정지 |
| H06 제목 칸 | 무엇을 알려 드릴까요 |
| H06 L0 안내 | 알림을 드리고, 처리는 직접 해 주세요. 누르면 정한 곳을 바로 열어요. |
| H06 짧은 달 | 짧은 달은 마지막 날에 알려 드려요 |
| H06 주소 오류 | 이 주소는 열 수 없어요 |
| H06 웹 | 이 기기에서는 알림을 받을 수 없어요. 휴대폰 앱에서 받을 수 있어요. |
| 저장 토스트 | 업무의 반복에 넣었어요 |
| 저장 실패 / 한도 | 저장하지 못했어요. 잠시 뒤 다시 시도해 주세요 / 반복 알림은 10개까지 만들 수 있어요 |
| 사전 안내 | 정한 시각에 알려 드리려면 알림 허용이 필요해요. 알림에는 제목만 보이고 금액이나 번호는 보이지 않아요. |
| 권한 꺼짐 | 알림이 꺼져 있어 알려 드릴 수 없어요. 설정에서 콜비 알림을 켜 주세요. |
| T07 멈춤 | 일시정지 중이에요 |
| 지우기 확인 | 이 반복 알림을 지울까요? 지우면 되돌릴 수 없어요. |
| 지워진 반복 | 이 반복 알림은 지워졌어요 |
| 열기 실패 | 정한 곳을 열지 못했어요 |
| 알림 본문 | 눌러서 바로 열고, 처리는 직접 해 주세요. |

모두 해요체이고 04 §2.2 금지 문구("자동으로 완료했어요" 등)를 쓰지 않는다.
