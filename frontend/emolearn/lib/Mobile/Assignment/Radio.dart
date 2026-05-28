import 'package:flutter/material.dart' hide Radio;
import 'Options.dart';

class Radio extends StatefulWidget {
  final List<String> options;
  final String? hint;
  final void Function(String? selectedOption)? submit;

  const Radio({super.key, required this.options, this.hint, this.submit});

  @override
  State<Radio> createState() => _RadioState();
}

class _RadioState extends State<Radio> {
  int? selectedIndex;

  void _onOptionTap(int index) {
    setState(() {
      if (selectedIndex == index) {
        // Tapping the same option deselects it
        selectedIndex = null;
        widget.submit?.call(null);
      } else {
        // Select the new option
        selectedIndex = index;
        widget.submit?.call(widget.options[index]);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        ...List.generate(widget.options.length, (i) {
          final label = String.fromCharCode(65 + i); // A, B, C...
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Option(
              text: widget.options[i],
              label: label,
              isSelected: selectedIndex == i,
              onTap: () => _onOptionTap(i),
            ),
          );
        }),
      ],
    );
  }
}
