import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

/// Shakes its child side to side once, like shaking a head "no", each time
/// [trigger] changes to a new non-null value.
class Wiggle extends StatefulWidget {
  const Wiggle({super.key, required this.trigger, required this.child});

  final Object? trigger;
  final Widget child;

  @override
  State<Wiggle> createState() => _WiggleState();
}

class _WiggleState extends State<Wiggle> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 450),
  );

  @override
  void didUpdateWidget(covariant Wiggle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.trigger != null &&
        widget.trigger != oldWidget.trigger &&
        !MediaQuery.disableAnimationsOf(context)) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final t = _controller.value;
        // Three side-to-side swings that die down; always wrapped so the
        // child keeps its state between wiggles.
        final dx = sin(t * pi * 6) * 0.06 * (1 - t);
        return FractionalTranslation(translation: Offset(dx, 0), child: child);
      },
    );
  }
}

/// Soft light rays that fan out from the center and slowly turn.
///
/// [progress] from 0 to 1 fades and grows the rays in.
class Sunburst extends StatefulWidget {
  const Sunburst({
    super.key,
    required this.progress,
    this.rays = 12,
    this.color = const Color(0xFFfff1ba),
  });

  final double progress;
  final int rays;
  final Color color;

  @override
  State<Sunburst> createState() => _SunburstState();
}

class _SunburstState extends State<Sunburst>
    with SingleTickerProviderStateMixin {
  late final AnimationController _turn = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 24),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _turn.stop();
    } else if (!_turn.isAnimating) {
      _turn.repeat();
    }
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.infinite,
          painter: _SunburstPainter(
            turn: _turn,
            progress: widget.progress,
            rays: widget.rays,
            color: widget.color,
          ),
        ),
      ),
    );
  }
}

class _SunburstPainter extends CustomPainter {
  _SunburstPainter({
    required this.turn,
    required this.progress,
    required this.rays,
    required this.color,
  }) : super(repaint: turn);

  final Animation<double> turn;
  final double progress;
  final int rays;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 * (0.6 + 0.4 * progress);
    final rect = Rect.fromCircle(center: center, radius: radius);

    // Rays brightest at the center, fading out towards the edge.
    final rayPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          color.withValues(alpha: 0.55 * progress),
          color.withValues(alpha: 0),
        ],
      ).createShader(rect);
    final path = Path();
    final slot = 2 * pi / rays;
    final start = turn.value * 2 * pi;
    for (var i = 0; i < rays; i++) {
      final a = start + i * slot;
      path
        ..moveTo(center.dx, center.dy)
        ..arcTo(rect, a, slot / 2, false)
        ..close();
    }
    canvas.drawPath(path, rayPaint);

    // A soft glow behind the middle.
    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          color.withValues(alpha: 0.35 * progress),
          color.withValues(alpha: 0),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: radius * 0.6));
    canvas.drawCircle(center, radius * 0.6, glowPaint);
  }

  @override
  bool shouldRepaint(_SunburstPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.rays != rays ||
      oldDelegate.color != color;
}

/// Celebrates a matched card: once [matched] turns true, the child pops up
/// with a warm glow, then shrinks and fades away while still showing its
/// face.
///
/// Built already matched (e.g. after a rotation rebuild), it starts gone.
class MatchPop extends StatefulWidget {
  const MatchPop({super.key, required this.matched, required this.child});

  final bool matched;
  final Widget child;

  @override
  State<MatchPop> createState() => _MatchPopState();
}

