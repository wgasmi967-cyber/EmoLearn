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
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12, left: 4),
          child: Row(
            children: [
              Icon(Icons.info_outline, size: 16, color: Colors.grey.shade600),
              const SizedBox(width: 8),
              Text(
                'Choose all that apply',
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.grey.shade600,
                  fontWeight: FontWeight.w500,
                  fontStyle: FontStyle.italic,
                ),
              ),
              const Spacer(),
              if (_selectedIndexes.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${_selectedIndexes.length} selected',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.blue.shade700,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
        ),
        ...List.generate(widget.options.length, (i) {
          final isSelected = _selectedIndexes.contains(i);
          final label = String.fromCharCode(65 + i);

          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Option(
              text: widget.options[i],
              label: label,
              isSelected: isSelected,
              isMultiChoice: true,
              onTap: () => _onTap(i),
            ),
          );
        }),
      ],
    );
  }
}
