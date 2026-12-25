import 'package:eidc_tracker/main.dart';
import 'package:eidc_tracker/portfolio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Json workspace() {
  const statuses = [
    'Discovered',
    'Verification Pending',
    'Not Approached',
    'Contacted',
    'Founder Interested',
    'Initial Assessment',
    'Support in Progress',
    'Incubation Application in Progress',
    'Under Incubation Review',
    'Incubated',
    'On Hold',
    'Referred',
    'Closed',
  ];
  return {
    'today': '2026-01-10',
    'user': {'role': 'Administrator', 'name': 'Example User', 'id': 1},
    'can_add_tasks': true,
    'statuses': statuses,
    'categories': ['Documentation'],
    'priorities': ['High'],
    'task_statuses': ['Waiting', 'Completed', 'Cancelled', 'Blocked'],
    'assignees': [
      {'id': 1, 'name': 'Owner'},
    ],
    'startups': [
      for (final (i, status) in statuses.indexed)
        <String, dynamic>{
          'id': 'EIDC-STARTUP-$i',
          'name': 'Venture $i',
          'status': status,
          'stage': 'Idea',
          'founder': 'Founder',
          'owner_name': 'Owner',
          'created_at': i == 0
              ? '2025-12-31T18:30:00Z'
              : '2025-12-31T18:29:00Z',
        },
    ],
    'tasks': [
      for (final (i, state) in [
        'Waiting',
        'Blocked',
        'Completed',
        'Cancelled',
      ].indexed)
        <String, dynamic>{
          'id': 'TASK-$i',
          'status': state,
          'description': 'Review application $i',
          'startup_id': 'EIDC-STARTUP-1',
          'startup_name': 'Venture 1',
          'priority': 'High',
          'category': 'Documentation',
          'assignee': 1,
          'assignee_name': 'Owner',
          'next_action': 'Check',
          'deadline': '2026-01-01',
          'flags': {'overdue': i == 0, 'due_soon': i == 1},
          'waiting_on': 'Founder',
          'remarks': 'Review required',
        },
    ],
  };
}

void main() {
  test('Groups partition all records and dates use India time', () {
    final p = Portfolio(workspace());
    expect(p.counts.values.fold(0, (a, b) => a + b) + p.other.length, 13);
    expect(p.counts['Support in Progress'], 3);
    expect(p.other['On Hold'], 1);
    expect(p.registrations(3).values.map((rows) => rows.length), [0, 12, 1]);
    expect(p.work('Open').length, 2);
    expect(p.work('My tasks').length, 2);
    expect(p.work('Overdue').single['status'], 'Waiting');
    expect(p.work('Due soon').single['status'], 'Blocked');
  });
  for (final width in [320.0, 390.0, 740.0, 960.0, 1220.0, 1672.0]) {
    testWidgets('Live dashboard at $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 941);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Workspace(initial: workspace(), logout: () {}),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Total Startups'), findsOneWidget);
      expect(find.text('Review application 0'), findsOneWidget);
      await tester.ensureVisible(find.text('Due Soon (1)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Due Soon (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Review application 1'), findsOneWidget);
      final link = find.text('Support in Progress').first;
      await tester.ensureVisible(link);
      await tester.pumpAndSettle();
      await tester.tap(link);
      await tester.pumpAndSettle();
      expect(find.text('Venture 6'), findsOneWidget);
      expect(find.text('Venture 7'), findsOneWidget);
      expect(find.text('Venture 8'), findsOneWidget);
      expect(find.text('Venture 9'), findsNothing);
    });
  }
}
