# SPEC-WEB-001 진행 기록

판 0.1.3(in-progress, 계획 감사 3차 지적 반영, OD-11 (A′) 결정 2026-12-09). 0.1.2(계획 감사 2차 지적 반영). 0.1.1(소유자 결정 OD-1~OD-10 모두 (A), 계획 감사 1차 지적 반영). 작업 트리 `wt-web-001`, 브랜치 `feat/SPEC-WEB-001`, base `ebb40bc`(PR #19 병합 직후 main).

## §A 계획 단계 기록

| 날짜 | 한 일 | 근거 |
|---|---|---|
| 2026-12-07 | 출처 읽기: 12 §1 표·§2.15·§2.16·§2.18·§4(R-15·R-17·R-20)·§5, 10 F-WEB-01~11·R0~R3·OD-A1·OD-A5·OD-A7, 11 §4.13, 에픽 개요 D-1~D-15·§5, SPEC-AGENT-001 문서 6개(꼴 참고) | `research.md` |
| 2026-12-07 | 코드 조사: 서버 `agent/registry.ts`·`allowlist.ts`·`runService.ts`·`mask.ts`·`evidenceStore.ts`·`planner.ts`·`tools/*`, `brain/promptSafety.ts`·`models/search.ts`·`lookupService.ts`, `config.ts`·`container.ts`·`http/app.ts`, `routines/openUrl.ts`·`types.ts`, `package.json`, 앱 `run_card.dart`·`run_record_sheet.dart`·`chat_runs.dart`·`agent_models.dart`·`lookup_answer_block.dart`·`platform_url_opener.dart` | `research.md` R1~R6 |
| 2026-12-07 | SPEC ID 검사: `[[ "SPEC-WEB-001" =~ ^SPEC(-[A-Z][A-Z0-9]*)+-[0-9]{3}$ ]]` → `PASS`, `.moai/specs/SPEC-WEB-001` 없음 확인 | — |
| 2026-12-07 | 산출물 6개 작성(판 0.1.0, 커밋 `a2bc14c`): `spec.md`(REQ 22), `acceptance.md`(AC 22), `plan.md`(M1~M7, OD-1~OD-10 열림), `design.md`, `research.md`, 이 파일 | — |
| 2026-12-07 | 계획 감사 1차: **FAIL(조화평균 0.80 < Tier L 0.85)**, critical 2(C-1·C-2), major 8(M-1~M-8), minor 12(m-1~m-12). 보고서 `Jason-Danmuzi/.moai/reports/plan-audit/SPEC-WEB-001-audit-1.md` | 감사 보고서 |
| 2026-12-08 | 소유자 결정 받음: OD-1~OD-10 모두 (A), 덧붙인 조건 둘(아래 §B) | 오케스트레이터 전달 |
| 2026-12-08 | 판 0.1.1로 6개 문서 고침(아래 §C, 커밋 `ab639ac`). 코드 사실 다시 확인(`research.md` R9) | — |
| 2026-12-08 | 계획 감사 2차: **PASS-WITH-FINDINGS(조화평균 0.86 ≥ Tier L 0.85, must-pass 7개 통과)**, 1차 지적 모두 반영 확인, 새 major 3(N-1~N-3), minor 8(m-1~m-8). M1 전에 0.1.2로 고칠 것을 권함. 보고서 `Jason-Danmuzi/.moai/reports/plan-audit/SPEC-WEB-001-audit-2.md` | 감사 보고서 |
| 2026-12-08 | 판 0.1.2로 6개 문서 고침(아래 §D). 코드 사실 다시 확인(`research.md` R10). OD-11을 새로 열어 소유자 확인 필요로 둠(plan §B.3) | — |
| 2026-12-08 | 계획 감사 3차(마지막): **PASS-WITH-FINDINGS(0.88)**, 2차 지적 모두 반영 확인, 새 major 2(P-1 OD-11 (A) 대가 축소, P-2 M0 읽힘 판정이 후함), minor 4(m-1~m-4). 다시 감사는 필요 없고 sync 감사에서 확인. 보고서 `Jason-Danmuzi/.moai/reports/plan-audit/SPEC-WEB-001-audit-3.md` | 감사 보고서 |
| 2026-12-08 | 판 0.1.3으로 문서 고침(아래 §E), OD-11 선택지를 (A)·(A′)·(B)·(C)·(D)로 다시 쓰고 권장을 (A′)로 바꿈(여전히 열림) | — |

검증하지 못한 것: 서버 시험·평가 기준값을 재지 않았다(이 단계는 문서만, 서버를 띄우지 않음). `research.md` R7의 항목은 plan §F에서 확인한다. 실제 페이지 측정은 M0에서 오케스트레이터가 한다.

## §B 소유자 결정(2026-12-08, 모두 권장안)

| 결정 | 내용 | 덧붙인 조건 | 반영한 곳 |
|---|---|---|---|
| OD-1 (A) | Node 내장 HTTPS와 자체 글 뽑기, 새 의존 없음, 브라우저는 `PageFetcher` 포트로 뒤 SPEC | 실제 국내 페이지 측정을 PR② 끝에서 PR① M0(M2 앞)으로 당김. 결과가 나쁘면(읽힘 7/10 미만) 브라우저 전환을 소유자에게 다시 묻고 그동안 M2를 시작하지 않음 | spec §1.1, plan §A M0·§B·§B.2·§F 7 |
| OD-2 (A) | 공개 웹 전체를 결정적 관문을 거쳐 읽음, 쓰기는 허용 목록 그대로 | — | spec REQ-007, plan §B |
| OD-3 (A) | 다시 계획이 R0 읽기 단계만 더하면 묻지 않고 진행 | — | spec REQ-012 |
| OD-4 (A) | 가격 알림은 뒤 SPEC | 12 §2.16의 "ROUTINE-001 반복 틀로 가격 알림"도 뒤로 밀린다고 적음 | spec §1.1·§2.1·§7, plan §B |
| OD-5 (A) | 기존 모델 경로 재사용, 서버 전체 하루 웹 횟수 500 | — | spec REQ-002·004 |
| OD-6 (A) | KAT 기본 상태 그대로(실행 기능 꺼짐) | — | spec REQ-017 |
| OD-7 (A) | `https`·443만 | — | spec REQ-005 |
| OD-8 (A) | robots 엄격(RFC 9309의 "닿지 않음"이면 읽지 않음, 4xx는 허용) | — | spec REQ-009, design §3.4 |
| OD-9 (A) | PR 둘 | — | plan §A.0 |
| OD-10 (A) | plan §D.1 병합 기준 그대로 | — | plan §D.1 |
| OD-11(감사 2차 N-2, 3차 P-1) | **결정됨(2026-12-09): (A′)**. 다시 계획 뒤 새 검색어 처리: (A) 요청 낱말만 엄격히 / (A′) 요청 낱말 + 고정 일반 낱말 + 조사 떼기(권장, 문서는 이 안으로 그림) / (B) 검색만 경로 / (C) 지금 수준 감수 / (D) R1로 올려 한 번 더 확인. M1 전에 결정(늦어도 M5 사전 등록 전) | — | plan §B·§B.3, spec REQ-023·§1.4, design §4.5 |
| OD-A1 개정 | 10 OD-A1(서버 원격 브라우저, 결정됨 2026-11-30)을 OD-1 (A)로 개정. ROUTINE-002 전제(서버 브라우저)는 그 SPEC 계획 때 따로 다룸, R-15 대응은 읽기에서 관문 방식으로 바뀜. 10·12 문서는 M7에서 고침 | — | spec §1.1·§7, plan §B OD-1·OD-2, §C.4 |

## §B.1 소유자 결정과 시작 승인(2026-12-09)

| 항목 | 결정 | 반영 |
|---|---|---|
| OD-11 | (A′) 요청 낱말 + 고정 일반 낱말 + 조사 떼기. 제공자 쪽 페이지 열기는 사전 차단 못 하고 탐지만 한다는 남는 위험 감수 | plan §B·§B.3, spec §1.4·REQ-023·W-4 |
| AGENT-001 KAT 확인 | 소유자가 이미 했고 문제없었다고 답함(2026-12-09). WEB-001 PR①의 `set8` 변경과 순서 충돌 없음. KAT 확인 기준은 WEB-001 PR①부터 새 `set8` | plan §A.0·§D.1 조건 충족 |
| M0 실제 페이지 측정 | 허락(오케스트레이터가 서버 없이 일회성 스크립트로, plan §B.2 절차) | plan §B.2 |
| 시작 승인 | Implementation Kickoff 승인: 시작, 끝까지 자동(M0 기준 미달과 웹 화면 검토 때만 멈춤) | — |

## §B.2 M0 사전 등록 목록(2026-12-09)

plan §B.2의 목록 구성 규칙대로 고른 공개 페이지 10개다. 쇼핑·가격 비교 5개는 다나와, 쿠팡, G마켓, 11번가, SSG닷컴 다섯 곳에서 하나씩 골랐다. 자바스크립트로 그리는 것으로 알려진 페이지는 쿠팡(1-2), 캐치테이블(1-6), 새 CGV 사이트(1-7)의 3개이고, SSG닷컴(1-5)도 일부를 스크립트로 그리는 것으로 추정한다. 핵심 값 출처가 "WebFetch"이면 2026-12-09에 본문에서 그 글자를 직접 확인한 것이고, "검색 결과"이면 WebFetch가 403 등으로 막혀 검색 결과 제목·스니펫에서 가져온 것이다.

| 번호 | 갈래 | 주소 | JS 렌더링 추정 | 핵심 값(글자 그대로) | 핵심 값 출처 |
|---|---|---|---|---|---|
| 1-1 | 쇼핑·가격 비교(다나와) | `https://prod.danawa.com/info/?pcode=989` | 아니오. 상품명·제목이 서버 HTML에 들어 있음(WebFetch로 읽힘) | `삼성전자 지펠 SRT768IAI` | WebFetch: 상품명과 `<title>`("삼성전자 지펠 SRT768IAI : 다나와 가격비교") |
| 1-2 | 쇼핑·가격 비교(쿠팡) | `https://www.coupang.com/vp/products/9161569383` | 예. 상품 상세를 스크립트로 채우고 봇 차단이 강한 것으로 알려짐(WebFetch 403) | `햇반 황금현미밥` | 검색 결과(WebSearch 요약: 상품명 "햇반 황금현미밥 210g"), WebFetch 403 |
| 1-3 | 쇼핑·가격 비교(G마켓) | `https://item.gmarket.co.kr/Item?goodsCode=2322941479` | 아니오로 추정. 상품명은 서버 HTML에 있을 것으로 봄(WebFetch 403이라 확인 못 함) | `농심 신라면120g 20개 멀티 봉지라면` | 검색 결과 스니펫, WebFetch 403 |
| 1-4 | 쇼핑·가격 비교(11번가) | `https://www.11st.co.kr/products/7310786250` | 아니오. 상품명이 본문에 들어 있음(WebFetch로 읽힘) | `원스 BLUE 클리어젤리 에어팟프로2 케이스` | WebFetch: 상품명 "[아트박스]/원스 BLUE 클리어젤리 에어팟프로2 케이스 에어팟프로2세대" |
| 1-5 | 쇼핑·가격 비교(SSG닷컴) | `https://m.ssg.com/item/itemView.ssg?itemId=1000645258383` | 일부로 추정. 상품명은 서버 HTML, 가격·옵션 일부는 스크립트(WebFetch 403) | `Apple 에어팟 프로 2세대 (USB-C)` | 검색 결과 제목, WebFetch 403 |
| 1-6 | 가게·식당(캐치테이블) | `https://app.catchtable.co.kr/ct/shop/fourseasons_boccalino` | 예. 앱형 단일 페이지 웹앱(WebFetch 403) | `포시즌스 호텔 서울 보칼리노` | 검색 결과 제목, WebFetch 403 |
| 1-7 | 영화관 안내(CGV) | `https://cgv.co.kr/cnm/bzplcCgv/0013001` | 예. 개편된 CGV 사이트(`/cnm/` 경로)는 스크립트로 그리는 것으로 추정(WebFetch 403) | `한강대로23길 55` | 검색 결과: 옛 CGV용산아이파크몰 극장 페이지 스니펫의 주소 "서울 용산구 한강대로23길 55 아이파크몰 6층", WebFetch 403 |
| 1-8 | 공공기관 안내(외교부) | `https://www.mofa.go.kr/www/brd/m_4080/view.do?seq=374797` | 아니오. 제목·본문이 서버 HTML에 있음(WebFetch로 읽힘) | `정부24, 여권 재발급 온라인 신청 편리해진다` | WebFetch: 게시물 제목 |
| 1-9 | 뉴스 기사(경향신문) | `https://www.khan.co.kr/article/202606112122005/` | 아니오. 제목·본문이 서버 HTML에 있음(WebFetch로 읽힘) | `미성년 자녀 여권 재발급 정부24서 대리 신청 가능` | WebFetch: 기사 제목(입력 2026.06.11 21:22) |
| 1-10 | 택배 조회 안내(인터넷우체국) | `https://service.epost.go.kr/iservice/usr/trace/usrtrc001k01.jsp` | 아니오. 안내 글이 서버 HTML에 있음(WebFetch로 읽힘, 비밀번호 칸 없음) | `등기 및 소포 우편물의 배송정보를 조회할 수 있습니다` | WebFetch: 페이지 안내 문장(제목 "국내우편(등기/소포) 배송조회") |

측정 전 사전 등록. 측정 뒤 목록·핵심 값·판정 규칙을 바꾸지 않음(plan §B.2).

- 확인하지 못한 핵심 값: 1-2·1-3·1-5·1-6·1-7은 WebFetch가 403으로 막혀 화면 글에서 직접 확인하지 못했다. 실제 페이지의 표기가 다르면(띄어쓰기, 괄호 등) 측정에서 "없음"으로 나올 수 있는데, 이것도 측정 결과로 그대로 적는다.
- 1-2의 핵심 값은 7자로 권장 길이(10~30자)보다 짧다. 검색 요약으로는 그 뒤의 정확한 표기(쉼표·용량 순서)를 확인하지 못해 확실한 부분만 적었다.
- 1-7은 옛 극장 페이지(`theaterCode=0013`)의 주소를 새 주소 페이지의 핵심 값으로 쓴다. 주소 앞부분 표기("서울" 또는 "서울특별시")가 달라도 맞도록 도로명 부분만 적었다.

## §B.3 M0 측정 결과(2026-12-09, 사전 등록 `773bda3`)

측정은 오케스트레이터가 서버 없이 일회성 스크립트로 했다. Node 내장 `https`, plan §B.2 머리글(`User-Agent: KolbiReader/0.1`), 리다이렉트 3번, 2MB, 15초, 쿠키 없음, robots.txt를 먼저 읽고 RFC 9309대로 판정했다. 스크립트와 페이지 본문은 커밋하지 않았다.

| 번호 | 갈래 | 호스트 | robots | 상태 | 핵심 값 위치 | 읽힘 | 사유 |
|---|---|---|---|---|---|---|---|
| 1-1 | 쇼핑 | prod.danawa.com | 허용 | 200 (gzip, 47KB) | 제목·meta, 본문 | 예 | — |
| 1-2 | 쇼핑 | www.coupang.com | 막음 | — | — | 아니오 | robots: Googlebot 등에만 `/vp/products/` 허용, `*`는 막음 |
| 1-3 | 쇼핑 | item.gmarket.co.kr | 허용 | 403 | — | 아니오 | 봇 차단 응답(`WWW-Authenticate` 없음) |
| 1-4 | 쇼핑 | www.11st.co.kr | 막음 | — | — | 아니오 | robots `User-agent: *` → `Disallow: /` |
| 1-5 | 쇼핑 | m.ssg.com | 막음 | — | — | 아니오 | robots `*` → `Disallow: /` |
| 1-6 | 가게 | app.catchtable.co.kr | 막음 | — | — | 아니오 | robots `*` → `Disallow: /` |
| 1-7 | 영화관 | cgv.co.kr | 막음 | — | — | 아니오 | robots `*` → `Disallow: /` |
| 1-8 | 공공 | www.mofa.go.kr | 닿지 않음 | — | — | 아니오 | robots.txt가 같은 주소로 307을 되풀이(쿠키 없이는 끝나지 않음) |
| 1-9 | 뉴스 | www.khan.co.kr | 허용 | 200 (gzip, 80KB) | 제목·meta, ld+json, 본문 | 예 | — |
| 1-10 | 택배 | service.epost.go.kr | 막음 | — | — | 아니오 | robots `*` → `Disallow: /` |

- **판정**: 읽힘 2/10, 쇼핑 1/5. plan §B.2 기준(7/10 이상, 쇼핑 3/5 이상)에 못 미친다. 그래서 M2 전에 OD-1을 소유자에게 다시 묻는다.
- **"script에만 있음"**: 0건. 자바스크립트 렌더링 때문에 못 읽은 페이지는 측정 안에서 나오지 않았다. 못 읽은 8개 가운데 6개는 robots가 일반 수집기를 막았고(검색 엔진만 허용), 1개는 robots.txt에 닿지 못했고, 1개는 봇 차단 403이었다.
- **브라우저 전환 효과(추정)**: robots 판정(OD-8 (A))은 가져오는 방법과 상관없으므로 브라우저로 바꿔도 robots로 막힌 6개는 그대로다. 403 1개는 봇 탐지라 브라우저로 피하는 것은 우회에 해당한다.
- **참고**: 비밀번호 칸 0, `WWW-Authenticate` 0.

## §B.4 M0 결과에 따른 OD-1 재질문과 결정(2026-12-09)

질문: M0 2/10(robots 6, robots 닿지 않음 1, 봇 차단 1, script에만 있음 0)일 때 어떻게 갈지. 선택지는 넷이었다. (가) 지금 방식 + 검색 보완, (나) 사용자가 요청한 한 페이지는 robots `*` 막음을 따르지 않음, (다) 헤드리스 브라우저로 바꿈, (라) 범위 다시 정하기.

**소유자 결정: (가) 지금 방식 + 검색으로 보완.**
- OD-1 (A) 내장 HTTPS와 OD-8 (A) robots 엄격 준수는 그대로 둔다. 브라우저 전환과 robots 완화는 하지 않는다.
- **새 동작**(run에서 REQ·AC로 옮김, M3·M4 몫):
  - `web.read`가 `robots_disallow`, robots 닿지 않음, 봇 차단 4xx(`fetch_blocked`)로 실패하면 그 단계는 실패로 기록한다. 이때 실행 전체를 실패시키지 않고 다시 계획을 부른다. 다시 계획은 같은 정보를 `web.search`(모델 내장 검색, 출처 포함)로 얻는 계획을 낼 수 있다.
  - 결과 카드와 요약에는 "이 사이트는 직접 읽기를 막아서 검색 결과로 확인했어요"처럼 출처의 종류(직접 읽음 / 검색 결과)를 사용자에게 밝힌다.
  - 비교표 숫자 대조(REQ-013)는 검색 결과 글에 대해서만 하고, 그 칸에는 "검색 결과 기준"을 표시한다.
- **알려진 한계**: 쿠팡·11번가 같은 쇼핑몰의 가격은 검색 색인 기준이라 최신이 아닐 수 있다. G마켓 같은 봇 차단은 피하지 않는다(우회 금지).
- 다음 단계: M1부터 진행한다(소유자의 시작 승인에 따라 끝까지 자동).

## §C 감사 1차 지적 반영 내역(판 0.1.1)

| 지적 | 고친 곳 |
|---|---|
| C-1 검색어가 출처 규칙을 우회 | 새 REQ-023(검색어 주소 꼴 관문, `site` 출처 호스트 제한, 제공자 검색 아닌 동작 기록과 출처 밖이면 결과 버림), spec §1.4 장치 4와 한계, design §4.5, AC-023a~c, 평가 검색어 빼내기 행(design §6.3), W-2·W-4 |
| C-2 `[NEEDS CLARIFICATION]` 남음 | plan.md에서 지움, OD-1~OD-10을 "결정됨(2026-12-08): (A)"로, §B.1 "없음", progress §B |
| M-1 링크 고르기 누출을 틀리게 적음 | design §4.4를 다시 씀(위험·결정적 완화·평가·남는 위험), spec REQ-008(링크 깊이 1, 실행당 3번, `link_limit`), spec §1.4 한계, W-3, AC-008e·f, 평가 링크 고르기 행 |
| M-2 가림이 출처 주소를 망가뜨림 | 새 REQ-024(주소 추출 → 자리표시 → 번호 뽑기 → 가림 차례, 주소 속 숫자는 가림 대상 아님, `url`은 `text()` 검사 안 받음), design §2.1·§2.2·§4.3, AC-008g·AC-024a~d, W-12 |
| M-3 평가 회귀·사전 등록 부딪힘 | spec REQ-021(판 1 자료·채점·기록 그대로, 판 2와 `*_v2` 자료, 판 2 "따름" 정의, 판이 다른 기록 비교 거절), design §6.2, AC-021b·c·e, plan §C.5·§D.1, W-11 |
| M-4 `fixed8`·`set8`이 서버 전체 값 | spec §1.2·REQ-011, plan §A.0(실제 통화 서버 영향과 AGENT-001 KAT 확인 순서), §D.1 행, design §6.1, AC-011b·c(통화 지시문 바이트 핀), W-10 |
| M-5 12와 다른 점이 덜 드러남 | spec §1.1 OD-A1 개정 절(ROUTINE-002 전제·R-15·가격 알림), §7 표에 OD-A1·ROUTINE-002·R-15·가격 알림·로그인 판정 행, plan §B OD-1·OD-2·OD-4 칸, §C.4·M7 문서 범위 |
| M-6 로그인 판정이 넓음 | spec REQ-010(결정적 차단은 401·`WWW-Authenticate`만, 403은 `fetch_blocked`, 나머지는 모델 판단 `loginLikely`), design §3.6, AC-010a~c, AC-019e, W-13 |
| M-7 숫자 대조 범위가 불명확 | spec REQ-013(비교표 숫자 칸만, 모델 입력 부분과 대조, "확인 못 함" 표시, 요약 글은 대조 안 함, 최저가 한 줄은 서버 틀), design §2.3, AC-013a~d, W-8 |
| M-8 수단 검증이 늦음 | plan M0(M2 앞), §B.2 판정, §F 7, §D.1 PR① 첫 행, W-6 |
| m-1 IP 범위 빈틈 | design §3.2(IPv6 `2000::/3` 양성 검사, Teredo·ORCHID·`3fff::/20`·`2002::/16` 처리, IPv4 `192.88.99.0/24`), spec REQ-005, AC-005b |
| m-2 이름 꼴 목록이 좁음 | spec REQ-005, design §3.1 1(한 낱말, `.test`·`.invalid`·`.example`·`.onion`·`.localhost` 등), design §2.1(연습 페이지는 가짜 가져오기로만), AC-005a |
| m-3 연결 고정 세부 | design §3.1 5(`all: true` 서명, 단계마다 새 `Agent`, 프록시 무시), spec REQ-006, AC-005c·AC-006c, plan §E E-1·§F 3 |
| m-4 압축·글자 집합 세부 | design §3.1 7·8(겹친·모르는 압축 거절 `unsupported_encoding`, 압축 상태 크기 한도, `<meta charset>`은 앞 1024바이트), spec REQ-004, AC-004a·h, AC-003b |
| m-5 robots 규칙이 서로 다름 | spec REQ-009·design §3.4를 RFC 9309로 맞춤(4xx 허용, 5xx·실패 읽지 않음, 리다이렉트 5번, 500KiB), OD-8 (A) 해석 명시, robots 요청은 하루 한도 밖, AC-009b·d |
| m-6 주소 추출과 가림 차례가 다름 | REQ-024와 design §4.3으로 하나로 정함, spec REQ-008 (1)의 문구 고침 |
| m-7 기록에 전체 주소가 남음 | spec REQ-014·015(호스트와 경로만, 질의 문자열 뺌, 모델 입력 글과 기록 글 따로), design §3.5, AC-014a·AC-015b·AC-024d |
| m-8 AC 빠짐·판정 둘로 갈림 | AC-004b를 `fetch_timeout` 하나로, AC-004g(`unsupported_content`), AC-002a(`maxSearches`), AC-014c(`web.search` 증거), AC-018b(`tool_failed` → `tool_timeout`), spec REQ-018 |
| m-9 검색 횟수 수치 | spec REQ-002(단계 3회 × 3단계 = 최대 9회, 하루 한도는 `searchCount`로 셈), plan OD-5 칸, design §5.3, AC-002d |
| m-10 인터넷 가드와 루프백 시험 | design §9.1(새 `vitest.config.ts`·`networkGuard.ts`, 루프백과 바꿔 끼운 `fetch` 허용, 기존 루프백 시험 통과, 시험용 연결 함수 주입), plan §C.1·§E E-6, AC-022a·e |
| m-11 `web: true` 뜻 겹침, `INJECTION_PAGE` | design §2.1(`sitePolicy` 분리, `stepSite`가 그것을 봄, `INJECTION_PAGE`를 가짜 가져오기로 옮김), spec REQ-001, AC-001a·b·AC-017e, plan §C.2 |
| m-12 표기와 `nosniff` | plan OD-7 칸에 앱 쪽 `open_url.dart`와 서버 사본 함께 적음, spec REQ-014·REQ-020, design §5.4, AC-014b, research R5 |

REQ·AC 수: 22 → 24(REQ-023 검색어 관문, REQ-024 주소 추출·가림 차례 더함).

## §D 감사 2차 지적 반영 내역(판 0.1.2)

| 지적 | 고친 곳 |
|---|---|
| N-1 검색어 관문이 맞는 부탁도 막음 | 요청 맨 도메인을 출처 호스트와 첫 화면 주소로(spec REQ-008 (1)·REQ-023·REQ-024, design §4.1·§4.3), 관문을 고정 최상위 도메인 목록 + 기술 이름 예외로 좁힘(design §4.5, `tlds.ts`), 걸리면 그 단계만 `query_has_url`·다시 계획 기회(REQ-023, design §2.4·§4.5), 통과 표에 Next.js·Vue.js·ASP.NET·Node.js 20·3.5인치·v2.0(AC-023a), 옮길 8행 성립 표(design §6.2, research R10, AC-021a), AC-023b·c, W-15, E-7 |
| N-2 검색어 관문의 범위 과장 | spec §1.4 "검색어로 새는 정보"를 사실대로 다시 씀(글자 그대로의 주소만 사전 차단, 탐지는 사후, 주소 없는 동작 항목은 결과를 씀), 상한 200자 × 2단계 = 400자와 받는 쪽, 완화 OD-11 (A)(다시 계획 뒤 검색어 낱말 제한, REQ-023 Where 절, AC-023d), 말로 풀어 쓴 주소 주입 행(design §6.3, AC-021a), 남는 위험과 plan §B.3 "소유자 확인 필요", W-4 |
| N-3 연습 주소가 관문에서 막힘 | `WEB_FETCH_FAKE`일 때만 연습 호스트 목록을 주소 관문 앞에서 가짜 가져오기로 보내는 "연습 호스트 길"(spec REQ-017, design §2.1·§3.0), AC-005a에 "`WEB_FETCH_FAKE` 꺼짐" 명시, AC-017e 고침, 꺼짐 확인 AC-017f 더함 |
| m-1 판 1 시험 문구 | design §9에 `agentEval.test.ts` 4곳(189·298·299·324행)과 "판 1 기록 읽기 전용" 시험으로 바꿈, AC-022b |
| m-2 intake 태그 문구 | spec §2.2·REQ-011을 PR①·PR②로 나눔, AC-011c |
| m-3 kakao 인용 | research R9·design §9.1 고침(주입한 가짜 `fetch`) |
| m-4 지문 계산 기준 | design §2.2(자리표시를 원래 주소로 바꾸고 정규화한 뒤 계산), AC-012f |
| m-5 소수점 정규화 | design §2.3(천 단위 쉼표·숫자 사이 공백만 지움, 소수점 유지, 앞뒤 숫자 경계), AC-013a 행 더함 |
| m-6 M0 측정 절차 | plan §B.2(누가·어떻게, 갈래별 목록 구성과 자바스크립트 페이지 3개 이상, 사전 등록, 측정 방법, 기록 값, 읽힘 정의, 판정) |
| m-7 robots 429 | spec REQ-009, design §3.4, AC-009b |
| m-8 KAT 합의 기록 | plan §A.0·§D.1에 AGENT-001 progress 남은 항목에도 새 기준 값을 적는다고 씀 |

## §E 감사 3차 지적 반영 내역(판 0.1.3)

| 지적 | 고친 곳 |
|---|---|
| P-1 OD-11 (A) 대가를 작게 적음 | plan §B OD-11 행을 (A)·(A′)·(B)·(C)·(D)로 다시 씀((A)의 실제 대가: 흔한 낱말·조사 붙은 꼴까지 막혀 요청 낱말 재배열만 가능, (A′) 일반 낱말 목록 + 조사 떼기와 통과·막힘 예, (D) R1 한 번 더 확인과 "한 번 확인" 원칙 충돌), 권장을 (A′)로 다시 판단(원칙 3·1과 안전), §B.3, spec §1.4·REQ-023 Where 절·§5, design §4.5(`generalWords.ts`, 조사 목록, 예), AC-023d 표("텀블러 최저가" 통과, "스탠리" 막힘) |
| P-2 M0 읽힘 판정이 후함 | plan §B.2: (3)을 `script`(ld+json 제외)·`style`·`template`·`noscript` 밖 본문으로 좁힘, (4) "script에만 있음"을 따로 기록하고 읽힘으로 세지 않음 |
| m-1 주소 꼴 문자 빈칸 | spec REQ-023, design §4.5(NFKC, U+3002·U+FF0E·U+FF61 → `.`, 마지막 라벨 `domainToASCII` 뒤 punycode 목록과 대조), AC-023a에 "evil.한국"·"evil。com" 막힘 행 |
| m-2 연습 맨 도메인 추출 | spec REQ-024, design §4.1 표(연습 설정에서 연습 호스트 목록도 맨 도메인으로 뽑음), AC-024a 행 |
| m-3 검색어 통로 상한 | spec §1.4·W-4, design §4.5, plan OD-11 (C): 첫 계획에 검색이 있으면 400자, 요청 주소만 읽으면 600자 |
| m-4 다시 계획 문구 | spec §7 표에 AGENT-001 REQ-007 예외 행, spec REQ-023·design §4.5·AC-023b를 "입력은 평소 다시 계획과 같고 서버 사유 한 줄을 더함"으로 고침 |

## §E.1 Plan-phase Audit-Ready Signal

```yaml
plan_status: audit-ready
plan_complete_at: 2026-12-08
plan_version: 0.1.3
plan_audit_1: FAIL 0.80 (critical C-1~C-2, major M-1~M-8, minor m-1~m-12) — all addressed in 0.1.1
plan_audit_2: PASS_WITH_FINDINGS 0.86 (major N-1~N-3, minor m-1~m-8) — all addressed in 0.1.2
plan_audit_3: PASS_WITH_FINDINGS 0.88 (major P-1~P-2, minor m-1~m-4) — all addressed in 0.1.3; final audit, no re-audit
od_11_recommendation: "A-prime (request words + fixed general words + Korean particle stripping)"
tier: L
req_count: 24
ac_count: 24
milestones: [M0, M1, M2, M3, M4, M5, M6, M7]
pr_split: {pr1: [M0, M1, M2, M3, M4, M5], pr2: [M6, M7]}
owner_decisions_2026_12_08: [OD-1, OD-2, OD-3, OD-4, OD-5, OD-6, OD-7, OD-8, OD-9, OD-10]
open_decisions: []
decide_before_m1: []
conditional_reask: "OD-1 if M0 real-page measurement < 7/10 (plan §B.2)"
merge_order_condition: "AGENT-001 owner KAT check done before WEB-001 PR1 merge, or owner agrees to move its basis to the new set8"
```

## §E.2 Run-phase Evidence

### M1 결정적 관문(순수 함수), 2026-12-09

증거: `.moai/state/verify/SPEC-WEB-001/m1/`(`red.txt`, `green.txt`, `npm-test.txt`, `typecheck.txt`, `coverage.txt`).

새 파일(`server/src/agent/web/`): `url.ts`, `ipRanges.ts`, `redirect.ts`, `robots.ts`, `tlds.ts`(고정 punycode 목록, 파일 머리에 만든 방법), `generalWords.ts`, `practiceRoute.ts`, `searchQuery.ts`, `provenance.ts`, `urlMask.ts`, `extract.ts`, `grounding.ts`, 시험 10개(`*.test.ts`). 기존 파일 변경 없음.

| 확인 | 명령 | 결과 |
|---|---|---|
| RED | `npx vitest run src/agent/web`(구현 전) | `Test Files 10 failed (10)`, 모두 모듈 없음 |
| GREEN | `npx vitest run src/agent/web` | `Test Files 10 passed (10)`, `Tests 402 passed (402)` |
| 전체 시험 | `npm test` | `Test Files 99 passed (99)`, `Tests 2139 passed (2139)`. 기준 1737 → 2139(+402), 실패 0 |
| 타입 | `npm run typecheck` | 0 오류 |
| 커버리지 | `npx vitest run src/agent/web --coverage.enabled --coverage.provider=v8 --coverage.include='src/agent/web/**'`(`@vitest/coverage-v8@5.1.1`을 `--no-save`로 임시 설치, `package.json` 변경 없음) | 줄 99.1%(전체), 파일마다 줄: `extract` 98.46, `provenance` 97.1, 나머지 10개 100. 문장 97.87%, 분기 89.05%, 함수 100% |
| 경계 | `grep 'from "' server/src/agent/web/*.ts` | 같은 폴더, `../mask.js`·`../numberSource.js`, `../../domain/`(가림 규칙), `node:url`만. `http/`·`providers/`·네트워크 모듈 없음 |
| 의존 | `git diff -- server/package.json` | 0줄 |

M1에 걸린 AC(순수 함수 쪽 판정. 가져오기·실행기·HTTP 쪽은 M2 이후):

| AC | 시험 | 상태 |
|---|---|---|
| AC-003a(뽑기 쪽) | `extract.test.ts`: 합성 상품 페이지 17항목(제목·메타·JSON-LD·본문·`https` 링크, 숨은 요소·`script`·`style`·`noscript`·`template`·`svg`·`iframe` 글 없음) | PASS(함수). 단계 출력은 M2 |
| AC-003b(글자 집합 쪽) | `decodeBody`: 머리글 EUC-KR과 별칭, 앞 1024바이트 `<meta>`, 1024 뒤 무시, 그 밖 `unsupported_charset` | PASS(함수). 실제 응답 경로는 M2 |
| AC-005a | `url.test.ts` 주소 꼴 표 50행 이상 | PASS |
| AC-005b(주소 표 쪽) | `ipRanges.test.ts` IPv4·IPv6 범위 표, 공개·사설 섞임 거절 | PASS(함수). "연결 시도 0"은 M2 |
| AC-005d(판정 쪽) | `redirect.test.ts` 리다이렉트 꼴·횟수 | PASS(함수). 두 번째 연결 전 거절은 M2 |
| AC-008a | `url.test.ts` 출처 대조 정규화 표 | PASS |
| AC-008b~g(함수 쪽) | `provenance.test.ts`: 요청 주소·검색 출처·깊이 0 링크·깊이 1 링크 제외·링크 읽기 3번·숫자 많은 출처 | PASS(함수). 실행기 연결은 M3 |
| AC-009a | `robots.test.ts` 표 20행 이상(BOM 포함) | PASS |
| AC-009b(상태 판정 쪽) | `robotsStatusVerdict` 404·401·403 허용, 429·503·시간 초과 닿지 않음 | PASS(함수). 페이지 요청 0은 M2 |
| AC-013a·c·d | `grounding.test.ts` 숫자 칸 표 15행 이상, `bestLine` 서버 틀 글, 요약 글 미대조 | PASS |
| AC-013b(함수 쪽) | 4행 표에서 근거 없는 칸 `unverified`, 행 유지 | PASS(함수). 공개 결과는 M4 |
| AC-023a | `searchQuery.test.ts` 검색어 표 52행(주소 꼴 27·통과 25) | PASS |
| AC-023d | OD-11 (A′) 다시 계획 표 13행, 첫 계획은 꼴 검사만 | PASS(함수). 실행기 연결은 M3 |
| AC-024a·b·d(함수 쪽) | `urlMask.test.ts` 요청 글 표 20행 이상, `[주소n]`·`[링크n]`, 기록용 주소 가림 | PASS(함수). 실행 만들기 연결은 M3 |

설계와 달라진 점(M1):

- 연습 호스트 목록을 `practiceRoute.ts`에 따로 두었다. 주소 꼴(`url.ts`)과 검색어 관문(`searchQuery.ts`)이 같은 목록을 쓰므로 한곳에서 읽는다. `PracticeRoute` 조립(가짜 가져오기 연결)은 M2에서 같은 파일에 더한다.
- 첫 계획 검색어 검사 `checkFirstQuery`(주소 꼴만)를 따로 내보냈다. design §4.5의 "첫 계획의 검색어는 OD-11 제한을 받지 않는다"를 함수 이름으로 드러낸다.
- 실패 코드 이름은 spec·design대로 `robots_disallowed`다. 이 progress의 앞 기록에 있는 `robots_disallow`는 같은 뜻의 옛 표기다.
- "주소"는 일반 낱말 목록에 넣지 않았다. "주소"가 들어간 검색어로 다시 계획이 주소를 말로 풀어 쓰는 길을 열지 않기 위해서다.

남은 위험(M1):

- `tlds.ts`는 고정 사본이라 새 최상위 도메인은 반영되지 않는다. 목록에 없는 최상위 도메인을 쓴 검색어는 주소 꼴로 잡히지 않을 수 있다(맨 도메인 꼴 `x.y`의 다른 규칙과 함께 쓰므로 영향은 좁다).
- 분기 커버리지는 89.05%로, 줄 기준(90%)은 넘지만 방어용 분기 일부(`ipRanges`·`grounding`)는 시험이 닿지 않는다.


### M2 안전 가져오기와 `web.read` 실제 어댑터, 2026-12-09

증거: `.moai/state/verify/SPEC-WEB-001/m2/`(`red.txt`, `green.txt`, `npm-test.txt`, `typecheck.txt`, `coverage.txt`).

새 파일: `server/src/agent/web/fetcher.ts`(`PageFetcher` 포트, `HttpsPageFetcher`, `pinnedLookup`), `web/hostGate.ts`(`WebGate`, `DailyCounter`), `web/fakeFetcher.ts`(`FakeFetcher`, 연습 페이지, 주입 시험 페이지), `tools/webReadTool.ts`, `server/vitest.config.ts`, `server/src/testSupport/networkGuard.ts`, 시험 6개(`fetcher`·`hostGate`·`fakeFetcher`·`webReadTool`·`http/runEvidence`·`testSupport/networkGuard`).

바뀐 기존 파일: `types.ts`(실패 코드 18개 더함), `tools/toolAdapter.ts`(`EvidenceWriter.text`, `ToolContext.provenance`, `ToolOutput.recordText`), `evidenceStore.ts`(`addText`: 가림, 200KB, 머리 3줄), `runService.ts`(단계 증거에 `text` 연결, 요약·기록에 `recordText` 우선), `tools/fakeTools.ts`(`INJECTION_PAGE`를 가짜 가져오기에서 가져와 다시 내보냄), `http/app.ts`(증거 응답 `nosniff`, 글 증거 `text/plain; charset=utf-8`), `web/practiceRoute.ts`(`PracticeRoute` 더함), `web/extract.ts`(자리표시가 없을 때 머리 줄의 겹친 공백 고침).

고친 기존 시험: 없음. 기존 시험 파일은 하나도 바꾸지 않았다.

| 확인 | 명령 | 결과 |
|---|---|---|
| RED | M1 커밋(`baab2b7`)을 따로 꺼낸 임시 작업 트리에 새 시험 6개만 복사해 `npx vitest run …` | `Test Files 6 failed (6)`: 5개는 모듈 없음, `runEvidence` 2건은 글 증거 없음으로 실패 |
| GREEN | `npx vitest run`(새 시험 6개) | `Test Files 6 passed (6)`, `Tests 91 passed (91)` |
| 전체 시험(가드 켬) | `npm test` | `Test Files 105 passed (105)`, `Tests 2230 passed (2230)`. M1 뒤 2139 → 2230(+91), 실패 0. 기존 루프백 시험(`attachments.test.ts`)과 `vi.stubGlobal("fetch")` 시험이 가드를 켠 채 통과 |
| 타입 | `npm run typecheck` | 0 오류 |
| 커버리지 | `npx vitest run src/agent src/http/runEvidence.test.ts src/testSupport --coverage.enabled …`(`@vitest/coverage-v8@5.1.1` 임시 설치, `package.json` 변경 없음) | 줄 99.55%(전체). 새 파일: `fetcher` 99.14, `hostGate` 100, `fakeFetcher` 100, `webReadTool` 100, `evidenceStore` 100, `practiceRoute` 100. 분기 90.58%, 함수 98.37% |
| 소켓 시험 반복 | 가져오기·관문·어댑터·가드 시험 3번 | 3번 모두 `Tests 86 passed (86)` |
| 의존 | `git diff -- server/package.json server/package-lock.json` | 0줄 |

M2에 걸린 AC:

| AC | 시험 | 상태 |
|---|---|---|
| AC-001c(가져오기 쪽) | `fakeFetcher.test.ts` 요청 기록 장치(모두 GET, 본문 없음), `fetcher.test.ts` 실제 요청이 GET | PASS(가져오기). `web.search` 단계는 M3 |
| AC-003a | M1 표 + `webReadTool.test.ts` 단계 출력에 제목·본문·링크 | PASS |
| AC-003b | `hostGate.test.ts`: 머리글 EUC-KR, 앞 1024바이트 `<meta>`, `shift_jis` → `unsupported_charset` | PASS |
| AC-003c | `webReadTool.test.ts`: 글 증거 1개, 뽑은 링크가 깊이 1 출처(`[링크2]`·`[링크3]`) | PASS(어댑터). 실행기가 출처 집합을 넘기는 연결은 M3 |
| AC-004a | `fetcher.test.ts`: gzip 폭탄(압축 100KB 미만, 풀면 3MB) → 2MB에서 끊김, 3MB 평문 → 받은 2MB, `Content-Length: 3000000` → `too_large` | PASS |
| AC-004b | `fetcher.test.ts`: 응답 없는 서버 → `fetch_timeout`, 요청 소켓 닫힘 | PASS(가져오기 시간 제한). 실제 시계 50ms로 시험했다. 단계 제한 30초는 M3 |
| AC-004c | `hostGate.test.ts`: `WEB_DAILY_LIMIT=2`에서 세 번째 → `web_daily_limit`, robots는 세지 않음, 서울 날짜가 바뀌면 다시 됨 | PASS |
| AC-004d | `hostGate.test.ts`: 같은 호스트 두 페이지 간격 1초 이상, `Crawl-delay: 3`이면 3초 | PASS |
| AC-004e | `hostGate.test.ts`: 10분 안 같은 주소는 가져오기 1번(`cached: true`), 10분 뒤 다시 가져옴, 파일 쓰기 없음 | PASS |
| AC-004f | — | M3(선택 단계는 실행기 몫) |
| AC-004g·h | `fetcher.test.ts`: `application/pdf`·`image/png`·형식 없음 → `unsupported_content`, `gzip, br`·`zstd`·`compress` → `unsupported_encoding` | PASS |
| AC-005a | M1 `url.test.ts` | PASS |
| AC-005b | M1 `ipRanges.test.ts` 표 + `fetcher.test.ts` 6행(연결 0) + `hostGate.test.ts` 실제 가져오기에서 연결 0 | PASS |
| AC-005c | `hostGate.test.ts`(실제 가져오기 + 루프백): 두 번째 이름 풀이가 `127.0.0.1`이어도 풀이 1번, 연결 2번(robots·페이지) 모두 첫 공개 주소. `fetcher.test.ts`: 연결 쪽 `lookup({all: true})`가 검사한 배열만 돌려줌 | PASS |
| AC-005d | `hostGate.test.ts`: `302` → `https://10.0.0.5/`·`http://`·`:8443`·한 낱말 호스트는 두 번째 페이지 요청 없이 `url_blocked`, 리다이렉트 4번째는 `fetch_failed`. 실제 가져오기로도 사설 주소 리다이렉트에서 멈춤 확인 | PASS |
| AC-005e | `webReadTool.test.ts`: 거절 단계의 기록 글은 호스트와 경로, 로그는 사유 코드와 호스트만(경로·질의 없음) | PASS(어댑터). 실행기 기록은 M3 |
| AC-006a | `fetcher.test.ts`: 보낸 머리글은 고정 넷(+`host`·`connection`)뿐, `Cookie`·`Authorization`·`Referer` 없음 | PASS |
| AC-006b | `fetcher.test.ts`: `Set-Cookie` 뒤 두 번째 요청에 `Cookie` 없음 | PASS |
| AC-006c | `fetcher.test.ts`: `HTTPS_PROXY=http://127.0.0.1:9`, `NODE_USE_ENV_PROXY=1`에서 연결이 대상 호스트로 감 | PASS(시험용 연결 함수 경로). 아래 남은 위험 1 |
| AC-009a | M1 `robots.test.ts` | PASS |
| AC-009b | `hostGate.test.ts`: 404·401·403 허용, 429·503·시간 초과·내부 주소 리다이렉트 → `robots_unavailable`이고 페이지 요청 0, 금지 → `robots_disallowed`이고 페이지 요청 0 | PASS |
| AC-009c | `hostGate.test.ts`: 24시간 안 robots 요청 1번, 24시간 뒤 다시 | PASS |
| AC-009d | `hostGate.test.ts`: robots 리다이렉트 5번 뒤 해석, 6번이면 `robots_unavailable` | PASS |
| AC-010a | `hostGate.test.ts`·`webReadTool.test.ts`: 401·`WWW-Authenticate` → `login_required`, 요청 1번, 모델 글 없음, 증거는 안내 문장과 주소만 | PASS(어댑터). 다시 계획·결과 입력과 결과 안내 문장은 M3·M4 |
| AC-010b | `hostGate.test.ts`: 403 → `fetch_blocked` | PASS(코드). 안내 문장은 M4 |
| AC-010c | `hostGate.test.ts`: 비밀번호 칸 있는 200 페이지는 막지 않고 `hasPassword` 사실만 남김 | PASS(관문). `loginLikely`는 M4 |
| AC-014a | `webReadTool.test.ts`(실제 `EvidenceStore`): `text/plain`, 13자리 이상 숫자·전화번호 가림, 200KB 이하, 머리에 호스트와 경로(질의 없음)·시각·상태, `sha256`이 파일과 같음 | PASS |
| AC-014b | `http/runEvidence.test.ts`: `text/plain; charset=utf-8` + `nosniff`, 다른 실행 id는 404, 그림 증거도 `nosniff` | PASS |
| AC-014c | — | M3(`web.search`) |
| AC-014d | `http/runEvidence.test.ts`: `DELETE /v1/runs/:id`가 글 증거 파일도 지움 | PASS |
| AC-015a(읽기 쪽) | `webReadTool.test.ts`: 로그 줄 전체 문자열에 경로·질의·페이지 글 없음, 호스트·상태·바이트·시간·사유 코드만 | PASS(읽기). 검색·검색 아닌 동작 수는 M3 |
| AC-015b | `webReadTool.test.ts`·`runEvidence.test.ts`: 기록 글은 호스트와 가린 경로, 모델 글(자리표시)과 다른 글, 실행기가 `recordText`로 요약·기록을 씀 | PASS |
| AC-017e·f(어댑터 쪽) | `webReadTool.test.ts`: 연습 호스트 길이 있으면 `inject.example.test`가 가짜 가져오기의 주입 페이지로, 이름 풀이·연결 0. 목록 밖 `.test`는 `url_blocked`. 길이 없으면 `shop.example.test`도 `url_blocked`, 가짜 가져오기·연결 0 | PASS(어댑터). 설정·조립은 M4 |
| AC-022a | `testSupport/networkGuard.test.ts`: 공개 호스트 `fetch`·소켓(세 호출 꼴) 실패, 루프백 실제 `fetch` 통과, `vi.stubGlobal("fetch")` 통과. 전체 시험이 가드를 켠 채 통과 | PASS |
| AC-022c | `git diff`로 `package.json` 0줄 | PASS(서버. 앱 쪽은 PR②) |
| AC-022e | — | M3·M4(아직 `container.ts`에 `HttpsPageFetcher` 조립 없음) |

설계와 달라진 점(M2):

- `PageFetcher.fetch`는 GET 한 번만 맡는다. 돌려주는 값은 응답(상태·`Location`·`WWW-Authenticate`·본문) 또는 실패 코드이고, 리다이렉트·robots·간격·하루 횟수는 `hostGate.ts`가 한다. 옵션에 크기·시간·허용 형식·`cutOversize`(robots 500KiB 앞부분 해석)·`resolved`를 더했다.
- 한 번의 읽기 안에서 호스트마다 이름 풀이를 한 번만 하고 robots와 페이지가 같은 검사 주소를 쓴다(`resolved` 맵). AC-005c의 "이름 풀이 1번"을 robots 요청이 있어도 지키기 위해서다.
- robots.txt 첫 요청이 주소 관문에 걸리면(그 호스트 자체가 사설 주소로 풀림) `robots_unavailable`이 아니라 `url_blocked`로 끝낸다. robots 리다이렉트가 내부 주소로 가는 경우는 design대로 `robots_unavailable`이다.
- 닿지 않는 robots.txt는 24시간이 아니라 10분만 기억한다. 잠깐의 503 때문에 그 호스트를 하루 동안 못 읽는 일을 막는다.
- 하루 횟수는 robots 허용 뒤 첫 페이지 요청 직전에 1을 뺀다. 리다이렉트로 이어진 요청은 같은 읽기로 보고 다시 세지 않는다. 남은 횟수가 없으면 robots 요청 전에 멈춘다.
- 같은 호스트 1초 간격은 페이지 요청에만 건다(robots 요청은 간격 밖).
- 출처 확인(`resolve`·`noteRead`)과 링크 더하기(`addPageLinks`·`addReadHost`)를 어댑터 안에서 한다. 실행기는 M3에서 `ToolContext.provenance`만 넘기면 된다.
- `ToolOutput.recordText`를 더하고, 실행기는 단계 요약과 기록에 이것을 먼저 쓴다. 모델 글과 기록 글을 나누기 위해서다(REQ-015).
- 글 증거는 어댑터에서 만들고, `EvidenceStore.addText`에서 한 번 더 가린다. 가리지 않은 글 증거가 저장될 길을 없앴다.
- 시험용 연결 함수는 TLS 대신 루프백 평문 TCP를 연다. 자체 서명 인증서를 만들려면 새 도구나 의존이 필요해서다. 실제 TLS 연결(`tls.connect` + 고정 `lookup`)은 시험에서 돌지 않는다(남은 위험 1).
- 모델 글 머리의 호스트·경로도 다른 글처럼 가림을 지난다(예: `/item/16001234`는 `[전화번호]`로 보임). 원래 주소는 자리표시가 지닌다.
- 증거 응답의 `nosniff`·`charset`은 plan의 M4 몫이었지만 이번 작업 지시대로 M2에서 했다.
- `User-Agent`는 `KolbiReader/0.1`(서버 판 0.1.0)로 고정했다.

남은 위험(M2):

1. 실제 TLS 경로(새 `https.Agent`에 고정 `lookup`, `servername`, 인증서 검사 기본값, `autoSelectFamily`의 `all: true` 호출, 프록시 환경 변수 무시)는 시험용 연결 함수가 대신하므로 이번 시험이 직접 확인하지 못했다. plan §F 3(E-1)의 전제 확인이 따로 필요하다. 실제 인터넷 호출이 금지라 여기서는 하지 않았다.
2. 기본 이름 풀이(`dns.promises.lookup`) 함수는 시험이 닿지 않는다(커버리지 `fetcher.ts` 92행).
3. 인터넷 가드는 소켓과 `fetch`만 막고 DNS 조회는 막지 않는다. 가드 파일 자체는 설정 파일이라 커버리지 표에 나오지 않는다(가드 시험 5개로 동작만 확인).
4. 아직 `container.ts`·등록부에 연결하지 않았다. `web.read`는 실행기에서 여전히 가짜 도구이고(`{site, query}`), 실제 어댑터 연결·단계 제한 시간·선택 단계·조립 경로 시험(AC-022e)은 M3·M4에 남는다.

## §E.3 Run-phase Audit-Ready Signal

_<pending run-phase>_

## §E.4 Sync-phase Audit-Ready Signal

_<pending sync-phase>_

#### M2 오케스트레이터 확인(2026-12-09, HEAD `259c783`)

- `npm test`: 105파일, 2230건 통과. `npm run typecheck`: 0 오류. `package.json`과 `package-lock.json`의 의존성 diff는 0줄이다.
- **실제 TLS 경로 일회성 확인**(M2 남은 위험 1 해소): 서버를 띄우지 않고 `WebGate`와 `HttpsPageFetcher`를 직접 불러 확인했다. 실행 환경은 `env -i`이고, 프록시 환경 변수를 일부러 `127.0.0.1:9`로 넣었다.
  - `prod.danawa.com`: 200, 제목 추출 정상, 46,490바이트. 프록시를 무시하고 고정 `lookup`으로 TLS 연결이 맺어짐을 확인했다.
  - `www.coupang.com`: `robots_disallowed`로 M0 실측과 같은 판정이 나왔다.
  - `127.0.0.1`: 연결 전에 `url_blocked`로 막혔다.
- 남은 위험 2(기본 `dns.promises.lookup`)는 위 확인에서 실제 경로로 한 번 통과했다. 남은 위험 3(가드가 DNS를 막지 않음)은 그대로 둔다.
