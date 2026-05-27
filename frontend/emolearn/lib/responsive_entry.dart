import 'package:flutter/material.dart';

import 'Mobile/MobileLayout.dart';
import 'Web/WebLayout.dart';

class ResponsiveEntry extends StatelessWidget {
  const ResponsiveEntry({super.key});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth > 600) {
          return WebLayout();
        }
        return MobileLayout();
      },
    );
  }
}
