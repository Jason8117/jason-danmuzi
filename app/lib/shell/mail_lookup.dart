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

/// The mailboxes this build offers: the sign-in is set up and the release gate is open (OD-4). Empty on the web.
final _offeredMailIdsProvider = Provider<List<ConnectionId>>((ref) {
  if (ref.watch(connectionPlatformProvider) == MapPlatform.web) return const [];
  if (ref.watch(fakeConnectionsEnabledProvider)) {
    return const [ConnectionId.gmail, ConnectionId.outlookMail];
  }
  return [
    if (ref.watch(googleAuthProvider).configured &&
        ref.watch(gmailEnabledProvider))
      ConnectionId.gmail,
    if (ref.watch(microsoftAuthProvider).configured &&
        ref.watch(outlookEnabledProvider))
      ConnectionId.outlookMail,
  ];
});

/// The offered mailboxes the user linked (a linked one that needs a new sign-in still counts — the card then offers
/// [다시 연결]).
List<ConnectionId> _linkedMailIds(Ref ref) {
  final prefs = ref.watch(connectionPrefsProvider);
  return [
    for (final id in ref.watch(_offeredMailIdsProvider))
      if (id == ConnectionId.gmail
          ? prefs.gmailLinked
          : prefs.microsoftLinked(id))
        id,
  ];
}

final _linkedMailIdsProvider = Provider<List<ConnectionId>>(_linkedMailIds);

/// Whether any mailbox (Gmail, Outlook mail) is linked on this device. False on the web.
final mailConnectedProvider = Provider<bool>(
  (ref) => ref.watch(_linkedMailIdsProvider).isNotEmpty,
);

/// REQ-011 / S-8: `mailConnected` goes only to a server that lists `mail_read`; otherwise the field is absent
/// (null), so an older server sees the request it always saw.
bool? mailConnectedForIntake(WidgetRef ref) {
  final info = currentServerInfo(ref);
  if (!(info?.has('mail_read') ?? false)) return null;
  return ref.read(mailConnectedProvider);
}

/// What the not-connected card can offer here: a mailbox to link, the phone app (web), or nothing yet (a build that
/// offers no mailbox, OD-4).
enum MailConnectOffer { connect, web, preparing }

MailConnectOffer mailConnectOffer(WidgetRef ref) {
  if (ref.read(connectionPlatformProvider) == MapPlatform.web) {
    return MailConnectOffer.web;
  }
  return ref.read(_offeredMailIdsProvider).isEmpty
      ? MailConnectOffer.preparing
      : MailConnectOffer.connect;
}

/// How one mail lookup ended (REQ-017, REQ-019).
@immutable
sealed class MailLookupOutcome {
  const MailLookupOutcome();
}

/// No mailbox linked (also when the app and the intake disagree).
final class MailLookupNotConnected extends MailLookupOutcome {
  const MailLookupNotConnected();
}

/// Every linked mailbox needs a new sign-in; [accounts] names them (`Gmail`, `Outlook`).
final class MailLookupNeedsReauth extends MailLookupOutcome {
  const MailLookupNeedsReauth({this.accounts = const ['Gmail']});
  final List<String> accounts;
}

/// Nothing found (or nothing left to search after clamping); the server was not called.
/// REQ-019: [reconnect] and [missed] name the linked accounts that could not be searched.
final class MailLookupEmpty extends MailLookupOutcome {
  const MailLookupEmpty({this.reconnect = const [], this.missed = const []});
  final List<String> reconnect;
  final List<String> missed;
}

/// The network or the server failed; [다시 시도]. [reconnect] names accounts that also need a new sign-in.
final class MailLookupFailed extends MailLookupOutcome {
  const MailLookupFailed({this.reconnect = const []});
  final List<String> reconnect;
}

/// Review 1 S-1: the server refused the request itself (a 4xx such as 400 `bad_request`); trying the same again
/// cannot help, so the card offers [다른 말로 찾기] only and the mail is not sent again by itself.
final class MailLookupRejected extends MailLookupOutcome {
  const MailLookupRejected();
}

/// The server answered (a [MailReading.limitReached] reading included).
final class MailLookupDone extends MailLookupOutcome {
  const MailLookupDone(this.reading);
  final MailReading reading;
}

/// The linked mailboxes, each with its connection and whether its last check failed.
List<({ConnectionId id, MailPort port, bool reauth})> _linkedMailboxes(
  WidgetRef ref,
) {
  final prefs = ref.read(connectionPrefsProvider);
  return [
    for (final id in ref.read(_linkedMailIdsProvider))
      if (id == ConnectionId.gmail)
        (
          id: id,
          port: ref.read(gmailMailPortProvider),
          reauth: prefs.gmailLastCheck == GoogleCheck.failed,
        )
      else
        (
          id: id,
          port: ref.read(outlookMailPortProvider),
          reauth: prefs.microsoftLastCheck(id) == GoogleCheck.failed,
        ),
  ];
}

