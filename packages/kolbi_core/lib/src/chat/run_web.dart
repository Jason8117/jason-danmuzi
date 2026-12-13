import 'package:meta/meta.dart';

import '../models/agent_models.dart';
import '../routines/open_url.dart';

// SPEC-WEB-001 design.md §8 (REQ-019, REQ-020, REQ-025): the words the run card shows for web steps and results,
// and the one link rule. Pure functions; the card draws them, nothing here opens anything.

/// A web step in the new argument shape (`web.search {query}`, `web.read {url}`); older runs keep their purpose line.
bool isWebStepLine(RunStep step) =>
    (step.tool == 'web.search' && (step.query ?? '').isNotEmpty) ||
    (step.tool == 'web.read' && (step.url ?? '').isNotEmpty);

/// The host of an address, or null.
String? runUrlHost(String? url) {
  final host = Uri.tryParse(url ?? '')?.host;
  return host == null || host.isEmpty ? null : host;
}

/// AC-019a: "검색: <검색어>" for a search, "<호스트> 읽기 · <목적>" for a read. Screen check 1 (finding 7): a search
/// limited to one site says the site too, so two searches for the same words read apart.
String runWebStepLine(RunStep step) {
  if (step.tool == 'web.search') {
    final site = step.site?.trim() ?? '';
    final line = '검색: ${step.query ?? ''}';
    return site.isEmpty ? line : '$line · $site';
  }
  final host = runUrlHost(step.url) ?? step.url ?? '';
  return step.purpose.isEmpty ? '$host 읽기' : '$host 읽기 · ${step.purpose}';
}

/// AC-019e.
const runLoginNote = '로그인이 필요해 보여요';

/// design.md §8: the one line under a summary that has numbers.
const runSummaryNumbersNote = '요약 속 숫자는 확인하지 않았어요';

bool runSummaryHasNumbers(String summary) => RegExp(r'\d').hasMatch(summary);

/// The user-facing reason of a web failure code (design.md §2.4), one short line.
String runWebFailureReason(String? code) => switch (code) {
  'robots_disallowed' => '사이트가 자동 읽기를 막았어요',
  'robots_unavailable' => '사이트의 읽기 규칙을 확인하지 못했어요',
  'fetch_blocked' => '사이트가 접속을 거절했어요',
  'login_required' => '로그인이 필요한 페이지예요',
  'fetch_timeout' || 'tool_timeout' => '시간이 너무 오래 걸렸어요',
  'too_large' => '페이지가 너무 커요',
  'unsupported_content' ||
  'unsupported_charset' ||
  'unsupported_encoding' => '읽을 수 없는 형식이에요',
  'url_blocked' => '열 수 없는 주소예요',
  'url_not_sourced' => '확인된 출처가 아닌 주소라 열지 않았어요',
  'link_limit' => '링크는 세 번까지만 따라가요',
  'query_has_url' => '검색어에 주소가 있어 검색하지 않았어요',
  'search_unavailable' => '지금은 검색을 쓸 수 없어요',
  'search_unsafe_action' => '안전하지 않은 검색 결과라 쓰지 않았어요',
  'web_daily_limit' => '오늘 웹 읽기 횟수를 다 썼어요',
  'fetch_failed' => '페이지를 가져오지 못했어요',
  _ => '읽지 못했어요',
};

final _code = RegExp(r'(?:^|: )([a-z_]+)$');

/// The failure code of [step] from its last `tool_result` record ("host/path: code" or a bare code).
String? runStepFailureCode(AgentRun run, RunStep step) {
  for (final r in run.records.reversed) {
    if (r.stepId != step.id || r.type != 'tool_result') continue;
    return _code.firstMatch(r.text.trim())?[1];
  }
  return null;
}

/// design.md §8 progress words: "읽는 중"·"읽음"·"못 읽음 · <사유>" (a search: "검색 중"·"찾음"·"못 찾음 · <사유>").
String runWebStepState(AgentRun run, RunStep step) {
  final search = step.tool == 'web.search';
  return switch (step.status) {
    RunStepStatus.running => search ? '검색 중' : '읽는 중',
    RunStepStatus.done => search ? '찾음' : '읽음',
    RunStepStatus.failed =>
      '${search ? '못 찾음' : '못 읽음'} · ${runWebFailureReason(runStepFailureCode(run, step))}',
    RunStepStatus.skipped => '하지 않음',
    _ => '대기',
  };
}

// @MX:ANCHOR: [AUTO] Every source link a run card shows passes here first (REQ-020, AC-020a).
// @MX:REASON: Only https opens; anything else (http, javascript:, app schemes) is never offered. The app checks the
// same rule again (openUrlCheck) right before url_opener opens it.
// @MX:SPEC: SPEC-WEB-001 REQ-020
/// The https address to open for a source (`host/path` from the server gets `https://`), or null.
String? runOpenableLink(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) return null;
  final hasScheme = RegExp(r'^[A-Za-z][A-Za-z0-9+.-]*:').hasMatch(trimmed);
  final candidate = hasScheme ? trimmed : 'https://$trimmed';
  if (!candidate.toLowerCase().startsWith('https://')) return null;
  final check = openUrlCheck(candidate);
  return check.allowed ? check.url : null;
}

/// REQ-025: a note when some facts came from search results (they can be older than the page).
String? runSearchBasisNote(AgentRun run) =>
    run.sourceKinds.contains(RunSourceKind.searchResult) ||
        run.sources.any((s) => s.kind == RunSourceKind.searchResult)
    ? '검색 결과로 확인한 내용은 최신이 아닐 수 있어요'
    : null;

/// A text evidence file (design.md §5.4): `url:` and `fetched:` lines on top, then the masked page text.
@immutable
class RunTextEvidence {
  const RunTextEvidence({required this.body, this.where, this.fetchedAt});
  final String? where;
  final DateTime? fetchedAt;
  final String body;
}

RunTextEvidence parseRunTextEvidence(String text) {
  final split = text.indexOf('\n\n');
  if (!text.startsWith('url: ') || split == -1) {
    return RunTextEvidence(body: text);
  }
  String? where;
  DateTime? at;
  for (final line in text.substring(0, split).split('\n')) {
    if (line.startsWith('url: ')) where = line.substring(5).trim();
    if (line.startsWith('fetched: ')) {
      at = DateTime.tryParse(line.substring(9).trim())?.toUtc();
    }
  }
  return RunTextEvidence(
    where: where,
    fetchedAt: at,
    body: text.substring(split + 2),
  );
}

/// A PNG file (the picture evidence); everything else is shown as text.
bool runEvidenceIsPicture(List<int> bytes) =>
    bytes.length >= 4 &&
    bytes[0] == 0x89 &&
    bytes[1] == 0x50 &&
    bytes[2] == 0x4E &&
    bytes[3] == 0x47;
