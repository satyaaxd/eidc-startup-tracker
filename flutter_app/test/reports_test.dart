import 'package:dio/dio.dart';
import 'package:eidc_tracker/main.dart';
import 'package:eidc_tracker/portfolio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'dashboard_test.dart' show workspace;

void main() {
  test('Weekly work excludes closed cases and counts overlapping queues', () {
    final data = workspace();
    data['tasks'][0]['flags']['waiting_follow_up_due'] = true;
    data['tasks'][0]['flags']['stale'] = true;
    final p = Portfolio(data);
    expect(p.needsAction.length, 8);
    expect(p.needsAction.any((s) => s['id'] == 'EIDC-STARTUP-1'), false);
    for (final view in ['Overdue', 'Stale', 'Waiting', 'Follow-up due']) {
      expect(p.work(view).single['id'], 'TASK-0');
    }
  });
  for (final width in [320.0, 1280.0]) {
    testWidgets('Report drilldown and month navigation on $width', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 820);
      addTearDown(tester.view.reset);
      final mock = InterceptorsWrapper(
        onRequest: (o, h) {
          expect(o.path, '/reports/monthly');
          h.resolve(
            Response<Json>(
              requestOptions: o,
              data: {
                'today': '2026-01-10',
                'timezone': 'Asia/Kolkata',
                'groups': {
                  'Startup activity': {
                    'Registered': ['EIDC-STARTUP-1'],
                  },
                  'Current workload': {
                    'Overdue': ['TASK-0'],
                  },
                },
              },
            ),
          );
        },
      );
      api.interceptors.add(mock);
      addTearDown(() => api.interceptors.remove(mock));
      await tester.pumpWidget(
        MaterialApp(
          home: Workspace(initial: workspace(), logout: () {}),
        ),
      );
      if (width < 960) {
        tester.state<ScaffoldState>(find.byType(Scaffold)).openDrawer();
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Reports'));
      await tester.pumpAndSettle();
      expect(find.text('No open task (8)'), findsOneWidget);
      await tester.tap(find.text('Monthly report'));
      await tester.pumpAndSettle();
      expect(find.text('January 2026'), findsOneWidget);
      await tester.tap(find.text('Registered'));
      await tester.pumpAndSettle();
      expect(find.text('Venture 1'), findsOneWidget);
      await tester.tap(find.byTooltip('Previous month'));
      await tester.pumpAndSettle();
      expect(find.text('December 2025'), findsOneWidget);
    });
  }
}
