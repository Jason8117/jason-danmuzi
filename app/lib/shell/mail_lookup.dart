import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:material_ui/material_ui.dart';

import '../core/clock.dart';
import '../features/calls/data/calls_repository.dart';
import '../features/calls/presentation/widgets/follow_up_actions.dart'
    show followUpServiceProvider;
import '../features/connections/connection_detail_sheet.dart';
import '../features/connections/mail/mail_port.dart';
import 'connections.dart';
import 'routes.dart';
import 'server_info.dart';

// SPEC-INTG-002 design.md §5.1–5.2: the assistant reaches the mail connections only through the shell
// (`allowedCrossFeature` stays empty). Results come back as kolbi_core shapes only.

/// Whether a mailbox is linked on this device (Gmail now; a linked one that needs a new sign-in still counts —
/// the card then offers [다시 연결]). False on the web.
final mailConnectedProvider = Provider<bool>((ref) {
  ref.watch(connectionPrefsProvider);
  if (ref.watch(connectionPlatformProvider) == MapPlatform.web) return false;
  final fake = ref.watch(fakeConnectionsEnabledProvider);
  final supported = fake || ref.watch(googleAuthProvider).configured;
  final enabled = fake || ref.watch(gmailEnabledProvider);
  return supported && enabled && ref.read(connectionPrefsProvider).gmailLinked;
});

/// REQ-011 / S-8: `mailConnected` goes only to a server that lists `mail_read`; otherwise the field is absent
/// (null), so an older server sees the request it always saw.
bool? mailConnectedForIntake(WidgetRef ref) {
  final info = currentServerInfo(ref);
  if (!(info?.has('mail_read') ?? false)) return null;
  return ref.read(mailConnectedProvider);
}

/// Whether this device can link a mailbox at all (the web cannot: the not-connected line then says so).
bool mailConnectable(WidgetRef ref) =>
    ref.read(connectionPlatformProvider) != MapPlatform.web;

/// How one mail lookup ended (REQ-017, REQ-019).
@immutable
sealed class MailLookupOutcome {
  const MailLookupOutcome();
}

/// No mailbox linked (also when the app and the intake disagree).
final class MailLookupNotConnected extends MailLookupOutcome {
  const MailLookupNotConnected();
}

/// Every linked mailbox needs a new sign-in.
final class MailLookupNeedsReauth extends MailLookupOutcome {
  const MailLookupNeedsReauth();
}

/// Nothing found (or nothing left to search after clamping); the server was not called.
final class MailLookupEmpty extends MailLookupOutcome {
  const MailLookupEmpty();
}

/// The network or the server failed; [다시 시도].
final class MailLookupFailed extends MailLookupOutcome {
  const MailLookupFailed();
}

/// The server answered (a [MailReading.limitReached] reading included).
final class MailLookupDone extends MailLookupOutcome {
  const MailLookupDone(this.reading);
  final MailReading reading;
}

/// The linked mailboxes, each with whether its last check failed.
List<({MailPort port, bool reauth})> _linkedMailboxes(WidgetRef ref) {
  if (!ref.read(mailConnectedProvider)) return const [];
  final prefs = ref.read(connectionPrefsProvider);
  return [
    (
      port: ref.read(gmailMailPortProvider),
      reauth: prefs.gmailLastCheck == GoogleCheck.failed,
    ),
  ];
}

// @MX:ANCHOR: [AUTO] The one path from a `mail_lookup` intent to the mailbox and `/v1/mail/read`.
// @MX:REASON: REQ-008/019/021 — clamping, the 5-message batch, "no messages, no server call" and "no action
// from mail" all hold here; the card only shows what this returns.
// @MX:SPEC: SPEC-INTG-002 REQ-017
/// Searches every linked mailbox together, sends the newest 5 to `/v1/mail/read`, and returns the outcome.
/// [onFound] tells the card how many messages are being read.
Future<MailLookupOutcome> runMailLookup(
  WidgetRef ref,
  String request,
  MailQuery? rawQuery, {
  void Function(int count)? onFound,
}) async {
  final boxes = _linkedMailboxes(ref);
  if (boxes.isEmpty) return const MailLookupNotConnected();
  final ready = [
    for (final b in boxes)
      if (!b.reauth) b.port,
  ];
  if (ready.isEmpty) return const MailLookupNeedsReauth();
  final query = clampMailQuery(
    rawQuery ?? const MailQuery(keywords: [], sinceDays: 30),
  );
  if (query.keywords.isEmpty) return const MailLookupEmpty();

  final found = <MailMessage>[];
  final reconnect = <String>[];
  var otherFailure = false;
  await Future.wait([
    for (final port in ready)
      () async {
        try {
          found.addAll(await port.search(query));
        } on MailFailure catch (failure) {
          if (failure.kind == MailFailureKind.permission) {
            reconnect.add(port.kind.label);
          } else {
            otherFailure = true;
          }
        } catch (_) {
          otherFailure = true;
        }
      }(),
  ]);
  ref.invalidate(connectionsProvider);
  final failedAll = reconnect.length + (otherFailure ? 1 : 0) >= ready.length;
  if (found.isEmpty && failedAll) {
    return otherFailure
        ? const MailLookupFailed()
        : const MailLookupNeedsReauth();
  }
  final batch = prepareMailBatch(found);
  if (batch.isEmpty) return const MailLookupEmpty();
  onFound?.call(batch.length);
  final now = ref.read(clockProvider)();
  try {
    final reading = await ref
        .read(callsRepositoryProvider)
        .readMail(request, batch, now: now, reconnect: reconnect);
    unawaited(
      ref.read(connectionPrefsProvider).markUsed(ConnectionId.gmail, now),
    );
    return MailLookupDone(reading);
  } catch (_) {
    return const MailLookupFailed();
  }
}

/// [연결하기] / [다시 연결] on the card: the Gmail detail (its [연결] runs the consent sheet first).
Future<void> openMailConnection(BuildContext context) =>
    showConnectionDetail(context, ConnectionId.gmail);

/// REQ-018: [캘린더에 추가] for one mail item. The draft has no task id, so nothing is recorded as "already
/// added"; the event goes in only on the sheet's [추가]. No calendar → connect one or get the `.ics` file.
Future<void> openMailItemCalendar(
  BuildContext context,
  WidgetRef ref,
  MailReading reading,
  MailItem item,
) async {
  final source = item.sourceIndex < reading.sources.length
      ? reading.sources[item.sourceIndex]
      : null;
  final draft = mailEventDraftFor(item, source);
  Future<void> shareIcs() => ref
      .read(followUpServiceProvider)
      .shareFile(
        bytes: Uint8List.fromList(
          utf8.encode(buildDraftIcs(draft, now: ref.read(clockProvider)())),
        ),
        name: 'appointment.ics',
        mimeType: 'text/calendar',
      );
  final connected = await ref.read(hasConnectedCalendarProvider.future);
  if (!context.mounted) return;
  if (connected) {
    await openCalendarAddSheetFor(context, draft, onIcs: shareIcs);
    return;
  }
  final router = GoRouter.of(context);
  await showNoCalendarSheet(
    context,
    onConnect: () => router.pushNamed(RouteNames.connections),
    onIcs: shareIcs,
  );
}
