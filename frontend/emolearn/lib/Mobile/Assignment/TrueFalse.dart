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
    final size = MediaQuery.of(context).size;

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        // ── True Button ──
        SizedBox(
          width: size.width * 0.38,
          height: 55,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor:
                  selected == true ? Colors.green : Colors.white,
              elevation: 2,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
            ),
            onPressed: () => _onTap(true),
            child: MyText(
              text: 'True',
              size: 16,
              fontWeight: FontWeight.bold,
              color: selected == true ? Colors.white : Colors.black,
            ),
          ),
        ),

        const SizedBox(width: 16),

        // ── False Button ──
        SizedBox(
          width: size.width * 0.38,
          height: 55,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor:
                  selected == false ? Colors.red : Colors.white,
              elevation: 2,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
            ),
            onPressed: () => _onTap(false),
            child: MyText(
              text: 'False',
              size: 16,
              fontWeight: FontWeight.bold,
              color: selected == false ? Colors.white : Colors.black,
            ),
          ),
        ),
      ],
    );
  }
}