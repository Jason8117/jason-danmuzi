import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

// SPEC-INTG-002 REQ-017/019, design.md §5.3: the one mail card. While it works or when it cannot finish it is a
// screen-memory card in the slot ([MailLookupStatusCard]); its result is the stored entry ([MailLookupCard]).
// It takes kolbi_core shapes only; no button here starts a call, a send, a payment, a run or a link (REQ-021).

const mailNotConnectedLine = '메일이 아직 연결되지 않았어요. 연결하면 받은 메일에서 찾아 드릴게요.';
const mailWebLine = '이 기기에서는 쓸 수 없어요, 휴대폰 앱에서 연결해 주세요';
const mailEmptyLine = '찾은 메일이 없어요. 다른 말로 다시 찾아 보세요';
const mailFailedLine = '메일을 읽지 못했어요. 잠시 뒤 다시 시도해 주세요';
const mailLimitLine = '오늘 메일 찾기 횟수를 다 썼어요. 내일 다시 해 주세요.';

/// What the slot card shows.
enum MailCardStage {
  reading,
  notConnected,
  web,
  needsReauth,
  empty,
  failed,
  limit,
}

/// The one button a stage offers (REQ-019); none for reading, web and limit.
enum MailCardAction { connect, reconnect, rephrase, retry }

/// The screen-memory card (REQ-024 of INTENT-001: never stored).
@immutable
class MailCardState {
  const MailCardState(this.stage, {this.count, this.text});

  final MailCardStage stage;

  /// How many messages are being read (null while searching).
  final int? count;

  /// A line to show instead of the stage's own (the server's not-connected line).
  final String? text;

  String get line => switch (stage) {
    MailCardStage.reading =>
      count == null ? '메일을 찾는 중이에요' : '메일 $count통 읽는 중이에요',
    MailCardStage.notConnected => text ?? mailNotConnectedLine,
    MailCardStage.web => '${text ?? mailNotConnectedLine}\n$mailWebLine',
    MailCardStage.needsReauth => 'Gmail을 다시 연결해 주세요',
    MailCardStage.empty => mailEmptyLine,
    MailCardStage.failed => mailFailedLine,
    MailCardStage.limit => mailLimitLine,
  };

  MailCardAction? get action => switch (stage) {
    MailCardStage.notConnected => MailCardAction.connect,
    MailCardStage.needsReauth => MailCardAction.reconnect,
    MailCardStage.empty => MailCardAction.rephrase,
    MailCardStage.failed => MailCardAction.retry,
    _ => null,
  };
}

String _actionLabel(MailCardAction action) => switch (action) {
  MailCardAction.connect => '연결하기',
  MailCardAction.reconnect => '다시 연결',
  MailCardAction.rephrase => '다른 말로 찾기',
  MailCardAction.retry => '다시 시도',
};

Widget _header(BuildContext context, String text) => Row(
  children: [
    Icon(
      Icons.mail_outline_rounded,
      size: 18,
      color: Theme.of(context).colorScheme.primary,
    ),
    const SizedBox(width: AppSpace.xs),
    Expanded(child: Text(text, style: Theme.of(context).textTheme.labelLarge)),
  ],
);

class MailLookupStatusCard extends StatelessWidget {
  const MailLookupStatusCard({
    super.key,
    required this.state,
    required this.onAction,
  });

  final MailCardState state;
  final void Function(MailCardAction action) onAction;

  @override
  Widget build(BuildContext context) {
    final action = state.action;
    return Padding(
      key: const Key('mail-lookup-card'),
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _header(context, '메일에서 찾기'),
          const SizedBox(height: AppSpace.xs),
          Semantics(
            liveRegion: true,
            child: Row(
              children: [
                if (state.stage == MailCardStage.reading) ...[
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: AppSpace.sm),
                ],
                Expanded(
                  child: Text(state.line, key: const Key('mail-lookup-line')),
                ),
              ],
            ),
          ),
          if (action != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.xs),
              child: OutlinedButton(
                key: Key('mail-lookup-${action.name}'),
                onPressed: () => onAction(action),
                child: Text(_actionLabel(action)),
              ),
            ),
        ],
      ),
    );
  }
}

/// "Gmail 2통" — the messages read, per account, in the order first seen.
String mailReadCountLabel(MailReading reading) {
  final counts = <String, int>{};
  for (final s in reading.sources) {
    counts[s.account] = (counts[s.account] ?? 0) + 1;
  }
  return [for (final e in counts.entries) '${e.key} ${e.value}통'].join(' · ');
}

String _sourceLine(MailSource s) {
  final d = s.received.toUtc().add(seoulOffset);
  return '출처: ${s.from} · "${s.subject}" · ${d.month}/${d.day}';
}

/// The stored result: header, one line per item with its source and [캘린더에 추가], the answer, the notice and
/// the reconnect line. Only [캘린더에 추가] acts, and only by opening the add sheet (R1).
class MailLookupCard extends StatelessWidget {
  const MailLookupCard({
    super.key,
    required this.reading,
    required this.onAddToCalendar,
  });

  final MailReading reading;
  final void Function(MailItem item) onAddToCalendar;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final small = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final count = mailReadCountLabel(reading);
    return AppCard(
      child: Column(
        key: const Key('mail-lookup-result'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(
            context,
            reading.items.isEmpty
                ? '메일에서 찾은 예약·일정 없음${count.isEmpty ? '' : ' ($count 읽음)'}'
                : '메일에서 찾은 예약·일정${count.isEmpty ? '' : ' ($count 읽음)'}',
          ),
          for (final (i, item) in reading.items.indexed) ...[
            const SizedBox(height: AppSpace.sm),
            Text(
              [
                '[${item.kindLabel}] ${item.title}',
                mailItemTimeLabel(item),
                ?item.place,
                ?item.amountText,
              ].join(' · '),
              key: Key('mail-item-$i'),
              style: theme.textTheme.bodyMedium,
            ),
            if (item.sourceIndex < reading.sources.length)
              Text(
                _sourceLine(reading.sources[item.sourceIndex]),
                style: small,
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: Key('mail-item-calendar-$i'),
                icon: const Icon(Icons.event_available_outlined, size: 18),
                onPressed: () => onAddToCalendar(item),
                label: const Text('캘린더에 추가'),
              ),
            ),
          ],
          if (reading.answer.isNotEmpty) ...[
            const SizedBox(height: AppSpace.xs),
            Text('답: ${reading.answer}', key: const Key('mail-lookup-answer')),
          ],
          if (reading.notice case final notice?) Text(notice, style: small),
          for (final account in reading.reconnect)
            Text(
              '$account 다시 연결이 필요해요',
              key: Key('mail-lookup-reconnect-$account'),
              style: small,
            ),
        ],
      ),
    );
  }
}
