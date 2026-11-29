import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../shell/routine_feed.dart';
import 'alarms/notification_scheduler.dart';
import 'routines_controller.dart';

// SPEC-ROUTINE-001 CMP-23 for notifications (REQ-020). The location and microphone notices have the same
// shape, but features never import each other, so this one lives here.

const notificationPurpose =
    '정한 시각에 알려 드리려면 알림 허용이 필요해요. 알림에는 제목만 보이고 금액이나 번호는 보이지 않아요.';

const notificationsOffText = '알림이 꺼져 있어 알려 드릴 수 없어요. 설정에서 콜비 알림을 켜 주세요.';

const notificationsUnsupportedText = '이 기기에서는 알림을 받을 수 없어요. 휴대폰 앱에서 받을 수 있어요.';

/// The purpose notice; the OS dialog appears only after [계속] (OD-7).
class NotificationConsentSheet extends StatelessWidget {
  const NotificationConsentSheet({super.key, required this.onContinue});

  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        key: const Key('notification-consent'),
        padding: const EdgeInsets.fromLTRB(
          AppSpace.lg,
          0,
          AppSpace.lg,
          AppSpace.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.notifications_outlined,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: AppSpace.md),
                Expanded(
                  child: Text(
                    notificationPurpose,
                    style: theme.textTheme.bodyLarge,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.lg),
            FilledButton(
              key: const Key('notification-consent-continue'),
              onPressed: onContinue,
              child: const Text('계속'),
            ),
          ],
        ),
      ),
    );
  }
}

/// After a new routine was saved (design.md D9.3): reconcile when notifications are on; when they are off and
/// the notice was never answered, show it, remember the answer, then ask the OS. Never asked twice.
Future<void> afterRoutineCreated(BuildContext context) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final scheduler = container.read(notificationSchedulerProvider);
  final status = container.read(notificationStatusProvider.notifier);
  final routines = container.read(routinesControllerProvider.notifier);
  final permission = await scheduler.permission();
  status.set(permission);
  switch (permission) {
    case NotificationPermission.unsupported:
      return;
    case NotificationPermission.enabled:
      await routines.reconcile();
      return;
    case NotificationPermission.disabled:
      if (container.read(notificationAskedProvider)) return;
      if (!context.mounted) return;
      final go = await showModalBottomSheet<bool>(
        context: context,
        useRootNavigator: true,
        showDragHandle: true,
        builder: (context) => NotificationConsentSheet(
          onContinue: () => Navigator.of(context).pop(true),
        ),
      );
      if (go != true) return;
      await container.read(notificationAskedProvider.notifier).markAsked();
      final after = await scheduler.request();
      status.set(after);
      if (after == NotificationPermission.enabled) await routines.reconcile();
  }
}

/// The off or unsupported line above routine screens; nothing when notifications work or were never asked.
class NotificationStateLine extends ConsumerWidget {
  const NotificationStateLine({
    super.key,
    this.showOff = true,
    this.showUnsupported = true,
  });

  /// The tasks tab and the detail show the off line (REQ-020); the sheet and the detail show unsupported (REQ-022).
  final bool showOff;
  final bool showUnsupported;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final permission = ref.watch(notificationStatusProvider).value;
    final (key, text) = switch (permission) {
      NotificationPermission.unsupported when showUnsupported => (
        'routine-unsupported',
        notificationsUnsupportedText,
      ),
      NotificationPermission.disabled
          when showOff && ref.watch(notificationAskedProvider) =>
        ('routine-permission-off', notificationsOffText),
      _ => (null, null),
    };
    if (key == null || text == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
      child: Row(
        key: Key(key),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.notifications_off_outlined,
            size: 20,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: AppSpace.sm),
          Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
  }
}
