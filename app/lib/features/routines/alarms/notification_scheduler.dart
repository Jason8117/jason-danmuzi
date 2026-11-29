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
