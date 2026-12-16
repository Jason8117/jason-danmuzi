import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../features/connections/connection_detail_sheet.dart';
import 'connections.dart';

// SPEC-INTG-001 REQ-002 (design §2): the one list both "내 정보 → 연결 앱 · 스킬" and the chat [+] sheet show.
// It lives in the shell so the assistant feature can use it. Opening it reads stored values and OS permission
// states only: no permission question, no network.

IconData _icon(ConnectionId id) => switch (id) {
  ConnectionId.deviceContacts => Icons.person_outline,
  ConnectionId.deviceCalendar => Icons.calendar_today_outlined,
  ConnectionId.location => Icons.location_on_outlined,
  ConnectionId.maps => Icons.map_outlined,
  ConnectionId.deviceMail => Icons.mail_outline,
  ConnectionId.googleCalendar => Icons.event_outlined,
  ConnectionId.gmail => Icons.alternate_email,
  ConnectionId.outlookMail => Icons.mail_outline,
  ConnectionId.outlookCalendar => Icons.event_note_outlined,
};

class ConnectionsList extends ConsumerStatefulWidget {
  const ConnectionsList({super.key});

  @override
  ConsumerState<ConnectionsList> createState() => _ConnectionsListState();
}

class _ConnectionsListState extends ConsumerState<ConnectionsList> {
  bool _soonOpen = false;

  Widget _group(BuildContext context, String label) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpace.lg,
      AppSpace.md,
      AppSpace.lg,
      AppSpace.xs,
    ),
    child: Semantics(
      header: true,
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelLarge
            ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    ),
  );

  Widget _row(
    BuildContext context, {
    required String key,
    required IconData icon,
    required String title,
    required String line,
    VoidCallback? onTap,
  }) => Semantics(
    label: '$title, $line',
    button: onTap != null,
    excludeSemantics: true,
    child: ListTile(
      key: Key('connection-$key'),
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(line),
      trailing: onTap == null ? null : const Icon(Icons.chevron_right_rounded),
      onTap: onTap,
    ),
  );

  void _open(ConnectionId id, {bool googleMaps = false}) =>
      showConnectionDetail(context, id, googleMaps: googleMaps);

  @override
  Widget build(BuildContext context) {
    final rows = ref.watch(connectionsProvider).value;
    final theme = Theme.of(context);
    // SPEC-INTG-002 OD-4: an account item this build does not offer yet (Gmail or Outlook without the release
    // flag) reads as "soon" and sits with the other soon rows.
    bool isSoon(ConnectionRow r) =>
        r.info.group == ConnectionGroup.soon ||
        ((r.info.group == ConnectionGroup.google ||
                r.info.group == ConnectionGroup.microsoft) &&
            r.status == ConnectionStatus.soon);
    List<Widget> group(ConnectionGroup g) => [
      for (final r in rows ?? const <ConnectionRow>[])
        if (r.info.group == g && !isSoon(r))
          _row(
            context,
            key: r.id.name,
            icon: _icon(r.id),
            title: r.info.title,
            line: r.line,
            onTap: () => _open(r.id),
          ),
    ];
    final soon = [
      for (final r in rows ?? const <ConnectionRow>[])
        if (isSoon(r)) r,
    ];
    return Column(
      key: const Key('connections-list'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (rows == null)
          const Padding(
            padding: EdgeInsets.all(AppSpace.lg),
            child: Center(child: CircularProgressIndicator()),
          )
        else ...[
          _group(context, '기기'),
          ...group(ConnectionGroup.device),
          _group(context, 'Google'),
          ...group(ConnectionGroup.google),
          // REQ-012: Google Maps needs no account; the row opens the map app picker.
          _row(
            context,
            key: 'googleMaps',
            icon: Icons.place_outlined,
            title: '구글 지도',
            line: '지도 앱 고르기에서 써요',
            onTap: () => _open(ConnectionId.maps, googleMaps: true),
          ),
          // SPEC-INTG-002 AC-001 b: the Outlook items have their own group.
          if (group(ConnectionGroup.microsoft) case final microsoft
              when microsoft.isNotEmpty) ...[
            _group(context, 'Microsoft'),
            ...microsoft,
          ],
          // Nothing left to come in this build: no empty fold.
          if (soon.isNotEmpty)
            Semantics(
              expanded: _soonOpen,
              child: ListTile(
                key: const Key('connections-soon'),
                title: Text('곧 연결할 수 있어요 (${soon.length})'),
                trailing: Icon(
                  _soonOpen ? Icons.expand_less : Icons.expand_more,
                ),
                onTap: () => setState(() => _soonOpen = !_soonOpen),
              ),
            ),
          if (_soonOpen)
            for (final r in soon)
              _row(
                context,
                key: r.id.name,
                icon: _icon(r.id),
                title: r.info.title,
                line: r.line,
              ),
        ],
        Padding(
          padding: const EdgeInsets.all(AppSpace.lg),
          child: Text(
            '연결하지 않은 앱의 정보는 읽지 않아요',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}
