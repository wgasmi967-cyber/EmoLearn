import 'package:flutter/material.dart';
import '../Component/Component.dart';

class MultiChoice extends StatefulWidget {
  final List<String> options;
  final void Function(Set<String> selectedOptions)? onSelectionChanged;

  const MultiChoice({
    super.key,
    required this.options,
    this.onSelectionChanged,
  });

  @override
  State<MultiChoice> createState() => _MultiChoiceState();
}

class _MultiChoiceState extends State<MultiChoice> {
  final Set<int> _selectedIndexes = {};

  void _onTap(int index) {
    setState(() {
      if (_selectedIndexes.contains(index)) {
        _selectedIndexes.remove(index);
      } else {
        _selectedIndexes.add(index);
      }
    });

    // Build the set of selected option strings and pass it up
    final Set<String> selectedOptions = _selectedIndexes
        .map((i) => widget.options[i])
        .toSet();
    widget.onSelectionChanged?.call(selectedOptions);
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    return Column(
      children: List.generate(widget.options.length, (i) {
        final isSelected = _selectedIndexes.contains(i);
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: SizedBox(
            width: size.width * 0.85,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: isSelected ? Colors.purple : Colors.white,
                elevation: 2,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              onPressed: () => _onTap(i),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: MyText(
                  text: widget.options[i],
                  size: 15,
                  color: isSelected ? Colors.white : Colors.black,
                ),
              ),
            ),
          ),
        );
      }),
    );
  }
}