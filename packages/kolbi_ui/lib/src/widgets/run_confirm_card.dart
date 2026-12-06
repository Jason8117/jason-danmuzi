import 'package:kolbi_core/kolbi_core.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import 'chat_card.dart';
import 'risk_chip.dart';

// SPEC-AGENT-001 design.md §7 (REQ-018, REQ-022, REQ-023): the confirm card of one R2/R3 step. The screen holds
// the picked number (a spoken approval needs it too) and sends `confirmId`, `via` and, for a contact,
// `contactNumber`.

/// The phone part of a confirm as the screen resolved it: the full number and its source (request, place, or the
/// device's own contacts), several numbers to pick from, or a contact the device could not number.
@immutable
class RunPhoneView {
  const RunPhoneView({
    required this.sourceLabel,
    this.number,
    this.choices = const [],
    this.notFound = false,
  });

  final String sourceLabel;
  final String? number;
  final List<PhoneChoice> choices;

  /// No number in the contacts, or no permission to read them: [직접 걸게요] instead of [보내기].
  final bool notFound;
}

class RunConfirmCard extends StatelessWidget {
  const RunConfirmCard({
    super.key,
    required this.step,
    required this.confirm,
    required this.onApprove,
    required this.onReject,
    this.phone,
    this.selected,
    this.onSelect,
    this.onHandoff,
    this.busy = false,
  });

  final RunStep step;
  final StepConfirm confirm;
  final RunPhoneView? phone;

  /// The picked index in [RunPhoneView.choices].
  final int? selected;
  final ValueChanged<int>? onSelect;
  final VoidCallback? onApprove;
  final VoidCallback? onReject;

  /// [직접 걸게요] for a contact the device could not number (`decision: "handoff"`).
  final VoidCallback? onHandoff;
  final bool busy;

  /// REQ-023: the confirm's own level, never lower than the step's.
  RiskLevel get risk =>
      confirm.risk.index >= step.risk.index ? confirm.risk : step.risk;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: '단계 확인: ${confirm.question}',
    child: KolbiChatCard(
      leading: RiskChip(risk),
      title: confirm.question,
      body: buildBody(context),
      actions: buildActions(),
    ),
  );

  /// The question's preview, amount or number and the expiry line; the run card embeds it (owner review 1).
  Widget buildBody(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final money = risk == RiskLevel.r3;
    final phone = this.phone;
    final choices = phone?.choices ?? const <PhoneChoice>[];
    final notFound = phone?.notFound ?? false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (phone == null && confirm.preview.isNotEmpty)
          Text(confirm.preview, style: theme.textTheme.bodyMedium),
        if (money && confirm.amountWon != null)
          Text(
            approvalAmountLabel(confirm.amountWon!),
            style: theme.textTheme.titleMedium,
          ),
        if (phone != null) ...[
          Text(phone.sourceLabel, style: muted),
          if (phone.number case final number?)
            Text(number, style: theme.textTheme.titleMedium),
          if (notFound)
            Text('연락처에서 번호를 찾지 못했어요', style: theme.textTheme.bodyMedium),
          for (final (i, choice) in choices.indexed)
            RadioListTile<int>(
              contentPadding: EdgeInsets.zero,
              value: i,
              // ignore: deprecated_member_use
              groupValue: selected,
              // ignore: deprecated_member_use
              onChanged: busy || onSelect == null ? null : (v) => onSelect!(v!),
              title: Text(choice.label),
              subtitle: Text(choice.number),
            ),
        ],
        const SizedBox(height: AppSpace.xs),
        if (money) Text('돈이 걸린 단계는 버튼으로만 확정해요', style: muted),
        Text('10분 안에 답하지 않으면 하지 않아요', style: muted),
      ],
    );
  }

  /// [하지 않기] and [보내기]/[확인] (or [직접 걸게요] for a contact with no number).
  List<Widget> buildActions() {
    final choices = phone?.choices ?? const <PhoneChoice>[];
    final ready = choices.isEmpty || selected != null;
    return [
      TextButton(onPressed: busy ? null : onReject, child: const Text('하지 않기')),
      if (phone?.notFound ?? false)
        FilledButton(
          onPressed: busy ? null : onHandoff,
          child: const Text('직접 걸게요'),
        )
      else
        FilledButton(
          onPressed: busy || !ready ? null : onApprove,
          child: Text(risk == RiskLevel.r3 ? '확인' : '보내기'),
        ),
    ];
  }
}
