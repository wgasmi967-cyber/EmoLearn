import 'package:flutter/material.dart';
import '../Component/Component.dart';

class TrueFalse extends StatefulWidget {
  final void Function(bool?)? onAnswerSelected;
  final String? hint;

  const TrueFalse({
    super.key,
    this.onAnswerSelected,
    this.hint,
  });

  @override
  State<TrueFalse> createState() => _TrueFalseState();
}

class _TrueFalseState extends State<TrueFalse> {
  bool? selected; // null = nothing selected, true = True, false = False

  void _onTap(bool value) {
    setState(() {
      // Tapping the same button deselects it
      selected = selected == value ? null : value;
    });
    widget.onAnswerSelected?.call(selected);
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        // ── True Button ──
        Expanded(
          child: _TrueFalseButton(
            label: 'True',
            icon: Icons.check_circle_outline,
            isSelected: selected == true,
            color: Colors.green,
            onTap: () => _onTap(true),
          ),
        ),

        const SizedBox(width: 16),

        // ── False Button ──
        Expanded(
          child: _TrueFalseButton(
            label: 'False',
            icon: Icons.cancel_outlined,
            isSelected: selected == false,
            color: Colors.red,
            onTap: () => _onTap(false),
          ),
        ),
      ],
    );
  }
}

class _TrueFalseButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isSelected;
  final Color color;
  final VoidCallback onTap;

  const _TrueFalseButton({
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: 100,
        decoration: BoxDecoration(
          color: isSelected ? color : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? color : Colors.grey.shade300,
            width: 2,
          ),
          boxShadow: [
            if (isSelected)
              BoxShadow(
                color: color.withOpacity(0.3),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 32,
              color: isSelected ? Colors.white : color,
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: isSelected ? Colors.white : Colors.black87,
              ),
            ),
          ],
        ),
      ),
    );
  }
}