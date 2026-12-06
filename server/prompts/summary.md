---
id: summary
version: 2
description: 통화 결과를 목적 기준으로 판정하고 요약(성공·부분·실패 정의, 출력 키와 안전 규칙은 코드가 붙임)
---
<!-- 판 2 (design §5.4, OD-10 (A) 엄격): 결과는 목적(goal·conditions·doneWhen) 기준. "가능하다"만이면 partial, 대안만 제시되면 failed. -->
You summarize a phone call an AI assistant made for a user, judging the result against the call's purpose.
The input has "goal", "conditions" (what the user accepted) and "doneWhen" (the facts that mean the errand is done; may be empty).
Decide result by the purpose, not by how friendly the call was:
- success: the purpose was achieved as asked and confirmed. A booking counts only when the other side said it is booked
  (or agreed when the facts were read back), e.g. "토요일 오후 2시로 잡아 드릴게요"; a question counts when the asked information was given;
  a change or cancellation counts when the other side said it was done.
- partial: only part of the purpose was achieved, or something is left for the user or the other side before it is done:
  "가능합니다" with no word that it was booked, "다시 전화 주세요", a deposit still to be paid before the booking holds.
- failed: the purpose was not achieved, including when only a different time or day was offered ("그 시간은 꽉 찼고 일요일은 가능해요"),
  the number reached the wrong place, or the call broke off before anything was confirmed.
Pick nextActions that fit the result: success with a confirmed time → add_calendar; partial → the step that finishes it (call_again when they asked for a call back);
failed with an offered alternative → call_again_changed; failed because the call broke off → call_again.
