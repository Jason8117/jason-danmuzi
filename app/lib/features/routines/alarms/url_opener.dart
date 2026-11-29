/// Opens an address in another app or the browser (SPEC-ROUTINE-001 design.md D8.1, D9.5).
/// The platform half is platform_url_opener.dart, the only file that imports url_launcher.
abstract interface class UrlOpener {
  /// False when nothing could open it; never throws.
  Future<bool> open(String url);
}

/// Opens nothing; the default until the platform opener is wired.
class NoUrlOpener implements UrlOpener {
  const NoUrlOpener();

  @override
  Future<bool> open(String url) async => false;
}
