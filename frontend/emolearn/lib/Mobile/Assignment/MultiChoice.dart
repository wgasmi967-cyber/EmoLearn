import 'package:flutter/material.dart';
import 'Options.dart';

class MultiChoice extends StatefulWidget {
  final List<String> options;
  final String? hint;
  final void Function(Set<String> selectedOptions)? onSelectionChanged;

  const MultiChoice({
    super.key,
    required this.options,
    this.hint,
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
    return Column(
      children: List.generate(widget.options.length, (i) {
        final isSelected = _selectedIndexes.contains(i);

        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Option(
            text: widget.options[i],
            isSelected: isSelected,
            onTap: () => _onTap(i),
          ),
        );
      }),
    );
  }
}
