import 'package:kolbi_core/kolbi_core.dart';
import 'package:test/test.dart';

// SPEC-AUTH-001 AC-023 c, d (design.md §9.5): a release build's error text names no address, token or code.
void main() {
  const codes = [
    'network',
    'unauthorized',
    'too_many_active_calls',
    'daily_limit',
    'service_busy',
    'phone_verification_required',
    'approval_closed',
    'invalid_state',
    'idempotency_key_reused',
    'plan_changed',
    'confirm_closed',
    'button_required',
    'token_expired',
    'session_revoked',
    'http_500',
    'internal_error',
  ];
  final forbidden = RegExp(r'서버 주소|API|토큰|https?:|[A-Za-z]');

  test('c: no release text names the server address, the token, an address or an English code', () {
    for (final code in codes) {
      final text = apiErrorText(
        code,
        'Bad request: see http://10.0.2.2:8787 ($code)',
        release: true,
      );
      expect(text, isNot(matches(forbidden)), reason: code);
      expect(text.trim(), isNotEmpty, reason: code);
    }
  });

  test('c: the release texts of design.md §9.5', () {
    String release(String code) => apiErrorText(code, 'x', release: true);
    expect(release('network'), '잠시 연결이 안 돼요. 다시 시도해 주세요.');
    expect(release('unauthorized'), '다시 로그인해 주세요.');
    expect(release('daily_limit'), '오늘 쓸 수 있는 횟수를 다 썼어요. 내일 다시 해 주세요.');
    expect(release('service_busy'), '지금은 이용하는 분이 많아요. 잠시 뒤 다시 해 주세요.');
    expect(
      release('phone_verification_required'),
      '전화를 걸려면 휴대폰 번호를 먼저 확인해 주세요.',
    );
    // A Korean sentence the server wrote is kept; anything else is the general line.
    expect(release('whatever'), '문제가 생겼어요. 잠시 후 다시 시도해 주세요.');
    expect(
      apiErrorText('whatever', '예약 시각이 지났어요', release: true),
      '예약 시각이 지났어요',
    );
  });

  test('c: a server sentence with an address, port, path or phone number is not shown as it is', () {
    for (final message in [
      '192.168.0.10에 연결하지 못했어요',
      '포트 :8787이 닫혀 있어요',
      '경로 /v1/tasks를 찾지 못했어요',
      '010-1234-5678로 걸 수 없어요',
      '02 123 4567은 막힌 번호예요',
      '+82 10 1234 5678은 막힌 번호예요',
    ]) {
      expect(
        apiErrorText('blocked_number', message, release: true),
        '문제가 생겼어요. 잠시 후 다시 시도해 주세요.',
        reason: message,
      );
    }
  });

  test('c: our own sentences with "AI" stay as they are', () {
    expect(
      apiErrorText(
        'ai_unavailable',
        'AI가 지금 답하지 못해요. 잠시 뒤 다시 해 주세요.',
        release: true,
      ),
      'AI가 지금 답하지 못해요. 잠시 뒤 다시 해 주세요.',
    );
    expect(
      apiErrorText('x', 'AIR 요금이 바뀌었어요', release: true),
      '문제가 생겼어요. 잠시 후 다시 시도해 주세요.',
    );
  });

  test('design §9.5: the number lines are the same in both builds', () {
    for (final release in [true, false]) {
      expect(
        apiErrorText(
          'phone_verification_required',
          'Phone verification required',
          release: release,
        ),
        '전화를 걸려면 휴대폰 번호를 먼저 확인해 주세요.',
      );
      expect(
        apiErrorText(
          'callback_not_verified',
          'Callback number not verified',
          release: release,
        ),
        '회신 번호는 확인한 휴대폰 번호만 쓸 수 있어요.',
      );
    }
  });

  test('d: the development build keeps today\'s texts', () {
    String dev(String code, [String message = 'm']) =>
        apiErrorText(code, message, release: false);
    expect(dev('network'), '서버에 연결할 수 없어요. 설정에서 서버 주소를 확인해 주세요.');
    expect(dev('unauthorized'), 'API 토큰이 올바르지 않아요. 설정에서 확인해 주세요.');
    expect(dev('daily_limit'), '오늘 걸 수 있는 통화 횟수를 모두 사용했어요.');
    expect(dev('whatever', 'Bad request'), 'Bad request');
    expect(const ApiException('network', 'x').userMessage, dev('network'));
  });
}
