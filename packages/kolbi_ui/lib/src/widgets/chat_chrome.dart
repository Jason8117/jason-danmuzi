import 'dart:ui' show ImageFilter;

import 'package:flutter/rendering.dart'
    show RenderProxyBox, RenderSliver, RenderViewport, ViewportOffset;
import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

// SPEC-CHAT-005 design.md §3.1, §4.4, §5, §8: the conversation's chrome — the floating top bar, the typing
// dots, the call wave and the jump-to-bottom button.

/// The pill in the middle of the top bar ("콜비", or the status words). Fixed 32 high, one line.
class _Pill extends StatelessWidget {
  const _Pill({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SizedBox(
      height: 32,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
          child: Center(
            widthFactor: 1,
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelLarge?.copyWith(
                height: 1.25,
                color: scheme.onSurface,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// @MX:NOTE: [AUTO] Only the two buttons take taps: the orb and pill ignore pointers, the painted layers sit in an
// IgnorePointer, and a childless translucent detector swallows long presses only, so taps and drags reach the
// history under the bar (SPEC-CHAT-005 design.md §2.3, audit 3 S-B).
// @MX:SPEC: SPEC-CHAT-005 REQ-001
/// One row of 56 floating over the history: [leading] (close), the orb and a pill with [title], [trailing]
/// (menu). [compact] hides the orb when the history area is short (design.md §3.1).
class KolbiChatTopBar extends StatelessWidget {
  const KolbiChatTopBar({
    super.key,
    required this.leading,
    required this.trailing,
    required this.orb,
    required this.title,
    required this.titleKey,
    this.compact = false,
  });

  static const double height = 56;

  final Widget leading;
  final Widget trailing;
  final Widget orb;
  final String title;
  final Key titleKey;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final highContrast = MediaQuery.highContrastOf(context);
    final paint = highContrast
        ? ColoredBox(color: scheme.surface)
        : ClipRect(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
              child: ColoredBox(color: scheme.surface.withValues(alpha: 0.72)),
            ),
          );
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: SizedBox(
        height: height,
        child: Stack(
          children: [
            Positioned.fill(child: IgnorePointer(child: paint)),
            // Long presses on the bar do nothing, so a hidden row's menu never opens from here.
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                excludeFromSemantics: true,
                onLongPress: () {},
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.sm,
                vertical: AppSpace.xs,
              ),
              child: Row(
                children: [
                  leading,
                  Expanded(
                    child: Center(
                      child: IgnorePointer(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (!compact) ...[
                              SizedBox(width: 32, height: 32, child: orb),
                              const SizedBox(width: AppSpace.xs),
                            ],
                            Flexible(
                              // Its own node, so the name is read (and checked) on the pill alone.
                              child: Semantics(
                                container: true,
                                child: _Pill(key: titleKey, text: title),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  trailing,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A controller that repeats while motion is allowed and stands still otherwise.
mixin _Repeating<T extends StatefulWidget>
    on State<T>, SingleTickerProviderStateMixin<T> {
  Duration get period;
  late final AnimationController controller = AnimationController(
    vsync: this,
    duration: period,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      controller
        ..stop()
        ..value = 0;
    } else if (!controller.isAnimating) {
      controller.repeat();
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }
}

/// Three dots rising in turn every 450ms; [label] is what the screen reader says (design.md §3.3).
class KolbiTypingDots extends StatefulWidget {
  const KolbiTypingDots({super.key, required this.label});

  final String label;

  @override
  State<KolbiTypingDots> createState() => _KolbiTypingDotsState();
}

class _KolbiTypingDotsState extends State<KolbiTypingDots>
    with SingleTickerProviderStateMixin, _Repeating {
  @override
  Duration get period => const Duration(milliseconds: 450 * 3);

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Semantics(
      label: widget.label,
      child: ExcludeSemantics(
        child: SizedBox(
          height: 20,
          child: AnimatedBuilder(
            animation: controller,
            builder: (context, _) => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < 3; i++)
                  Padding(
                    padding: EdgeInsets.only(
                      left: i == 0 ? 0 : AppSpace.xs,
                      top: _lift(i) ? 0 : 2,
                      bottom: _lift(i) ? 2 : 0,
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                      ),
                      child: const SizedBox(width: 6, height: 6),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Dot [i] is up during its third of the period; never while the controller stands still.
  bool _lift(int i) =>
      controller.isAnimating && (controller.value * 3).floor() == i;
}

/// Five bars changing height in turn every [AppMotion.pulse]; fixed under reduced motion. Decoration only.
class KolbiCallWave extends StatefulWidget {
  const KolbiCallWave({super.key, this.color});

  /// Defaults to the theme's primary colour.
  final Color? color;

  @override
  State<KolbiCallWave> createState() => _KolbiCallWaveState();
}

class _KolbiCallWaveState extends State<KolbiCallWave>
    with SingleTickerProviderStateMixin, _Repeating {
  @override
  Duration get period => AppMotion.pulse;

  static const _still = [8.0, 12.0, 16.0, 12.0, 8.0];

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? Theme.of(context).colorScheme.primary;
    return ExcludeSemantics(
      child: SizedBox(
        height: 16,
        child: AnimatedBuilder(
          animation: controller,
          builder: (context, _) => Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              for (var i = 0; i < 5; i++)
                Padding(
                  padding: EdgeInsets.only(left: i == 0 ? 0 : 2),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(1),
                    ),
                    child: SizedBox(width: 2, height: _height(i)),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  double _height(int i) {
    if (!controller.isAnimating) return _still[i];
    final phase = (controller.value * 5 + i) % 5;
    return 6 + (phase < 2.5 ? phase : 5 - phase) * 4;
  }
}

/// design.md §5: "새 메시지 N" when new lines came while scrolled up, otherwise a chevron "맨 아래로".
class KolbiJumpButton extends StatelessWidget {
  const KolbiJumpButton({
    super.key,
    required this.count,
    required this.onPressed,
  });

  final int count;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final label = count > 0 ? '새 메시지 $count개 보기' : '맨 아래로';
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: scheme.surfaceContainerHigh,
        shape: const StadiumBorder(),
        elevation: 2,
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onPressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: kMinTapTarget,
              minHeight: kMinTapTarget,
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: count > 0 ? AppSpace.md : 0,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (count > 0) ...[
                    Text(
                      '새 메시지 $count',
                      style: Theme.of(context).textTheme.labelLarge
                          ?.copyWith(color: scheme.onSurface),
                    ),
                    const SizedBox(width: AppSpace.xs),
                  ],
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: scheme.onSurface,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// @MX:NOTE: [AUTO] Semantics only: lines scrolled under the floating bar are still painted (blurred) but read as
// off screen, so the screen reader scrolls to them and the contrast check does not judge blurred text. A list
// view subclass because the viewport's own semantics clip replaces any clip set above it.
/// The history list under [KolbiChatTopBar]: a [ListView] whose top [covered] pixels count as off screen for
/// assistive technology (design.md §2.3). Painting, scrolling and hit testing are those of [ListView].
class KolbiCoveredListView extends ListView {
  KolbiCoveredListView({
    super.key,
    required this.covered,
    super.controller,
    super.padding,
    super.children,
  });

  final double covered;

  // The scrollable's own node starts below the bar too, so a button half under the bar touches the
  // scrollable's edge and reads as partly scrolled away (as at any scroll edge).
  @override
  Widget build(BuildContext context) =>
      _SemanticsInset(covered: covered, child: super.build(context));

  @override
  Widget buildViewport(
    BuildContext context,
    ViewportOffset offset,
    AxisDirection axisDirection,
    List<Widget> slivers,
  ) => _CoveredViewport(
    covered: covered,
    axisDirection: axisDirection,
    offset: offset,
    slivers: slivers,
    clipBehavior: clipBehavior,
  );
}

class _CoveredViewport extends Viewport {
  _CoveredViewport({
    required this.covered,
    required super.axisDirection,
    required super.offset,
    required super.slivers,
    required super.clipBehavior,
  });

  final double covered;

  @override
  RenderViewport createRenderObject(BuildContext context) =>
      _RenderCoveredViewport(
        covered: covered,
        axisDirection: axisDirection,
        crossAxisDirection:
            crossAxisDirection ??
            Viewport.getDefaultCrossAxisDirection(context, axisDirection),
        offset: offset,
        clipBehavior: clipBehavior,
      );

  @override
  void updateRenderObject(BuildContext context, RenderViewport renderObject) {
    super.updateRenderObject(context, renderObject);
    (renderObject as _RenderCoveredViewport).covered = covered;
  }
}

class _RenderCoveredViewport extends RenderViewport {
  _RenderCoveredViewport({
    required double covered,
    super.axisDirection,
    required super.crossAxisDirection,
    required super.offset,
    super.clipBehavior,
  }) : _covered = covered;

  double _covered;
  set covered(double value) {
    if (value == _covered) return;
    _covered = value;
    markNeedsSemanticsUpdate();
  }

  @override
  Rect? describeSemanticsClip(RenderSliver? child) {
    final clip = super.describeSemanticsClip(child);
    if (clip == null) return null;
    final top = semanticBounds.top + _covered;
    return Rect.fromLTRB(
      clip.left,
      clip.top > top ? clip.top : top,
      clip.right,
      clip.bottom,
    );
  }
}

class _SemanticsInset extends SingleChildRenderObjectWidget {
  const _SemanticsInset({required this.covered, super.child});

  final double covered;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderSemanticsInset(covered);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderSemanticsInset renderObject,
  ) => renderObject.covered = covered;
}

class _RenderSemanticsInset extends RenderProxyBox {
  _RenderSemanticsInset(this._covered);

  double _covered;
  set covered(double value) {
    if (value == _covered) return;
    _covered = value;
    markNeedsSemanticsUpdate();
  }

  @override
  Rect? describeSemanticsClip(RenderObject? child) => Rect.fromLTRB(
    0,
    _covered.clamp(0, size.height).toDouble(),
    size.width,
    size.height,
  );
}
