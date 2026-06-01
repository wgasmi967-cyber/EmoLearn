import 'dart:async';

import 'package:emolearn/Mobile/Component/generation_loading_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('closes immediately when the task succeeds', (tester) async {
    final routeResult = Completer<String?>();
    final taskCompleter = Completer<String>();

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            return Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async {
                    final result = await Navigator.of(context).push<String>(
                      MaterialPageRoute(
                        builder: (_) => GenerationLoadingScreen<String>(
                          title: 'Creating your summary...',
                          messages: const ['Working...'],
                          task: () => taskCompleter.future,
                        ),
                      ),
                    );
                    routeResult.complete(result);
                  },
                  child: const Text('Open loader'),
                ),
              ),
            );
          },
        ),
      ),
    );

    await tester.tap(find.text('Open loader'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Creating your summary...'), findsOneWidget);

    taskCompleter.complete('done');
    await tester.pump();
    await tester.pumpAndSettle();

    expect(await routeResult.future, 'done');
    expect(find.text('Open loader'), findsOneWidget);
    expect(find.text('Ready!'), findsNothing);
  });
}
