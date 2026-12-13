import '../models/agent_models.dart';

// SPEC-WEB-001 screen check 1 (finding 8): the lines the record sheet shows. The server writes a step's start
// line and the AI's call line with the same purpose, and an older server ended runs with an English status word;
// the sheet shows each line once, in Korean. Display only: the stored records are untouched.

/// Status codes an older server wrote as the whole line of a server record, read in Korean.
const _codeLines = {
  'completed': '다 마쳤어요.',
  'refused': '할 수 없는 부탁이라 멈췄어요.',
  'idle_timeout': '오래 답이 없어 멈췄어요.',
};

final _bareCode = RegExp(r'^[a-z][a-z0-9_]*$');

String _serverLine(RunRecord r) {
  final text = r.text.trim();
  if (_codeLines[text] case final line?) return line;
  if (text.startsWith('failed')) return '마치지 못했어요.';
  if (r.type == 'plan_replanned' && _bareCode.hasMatch(text)) {
    return '남은 단계를 다시 계획하지 못했어요.';
  }
  return r.text;
}

RunRecord _withText(RunRecord r, String text) => RunRecord(
  at: r.at,
  actor: r.actor,
  text: text,
  type: r.type,
  risk: r.risk,
  evidenceId: r.evidenceId,
  stepId: r.stepId,
);

bool _sameLine(RunRecord a, RunRecord b) =>
    a.stepId == b.stepId &&
    a.text.trim() == b.text.trim() &&
    a.actor != b.actor;

/// The record in time order, with a server line dropped when the next or previous line says the same thing for
/// the same step from the AI or the user, and English status codes from older servers read in Korean.
List<RunRecord> runRecordLines(List<RunRecord> records) {
  final sorted = [
    for (final r in records)
      r.actor == RecordActor.system ? _withText(r, _serverLine(r)) : r,
  ]..sort((a, b) => a.at.compareTo(b.at));
  return [
    for (var i = 0; i < sorted.length; i++)
      if (!(sorted[i].actor == RecordActor.system &&
          ((i > 0 && _sameLine(sorted[i - 1], sorted[i])) ||
              (i + 1 < sorted.length && _sameLine(sorted[i], sorted[i + 1])))))
        sorted[i],
  ];
}
