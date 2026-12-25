import 'package:eidc_tracker/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final width in [320.0, 1280.0]) {
    testWidgets('Team and workflow settings on $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 820);
      addTearDown(tester.view.reset);
      final user = {
        'id': 1,
        'name': 'Admin',
        'role': 'Administrator',
        'active': true,
      };
      await tester.pumpWidget(
        MaterialApp(
          home: Workspace(
            initial: {
              'today': '2026-12-25',
              'user': user,
              'startups': [],
              'tasks': [],
              'team': [
                user,
                {
                  'id': 2,
                  'name': 'Editor',
                  'role': 'Team Member',
                  'active': true,
                },
              ],
              'roles': ['Administrator', 'Team Member'],
              'timezones': ['Asia/Kolkata', 'UTC'],
              'settings': {
                'timezone': 'Asia/Kolkata',
                'stale_days': 14,
                'extra_categories': [],
              },
              'admin_history': [],
            },
            logout: () {},
          ),
        ),
      );
      Future<void> go(String label) async {
        if (width < 960) {
          tester.state<ScaffoldState>(find.byType(Scaffold)).openDrawer();
          await tester.pumpAndSettle();
        }
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }

      await go('Team');
      expect(find.byTooltip('Edit Admin'), findsNothing);
      await tester.tap(find.byTooltip('Edit Editor'));
      await tester.pumpAndSettle();
      expect(find.text('Active'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await go('Settings');
      await tester.tap(find.text('Edit settings'));
      await tester.pumpAndSettle();
      expect(find.text('Workflow settings'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).first, '0');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(
        find.text('Enter a threshold from 1 to 365 days.'),
        findsOneWidget,
      );
    });
  }
}
