import 'dart:math';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

/// Confetti fired from both bottom corners of the screen, which then
/// tumbles down and falls off the bottom.
///
/// Fills its parent and ignores taps, so it can sit on top of buttons.
/// Draws nothing when the platform asks for reduced motion.
class ConfettiBurst extends StatefulWidget {
  const ConfettiBurst({
    super.key,
    this.piecesPerSide = 70,
    this.volleys = const [Duration.zero],
  });

  /// Pieces fired from each corner in every volley.
  final int piecesPerSide;

  /// When each volley fires, measured from when the widget appears.
  final List<Duration> volleys;

  @override
  State<ConfettiBurst> createState() => _ConfettiBurstState();
}

class _ConfettiBurstState extends State<ConfettiBurst>
    with SingleTickerProviderStateMixin {
  static const List<Color> _colors = [
    Color(0xFFffe684), // card yellow
    Color(0xFFfecc4f), // star amber
    Color(0xFF9da2cd), // card lavender
    Color(0xFFfff1ba), // tag cream
    Color(0xFFff6b9a), // pink
    Color(0xFF5ed6b4), // mint
    Color(0xFF5ab8ff), // sky
    Color(0xFFff8a5c), // coral
  ];

  // Fraction of velocity kept after one second of air drag.
  static const double _dragPerSecond = 0.35;

  final Random _random = Random();
  final List<_Piece> _pieces = [];
  final ValueNotifier<int> _repaint = ValueNotifier<int>(0);
  late final Ticker _ticker = createTicker(_onTick);
  Duration _lastTick = Duration.zero;
  Size _size = Size.zero;
  bool _launched = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_launched || MediaQuery.disableAnimationsOf(context)) return;
    _launched = true;
    _size = MediaQuery.sizeOf(context);
    _launch();
    _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _repaint.dispose();
    super.dispose();
  }

  void _launch() {
    final double k = -log(_dragPerSecond);
    for (final volley in widget.volleys) {
      _launchVolley(k, volley.inMicroseconds / 1e6);
    }
  }

  void _launchVolley(double k, double startDelay) {
    for (final fromLeft in [true, false]) {
      for (var i = 0; i < widget.piecesPerSide; i++) {
        // How far across and up this piece travels, as fractions of the
        // screen. Drag alone stops the sideways motion after `reach`.
        final double reach = 0.15 + _random.nextDouble() * 0.75;
        final double rise = 0.3 + _random.nextDouble() * 0.55;
        final double vx = reach * _size.width * k * (fromLeft ? 1 : -1);
        // Launch speed that peaks at about `rise` of the height (fitted to
        // the drag, gravity and fall-speed settings below).
        final double vy = -(0.5 + 1.78 * rise) * _size.height;
        final double width = 6 + _random.nextDouble() * 6;
        _pieces.add(_Piece(
          x: fromLeft ? 0 : _size.width,
          y: _size.height,
          vx: vx,
          vy: vy,
          width: width,
          height: _random.nextBool() ? width : width * 0.5,
          isCircle: _random.nextDouble() < 0.25,
          color: _colors[_random.nextInt(_colors.length)],
          rotation: _random.nextDouble() * pi * 2,
          spin: (_random.nextDouble() - 0.5) * 12,
          tumble: _random.nextDouble() * pi * 2,
          tumbleSpeed: 4 + _random.nextDouble() * 6,
          sway: _random.nextDouble() * pi * 2,
          swaySpeed: 2 + _random.nextDouble() * 3,
          delay: startDelay + _random.nextDouble() * 0.15,
        ));
      }
    }
  }

  void _onTick(Duration elapsed) {
    final double dt =
        ((elapsed - _lastTick).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _lastTick = elapsed;

    final double drag = pow(_dragPerSecond, dt).toDouble();
    final double gravity = _size.height * 1.1;
    // Confetti drifts down slowly instead of dropping like a stone.
    final double maxFall = _size.height * 0.3;
    var anyVisible = false;

    for (final p in _pieces) {
      if (p.delay > 0) {
        p.delay -= dt;
        anyVisible = true;
        continue;
      }
      p.vx *= drag;
      p.vy = min(p.vy * drag + gravity * dt, maxFall);
      p.sway += p.swaySpeed * dt;
      p.x += (p.vx + sin(p.sway) * 30) * dt;
      p.y += p.vy * dt;
      p.rotation += p.spin * dt;
      p.tumble += p.tumbleSpeed * dt;
      if (p.y < _size.height + 20) anyVisible = true;
    }

    _repaint.value++;
    if (!anyVisible) _ticker.stop();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.infinite,
          painter: _ConfettiPainter(_pieces, _repaint),
        ),
      ),
    );
  }
}

class _Piece {
  _Piece({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.width,
    required this.height,
    required this.isCircle,
    required this.color,
    required this.rotation,
    required this.spin,
    required this.tumble,
    required this.tumbleSpeed,
    required this.sway,
    required this.swaySpeed,
    required this.delay,
  });

  double x, y, vx, vy;
  final double width, height;
  final bool isCircle;
  final Color color;
  double rotation;
  final double spin;
  // Phase of the 3D flip, drawn by squashing the piece vertically.
  double tumble;
  final double tumbleSpeed;
  double sway;
  final double swaySpeed;
  double delay;
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.pieces, Listenable repaint) : super(repaint: repaint);

  final List<_Piece> pieces;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (final p in pieces) {
      if (p.delay > 0 || p.y > size.height + 20) continue;
      paint.color = p.color;
      canvas.save();
      canvas.translate(p.x, p.y);
      canvas.rotate(p.rotation);
      canvas.scale(1, cos(p.tumble));
      final rect = Rect.fromCenter(
        center: Offset.zero,
        width: p.width,
        height: p.height,
      );
      if (p.isCircle) {
        canvas.drawOval(rect, paint);
      } else {
        canvas.drawRect(rect, paint);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter oldDelegate) => false;
}
