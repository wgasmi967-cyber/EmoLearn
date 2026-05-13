import 'package:flutter/material.dart';
import '../models/character_model.dart';

class HairPainter extends CustomPainter {
  final CharacterModel model;
  HairPainter(this.model);

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..color = model.hairColor;
    final outline = Paint()
      ..color = Colors.black
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.025;
    final top = Offset(size.width * 0.5, size.height * 0.15);

    switch (model.hairStyle) {
      case 'none':
        return;
      case 'spiky':
        _drawSpikes(canvas, top, fill, outline, count: 4);
        break;
      case 'mohawk':
        _drawMohawk(canvas, top, fill, outline);
        break;
      case 'afro':
        canvas.drawCircle(
          top.translate(0, -size.height * 0.02),
          size.width * 0.13,
          fill,
        );
        canvas.drawCircle(
          top.translate(0, -size.height * 0.02),
          size.width * 0.13,
          outline,
        );
        break;
      case 'bowl_cut':
        final rect = Rect.fromCenter(
          center: top.translate(0, size.height * 0.02),
          width: size.width * 0.34,
          height: size.height * 0.16,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, Radius.circular(size.width * 0.18)),
          fill,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, Radius.circular(size.width * 0.18)),
          outline,
        );
        break;
      case 'side_part':
        final path = Path()
          ..moveTo(size.width * 0.32, size.height * 0.1)
          ..quadraticBezierTo(
            size.width * 0.55,
            size.height * 0.02,
            size.width * 0.72,
            size.height * 0.12,
          )
          ..quadraticBezierTo(
            size.width * 0.58,
            size.height * 0.09,
            size.width * 0.42,
            size.height * 0.15,
          )
          ..close();
        canvas.drawPath(path, fill);
        canvas.drawPath(path, outline);
        break;
      case 'curly':
        for (final dx in [-0.08, 0.0, 0.08]) {
          canvas.drawCircle(
            top.translate(size.width * dx, 0),
            size.width * 0.035,
            fill,
          );
          canvas.drawCircle(
            top.translate(size.width * dx, 0),
            size.width * 0.035,
            outline,
          );
        }
        break;
      case 'long_back':
        final path = Path()
          ..moveTo(size.width * 0.36, size.height * 0.14)
          ..quadraticBezierTo(
            size.width * 0.5,
            0,
            size.width * 0.64,
            size.height * 0.14,
          )
          ..quadraticBezierTo(
            size.width * 0.68,
            size.height * 0.32,
            size.width * 0.58,
            size.height * 0.33,
          )
          ..quadraticBezierTo(
            size.width * 0.58,
            size.height * 0.42,
            size.width * 0.40,
            size.height * 0.38,
          )
          ..close();
        canvas.drawPath(path, fill);
        canvas.drawPath(path, outline);
        break;
      case 'crown_braid':
        final rect = Rect.fromCenter(
          center: top.translate(0, size.height * 0.01),
          width: size.width * 0.30,
          height: size.height * 0.14,
        );
        canvas.drawOval(rect, fill);
        canvas.drawOval(rect, outline);
        break;
      case 'tuft':
      default:
        final path = Path()
          ..moveTo(size.width * 0.5, size.height * 0.07)
          ..quadraticBezierTo(
            size.width * 0.48,
            size.height * 0.0,
            size.width * 0.44,
            size.height * 0.06,
          )
          ..quadraticBezierTo(
            size.width * 0.5,
            size.height * 0.03,
            size.width * 0.56,
            size.height * 0.06,
          )
          ..quadraticBezierTo(
            size.width * 0.52,
            size.height * 0.0,
            size.width * 0.5,
            size.height * 0.07,
          )
          ..close();
        canvas.drawPath(path, fill);
        canvas.drawPath(path, outline);
    }
  }

  void _drawSpikes(
    Canvas canvas,
    Offset top,
    Paint fill,
    Paint outline, {
    required int count,
  }) {
    final path = Path();
    final spread = 0.12;
    for (var i = 0; i < count; i++) {
      final dx = -spread + (spread * 2 / (count - 1)) * i;
      final x = top.dx + top.dx * dx;
      final y = top.dy - 2;
      if (i == 0) path.moveTo(x, y);
      path.lineTo(x + 5, y - 18);
      path.lineTo(x + 10, y);
    }
    path.close();
    canvas.drawPath(path, fill);
    canvas.drawPath(path, outline);
  }

  void _drawMohawk(Canvas canvas, Offset top, Paint fill, Paint outline) {
    final rect = Rect.fromCenter(
      center: top.translate(0, -8),
      width: 20,
      height: 44,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(10)),
      fill,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(10)),
      outline,
    );
  }

  @override
  bool shouldRepaint(covariant HairPainter oldDelegate) =>
      oldDelegate.model != model;
}
