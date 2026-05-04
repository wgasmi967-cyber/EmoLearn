import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../Component/AppThemeProvider.dart';

class Prompt extends StatefulWidget {
  final void Function(String text)? onTextChanged;
  final String? hint;

  const Prompt({super.key, this.onTextChanged, this.hint});

  @override
  State<Prompt> createState() => _PromptState();
}

class _PromptState extends State<Prompt> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appColors = Provider.of<AppThemeProvider>(context).currentTheme;
    
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: appColors.primary.withOpacity(0.2)),
        boxShadow: [
          BoxShadow(
            color: appColors.primary.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: TextField(
        controller: _controller,
        maxLines: 4,
        minLines: 2,
        onChanged: widget.onTextChanged,
        decoration: const InputDecoration(
          hintText: 'Type your answer here...',
          border: InputBorder.none,
          hintStyle: TextStyle(color: Colors.grey),
        ),
        style: const TextStyle(fontSize: 11, color: Colors.black87),
      ),
    );
  }
}
