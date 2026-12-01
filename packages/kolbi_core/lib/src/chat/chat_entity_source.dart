import '../models/call_models.dart';
import 'chat_entities.dart';

// @MX:NOTE: [AUTO] SPEC-SRV-001 REQ-020: the app never finds entities in free text itself. A text gets the server's
// spans only when it is exactly the text those spans were made for; a masked or edited text gets none.
/// The server's spans for [text]: the request text in [intake] (screen memory only), a task's `outcome.summary`,
/// or a transcript line. Empty when none matches exactly.
List<ChatEntity> entitiesForText(
  String text, {
  required Iterable<CallTask> tasks,
  Map<String, List<ChatEntity>> intake = const {},
}) {
  final fromIntake = intake[text];
  if (fromIntake != null && fromIntake.isNotEmpty) return fromIntake;
  for (final task in tasks) {
    final outcome = task.outcome;
    if (outcome != null &&
        outcome.entities.isNotEmpty &&
        outcome.summary == text)
      return outcome.entities;
    for (final line in task.transcript) {
      if (line.entities.isNotEmpty && line.text == text) return line.entities;
    }
  }
  return const [];
}
