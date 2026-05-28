import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../Component/Component.dart';

class Option extends StatelessWidget {
  final String text;
  final bool isSelected;
  final String label;
  final bool isMultiChoice;
  final VoidCallback? onTap;

  const Option({
    super.key,
    required this.text,
    required this.label,
    this.isSelected = false,
    this.isMultiChoice = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final appColors = Provider.of<AppThemeProvider>(context).currentTheme;
    
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: isSelected ? appColors.primary.withOpacity(0.08) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? appColors.primary : Colors.grey.shade300,
            width: 2,
          ),
          boxShadow: [
            if (isSelected)
              BoxShadow(
                color: appColors.primary.withOpacity(0.1),
                blurRadius: 8,
                offset: const Offset(0, 4),
              ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: isSelected ? appColors.primary : Colors.grey.shade100,
                borderRadius: isMultiChoice ? BorderRadius.circular(8) : BorderRadius.circular(18),
                border: Border.all(
                  color: isSelected ? appColors.primary : Colors.grey.shade300,
                  width: 1,
                ),
              ),
              child: Center(
                child: Text(
                  label,
                  style: TextStyle(
                    color: isSelected ? Colors.white : Colors.grey.shade700,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  color: isSelected ? appColors.primary : Colors.black87,
                  fontSize: 15,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
            if (isSelected)
              Icon(
                isMultiChoice ? Icons.check_box : Icons.check_circle,
                color: appColors.primary,
                size: 24,
              )
            else if (isMultiChoice)
              Icon(
                Icons.check_box_outline_blank,
                color: Colors.grey.shade400,
                size: 24,
              ),
          ],
        ),
      ),
    );
  }
}
