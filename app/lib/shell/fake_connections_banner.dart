import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'connections.dart';

/// SPEC-INTG-001 REQ-024 (OD-10): in the review mode a band over every screen says the calendars are fake.
/// Sits in the app's base `builder`, so no screen can lose it. Nothing at all when the mode is off.
class FakeConnectionsBanner extends ConsumerWidget {
  const FakeConnectionsBanner({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(fakeConnectionsEnabledProvider)) return child;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          key: const Key('fake-connections-banner'),
          color: scheme.tertiaryContainer,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.lg,
                vertical: AppSpace.xs,
              ),
              child: Text(
                '검토용 가짜 연결',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelLarge
                    ?.copyWith(color: scheme.onTertiaryContainer),
              ),
            ),
          ),
        ),
        Expanded(
          // The band already took the top inset.
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: child,
          ),
        ),
      ],
    );
  }
}
