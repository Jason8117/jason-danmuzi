import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kolbi_core/kolbi_core.dart';

import '../features/calls/data/calls_repository.dart';
import '../features/routines/alarms/notification_scheduler.dart';
import '../features/routines/alarms/url_opener.dart';
import '../features/routines/routines_controller.dart';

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
  (ref) => const UnsupportedNotificationScheduler(),
);

/// Opens a reminder's address. Tests override it with a fake.
final urlOpenerProvider = Provider<UrlOpener>((ref) => const NoUrlOpener());

/// Whether at least one routine exists; the tasks tab then shows its groups instead of the empty state.
final hasRoutinesProvider = Provider<bool>(
  (ref) => ref.watch(routinesControllerProvider).value?.isNotEmpty ?? false,
);
