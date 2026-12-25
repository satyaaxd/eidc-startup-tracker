import 'package:dio/dio.dart';
import 'package:eidc_tracker/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final width in [320.0, 1280.0]) {
    testWidgets('Task view and locked startup on $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 820);
      addTearDown(tester.view.reset);
      const page =
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';
      bool hasDeck = false;
      final mock = InterceptorsWrapper(
        onRequest: (options, handler) {
          if (options.path == '/startups/EIDC-STARTUP-001/pitch-deck') {
            handler.resolve(
              Response<Json>(
                requestOptions: options,
                data: hasDeck
                    ? {
                        'version': 1,
                        'pdf': 'JVBERg==',
                        'pages': [page, page, page],
                        'uploaded_at': '2026-12-25T10:00:00Z',
                      }
                    : {'version': 0},
              ),
            );
            return;
          }
          expect(options.path, '/startups/EIDC-STARTUP-001/profile-preview');
          handler.resolve(
            Response<Json>(
              requestOptions: options,
              data: {
                'pdf': 'JVBERg==',
                'pages': [page, page],
              },
            ),
          );
        },
      );
      api.interceptors.add(mock);
      addTearDown(() => api.interceptors.remove(mock));
      final data = <String, dynamic>{
        'today': '2026-12-25',
        'user': {'id': 1, 'name': 'Alice', 'role': 'Administrator'},
        'startups': [
          {
            'created_at': '2026-12-01T10:00:00Z',
            'name': 'Aero',
            'id': 'EIDC-STARTUP-001',
            'owner': 1,
            'owner_name': 'Alice',
            'stage': 'Idea',
            'founder': 'A',
            'status': 'Discovered',
            'editable': true,
          },
        ],
        'statuses': ['Discovered'],
        'task_statuses': ['Not Started', 'In Progress', 'Blocked', 'Completed'],
        'assignees': [
          {'name': 'Alice', 'id': 1},
        ],
        'can_add_tasks': true,
        'priorities': ['Medium'],
        'categories': ['Documentation'],
        'tasks': [
          {
            'id': 'TASK-0001',
            'startup_name': 'Aero',
            'startup_id': 'EIDC-STARTUP-001',
            'description': 'Review pitch deck',
            'status': 'In Progress',
            'category': 'Documentation',
            'priority': 'Medium',
            'assignee': 1,
            'assignee_name': 'Alice',
            'flags': {'overdue': true},
            'next_action': 'Read slides',
            'deadline': '2025-01-01',
          },
        ],
      };
      await tester.pumpWidget(
        MaterialApp(
          home: Workspace(initial: data, logout: () {}),
        ),
      );
      if (width < 960) {
        tester.state<ScaffoldState>(find.byType(Scaffold)).openDrawer();
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Startups'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aero'));
      await tester.pumpAndSettle();
      expect(find.byType(StartupPage), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      if (width < 940) {
        await tester.tap(find.text('PDF preview'));
        await tester.pumpAndSettle();
      }
      expect(find.text('Download PDF'), findsOneWidget);
      expect(find.text('Page 1 of 2'), findsOneWidget);
      await tester.tap(find.byTooltip('Next page'));
      await tester.pumpAndSettle();
      expect(find.text('Page 2 of 2'), findsOneWidget);
      await tester.tap(find.byTooltip('Full screen'));
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pitch deck'));
      await tester.pumpAndSettle();
      expect(find.text('Upload pitch deck'), findsOneWidget);
      hasDeck = true;
      await tester.tap(find.text('PDF preview'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pitch deck'));
      await tester.pumpAndSettle();
      expect(find.text('Replace PDF'), findsOneWidget);
      expect(find.text('Page 1 of 3'), findsOneWidget);
      await tester.tap(find.byTooltip('Next page'));
      await tester.pumpAndSettle();
      expect(find.text('Page 2 of 3'), findsOneWidget);
      await tester.tap(find.text('PDF preview'));
      await tester.pumpAndSettle();
      if (width < 940) {
        await tester.tap(find.text('Tasks (1)'));
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(find.text('Add task'));
      await tester.pumpAndSettle();
      expect(find.text('Linked tasks (1)'), findsOneWidget);
      await tester.tap(find.text('Add task'));
      await tester.pumpAndSettle();
      expect(find.text('Aero · EIDC-STARTUP-001'), findsOneWidget);
      expect(find.text('Startup'), findsNothing);
      await tester.tap(find.text('Save task'));
      await tester.pumpAndSettle();
      expect(find.text('Required'), findsWidgets);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      if (width < 740) {
        tester.state<ScaffoldState>(find.byType(Scaffold)).openDrawer();
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Tasks'));
      await tester.pumpAndSettle();
      expect(find.text('Review pitch deck'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'unrelated');
      await tester.pumpAndSettle();
      expect(find.text('No tasks match these filters.'), findsOneWidget);
      await tester.tap(find.text('Add task'));
      await tester.pumpAndSettle();
      expect(find.text('Startup'), findsOneWidget);
    });
  }
}
