import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// Animated bicycle riding along a road. Used for every full-area loading
/// state in the app.
class BikeLoader extends StatefulWidget {
  final double size;
  final String? label;
  final Color color;

  const BikeLoader({
    super.key,
    this.size = 150,
    this.label,
    this.color = AppColors.teal,
  });

  @override
  State<BikeLoader> createState() => _BikeLoaderState();
}

class _BikeLoaderState extends State<BikeLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        RepaintBoundary(
          child: SizedBox(
            width: widget.size,
            height: widget.size * 0.62,
            child: AnimatedBuilder(
              animation: _c,
              builder: (_, __) => CustomPaint(
                painter: _BikePainter(_c.value, widget.color),
              ),
            ),
          ),
        ),
        if (widget.label != null) ...[
          const SizedBox(height: 10),
          Text(widget.label!,
              style: inter(13, weight: FontWeight.w600, color: AppColors.hint)),
        ],
      ],
    );
  }
}

class _BikePainter extends CustomPainter {
  final double t; // 0..1 loop
  final Color color;
  _BikePainter(this.t, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    // Design space is 160 x 100.
    final s = size.width / 160;
    canvas.save();
    canvas.scale(s, s);

    final bob = math.sin(t * math.pi * 4) * 1.2;
    final spin = t * math.pi * 2 * 2; // two wheel turns per loop

    // Road: dashes sliding backwards.
    final road = Paint()
      ..color = AppColors.border
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    const roadY = 86.0;
    final offset = -(t * 40) % 40;
    for (double x = offset - 40; x < 170; x += 40) {
      canvas.drawLine(Offset(x, roadY), Offset(x + 20, roadY), road);
    }

    canvas.translate(0, bob);

    final frame = Paint()
      ..color = color
      ..strokeWidth = 4.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    final thin = Paint()
      ..color = AppColors.ink
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final spoke = Paint()
      ..color = AppColors.hint
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;

    const r = 19.0;
    const rear = Offset(38, 66);
    const front = Offset(122, 66);
    const bb = Offset(80, 66); // bottom bracket
    const seat = Offset(66, 38);
    const head = Offset(110, 40);

    for (final c in [rear, front]) {
      canvas.drawCircle(c, r, thin);
      for (var i = 0; i < 4; i++) {
        final a = spin + i * math.pi / 4;
        final d = Offset(math.cos(a), math.sin(a)) * (r - 2);
        canvas.drawLine(c - d, c + d, spoke);
      }
    }

    // Frame
    final path = Path()
      ..moveTo(rear.dx, rear.dy)
      ..lineTo(seat.dx, seat.dy)
      ..lineTo(head.dx, head.dy)
      ..lineTo(bb.dx, bb.dy)
      ..lineTo(rear.dx, rear.dy)
      ..moveTo(seat.dx, seat.dy)
      ..lineTo(bb.dx, bb.dy)
      ..moveTo(head.dx, head.dy)
      ..lineTo(front.dx, front.dy);
    canvas.drawPath(path, frame);

    // Seat and handlebar
    canvas.drawLine(const Offset(58, 33), const Offset(72, 33), thin);
    canvas.drawLine(seat, const Offset(66, 33), frame);
    canvas.drawLine(head, const Offset(114, 30), frame);
    canvas.drawLine(const Offset(110, 30), const Offset(122, 30), thin);

    // Pedals (crank rotates with the wheels)
    final crank = Offset(math.cos(spin), math.sin(spin)) * 9;
    canvas.drawLine(bb - crank, bb + crank, thin);
    canvas.drawCircle(bb, 3.5, Paint()..color = AppColors.orange);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _BikePainter old) =>
      old.t != t || old.color != color;
}

/// Centered loader that fills its parent.
class BikeLoading extends StatelessWidget {
  final String? label;
  const BikeLoading({super.key, this.label});

  @override
  Widget build(BuildContext context) =>
      Center(child: BikeLoader(label: label ?? 'Loading…'));
}