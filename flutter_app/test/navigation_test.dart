import 'package:eidc_tracker/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final width in [320.0, 390.0, 1280.0]) {
    testWidgets('Open registration and validate on $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 800);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Workspace(
            initial: {
              'today': '2026-12-25',
              'user': {'name': 'Test', 'role': 'Administrator', 'id': 1},
              'owners': [
                {'name': 'Test', 'id': 1},
              ],
              'statuses': ['Discovered'],
              'stages': ['Unknown'],
              'verification': ['Unverified'],
              'startups': [],
              'tasks': [],
              'can_add_tasks': true,
            },
            logout: () {},
          ),
        ),
      );
      if (width < 960) {
        tester.state<ScaffoldState>(find.byType(Scaffold)).openDrawer();
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Startups'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add startup'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save startup'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a working name'), findsOneWidget);
    });
  }
}
