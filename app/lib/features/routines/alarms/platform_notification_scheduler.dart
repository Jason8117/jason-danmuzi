import 'dart:async';

import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/services.dart' show MissingPluginException;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'alarm_ranges.dart';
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

  late final _ranges = AlarmRanges(_PluginBackend(this));

  // SPEC-SCHED-001 sync audit 1 M1: the range rules (pending-only clearing for routines) live in AlarmRanges.
  @override
  Future<void> replaceAll(List<AlarmRequest> requests) async {
    if (!await _init()) return;
    try {
      await _ranges.replaceRoutines(requests);
    } on MissingPluginException {
      return;
    } catch (_) {
      // A failed schedule is retried by the next reconcile; nothing is thrown at the screens.
    }
  }

  @override
  Future<void> replaceCallNotices(List<AlarmRequest> requests) async {
    if (!await _init()) return;
    try {
      await _ranges.replaceNotices(requests);
    } on MissingPluginException {
      return;
    } catch (_) {
      // Retried on the next change.
    }
  }

  Future<void> _schedule(AlarmRequest request) async {
    final (first, match) = _trigger(request.repeat, DateTime.now().toUtc());
    if (first == null) return;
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

/// The plugin as [AlarmRanges] sees it.
class _PluginBackend implements PendingAlarmBackend {
  _PluginBackend(this._owner);

  final PlatformNotificationScheduler _owner;

  @override
  Future<List<int>> pendingIds() async => [
    for (final r in await _owner._plugin.pendingNotificationRequests()) r.id,
  ];

  @override
  Future<void> cancelAllPending() => _owner._plugin.cancelAllPendingNotifications();

  // @MX:WARN: [AUTO] The plugin's cancel(id) also removes a notification already shown with that id.
  // @MX:REASON: Only AlarmRanges.replaceNotices calls it, for pending one-time call notices (sync audit 1 M1).
  @override
  Future<void> cancel(int id) => _owner._plugin.cancel(id: id);

  @override
  Future<void> schedule(AlarmRequest request) => _owner._schedule(request);
}
