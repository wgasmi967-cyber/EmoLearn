import 'package:flutter/material.dart';
import '../models/character_model.dart';

class ShoesPainter extends CustomPainter {
  final CharacterModel model;
  ShoesPainter(this.model);

  @override
  void paint(Canvas canvas, Size size) {
    final outline = Paint()
      ..color = Colors.black
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.02;
    final fill = Paint()..color = model.shoeColor;

    final left = Rect.fromCenter(
      center: Offset(size.width * 0.40, size.height * 0.93),
      width: size.width * 0.16,
      height: size.height * 0.08,
    );
    final right = Rect.fromCenter(
      center: Offset(size.width * 0.60, size.height * 0.93),
      width: size.width * 0.16,
      height: size.height * 0.08,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(left, Radius.circular(size.width * 0.04)),
      fill,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(right, Radius.circular(size.width * 0.04)),
      fill,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(left, Radius.circular(size.width * 0.04)),
      outline,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(right, Radius.circular(size.width * 0.04)),
      outline,
    );
  }

  @override
  bool shouldRepaint(covariant ShoesPainter oldDelegate) =>
      oldDelegate.model != model;
}
