import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:it_class/main.dart';

void main() {
  testWidgets('teacher list keeps account number alongside contact details', (
    t,
  ) async {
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
    ItClassApi.instance = ItClassApi.forTesting(
      MockClient((r) async {
        Object? data = [];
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
        } else if (r.url.path.endsWith('/page')) {
          data = {'list': [], 'total': 0};
        }
        return http.Response(
          jsonEncode({'code': 0, 'data': data}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    await t.pumpWidget(const MaterialApp(home: TeacherHomePage()));
    await t.pumpAndSettle();
    await t.tap(find.text('システム管理').first);
    await t.pumpAndSettle();
    await t.tap(find.text('全学生').first);
    await t.pumpAndSettle();
    expect(find.text('検証学生'), findsOneWidget);
    expect(
      find.textContaining('TWS_TEST\nstudent@example.test'),
      findsOneWidget,
    );
    expect(find.textContaining('有効 · 09012345678'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
