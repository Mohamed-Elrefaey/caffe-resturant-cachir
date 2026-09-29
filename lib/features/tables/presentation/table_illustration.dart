import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Top-down drawing of a table with its chairs (no image assets).
/// * 6+ seats → long rectangular table, chairs on both long sides.
/// * otherwise → round or square table (alternating by [variant]).
class TableIllustrationPainter extends CustomPainter {
  TableIllustrationPainter({
    required this.seats,
    required this.variant,
    required this.label,
  });

  final int seats;
  final int variant;
  final String label;

  static const _woods = [
    Color(0xFFB9824F),
    Color(0xFFE8E4DE),
    Color(0xFFA86F3D),
    Color(0xFF2B2F3A),
  ];
  static const _chairs = [
    Color(0xFF1F4A45),
    Color(0xFFB9B2A8),
    Color(0xFF7A4A28),
    Color(0xFFCFC8BE),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final unit = math.min(size.width / 2.6, size.height) / 2;
    final seats = this.seats.clamp(1, 12);
    final long = seats >= 6;
    final round = !long && variant.isEven;
    final wood = _woods[variant % _woods.length];
    final chair = _chairs[variant % _chairs.length];
    final shadow = Paint()..color = Colors.black.withValues(alpha: 0.35);
    final chairPaint = Paint()..color = chair;
    final chairEdge = Paint()
      ..color = Colors.black.withValues(alpha: 0.25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    void drawChair(Offset at, double angle, double w, double h) {
      canvas.save();
      canvas.translate(at.dx, at.dy);
      canvas.rotate(angle);
      final seat = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset.zero, width: w, height: h),
        Radius.circular(h * 0.35),
      );
      canvas.drawRRect(seat.shift(const Offset(0, 2)), shadow);
      canvas.drawRRect(seat, chairPaint);
      canvas.drawRRect(seat, chairEdge);
      // Backrest on the outer side.
      final back = RRect.fromRectAndRadius(
        Rect.fromLTWH(-w / 2, -h / 2, w, h * 0.32),
        Radius.circular(h * 0.2),
      );
      canvas.drawRRect(
        back,
        Paint()..color = Color.lerp(chair, Colors.black, 0.25)!,
      );
      canvas.restore();
    }

    late Rect top;
    if (long) {
      top = Rect.fromCenter(center: c, width: unit * 3.4, height: unit * 1.25);
      final perSide = (seats / 2).ceil();
      for (var side = 0; side < 2; side++) {
        final n = side == 0 ? perSide : seats - perSide;
        for (var i = 0; i < n; i++) {
          final x = top.left + top.width * (i + 0.5) / n;
          final y = side == 0
              ? top.top - unit * 0.28
              : top.bottom + unit * 0.28;
          drawChair(
            Offset(x, y),
            side == 0 ? 0 : math.pi,
            unit * 0.62,
            unit * 0.52,
          );
        }
      }
    } else if (round) {
      final r = unit * 0.82;
      top = Rect.fromCircle(center: c, radius: r);
      for (var i = 0; i < seats; i++) {
        final a =
            -math.pi / 2 +
            2 * math.pi * i / seats +
            (seats == 4 ? math.pi / 4 : 0);
        final at = c + Offset(math.cos(a), math.sin(a)) * (r + unit * 0.22);
        drawChair(at, a + math.pi / 2, unit * 0.62, unit * 0.52);
      }
    } else {
      top = Rect.fromCenter(center: c, width: unit * 1.55, height: unit * 1.55);
      final sides = [0, 0, 0, 0];
      for (var i = 0; i < seats; i++) {
        sides[i % 4]++;
      }
      for (var s = 0; s < 4; s++) {
        for (var i = 0; i < sides[s]; i++) {
          final t = (i + 0.5) / sides[s];
          final (Offset at, double angle) = switch (s) {
            0 => (Offset(top.left + top.width * t, top.top - unit * 0.26), 0.0),
            1 => (
              Offset(top.right + unit * 0.26, top.top + top.height * t),
              math.pi / 2,
            ),
            2 => (
              Offset(top.left + top.width * t, top.bottom + unit * 0.26),
              math.pi,
            ),
            _ => (
              Offset(top.left - unit * 0.26, top.top + top.height * t),
              -math.pi / 2,
            ),
          };
          drawChair(at, angle, unit * 0.6, unit * 0.5);
        }
      }
    }

    // Table top with a soft shadow and subtle grain.
    final topPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color.lerp(wood, Colors.white, 0.18)!,
          wood,
          Color.lerp(wood, Colors.black, 0.18)!,
        ],
      ).createShader(top);
    final rr = round
        ? RRect.fromRectAndRadius(top, Radius.circular(top.width / 2))
        : RRect.fromRectAndRadius(top, Radius.circular(unit * 0.14));
    canvas.drawRRect(
      rr.shift(const Offset(0, 4)),
      Paint()..color = Colors.black.withValues(alpha: 0.4),
    );
    canvas.drawRRect(rr, topPaint);
    canvas.drawRRect(
      rr,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.2)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    // Small plant.
    final plant = c + Offset(-unit * 0.28, 0);
    canvas.drawCircle(
      plant,
      unit * 0.14,
      Paint()..color = const Color(0xFF6B4A2B),
    );
    for (var i = 0; i < 6; i++) {
      final a = 2 * math.pi * i / 6;
      canvas.drawCircle(
        plant + Offset(math.cos(a), math.sin(a)) * unit * 0.08,
        unit * 0.07,
        Paint()..color = const Color(0xFF3F7D3A),
      );
    }

    // Table number.
    if (label.isNotEmpty) {
      final dark = wood.computeLuminance() > 0.5;
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            fontSize: unit * 0.5,
            fontWeight: FontWeight.bold,
            fontFamily: 'NotoSansArabic',
            color: dark ? const Color(0xFF3A3A3A) : Colors.white,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, c + Offset(unit * 0.2, -tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(TableIllustrationPainter old) =>
      old.seats != seats || old.variant != variant || old.label != label;
}
