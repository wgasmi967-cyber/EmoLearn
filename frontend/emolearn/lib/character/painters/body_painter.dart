import 'package:flutter/material.dart';
import '../models/character_model.dart';

class BodyPainter extends CustomPainter {
  final CharacterModel model;
  BodyPainter(this.model);

  @override
  void paint(Canvas canvas, Size size) {
    final outline = Paint()
      ..color = Colors.black
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.03;
    final fill = Paint()..color = const Color(0xFF8A8A8A);
    final belly = Paint()..color = Colors.white;

    final bodyRect = Rect.fromCenter(
      center: Offset(size.width * 0.5, size.height * 0.74),
      width: size.width * 0.58,
      height: size.height * 0.56,
    );
    canvas.drawOval(bodyRect, fill);
    canvas.drawOval(bodyRect, outline);

    final bellyRect = Rect.fromCenter(
      center: Offset(size.width * 0.5, size.height * 0.78),
      width: size.width * 0.36,
      height: size.height * 0.34,
    );
    canvas.drawOval(bellyRect, belly);
    canvas.drawOval(bellyRect, outline);
  }

  @override
  bool shouldRepaint(covariant BodyPainter oldDelegate) =>
      oldDelegate.model != model;
}
