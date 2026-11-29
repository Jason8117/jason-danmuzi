// SPEC-ROUTINE-001: records what would have been opened; no real app or site is opened in tests.
import 'package:callmate/features/routines/alarms/url_opener.dart';

class FakeUrlOpener implements UrlOpener {
  final opened = <String>[];

  /// What `open` answers.
  bool result = true;

  @override
  Future<bool> open(String url) async {
    opened.add(url);
    return result;
  }
}
