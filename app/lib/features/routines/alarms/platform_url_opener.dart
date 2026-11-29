import 'package:url_launcher/url_launcher.dart';

import 'url_opener.dart';

// SPEC-ROUTINE-001 REQ-023: the only file that imports url_launcher.

/// Opens a reminder's address in its app or the browser. `canLaunchUrl` is not used, so no
/// `LSApplicationQueriesSchemes` / `<queries>` entries are needed (design.md D11).
class PlatformUrlOpener implements UrlOpener {
  const PlatformUrlOpener();

  @override
  Future<bool> open(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}
