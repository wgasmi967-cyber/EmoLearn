import 'package:flutter/material.dart';
import '../Component/Component.dart';

class Option extends StatefulWidget {
  final String text;
  final bool isSelected;
  final VoidCallback? onTap;

  const Option({
    super.key,
    required this.text,
    this.isSelected = false,
    this.onTap,
  });

  @override
  State<Option> createState() => _OptionState();
}

class _OptionState extends State<Option> {
  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    return SizedBox(
      width: size.width * 0.85,
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: widget.isSelected ? Colors.purple : Colors.white,
          elevation: 2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
        ),
        onPressed: () {
          widget.onTap?.call();
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: MyText(
            text: widget.text,
            size: 15,
            color: widget.isSelected ? Colors.white : Colors.black,
          ),
        ),
      ),
    );
  }
}