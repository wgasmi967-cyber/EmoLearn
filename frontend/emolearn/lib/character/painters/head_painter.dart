import 'package:flutter/material.dart';
import '../models/character_model.dart';

class HeadPainter extends CustomPainter {
  final CharacterModel model;
  HeadPainter(this.model);

  @override
  void paint(Canvas canvas, Size size) {
    final outline = Paint()
      ..color = Colors.black
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.03;
    final fill = Paint()..color = const Color(0xFF9CA3AF);
    final patch = Paint()..color = Colors.white;

    final headRect = Rect.fromCenter(
      center: Offset(size.width * 0.5, size.height * 0.33),
      width: size.width * 0.52,
      height: size.height * 0.42,
    );
    canvas.drawOval(headRect, fill);
    canvas.drawOval(headRect, outline);

    final patchRect = Rect.fromCenter(
      center: Offset(size.width * 0.5, size.height * 0.38),
      width: size.width * 0.34,
      height: size.height * 0.22,
    );
    canvas.drawOval(patchRect, patch);
    canvas.drawOval(patchRect, outline);
  }

  @override
  bool shouldRepaint(covariant HeadPainter oldDelegate) =>
      oldDelegate.model != model;
}
