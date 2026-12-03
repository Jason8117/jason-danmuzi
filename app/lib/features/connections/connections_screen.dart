import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../shell/connections_list.dart';

/// SPEC-INTG-001 REQ-002: "내 정보 → 연결 앱 · 스킬", the same list as the chat [+] sheet.
class ConnectionsScreen extends StatelessWidget {
  const ConnectionsScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    key: const Key('connections-screen'),
    appBar: AppBar(title: const Text('연결 앱 · 스킬')),
    // SPEC-CHAT-003 REQ-001 (c): the last row ends above the floating tab pill.
    body: ResponsiveBody(
      child: SingleChildScrollView(
        padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
        child: const ConnectionsList(),
      ),
    ),
  );
}
