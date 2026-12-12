import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:it_class/main.dart';

void main() {
  testWidgets(
    'student management shows contact details and rejects duplicate emails',
    (t) async {
      final previous = ItClassApi.instance;
      final session = ItClassSession.current;
      addTearDown(() {
        ItClassApi.instance = previous;
        ItClassSession.current = session;
      });
      t.view.physicalSize = const Size(1600, 1000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      ItClassSession.current = AuthSession.fromJson({
        'userId': 1,
        'schoolAccountId': 1,
        'schoolAccountType': 1,
        'accessToken': 'test',
        'nickname': '先生',
      });
      final createRequests = <http.Request>[];
      ItClassApi.instance = ItClassApi.forTesting(
        MockClient((r) async {
          Object? data = [];
          var code = 0;
          if (r.url.path.endsWith('/student/list-simple')) {
            data = [
              {
                'id': 2,
                'accountNo': 'TWS_TEST',
                'realName': '検証学生',
                'email': 'student@example.test',
                'mobile': '09012345678',
                'status': 0,
              },
            ];
          } else if (r.url.path.endsWith('/create-student')) {
            createRequests.add(r);
            code = 1004001004;
          } else if (r.url.path.endsWith('/page')) {
            data = {'list': [], 'total': 0};
          }
          return http.Response(
            jsonEncode({'code': code, 'data': data}),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );
      await t.pumpWidget(const MaterialApp(home: TeacherHomePage()));
      await t.pumpAndSettle();
      await t.tap(find.text('学生管理').first);
      await t.pumpAndSettle();
      await t.tap(find.text('全学生').first);
      await t.pumpAndSettle();
      expect(find.text('検証学生'), findsOneWidget);
      expect(
        find.textContaining('TWS_TEST\nstudent@example.test'),
        findsOneWidget,
      );
      expect(find.textContaining('有効 · 09012345678'), findsOneWidget);

      await t.tap(find.text('新規学生作成'));
      await t.pumpAndSettle();
      Finder input(String label) => find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.labelText == label,
      );
      final email = input('学生アカウント / メール');
      final create = find.widgetWithText(FilledButton, '学生アカウントを作成');
      final error = find.text('このメールアドレスはすでに登録されています。');
      await t.enterText(input('学生名'), '新規学生');
      await t.enterText(input('初期パスワード'), 'local-password');
      await t.enterText(email, ' STUDENT@example.test ');
      await t.tap(create);
      await t.pumpAndSettle();
      expect(error, findsOneWidget);
      expect(createRequests, isEmpty);

      await t.enterText(email, 'other@example.test');
      await t.pumpAndSettle();
      expect(error, findsNothing);
      await t.tap(create);
      await t.pumpAndSettle();
      expect(error, findsOneWidget);
      expect(createRequests, hasLength(1));
      expect(t.widget<TextField>(email).controller!.text, 'other@example.test');
      expect(t.takeException(), isNull);
    },
  );
}