class _MatchPopState extends State<MatchPop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
    value: widget.matched ? 1 : 0,
  );

  // Grow a little, then shrink away.
  late final Animation<double> _scale = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(begin: 1.0, end: 1.15)
          .chain(CurveTween(curve: Curves.easeOutBack)),
      weight: 35,
    ),
    TweenSequenceItem(
      tween: Tween(begin: 1.15, end: 0.0)
          .chain(CurveTween(curve: Curves.easeInCubic)),
      weight: 65,
    ),
  ]).animate(_controller);

  // Fades the whole time, gently at first so the pop still reads.
  late final Animation<double> _opacity = Tween(begin: 1.0, end: 0.0).animate(
    CurvedAnimation(parent: _controller, curve: Curves.easeIn),
  );

  // Glow peaks with the pop and is gone before the card is.
  late final Animation<double> _glow = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.0), weight: 35),
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.0), weight: 40),
    TweenSequenceItem(tween: ConstantTween(0.0), weight: 25),
  ]).animate(_controller);

  @override
  void didUpdateWidget(covariant MatchPop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.matched == oldWidget.matched) return;
    if (!widget.matched) {
      _controller.value = 0;
    } else if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final glow = _glow.value;
        return Opacity(
          opacity: _opacity.value,
          child: Transform.scale(
            scale: _scale.value,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(19),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFfecc4f).withValues(alpha: 0.9 * glow),
                    blurRadius: 18 * glow,
                    spreadRadius: 3 * glow,
                  ),
                ],
              ),
              child: child,
            ),
          ),
        );
      },
    );
  }
}

/// While [active], gives its child a quick pop after [delay] and then a
/// light gleam sweeping across it every couple of seconds. Otherwise shows
/// the child unchanged.
class Shine extends StatefulWidget {
  const Shine({
    super.key,
    required this.active,
    this.delay = Duration.zero,
    required this.child,
  });

  final bool active;
  final Duration delay;
  final Widget child;

  @override
  State<Shine> createState() => _ShineState();
}

class _ShineState extends State<Shine> with TickerProviderStateMixin {
  late final AnimationController _pop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 500),
  );
  late final AnimationController _gleam = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );
  late final Animation<double> _popScale = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(begin: 1.0, end: 1.35)
          .chain(CurveTween(curve: Curves.easeOut)),
      weight: 40,
    ),
    TweenSequenceItem(
      tween: Tween(begin: 1.35, end: 1.0)
          .chain(CurveTween(curve: Curves.elasticOut)),
      weight: 60,
    ),
  ]).animate(_pop);
  Timer? _start;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!widget.active || _start != null) return;
    if (MediaQuery.disableAnimationsOf(context)) return;
    _start = Timer(widget.delay, () {
      _pop.forward();
      _gleam.repeat();
    });
  }

  @override
  void dispose() {
    _start?.cancel();
    _pop.dispose();
    _gleam.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active) return widget.child;
    return AnimatedBuilder(
      animation: Listenable.merge([_pop, _gleam]),
      child: widget.child,
      builder: (context, child) {
        // The gleam crosses during the first third of each cycle, then rests.
        final sweep = (_gleam.value / 0.35).clamp(0.0, 1.0);
        return Transform.scale(
          scale: _popScale.value,
          child: ShaderMask(
            blendMode: BlendMode.srcATop,
            shaderCallback: (bounds) => LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withValues(alpha: 0),
                Colors.white.withValues(alpha: _gleam.isAnimating ? 0.85 : 0),
                Colors.white.withValues(alpha: 0),
              ],
              stops: const [0.35, 0.5, 0.65],
              transform: _SlideGradient(-1.5 + 3 * sweep),
            ).createShader(bounds),
            child: child,
          ),
        );
      },
    );
  }
}

/// Moves a gradient sideways by [slide] widths of its bounds.
class _SlideGradient extends GradientTransform {
  const _SlideGradient(this.slide);

  final double slide;

  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) =>
      Matrix4.translationValues(bounds.width * slide, 0, 0);
}

/// Pops its child in from nothing after [delay], like a card being dealt.
class DealIn extends StatefulWidget {
  const DealIn({super.key, this.delay = Duration.zero, required this.child});

  final Duration delay;
  final Widget child;

  @override
  State<DealIn> createState() => _DealInState();
}

class _DealInState extends State<DealIn> with SingleTickerProviderStateMixin {
  static const Duration _popLength = Duration(milliseconds: 300);

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.delay + _popLength,
  );
  // Waits out the delay, then grows with a slight overshoot.
  late final Animation<double> _scale = CurvedAnimation(
    parent: _controller,
    curve: Interval(
      widget.delay.inMicroseconds / _controller.duration!.inMicroseconds,
      1.0,
      curve: Curves.easeOutBack,
    ),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller.isAnimating || _controller.isCompleted) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) => Opacity(
        opacity: _scale.value.clamp(0.0, 1.0),
        child: Transform.scale(scale: _scale.value, child: child),
      ),
    );
  }
}
