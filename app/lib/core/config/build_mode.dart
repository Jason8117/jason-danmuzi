import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

/// `KOLBI_DEV_SETTINGS=true`: the owner developing in a release build on their own phone (design.md §9.5).
const devSettingsDefine = bool.fromEnvironment('KOLBI_DEV_SETTINGS');

/// SPEC-AUTH-001 REQ-023 (design.md §9.5): which build this is, as values a test can choose.
@immutable
class BuildMode {
  const BuildMode({required this.release, this.devSettings = false});

  final bool release;
  final bool devSettings;

  /// The development settings (server address, token, connection test) show and the stored ones count.
  bool get showsDevSettings => !release || devSettings;
}

final buildModeProvider = Provider<BuildMode>(
  (ref) =>
      const BuildMode(release: kReleaseMode, devSettings: devSettingsDefine),
);

/// `CALLMATE_SERVER_URL` as built in.
final buildServerUrlProvider = Provider<String>(
  (ref) => const String.fromEnvironment('CALLMATE_SERVER_URL'),
);

/// The release build's server address: an `https` address with a host, without a trailing slash; else null
/// (the app asks for an update).
String? releaseServerUrl(String fromBuild) {
  final uri = Uri.tryParse(fromBuild.trim());
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
  return uri.toString().replaceAll(RegExp(r'/+$'), '');
}

/// AC-023 b: a release build without a usable server address shows only the update notice and calls nothing.
final appUpdateRequiredProvider = Provider<bool>((ref) {
  final mode = ref.watch(buildModeProvider);
  return !mode.showsDevSettings &&
      releaseServerUrl(ref.watch(buildServerUrlProvider)) == null;
});

const appUpdateLine = '앱을 최신 버전으로 업데이트해 주세요';

/// The client of an app that must be updated: every request fails before it leaves the phone.
class NoServerClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      Future.error(http.ClientException('update required', request.url));
}
