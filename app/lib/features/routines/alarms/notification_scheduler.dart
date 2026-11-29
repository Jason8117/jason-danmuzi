import 'package:kolbi_core/kolbi_core.dart';

/// What the OS allows (SPEC-ROUTINE-001 design.md D9.3): on or off only, or no local notifications at all.
enum NotificationPermission { enabled, disabled, unsupported }

/// The local notification port (design.md D8.1). The platform half lives in
/// platform_notification_scheduler.dart, the only file that imports the notification packages.
abstract interface class NotificationScheduler {
  /// The OS state; iOS "not determined yet" reads as [NotificationPermission.disabled].
  Future<NotificationPermission> permission();

  /// Asks the OS, then returns [permission] as it is afterwards.
  Future<NotificationPermission> request();

  /// Replaces every pending reminder with [requests] ("cancel all, then schedule the plan").
  Future<void> replaceAll(List<AlarmRequest> requests);

  /// Payloads of reminders tapped while the app runs.
  Stream<String> get taps;

  /// The payload of the reminder that launched the app, if one did.
  Future<String?> launchPayload();
}

/// No local notifications on this device (web, tests without a plugin): every call is a quiet no-op.
class UnsupportedNotificationScheduler implements NotificationScheduler {
  const UnsupportedNotificationScheduler();

  @override
  Future<NotificationPermission> permission() async =>
      NotificationPermission.unsupported;

  @override
  Future<NotificationPermission> request() async =>
      NotificationPermission.unsupported;

  @override
  Future<void> replaceAll(List<AlarmRequest> requests) async {}

  @override
  Stream<String> get taps => const Stream.empty();

  @override
  Future<String?> launchPayload() async => null;
}
