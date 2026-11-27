import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../theme/app_motion.dart';

/// Wraps any tappable surface with spring-driven press feedback.
///
/// The child sinks to [AppMotion.pressedScale] on touch-down and springs
/// back on release. Because the scale is driven by a spring simulation
/// rather than a tween, a quick tap that releases mid-press reverses
/// smoothly from wherever it is â€” there is never a visible snap.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.haptic = true,
    this.scale = AppMotion.pressedScale,
    this.enabled = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// Light haptic tick on tap. Off for controls fired in quick succession.
  final bool haptic;
  final double scale;
  final bool enabled;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable>
    with SingleTickerProviderStateMixin {
  // 0 = resting, 1 = fully pressed. Unbounded so the settle spring can
  // overshoot slightly past rest.
  late final AnimationController _press = AnimationController.unbounded(
    vsync: this,
  );

  bool get _interactive =>
      widget.enabled && (widget.onTap != null || widget.onLongPress != null);

  void _springTo(double target, SpringDescription spring) {
    if (AppMotion.reduced(context)) {
      _press.value = target;
      return;
    }
    _press.animateWith(
      SpringSimulation(spring, _press.value, target, _press.velocity),
    );
  }

  void _down(TapDownDetails _) => _springTo(1, AppMotion.pressSpring);

  void _up([Object? _]) => _springTo(0, AppMotion.settleSpring);

  void _tap() {
    if (widget.haptic) HapticFeedback.selectionClick();
    widget.onTap?.call();
  }

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_interactive) return widget.child;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: _down,
      onTapUp: _up,
      onTapCancel: _up,
      onTap: widget.onTap == null ? null : _tap,
      onLongPress: widget.onLongPress == null
          ? null
          : () {
              HapticFeedback.mediumImpact();
              _up();
              widget.onLongPress!();
            },
      child: AnimatedBuilder(
        animation: _press,
        child: widget.child,
        builder: (context, child) => Transform.scale(
          scale: 1 - (1 - widget.scale) * _press.value,
          child: child,
        ),
      ),
    );
  }
}

/// Positions [child] over slot [index] of [count] equal slots and springs
/// it to the new slot when the index changes. Fills its parent's height.
///
/// Used for segmented-control thumbs. Spring-driven so that tapping a new
/// option mid-flight redirects the thumb with its current velocity.
class SlidingSelection extends StatefulWidget {
  const SlidingSelection({
    super.key,
    required this.index,
    required this.count,
    required this.child,
  });

  final int index;
  final int count;
  final Widget child;

  @override
  State<SlidingSelection> createState() => _SlidingSelectionState();
}

class _SlidingSelectionState extends State<SlidingSelection>
    with SingleTickerProviderStateMixin {
  late final AnimationController _position = AnimationController.unbounded(
    vsync: this,
    value: widget.index.toDouble(),
  );

  @override
  void didUpdateWidget(SlidingSelection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index == widget.index) return;
    final target = widget.index.toDouble();
    if (AppMotion.reduced(context)) {
      _position.value = target;
      return;
    }
    _position.animateWith(
      SpringSimulation(
        AppMotion.settleSpring,
        _position.value,
        target,
        _position.velocity,
      ),
    );
  }

  @override
  void dispose() {
    _position.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.index < 0) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final slot = constraints.maxWidth / widget.count;
        return AnimatedBuilder(
          animation: _position,
          child: SizedBox(
            width: slot,
            height: constraints.maxHeight,
            child: widget.child,
          ),
          builder: (context, child) => Align(
            alignment: Alignment.topLeft,
            child: Transform.translate(
              offset: Offset(slot * _position.value, 0),
              child: child,
            ),
          ),
        );
      },
    );
  }
}

/// Fades and lifts its child into place once, when first built.
///
/// Give consecutive siblings increasing [index] values to stagger them.
/// State is kept by the widget tree, so a screen that stays alive (a tab
/// in the shell) does not replay its entrance when revisited.
class Reveal extends StatefulWidget {
  const Reveal({
    super.key,
    required this.child,
    this.index = 0,
    this.offset = AppMotion.enterOffset,
  });

  final Widget child;
  final int index;

  /// Vertical travel in logical pixels.
  final double offset;

  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AppMotion.enterDuration,
  );
  late final Animation<double> _curve = CurvedAnimation(
    parent: _controller,
    curve: AppMotion.enter,
  );

  // Items far down a long list would otherwise wait a noticeable time.
  static const _maxStaggeredIndex = 8;

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (AppMotion.reduced(context)) {
      _controller.value = 1;
      return;
    }
    final steps = widget.index.clamp(0, _maxStaggeredIndex);
    Future<void>.delayed(AppMotion.stagger * steps, () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _curve,
      child: widget.child,
      builder: (context, child) {
        final t = _curve.value;
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, widget.offset * (1 - t)),
            child: child,
          ),
        );
      },
    );
  }
}

/// A number that animates from its previous value to the new one.
///
/// Used for every headline figure, so logging a set visibly *moves*
/// the totals it affects instead of silently swapping text.
class AnimatedNumber extends StatefulWidget {
  const AnimatedNumber({
    super.key,
    required this.value,
    required this.format,
    this.style,
    this.animateFromZero = false,
    this.duration = const Duration(milliseconds: 700),
  });

  final double value;
  final String Function(double value) format;
  final TextStyle? style;

  /// Count up from zero on first build (hero figures only).
  final bool animateFromZero;
  final Duration duration;

  @override
  State<AnimatedNumber> createState() => _AnimatedNumberState();
}

class _AnimatedNumberState extends State<AnimatedNumber> {
  late double _from = widget.animateFromZero ? 0 : widget.value;

  @override
  void didUpdateWidget(AnimatedNumber oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) _from = oldWidget.value;
  }

  @override
  Widget build(BuildContext context) {
    final reduced = AppMotion.reduced(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduced ? widget.value : _from, end: widget.value),
      duration: reduced ? Duration.zero : widget.duration,
      curve: Curves.easeOutQuart,
      builder: (context, value, _) => Text(
        widget.format(value),
        style: widget.style,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}
