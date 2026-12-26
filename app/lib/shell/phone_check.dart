import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'routes.dart';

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
