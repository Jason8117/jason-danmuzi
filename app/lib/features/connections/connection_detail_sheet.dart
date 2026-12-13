import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../shell/connections.dart';
import 'calendar/calendar_port.dart';

/// Sync audit 1 M1: shown when no device calendar is chosen to read.
const noReadCalendarLine = '읽을 캘린더를 고르지 않아 일정을 읽지 않아요';

/// Sync audit 2 R1: the device calendar list could not be read.
const calendarListFailedLine = '캘린더 목록을 읽지 못했어요';

/// SPEC-INTG-001 REQ-002: one connection's detail — what it reads, writes and sends, and [연결] /
/// [연결 끊기] / [설정 열기]. [googleMaps] opens the map picker from the Google group (REQ-012).
Future<void> showConnectionDetail(
  BuildContext context,
  ConnectionId id, {
  bool googleMaps = false,
}) => showModalBottomSheet<void>(
  useRootNavigator: true,
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (context) => ConnectionDetailSheet(id: id, googleMaps: googleMaps),
);

class ConnectionDetailSheet extends ConsumerStatefulWidget {
  const ConnectionDetailSheet({
    super.key,
    required this.id,
    this.googleMaps = false,
  });

  final ConnectionId id;
  final bool googleMaps;

  @override
  ConsumerState<ConnectionDetailSheet> createState() =>
      _ConnectionDetailSheetState();
}

class _ConnectionDetailSheetState extends ConsumerState<ConnectionDetailSheet> {
  String? _message;
  bool _busy = false;

  /// SPEC-INTG-002 OD-14: the other Google item that ended with this one, offered [다시 연결].
  ConnectionId? _reconnect;
  List<({String target, String name})>? _targets;
  List<ReadableCalendar>? _readable;
  bool _readableFailed = false;

  ConnectionId get id => widget.id;

  @override
  void initState() {
    super.initState();
    if (id == ConnectionId.googleCalendar) {
      // REQ-014: one silent check when the Google detail opens.
      Future.microtask(() => checkGoogleOnce(ref));
    }
    if (id == ConnectionId.gmail) Future.microtask(() => checkGmailOnce(ref));
    if (microsoftItems.contains(id)) {
      Future.microtask(() => checkOutlookOnce(ref, id));
    }
    _loadTargets();
  }

  Future<void> _loadTargets() async {
    if (id != ConnectionId.deviceCalendar &&
        id != ConnectionId.googleCalendar &&
        id != ConnectionId.outlookCalendar) {
      return;
    }
    final targets = await calendarTargets(ref);
    final readable = id == ConnectionId.deviceCalendar
        ? await deviceReadableCalendars(ref)
        : null;
    if (mounted) {
      setState(() {
        _targets = targets;
        _readable = readable;
        _readableFailed = id == ConnectionId.deviceCalendar && readable == null;
      });
    }
  }

