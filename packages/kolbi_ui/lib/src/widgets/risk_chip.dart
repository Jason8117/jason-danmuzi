import 'package:kolbi_core/kolbi_core.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/tokens.dart';

// @MX:NOTE: [AUTO] D-13: a level is never told by color alone — each has its own icon and word too.
// @MX:SPEC: SPEC-AGENT-001 REQ-022
/// SPEC-AGENT-001 REQ-022: a run step's approval level (R0 "공개 정보" … R3 "돈·약속").
class RiskChip extends StatelessWidget {
  const RiskChip(this.risk, {super.key});

  final RiskLevel risk;

  static IconData iconOf(RiskLevel risk) => switch (risk) {
    RiskLevel.r0 => Icons.public_rounded,
    RiskLevel.r1 => Icons.person_rounded,
    RiskLevel.r2 => Icons.send_rounded,
    RiskLevel.r3 => Icons.payments_rounded,
  };

  static ToneColors colorsOf(ColorScheme scheme, RiskLevel risk) =>
      switch (risk) {
        RiskLevel.r0 => scheme.tone(CardTone.neutral),
        RiskLevel.r1 => scheme.live,
        RiskLevel.r2 => scheme.tone(CardTone.attention),
        RiskLevel.r3 => scheme.tone(CardTone.critical),
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = colorsOf(theme.colorScheme, risk);
    return Semantics(
      container: true,
      label: '등급: ${risk.label}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.sm,
          vertical: AppSpace.xs / 2,
        ),
        decoration: BoxDecoration(
          color: colors.background,
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(iconOf(risk), size: 14, color: colors.accent),
            const SizedBox(width: AppSpace.xs),
            Text(
              risk.label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.foreground,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
