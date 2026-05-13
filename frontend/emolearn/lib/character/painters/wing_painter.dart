import 'package:flutter/material.dart';
import '../models/character_model.dart';

class WingPainter extends CustomPainter {
  final CharacterModel model;
  final String animationState;
  WingPainter(this.model, this.animationState);

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..color = const Color(0xFF8A8A8A);
    final outline = Paint()..color = Colors.black..style = PaintingStyle.stroke..strokeWidth = size.width * 0.02;

    double leftY = size.height * 0.60;
    double rightY = size.height * 0.60;
    if (animationState == 'thinking' || animationState == 'thinking_deep') {
      rightY = size.height * 0.48;
    } else if (animationState == 'greeting') {
      rightY = size.height * 0.42;
    } else if (animationState == 'correct' || animationState == 'celebrating') {
      leftY = size.height * 0.50;
      rightY = size.height * 0.50;
    } else if (animationState == 'wrong') {
      leftY = size.height * 0.64;
      rightY = size.height * 0.64;
    }

    _drawWing(canvas, Offset(size.width * 0.24, leftY), size.width * 0.11, size.height * 0.10, fill, outline, left: true);
    _drawWing(canvas, Offset(size.width * 0.76, rightY), size.width * 0.11, size.height * 0.10, fill, outline, left: false);
  }

  void _drawWing(Canvas canvas, Offset center, double width, double height, Paint fill, Paint outline, {required bool left}) {
    final rect = Rect.fromCenter(center: center, width: width, height: height);
    final path = Path()..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(width / 2)));
    canvas.save();
    if (left) {
      canvas.translate(center.dx - width * 0.15, center.dy);
      canvas.rotate(-0.35);
      canvas.translate(-(center.dx - width * 0.15), -center.dy);
    } else {
      canvas.translate(center.dx + width * 0.15, center.dy);
      canvas.rotate(0.35);
      canvas.translate(-(center.dx + width * 0.15), -center.dy);
    }
    canvas.drawPath(path, fill);
    canvas.drawPath(path, outline);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant WingPainter oldDelegate) => oldDelegate.model != model || oldDelegate.animationState != animationState;
}
