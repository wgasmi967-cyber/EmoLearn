import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/character_model.dart';

class FacePainter extends CustomPainter {
  final CharacterModel model;
  final String animationState;
  FacePainter(this.model, this.animationState);

  Color _beakColor() {
    switch (model.beakColor) {
      case 'orange':
        return const Color(0xFFF97316);
      case 'gold':
        return const Color(0xFFF59E0B);
      case 'pink':
        return const Color(0xFFF472B6);
      case 'red':
        return const Color(0xFFEF4444);
      default:
        return const Color(0xFFFBBF24);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final outline = Paint()
      ..color = Colors.black
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.025;
    final beakFill = Paint()..color = _beakColor();
    final eyeFill = Paint()..color = Colors.black;
    final white = Paint()..color = Colors.white;

    final leftEye = Offset(size.width * 0.39, size.height * 0.31);
    final rightEye = Offset(size.width * 0.61, size.height * 0.31);
    final eyeRadius = size.width * 0.035;

    void drawSimpleEye(
      Offset center, {
      bool wink = false,
      bool sleepy = false,
    }) {
      if (wink) {
        final path = Path()
          ..moveTo(center.dx - eyeRadius, center.dy)
          ..quadraticBezierTo(
            center.dx,
            center.dy + eyeRadius * 0.5,
            center.dx + eyeRadius,
            center.dy,
          );
        canvas.drawPath(path, outline);
        return;
      }
      if (sleepy) {
        final rect = Rect.fromCenter(
          center: center,
          width: eyeRadius * 2.2,
          height: eyeRadius * 1.0,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, Radius.circular(eyeRadius)),
          eyeFill,
        );
        return;
      }
      canvas.drawCircle(center, eyeRadius, eyeFill);
      canvas.drawCircle(
        center.translate(-eyeRadius * 0.18, -eyeRadius * 0.18),
        eyeRadius * 0.3,
        white,
      );
    }

    switch (model.eyeStyle) {
      case 'big_round':
        canvas.drawCircle(leftEye, eyeRadius * 1.35, eyeFill);
        canvas.drawCircle(rightEye, eyeRadius * 1.35, eyeFill);
        canvas.drawCircle(
          leftEye.translate(-eyeRadius * 0.35, -eyeRadius * 0.35),
          eyeRadius * 0.36,
          white,
        );
        canvas.drawCircle(
          rightEye.translate(-eyeRadius * 0.35, -eyeRadius * 0.35),
          eyeRadius * 0.36,
          white,
        );
        break;
      case 'sleepy':
        drawSimpleEye(leftEye, sleepy: true);
        drawSimpleEye(rightEye, sleepy: true);
        break;
      case 'star_eyes':
        _drawStar(canvas, leftEye, eyeRadius * 1.3, eyeFill);
        _drawStar(canvas, rightEye, eyeRadius * 1.3, eyeFill);
        break;
      case 'heart_eyes':
        _drawHeart(canvas, leftEye, eyeRadius * 1.2, eyeFill);
        _drawHeart(canvas, rightEye, eyeRadius * 1.2, eyeFill);
        break;
      case 'wink_left':
        drawSimpleEye(leftEye, wink: true);
        drawSimpleEye(rightEye);
        break;
      case 'glasses_nerd':
        _drawGlasses(canvas, leftEye, rightEye, eyeRadius, outline, eyeFill);
        break;
      case 'cool_squint':
        final left = Rect.fromCenter(
          center: leftEye,
          width: eyeRadius * 2.1,
          height: eyeRadius * 0.85,
        );
        final right = Rect.fromCenter(
          center: rightEye,
          width: eyeRadius * 2.1,
          height: eyeRadius * 0.85,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(left, Radius.circular(eyeRadius)),
          eyeFill,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(right, Radius.circular(eyeRadius)),
          eyeFill,
        );
        break;
      default:
        drawSimpleEye(leftEye);
        drawSimpleEye(rightEye);
    }

    final beak = Path()
      ..moveTo(size.width * 0.5, size.height * 0.38)
      ..lineTo(size.width * 0.46, size.height * 0.44)
      ..lineTo(size.width * 0.54, size.height * 0.44)
      ..close();
    canvas.drawPath(beak, beakFill);
    canvas.drawPath(beak, outline);

    if (animationState == 'wrong') {
      final mouth = Path()
        ..moveTo(size.width * 0.445, size.height * 0.47)
        ..quadraticBezierTo(
          size.width * 0.5,
          size.height * 0.43,
          size.width * 0.555,
          size.height * 0.47,
        );
      canvas.drawPath(mouth, outline);
    } else if (animationState == 'correct' || animationState == 'celebrating') {
      final mouth = Path()
        ..moveTo(size.width * 0.44, size.height * 0.475)
        ..quadraticBezierTo(
          size.width * 0.5,
          size.height * 0.52,
          size.width * 0.56,
          size.height * 0.475,
        );
      canvas.drawPath(mouth, outline);
    }

    if (animationState == 'timeWarning') {
      final drop = Path()
        ..moveTo(size.width * 0.72, size.height * 0.18)
        ..quadraticBezierTo(
          size.width * 0.76,
          size.height * 0.22,
          size.width * 0.72,
          size.height * 0.26,
        )
        ..quadraticBezierTo(
          size.width * 0.68,
          size.height * 0.22,
          size.width * 0.72,
          size.height * 0.18,
        );
      canvas.drawPath(drop, Paint()..color = const Color(0xFFBFDBFE));
      canvas.drawPath(drop, outline..strokeWidth = size.width * 0.015);
    }
  }

  void _drawStar(Canvas canvas, Offset center, double radius, Paint paint) {
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final a = -math.pi / 2 + i * math.pi / 5;
      final r = i.isEven ? radius : radius * 0.45;
      final p = Offset(
        center.dx + math.cos(a) * r,
        center.dy + math.sin(a) * r,
      );
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    path.close();
    canvas.drawPath(path, paint);
  }

  void _drawHeart(Canvas canvas, Offset center, double radius, Paint paint) {
    final path = Path()
      ..moveTo(center.dx, center.dy + radius * 0.75)
      ..cubicTo(
        center.dx - radius,
        center.dy + radius * 0.2,
        center.dx - radius * 0.7,
        center.dy - radius * 0.8,
        center.dx,
        center.dy - radius * 0.25,
      )
      ..cubicTo(
        center.dx + radius * 0.7,
        center.dy - radius * 0.8,
        center.dx + radius,
        center.dy + radius * 0.2,
        center.dx,
        center.dy + radius * 0.75,
      )
      ..close();
    canvas.drawPath(path, paint);
  }

  void _drawGlasses(
    Canvas canvas,
    Offset leftEye,
    Offset rightEye,
    double eyeRadius,
    Paint outline,
    Paint fill,
  ) {
    final left = Rect.fromCircle(center: leftEye, radius: eyeRadius * 1.2);
    final right = Rect.fromCircle(center: rightEye, radius: eyeRadius * 1.2);
    canvas.drawOval(left, outline);
    canvas.drawOval(right, outline);
    canvas.drawLine(
      Offset(leftEye.dx + eyeRadius * 1.2, leftEye.dy),
      Offset(rightEye.dx - eyeRadius * 1.2, rightEye.dy),
      outline,
    );
    canvas.drawCircle(leftEye, eyeRadius * 0.35, fill);
    canvas.drawCircle(rightEye, eyeRadius * 0.35, fill);
  }

  @override
  bool shouldRepaint(covariant FacePainter oldDelegate) =>
      oldDelegate.model != model ||
      oldDelegate.animationState != animationState;
}
