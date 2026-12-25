import 'package:dio/dio.dart';
import 'package:eidc_tracker/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'dashboard_test.dart' show workspace;

void main() {
  for (final setup in [true, false]) {
    testWidgets('Account entry with setup=$setup', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 740);
      addTearDown(tester.view.reset);
      bool signed = false;
      final mock = InterceptorsWrapper(
        onRequest: (o, h) {
          expect(o.headers['X-EIDC-Client'], 'web');
          if (o.path == '/auth/status') {
            h.resolve(
              Response<Json>(
                requestOptions: o,
                data: {'setup': setup, 'demo': false},
              ),
            );
            return;
          }
          if (o.path == '/workspace' && !signed) {
            h.reject(
              DioException(
                requestOptions: o,
                response: Response(requestOptions: o, statusCode: 401),
              ),
            );
            return;
          }
          if (o.path == '/auth/login' || o.path == '/auth/enroll') {
            expect(o.data.containsKey('role'), false);
            expect(o.data['email'], 'local@example.test');
            signed = true;
          }
          h.resolve(
            Response<Json>(
              requestOptions: o,
              data: o.path == '/workspace' ? workspace() : {},
            ),
          );
        },
      );
      api.interceptors.add(mock);
      addTearDown(() => api.interceptors.remove(mock));
      await tester.pumpWidget(const TrackerApp());
      await tester.pumpAndSettle();
      expect(find.text('Dashboard'), findsNothing);
      expect(find.text('Choose a demo role'), findsNothing);
      if (!setup) {
        await tester.tap(find.text('I have an invitation code'));
        await tester.pumpAndSettle();
        expect(find.text('Invitation code'), findsOneWidget);
        await tester.tap(find.text('Back to sign in'));
        await tester.pumpAndSettle();
      }
      final fields = find.byType(TextField);
      if (setup) await tester.enterText(fields.first, 'Test Operator');
      await tester.enterText(fields.at(setup ? 1 : 0), 'local@example.test');
      await tester.enterText(fields.at(setup ? 2 : 1), 'example test input');
      if (setup) await tester.enterText(fields.last, 'example test input');
      await tester.ensureVisible(find.byType(FilledButton));
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
      expect(find.text('Total Startups'), findsOneWidget);
    });
  }
}
