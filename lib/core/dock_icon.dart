import 'package:flutter/material.dart';

enum DockGlyph { home, compass, calendar, heart, profile }

/// A 24-point icon set with matching round terminals and optical sizes.
class DockIconPainter extends CustomPainter {
  const DockIconPainter(this.glyph, this.color);

  final DockGlyph glyph;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final pen = Paint()
      ..color = color
      ..strokeWidth = 1.85
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    switch (glyph) {
      case DockGlyph.home:
        final house = Path()
          ..moveTo(3, 10)
          ..quadraticBezierTo(3, 8.5, 4.3, 7.5)
          ..lineTo(10, 3)
          ..quadraticBezierTo(12, 1.4, 14, 3)
          ..lineTo(19.7, 7.5)
          ..quadraticBezierTo(21, 8.5, 21, 10)
          ..lineTo(21, 17.5)
          ..quadraticBezierTo(21, 21.5, 17, 21.5)
          ..lineTo(7, 21.5)
          ..quadraticBezierTo(3, 21.5, 3, 17.5)
          ..close();
        canvas.drawPath(house, pen);
        canvas.drawLine(const Offset(9.5, 17), const Offset(14.5, 17), pen);
      case DockGlyph.compass:
        canvas.drawCircle(const Offset(12, 12), 9.6, pen);
        final needle = Path()
          ..moveTo(16.3, 7.7)
          ..lineTo(13.8, 13.8)
          ..lineTo(7.7, 16.3)
          ..lineTo(10.2, 10.2)
          ..close();
        canvas.drawPath(needle, pen..strokeWidth = 1.65);
      case DockGlyph.calendar:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(3, 4.5, 21, 21.5),
            const Radius.circular(4),
          ),
          pen,
        );
        for (final x in [8.0, 16.0]) {
          canvas.drawLine(Offset(x, 2.5), Offset(x, 6.5), pen);
        }
        canvas.drawLine(const Offset(3, 10), const Offset(21, 10), pen);
        canvas.drawPath(
          Path()
            ..moveTo(9.2, 15.5)
            ..lineTo(11.2, 17.4)
            ..lineTo(15, 13.7),
          pen,
        );
      case DockGlyph.heart:
        final heart = Path()
          ..moveTo(12, 6.3)
          ..cubicTo(7.8, .8, .9, 5, 2.5, 11.3)
          ..cubicTo(3.4, 15.4, 9.2, 20.6, 12, 21)
          ..cubicTo(14.8, 20.6, 20.6, 15.4, 21.5, 11.3)
          ..cubicTo(23.1, 5, 16.2, .8, 12, 6.3)
          ..close();
        canvas.drawPath(heart, pen);
      case DockGlyph.profile:
        canvas.drawCircle(const Offset(12, 6.8), 4.3, pen);
        final shoulders = Path()
          ..moveTo(4, 19)
          ..cubicTo(4, 12.5, 20, 12.5, 20, 19)
          ..cubicTo(20, 22.5, 4, 22.5, 4, 19)
          ..close();
        canvas.drawPath(shoulders, pen);
    }
  }

  @override
  bool shouldRepaint(DockIconPainter oldDelegate) =>
      glyph != oldDelegate.glyph || color != oldDelegate.color;
}
