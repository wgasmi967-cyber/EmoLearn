import 'package:flutter/material.dart';
import '../models/character_model.dart';

class SuitPainter extends CustomPainter {
  final CharacterModel model;
  SuitPainter(this.model);

  @override
  void paint(Canvas canvas, Size size) {
    final outline = Paint()
      ..color = Colors.black
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.025;
    final suitFill = Paint()..color = model.suitColor;
    final shirtFill = Paint()..color = Colors.white;
    final tieFill = Paint()..color = model.tieColor;

    final jacket = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(size.width * 0.5, size.height * 0.74),
        width: size.width * 0.48,
        height: size.height * 0.42,
      ),
      Radius.circular(size.width * 0.08),
    );
    canvas.drawRRect(jacket, suitFill);
    canvas.drawRRect(jacket, outline);

    if (model.suitStyle != 'hoodie') {
      final shirt = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(size.width * 0.5, size.height * 0.71),
          width: size.width * 0.18,
          height: size.height * 0.22,
        ),
        Radius.circular(size.width * 0.05),
      );
      canvas.drawRRect(shirt, shirtFill);
      canvas.drawRRect(shirt, outline);
    }

    if (model.tieStyle != 'no_tie' && model.suitStyle != 'hoodie') {
      if (model.tieStyle == 'bow_tie') {
        final left = Path()
          ..moveTo(size.width * 0.49, size.height * 0.66)
          ..lineTo(size.width * 0.44, size.height * 0.69)
          ..lineTo(size.width * 0.49, size.height * 0.72)
          ..close();
        final right = Path()
          ..moveTo(size.width * 0.51, size.height * 0.66)
          ..lineTo(size.width * 0.56, size.height * 0.69)
          ..lineTo(size.width * 0.51, size.height * 0.72)
          ..close();
        canvas.drawPath(left, tieFill);
        canvas.drawPath(right, tieFill);
        canvas.drawPath(left, outline);
        canvas.drawPath(right, outline);
      } else {
        final tie = Path()
          ..moveTo(size.width * 0.5, size.height * 0.64)
          ..lineTo(size.width * 0.47, size.height * 0.74)
          ..lineTo(size.width * 0.53, size.height * 0.74)
          ..close();
        canvas.drawPath(tie, tieFill);
        canvas.drawPath(tie, outline);
      }
    }

    if (model.suitStyle == 'hoodie') {
      final pocket = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(size.width * 0.5, size.height * 0.82),
          width: size.width * 0.17,
          height: size.height * 0.10,
        ),
        Radius.circular(size.width * 0.04),
      );
      canvas.drawRRect(pocket, shirtFill);
      canvas.drawRRect(pocket, outline);
    }

    if (model.hasBadge) {
      final badgeCenter = Offset(size.width * 0.67, size.height * 0.63);
      canvas.drawCircle(
        badgeCenter,
        size.width * 0.04,
        Paint()..color = const Color(0xFFFACC15),
      );
      canvas.drawCircle(badgeCenter, size.width * 0.04, outline);
    }
  }

  @override
  bool shouldRepaint(covariant SuitPainter oldDelegate) =>
      oldDelegate.model != model;
}
