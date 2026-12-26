import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/config/app_settings.dart';
import 'account_session.dart' show authControllerProvider;
import 'routes.dart';
import 'server_info.dart' show practiceServerProvider;

// SPEC-AUTH-001 design.md §9.5: shared by the conversation and the plan card, so neither imports the account feature.

/// The server's `phone_verification_required` line (design.md §9.5); the screens add [번호 확인하기] under it.
const phoneVerificationLine = '전화를 걸려면 휴대폰 번호를 먼저 확인해 주세요.';

/// [번호 확인하기]: opens the number check over the current screen.
class PhoneCheckButton extends StatelessWidget {
  const PhoneCheckButton({super.key});

  @override
  Widget build(BuildContext context) => TextButton(
    key: const Key('phone-check-open'),
    onPressed: () => context.pushNamed(RouteNames.phone),
    child: const Text('번호 확인하기'),
  );
}

// @MX:NOTE: [AUTO] The one callback rule (PR④ review M1): every way to start a call asks here, never the settings.
// @MX:SPEC: SPEC-AUTH-001 REQ-016
/// The callback number a new call sends (owner decision 2026-12-26). A real-call server that confirms numbers says
/// the account's confirmed number itself, so the typed one is not sent there (empty is left out of the request);
/// a practice server, also one that confirms numbers with FAKE_SMS, and every other server take the one in the
/// settings (design.md §8).
String callbackNumberToSend(WidgetRef ref, AppSettings settings) =>
    confirmedNumberIsCallback(ref) ? '' : settings.callbackNumber;

/// Whether the server says the confirmed number as the callback number: it confirms numbers and is not known to be
/// a practice server (unknown counts as real calls, so nothing typed goes out to be refused; PR④ re-review S-A).
bool confirmedNumberIsCallback(WidgetRef ref) =>
    ref.read(authControllerProvider).account?.phoneVerification == true &&
    !ref.read(practiceServerProvider);
