import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:material_ui/material_ui.dart';

import '../features/calls/application/calls_controller.dart';
import '../features/calls/data/calls_repository.dart';
import '../features/calls/presentation/approval_listener.dart'
    show scaffoldMessengerKey;
import '../features/routines/alarms/notification_scheduler.dart';
import '../features/routines/alarms/platform_notification_scheduler.dart';
import '../features/routines/alarms/platform_url_opener.dart';
import '../features/routines/alarms/url_opener.dart';
import '../features/routines/routines_controller.dart';
import 'app_router.dart';
import 'chat_tab.dart' show showTaskInChat;
import 'navigation.dart';

export '../features/routines/routine_group.dart' show RoutineGroup;
export '../features/routines/routine_sheet.dart' show showRoutineSheet;

// SPEC-ROUTINE-001 design.md D8.1: the tasks tab and the assistant reach the routines feature through the shell,
// like place_search.dart; features never import each other.

/// `/v1/routines` over the app's API client. Tests override it with a fake.
final routinesRepositoryProvider = Provider<RoutinesRepository>(
  (ref) => RoutinesRepository(ref.watch(apiClientProvider)),
);

/// Local notifications. Tests override it with a fake; nothing schedules real OS notifications in tests.
final notificationSchedulerProvider = Provider<NotificationScheduler>(
  (ref) => PlatformNotificationScheduler(),
);

/// Opens a reminder's address. Tests override it with a fake.
final urlOpenerProvider = Provider<UrlOpener>(
  (ref) => const PlatformUrlOpener(),
);

/// Whether at least one routine exists; the tasks tab then shows its groups instead of the empty state.
final hasRoutinesProvider = Provider<bool>(
  (ref) => ref.watch(routinesControllerProvider).value?.isNotEmpty ?? false,
);

/// Routine events from the tasks' live channel (design.md D8.2): one WebSocket for both.
final routineLiveEventsProvider = Provider<Stream<RoutinesEvent>>(
  (ref) => ref
      .watch(liveMessagesProvider)
      .stream
      .map(RoutinesRepository.parseEvent)
      .where((event) => event != null)
      .cast<RoutinesEvent>(),
);

/// The live channel's state; a reconnect reads the routine list again.
final routineLiveStatusProvider = Provider<LiveStatus>(
  (ref) => ref.watch(liveStatusProvider),
);

/// How long a reminder that launched the app waits for the routine list (design.md D9.5).
const reminderListWait = Duration(seconds: 2);

/// SPEC-SCHED-001 REQ-019: a scheduled-call notice carries `{"taskId": …}`.
String? _taskIdOf(String payload) {
  try {
    final json = jsonDecode(payload);
    final id = json is Map ? json['taskId'] : null;
    return id is String && id.isNotEmpty ? id : null;
  } catch (_) {
    return null;
  }
}

String? _routineIdOf(String payload) {
  try {
    final json = jsonDecode(payload);
    final id = json is Map ? json['routineId'] : null;
    return id is String && id.isNotEmpty ? id : null;
  } catch (_) {
    return null;
  }
}

// @MX:ANCHOR: [AUTO] Every reminder tap (running app and launch) ends here; main.dart and the tests start it.
// @MX:REASON: REQ-021: a deleted or paused routine never opens, and the address always comes from the list,
// never from the payload; without a confirmed list within 2 s nothing opens.
/// Handles one tapped reminder (design.md D9.5).
Future<void> handleReminderTap(
  ProviderContainer container,
  String payload,
) async {
  // SPEC-SCHED-001 REQ-019 with SPEC-CHAT-003 REQ-009 (OD-9 (A)): a call notice opens that task in the
  // conversation (its card, its approval, or the task screen).
  if (_taskIdOf(payload) case final taskId?) {
    await showTaskInChat(container, taskId);
    return;
  }
  final id = _routineIdOf(payload);
  if (id == null) return;
  final router = container.read(routerProvider);

  Map<String, Routine>? list;
  final known = container.read(routinesControllerProvider);
  if (known.hasValue && !known.isLoading) {
    list = known.value;
  } else {
    try {
      list = await container
          .read(routinesControllerProvider.future)
          .timeout(reminderListWait);
    } catch (_) {
      list = null;
    }
  }

  final routine = list?[id];
  final check = openUrlCheck(routine?.openUrl);
  if (routine == null || !routine.enabled || !check.allowed) {
    openRoutine(router, id);
    return;
  }
  var opened = false;
  try {
    opened = await container.read(urlOpenerProvider).open(check.url!);
  } catch (_) {
    opened = false;
  }
  if (!opened) {
    openRoutine(router, id);
    scaffoldMessengerKey.currentState?.showSnackBar(
      const SnackBar(content: Text('정한 곳을 열지 못했어요')),
    );
  }
}

/// Listens to reminder taps and handles the one that launched the app. Called once, from main.dart; the
/// subscription lives as long as the app.
Future<StreamSubscription<String>> startReminderTaps(
  ProviderContainer container,
) async {
  final scheduler = container.read(notificationSchedulerProvider);
  final subscription = scheduler.taps.listen(
    (payload) => unawaited(handleReminderTap(container, payload)),
  );
  final launch = await scheduler.launchPayload();
  if (launch != null) await handleReminderTap(container, launch);
  return subscription;
}

/// App start (main.dart only, design.md D8.3): reads the OS state and the routine list, which reconciles, and
/// starts reminder taps. Widget tests start `CallMateApp` directly and never come through here.
Future<void> startRoutines(ProviderContainer container) async {
  unawaited(
    container
        .read(notificationStatusProvider.future)
        .then((_) {}, onError: (_) {}),
  );
  unawaited(
    container
        .read(routinesControllerProvider.future)
        .then((_) {}, onError: (_) {}),
  );
  await startReminderTaps(container);
}
