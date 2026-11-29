// SPEC-ROUTINE-001: a scheduler that keeps the "pending" list in memory; no real OS notification is ever shown.
import 'dart:async';

import 'package:callmate/features/routines/alarms/notification_scheduler.dart';
import 'package:kolbi_core/kolbi_core.dart';

class FakeNotificationScheduler implements NotificationScheduler {
  /// The OS state `permission()` reports while [supported].
  NotificationPermission osState = NotificationPermission.enabled;

  /// The OS state after `request()`; unchanged when null.
  NotificationPermission? afterRequest;

  /// False = web or no plugin: `permission()` is unsupported.
  bool supported = true;

  int requestCalls = 0;

  /// Every `replaceAll` argument, in order.
  final replaceAllCalls = <List<AlarmRequest>>[];

  /// What is scheduled right now.
  List<AlarmRequest> pending = const [];

  /// The payload that launched the app.
  String? launch;

  /// When set, `replaceAll` works like the platform adapter: it clears the pending list at once, then
  /// schedules one request at a time, each after [hold] completes (overlap test, sync audit 1 S1).
  Completer<void>? hold;

  final _taps = StreamController<String>.broadcast();

  void emitTap(String payload) => _taps.add(payload);

  @override
  Future<NotificationPermission> permission() async =>
      supported ? osState : NotificationPermission.unsupported;

  @override
  Future<NotificationPermission> request() async {
    requestCalls++;
    if (afterRequest case final next?) osState = next;
    return permission();
  }

  @override
  Future<void> replaceAll(List<AlarmRequest> requests) async {
    replaceAllCalls.add(requests);
    final gate = hold;
    if (gate == null) {
      pending = requests;
      return;
    }
    pending = const [];
    for (final request in requests) {
      await gate.future;
      pending = [...pending.where((p) => p.id != request.id), request];
    }
  }

  @override
  Stream<String> get taps => _taps.stream;

  @override
  Future<String?> launchPayload() async => launch;
}