// @MX:ANCHOR: [AUTO] The one path from a `mail_lookup` intent to the mailbox and `/v1/mail/read`.
// @MX:REASON: REQ-008/019/021 — clamping, the 5-message batch, "no messages, no server call" and "no action
// from mail" all hold here; the card only shows what this returns.
// @MX:SPEC: SPEC-INTG-002 REQ-017
/// Searches every linked mailbox together, sends the newest 5 to `/v1/mail/read`, and returns the outcome.
/// [onFound] tells the card how many messages are being read. [mounted] says whether the calling screen is still
/// there; once it is gone no [WidgetRef] is used and nothing more is sent (the caller drops the outcome anyway).
Future<MailLookupOutcome> runMailLookup(
  WidgetRef ref,
  String request,
  MailQuery? rawQuery, {
  void Function(int count)? onFound,
  bool Function()? mounted,
}) async {
  bool alive() => mounted?.call() ?? true;
  final boxes = _linkedMailboxes(ref);
  if (boxes.isEmpty) return const MailLookupNotConnected();
  final ready = [
    for (final b in boxes)
      if (!b.reauth) b,
  ];
  if (ready.isEmpty) {
    return MailLookupNeedsReauth(
      accounts: [for (final b in boxes) b.port.kind.label],
    );
  }
  // REQ-019: a linked mailbox that already needs a new sign-in is named under the result, too.
  final reconnect = <String>[
    for (final b in boxes)
      if (b.reauth) b.port.kind.label,
  ];
  final query = clampMailQuery(
    rawQuery ?? const MailQuery(keywords: [], sinceDays: 30),
  );
  if (query.keywords.isEmpty) return MailLookupEmpty(reconnect: reconnect);
  // Everything used after the waits is read now, while the screen is surely there (review 1 Nit 8).
  final prefs = ref.read(connectionPrefsProvider);
  final calls = ref.read(callsRepositoryProvider);
  final clock = ref.read(clockProvider);

  final found = <MailMessage>[];
  final searched = <ConnectionId>[];
  // REQ-019: accounts that failed for another reason than the permission (network, 5xx).
  final missed = <String>[];
  var failures = 0;
  await Future.wait([
    for (final box in ready)
      () async {
        try {
          found.addAll(await box.port.search(query));
          searched.add(box.id);
        } on MailFailure catch (failure) {
          failures++;
          if (failure.kind == MailFailureKind.permission) {
            reconnect.add(box.port.kind.label);
          } else {
            missed.add(box.port.kind.label);
          }
        } catch (_) {
          failures++;
          missed.add(box.port.kind.label);
        }
      }(),
  ]);
  if (!alive()) return const MailLookupFailed();
  ref.invalidate(connectionsProvider);
  final failedAll = failures >= ready.length;
  if (found.isEmpty && failedAll) {
    return missed.isNotEmpty
        ? MailLookupFailed(reconnect: reconnect)
        : MailLookupNeedsReauth(accounts: reconnect);
  }
  final batch = prepareMailBatch(found);
  if (batch.isEmpty) {
    return MailLookupEmpty(reconnect: reconnect, missed: missed);
  }
  onFound?.call(batch.length);
  final now = clock();
  try {
    // Review 1 S-1: the route takes 500 characters; the chat box allows 1,000.
    final reading = await calls.readMail(
      clampMailRequest(request),
      batch,
      now: now,
      reconnect: reconnect,
      missed: missed,
    );
    for (final id in searched) {
      unawaited(prefs.markUsed(id, now));
    }
    return MailLookupDone(reading);
  } on ApiException catch (e) {
    final status = e.statusCode;
    if (status != null &&
        status >= 400 &&
        status < 500 &&
        status != 408 &&
        status != 429) {
      return const MailLookupRejected();
    }
    return MailLookupFailed(reconnect: reconnect);
  } catch (_) {
    return MailLookupFailed(reconnect: reconnect);
  }
}

/// [연결하기] / [다시 연결] on the card: the detail of the mailbox that needs a new sign-in, else Gmail when this
/// build offers it, else Outlook mail (its [연결] runs the consent sheet first). [account] (`Gmail`, `Outlook`)
/// names the mailbox directly (REQ-019, one account's [다시 연결] line).
Future<void> openMailConnection(
  BuildContext context,
  WidgetRef ref, {
  String? account,
}) {
  if (account != null) {
    return showConnectionDetail(
      context,
      account == MailAccountKind.outlook.label
          ? ConnectionId.outlookMail
          : ConnectionId.gmail,
    );
  }
  final boxes = _linkedMailboxes(ref);
  final reauth = boxes.where((b) => b.reauth).firstOrNull;
  final id =
      reauth?.id ??
      ref.read(_offeredMailIdsProvider).firstOrNull ??
      ConnectionId.gmail;
  return showConnectionDetail(context, id);
}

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
