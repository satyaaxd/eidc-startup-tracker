import 'package:eidc_tracker/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final width in [280.0, 320.0, 390.0, 1024.0]) {
    testWidgets('Startup form fits width $width with long labels', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 650);
      addTearDown(tester.view.reset);
      const status = 'Incubation Application in Progress';
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => const Editor(
                    data: {
                      'user': {'role': 'Administrator', 'id': 1},
                      'owners': [
                        {
                          'name': 'Ananya Rao with a very long display name',
                          'id': 1,
                        },
                      ],
                      'stages': ['Prototype'],
                      'verification': ['Unverified', 'Partially verified'],
                      'statuses': ['Discovered', status],
                    },
                    row: {
                      'name': 'Example',
                      'owner': 1,
                      'stage': 'Prototype',
                      'verification': 'Unverified',
                      'status': status,
                    },
                  ),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      final dropdowns = find.byWidgetPredicate(
        (w) => w is DropdownButtonFormField,
      );
      expect(dropdowns, findsNWidgets(4));
      for (final element in dropdowns.evaluate().toList()) {
        final rect = tester.getRect(find.byWidget(element.widget));
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(width));
      }
      await tester.ensureVisible(find.text('Unverified'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Unverified'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Partially verified').last);
      await tester.pumpAndSettle();
      expect(find.text('Partially verified'), findsOneWidget);
      expect(
        tester.getRect(find.text('Save startup')).right,
        lessThanOrEqualTo(width),
      );
    });
  }
}
