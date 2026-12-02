import 'dart:async';

import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/services.dart' show MissingPluginException;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'notification_scheduler.dart';

// SPEC-ROUTINE-001 REQ-023: the only file that imports flutter_local_notifications and timezone.

const _channelId = 'routine_deadline';
const _channelName = '마감 알림';

/// flutter_local_notifications 22.3.3 behind the scheduler port (design.md D5, D8.1, D9.3, D11).
///
/// Web and a missing plugin (widget tests) report [NotificationPermission.unsupported] and do nothing; no
/// exception ever leaves this class (REQ-022).
class PlatformNotificationScheduler implements NotificationScheduler {
  PlatformNotificationScheduler({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  final _taps = StreamController<String>.broadcast();
  Future<bool>? _ready;
  late tz.Location _seoul;

  bool get _android => defaultTargetPlatform == TargetPlatform.android;
  bool get _darwin =>
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.macOS;

  Future<bool> _init() => _ready ??= _initialize();

  Future<bool> _initialize() async {
    // Browsers cannot schedule or repeat notifications (research.md R1.1).
    if (kIsWeb || !(_android || _darwin)) return false;
    try {
      tzdata.initializeTimeZones();
      _seoul = tz.getLocation('Asia/Seoul');
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          // The OS dialog comes only after the purpose notice (OD-7), never at start.
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
        onDidReceiveNotificationResponse: (response) {
          if (response.payload case final payload?) _taps.add(payload);
        },
      );
      return true;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<NotificationPermission> permission() async {
    if (!await _init()) return NotificationPermission.unsupported;
    try {
      final bool? enabled;
      if (_android) {
        enabled = await _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.areNotificationsEnabled();
      } else {
        // "Not determined yet" reads as off (design.md D9.3).
        enabled =
            (await _plugin
                    .resolvePlatformSpecificImplementation<
                      IOSFlutterLocalNotificationsPlugin
                    >()
                    ?.checkPermissions())
                ?.isEnabled;
      }
      return enabled == true
          ? NotificationPermission.enabled
          : NotificationPermission.disabled;
    } on MissingPluginException {
      return NotificationPermission.unsupported;
    } catch (_) {
      return NotificationPermission.disabled;
    }
  }

  @override
  Future<NotificationPermission> request() async {
    if (!await _init()) return NotificationPermission.unsupported;
    try {
      if (_android) {
        await _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.requestNotificationsPermission();
      } else {
        await _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >()
            ?.requestPermissions(alert: true, sound: true);
      }
    } catch (_) {
      // The state is read below either way.
    }
    return permission();
  }

  // @MX:WARN: [AUTO] Clears only pending reminders, never ones already shown (M6 check: cancelAll and cancel(id)
  // also remove delivered notifications on Android and iOS).
  // @MX:REASON: design.md D5: a start reconcile must not wipe a 21:00 reminder the user has not tapped yet.
  @override
  Future<void> replaceAll(List<AlarmRequest> requests) =>
      _replaceRange(requests, (id) => id < callNoticeFirstId);

  @override
  Future<void> replaceCallNotices(List<AlarmRequest> requests) =>
      _replaceRange(requests, (id) => id >= callNoticeFirstId);

  // SPEC-SCHED-001 REQ-019: routines and scheduled-call notices each replace only their own id range.
  Future<void> _replaceRange(
    List<AlarmRequest> requests,
    bool Function(int id) mine,
  ) async {
    if (!await _init()) return;
    try {
      for (final pending in await _plugin.pendingNotificationRequests()) {
        if (mine(pending.id)) await _plugin.cancel(id: pending.id);
      }
      final now = DateTime.now().toUtc();
      for (final request in requests) {
        final (first, match) = _trigger(request.repeat, now);
        if (first == null) continue;
        await _plugin.zonedSchedule(
          id: request.id,
          scheduledDate: tz.TZDateTime.from(first, _seoul),
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails(
              _channelId,
              _channelName,
              importance: Importance.defaultImportance,
              priority: Priority.defaultPriority,
            ),
            iOS: DarwinNotificationDetails(),
          ),
          // OD-2: roughly on time, no exact-alarm permission.
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          title: request.text.title,
          body: request.text.body,
          payload: request.payload,
          matchDateTimeComponents: match,
        );
      }
    } on MissingPluginException {
      return;
    } catch (_) {
      // A failed schedule is retried by the next reconcile; nothing is thrown at the screens.
    }
  }

  /// The first fire time (UTC) and how the platform repeats it; once alarms in the past are skipped.
  (DateTime?, DateTimeComponents?) _trigger(AlarmRepeat repeat, DateTime now) {
    String hhmm(int h, int m) =>
        '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
    final time = hhmm(repeat.hour, repeat.minute);
    return switch (repeat.kind) {
      AlarmRepeatKind.daily => (
        nextOccurrence(
          RoutineSchedule(freq: RoutineFreq.daily, time: time),
          after: now,
        ),
        DateTimeComponents.time,
      ),
      AlarmRepeatKind.weekly => (
        nextOccurrence(
          RoutineSchedule(
            freq: RoutineFreq.weekly,
            time: time,
            weekdays: [repeat.weekday!],
          ),
          after: now,
        ),
        DateTimeComponents.dayOfWeekAndTime,
      ),
      AlarmRepeatKind.monthly => (
        nextOccurrence(
          RoutineSchedule(
            freq: RoutineFreq.monthly,
            time: time,
            dayOfMonth: repeat.day,
          ),
          after: now,
        ),
        DateTimeComponents.dayOfMonthAndTime,
      ),
      AlarmRepeatKind.once => (
        repeat.atUtc!.isAfter(now) ? repeat.atUtc : null,
        null,
      ),
    };
  }

  @override
  Stream<String> get taps {
    unawaited(_init());
    return _taps.stream;
  }

  @override
  Future<String?> launchPayload() async {
    if (!await _init()) return null;
    try {
      final details = await _plugin.getNotificationAppLaunchDetails();
      return details?.didNotificationLaunchApp == true
          ? details?.notificationResponse?.payload
          : null;
    } catch (_) {
      return null;
    }
  }
}