  Future<void> _run(Future<String?> Function() action) async {
    setState(() => _busy = true);
    final message = await action();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = message;
    });
    await _loadTargets();
  }

  Future<void> _disconnect() async {
    final other = otherGoogleItem(id);
    final together = other != null && otherGoogleLinked(ref, id);
    // SPEC-INTG-002 AC-004 c/c2: the Microsoft account page line, then (when the other Outlook item is on) that
    // removing Kolbi there ends it too.
    final microsoftOther = otherMicrosoftItem(id);
    final microsoft = microsoftOther != null;
    final microsoftTogether = microsoft && otherMicrosoftLinked(ref, id);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('연결을 끊을까요?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // SPEC-INTG-002 AC-004 a: the shared grant is said first.
            if (together)
              Text(
                googleTogetherLine(other),
                key: const Key('connection-disconnect-together'),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            Text(switch (id) {
              ConnectionId.googleCalendar => '콜비가 구글 캘린더를 더 읽거나 쓰지 않아요',
              ConnectionId.gmail => '콜비가 Gmail을 더 검색하지 않아요',
              ConnectionId.outlookMail => '콜비가 이 기기에서 Outlook 메일을 더 검색하지 않아요',
              ConnectionId.outlookCalendar =>
                '콜비가 이 기기에서 Outlook 캘린더를 더 읽거나 쓰지 않아요',
              _ => '콜비가 이 정보를 더 읽지 않아요. 휴대폰 권한은 설정에서 끌 수 있어요',
            }),
            if (microsoft) ...[
              const SizedBox(height: AppSpace.sm),
              const Text(
                microsoftAccountLine,
                key: Key('connection-disconnect-account'),
              ),
              if (microsoftTogether)
                Text(
                  microsoftTogetherLine(microsoftOther),
                  key: const Key('connection-disconnect-microsoft-together'),
                ),
              _consentPageLinks(),
            ],
          ],
        ),
        actions: [
          TextButton(
            key: const Key('connection-disconnect-cancel'),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('취소'),
          ),
          FilledButton(
            key: const Key('connection-disconnect-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('연결 끊기'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await _run(() => disconnectConnection(ref, id));
      if (mounted && together) setState(() => _reconnect = other);
    }
  }

  /// OD-14 (A): the two Microsoft account pages where Kolbi's consent is removed.
  Widget _consentPageLinks() => Wrap(
    spacing: AppSpace.sm,
    children: [
      TextButton(
        key: const Key('connection-microsoft-personal-page'),
        onPressed: () => openMicrosoftConsentPage(ref, work: false),
        child: const Text('개인 계정 권한 화면 열기'),
      ),
      TextButton(
        key: const Key('connection-microsoft-work-page'),
        onPressed: () => openMicrosoftConsentPage(ref, work: true),
        child: const Text('회사·학교 계정 앱 화면 열기'),
      ),
    ],
  );

  Widget _part(String label, List<String> lines) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: theme.textTheme.labelLarge),
          for (final line in lines.isEmpty ? const ['없음'] : lines)
            Text(line, style: theme.textTheme.bodyMedium),
        ],
      ),
    );
  }

  Widget _mapPicker(ConnectionPrefs prefs) => RadioGroup<MapApp>(
    groupValue: prefs.mapApp,
    onChanged: (app) async {
      if (app == null) return;
      await prefs.setMapApp(app);
      ref.invalidate(connectionsProvider);
    },
    child: Column(
      children: [
        for (final app in MapApp.values)
          RadioListTile<MapApp>(
            key: Key('maps-app-${app.name}'),
            value: app,
            title: Text(app.label),
          ),
      ],
    ),
  );

  /// Sync audit 1 M1 (REQ-009): which device calendars are read; the default is the writable, visible ones.
  Widget _readChoice(ConnectionPrefs prefs) {
    final readable = _readable ?? const <ReadableCalendar>[];
    final present = {for (final c in readable) c.id};
    // Sync audit 2 R2: ids no longer on the device are neither shown nor counted (and not cleared here).
    final chosen = [
      for (final x in prefs.readCalendarIds ?? defaultReadCalendarIds(readable))
        if (present.contains(x)) x,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('쓸 캘린더', style: Theme.of(context).textTheme.labelLarge),
        const Text('고른 캘린더의 일정만 겹침과 바쁜 시간에 써요'),
        for (final c in readable)
          CheckboxListTile(
            key: Key('calendar-read-${c.id}'),
            value: chosen.contains(c.id),
            title: Text(c.name),
            onChanged: (on) => prefs.setReadCalendarIds([
              for (final x in chosen)
                if (x != c.id) x,
              if (on ?? false) c.id,
            ]),
          ),
        if (_readableFailed)
          const Text(calendarListFailedLine)
        else if (_readable != null && chosen.isEmpty)
          const Text(noReadCalendarLine),
      ],
    );
  }

  Widget _calendarOptions(ConnectionPrefs prefs) {
    final targets = _targets ?? const [];
    final current =
        prefs.calendarTarget ?? (targets.isEmpty ? null : targets.first.target);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (targets.isNotEmpty) ...[
          Text('넣을 캘린더', style: Theme.of(context).textTheme.labelLarge),
          RadioGroup<String>(
            groupValue: current,
            onChanged: (target) async {
              if (target == null) return;
              await prefs.setCalendarTarget(target);
            },
            child: Column(
              children: [
                for (final t in targets)
                  RadioListTile<String>(
                    key: Key('calendar-target-${t.target}'),
                    value: t.target,
                    title: Text(t.name),
                  ),
              ],
            ),
          ),
        ],
        SwitchListTile(
          key: const Key('calendar-busy-switch'),
          title: const Text('통화할 때 바쁜 시간 알려 주기'),
          subtitle: const Text('업체에 전화할 때 시작·끝만 알려요'),
          value: prefs.busyTimesOn,
          onChanged: (on) => prefs.setBusyTimesOn(on),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final prefs = ref.watch(connectionPrefsProvider);
    final rows = ref.watch(connectionsProvider).value ?? const [];
    final info = connectionInfoOf(id);
    final row = rows.where((r) => r.id == id).firstOrNull;
    final status = row?.status;
    final calendar =
        id == ConnectionId.deviceCalendar ||
        id == ConnectionId.googleCalendar ||
        id == ConnectionId.outlookCalendar;
    final device =
        id == ConnectionId.deviceContacts ||
        id == ConnectionId.deviceCalendar ||
        id == ConnectionId.location;
    final canConnect =
        status == ConnectionStatus.notConnected ||
        status == ConnectionStatus.off ||
        status == ConnectionStatus.needsReauth;
    final canDisconnect =
        status == ConnectionStatus.connected &&
        (device || googleItems.contains(id) || microsoftItems.contains(id));
    final settings =
        device &&
        (status == ConnectionStatus.off || status == ConnectionStatus.denied);

    return SafeArea(
      child: SingleChildScrollView(
        child: Padding(
          key: const Key('connection-detail'),
          padding: const EdgeInsets.all(AppSpace.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.googleMaps ? '구글 지도' : info.title,
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpace.sm),
              if (id == ConnectionId.maps) ...[
                if (widget.googleMaps)
                  const Text('Google 지도는 계정 연결 없이 링크로 열어요'),
                const Text('장소를 열 지도 앱을 골라 주세요'),
                _mapPicker(prefs),
              ] else if (id == ConnectionId.deviceMail)
                const Text(deviceMailNotice)
              else ...[
                if (row != null) ...[
                  Text('상태', style: theme.textTheme.labelLarge),
                  Text(status!.label),
                  if (row.line != status.label && row.line.isNotEmpty)
                    Text(row.line, style: theme.textTheme.bodySmall),
                  const SizedBox(height: AppSpace.md),
                ],
                if (status == ConnectionStatus.needsReauth)
                  Text(switch (id) {
                    ConnectionId.gmail => 'Gmail을 다시 연결해 주세요',
                    ConnectionId.outlookMail => 'Outlook 메일을 다시 연결해 주세요',
                    ConnectionId.outlookCalendar => 'Outlook 캘린더를 다시 연결해 주세요',
                    _ => 'Google 캘린더를 다시 연결해 주세요',
                  }),
                if (info.fixedState == null) ...[
                  _part('읽는 것', info.reads),
                  _part('쓰는 것', info.writes),
                  _part('밖으로 보내는 것', info.sends),
                  _part('보내지 않는 것', info.notSent),
                ],
                if (id == ConnectionId.deviceCalendar &&
                    status == ConnectionStatus.connected)
                  _readChoice(prefs),
                if (calendar && status == ConnectionStatus.connected)
                  _calendarOptions(prefs),
                // REQ-004: the detail says where the Microsoft consent is removed, too.
                if (microsoftItems.contains(id) &&
                    status != ConnectionStatus.unsupported &&
                    status != ConnectionStatus.soon) ...[
                  const Text(
                    microsoftAccountLine,
                    key: Key('connection-detail-account'),
                  ),
                  _consentPageLinks(),
                ],
              ],
              if (_message case final message?) ...[
                const SizedBox(height: AppSpace.sm),
                Text(
                  message,
                  key: const Key('connection-message'),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
              const SizedBox(height: AppSpace.md),
              if (canConnect)
                FilledButton(
                  key: const Key('connection-connect'),
                  onPressed: _busy
                      ? null
                      : () => _run(() => connectConnection(context, ref, id)),
                  child: const Text('연결'),
                ),
              if (_reconnect case final other?)
                TextButton(
                  key: const Key('connection-reconnect-other'),
                  onPressed: _busy
                      ? null
                      : () => _run(() async {
                          final line = await connectConnection(
                            context,
                            ref,
                            other,
                          );
                          if (mounted) setState(() => _reconnect = null);
                          return line;
                        }),
                  child: Text(
                    '${other == ConnectionId.gmail ? 'Gmail' : 'Google 캘린더'} 다시 연결',
                  ),
                ),
              if (canDisconnect)
                OutlinedButton(
                  key: const Key('connection-disconnect'),
                  onPressed: _busy ? null : _disconnect,
                  child: const Text('연결 끊기'),
                ),
              if (settings)
                TextButton(
                  key: const Key('connection-settings'),
                  onPressed: () => openConnectionSettings(ref, id),
                  child: const Text('설정 열기'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
