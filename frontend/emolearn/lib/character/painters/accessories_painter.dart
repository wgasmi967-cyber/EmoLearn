import 'package:flutter/material.dart';
import '../models/character_model.dart';

class AccessoriesPainter extends CustomPainter {
  final CharacterModel model;
  AccessoriesPainter(this.model);

  @override
  void paint(Canvas canvas, Size size) {
    final outline = Paint()
      ..color = Colors.black
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.022;
    final fill = Paint()..color = model.hatColor;

    if (model.hasHat && model.hatStyle != 'none') {
      final hatY = size.height * 0.05;
      switch (model.hatStyle) {
        case 'crown':
          final crown = Path()
            ..moveTo(size.width * 0.38, hatY + 18)
            ..lineTo(size.width * 0.43, hatY)
            ..lineTo(size.width * 0.48, hatY + 16)
            ..lineTo(size.width * 0.52, hatY)
            ..lineTo(size.width * 0.57, hatY + 16)
            ..lineTo(size.width * 0.62, hatY)
            ..lineTo(size.width * 0.67, hatY + 18)
            ..close();
          canvas.drawPath(crown, fill);
          canvas.drawPath(crown, outline);
          break;
        case 'beanie':
          final rect = Rect.fromCenter(
            center: Offset(size.width * 0.5, hatY + 20),
            width: size.width * 0.30,
            height: size.height * 0.12,
          );
          canvas.drawRRect(
            RRect.fromRectAndRadius(rect, Radius.circular(size.width * 0.16)),
            fill,
          );
          canvas.drawRRect(
            RRect.fromRectAndRadius(rect, Radius.circular(size.width * 0.16)),
            outline,
          );
          break;
        default:
          final rect = Rect.fromCenter(
            center: Offset(size.width * 0.5, hatY + 18),
            width: size.width * 0.26,
            height: size.height * 0.10,
          );
          canvas.drawRRect(
            RRect.fromRectAndRadius(rect, Radius.circular(size.width * 0.05)),
            fill,
          );
          canvas.drawRRect(
            RRect.fromRectAndRadius(rect, Radius.circular(size.width * 0.05)),
            outline,
          );
      }
    }

    if (model.hasSunglasses) {
      final glassFill = Paint()
        ..color = model.sunglassesColor.withValues(alpha: 0.88);
      final left = Rect.fromCenter(
        center: Offset(size.width * 0.39, size.height * 0.31),
        width: size.width * 0.12,
        height: size.height * 0.07,
      );
      final right = Rect.fromCenter(
        center: Offset(size.width * 0.61, size.height * 0.31),
        width: size.width * 0.12,
        height: size.height * 0.07,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(left, Radius.circular(size.width * 0.03)),
        glassFill,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(right, Radius.circular(size.width * 0.03)),
        glassFill,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(left, Radius.circular(size.width * 0.03)),
        outline,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(right, Radius.circular(size.width * 0.03)),
        outline,
      );
      canvas.drawLine(
        Offset(size.width * 0.45, size.height * 0.34),
        Offset(size.width * 0.55, size.height * 0.34),
        outline,
      );
    }
  }

  @override
  bool shouldRepaint(covariant AccessoriesPainter oldDelegate) =>
      oldDelegate.model != model;
}
