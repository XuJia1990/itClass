import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:it_class/main.dart';

void main() {
  late ItClassApi previous;
  late AuthSession? previousSession;
  final attempts = <int, Map<int, String>>{};
  final statuses = <int, int>{};
  var startCalls = 0;
  var pendingGrade = false;
  var archived = false;
  http.Response ok(Object? data, {int code = 0}) => http.Response(
    jsonEncode({'code': code, 'data': data, 'msg': ''}),
    200,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );
  Map<String, Object?> page(List<Object?> rows) => {
    'list': rows,
    'total': rows.length,
  };
  List<Map<String, Object?>> questions(int attemptId) => [
    for (var id = 1; id <= 20; id++)
      {
        'paperQuestionId': id,
        'questionId': id,
        'type': 1,
        'score': 5,
        'title': id == 2 ? '問題文2' : '第08回：問題$id',
        'content': '問題文$id',
        'savedAnswer': attempts[attemptId]?[id],
        'options': [
          {'optionKey': 'A', 'content': '選択肢A$id'},
          {'optionKey': 'B', 'content': '選択肢B$id'},
        ],
      },
  ];
  setUp(() {
    previous = ItClassApi.instance;
    previousSession = ItClassSession.current;
    attempts.clear();
    statuses.clear();
    startCalls = 0;
    pendingGrade = false;
    archived = false;
    ItClassSession.current = AuthSession.fromJson({
      'schoolAccountId': 1,
      'schoolAccountType': 2,
      'accessToken': 'fixture',
    });
    final client = MockClient((request) async {
      final path = request.url.path.replaceFirst('/app-api/school/', '');
      switch (path) {
        case 'classroom/my-list':
        case 'teacher/list':
        case 'practice-question/list':
        case 'code-scoring/assignment/list':
          return ok([]);
        case 'ai-tutor/config/get':
          return ok({'autoAnswerEnabled': true});
        case 'ai-tutor/conversation/page':
        case 'chat/conversation/page':
        case 'course-video/page':
        case 'course-document/page':
          return ok(page([]));
        case 'exam/page':
          return ok(
            page([
              {
                'id': 1,
                'title': 'Flutter テスト（第1〜17回）',
                'programmingLanguage': 'FLUTTER',
                'status': archived ? 30 : 10,
                'alwaysAvailable': true,
                'latestAttemptId': attempts.isEmpty ? null : attempts.length,
                'latestAttemptStatus': statuses[attempts.length],
                'maxAttempts': 0,
                'durationMinutes': 0,
              },
            ]),
          );
        case 'exam/start':
          startCalls++;
          final active = statuses.entries
              .where((e) => e.value == 0)
              .firstOrNull;
          final id = active?.key ?? attempts.length + 1;
          attempts.putIfAbsent(id, () => {});
          statuses[id] = 0;
          return ok({
            'attemptId': id,
            'examId': 1,
            'examTitle': 'Flutter テスト（第1〜17回）',
            'status': 0,
            'questions': questions(id),
          });
        case 'exam/attempt':
          final id = int.parse(request.url.queryParameters['attemptId']!);
          return ok({
            'attemptId': id,
            'examId': 1,
            'examTitle': 'Flutter テスト（第1〜17回）',
            'status': statuses[id],
            'questions': questions(id),
          });
        case 'exam/save-answer':
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          attempts[body['attemptId']]![body['paperQuestionId']] =
              body['answerContent'];
          return ok(true);
        case 'exam/submit':
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final id = body['attemptId'] as int;
          expect(attempts[id], hasLength(20));
          statuses[id] = pendingGrade ? 20 : 30;
          return ok({'attemptId': id});
        case 'exam/attempt/page':
          return ok(
            page([
              for (final id in attempts.keys.toList().reversed)
                {
                  'id': id,
                  'examId': 1,
                  'examTitle': 'Flutter テスト（第1〜17回）',
                  'programmingLanguage': 'FLUTTER',
                  'status': statuses[id],
                  'attemptNo': id,
                  'totalScore': 100,
                  'paperTotalScore': 100,
                },
            ]),
          );
        case 'exam/result':
          if (pendingGrade) return ok(null, code: 1004002033);
          final id = int.parse(request.url.queryParameters['attemptId']!);
          return ok({
            'attemptId': id,
            'status': 30,
            'passed': true,
            'totalScore': 100,
            'paperTotalScore': 100,
            'answersVisible': true,
            'answers': [
              for (var q = 1; q <= 20; q++)
                {
                  'paperQuestionId': q,
                  'answerContent': attempts[id]?[q],
                  'referenceAnswer': 'A',
                  'analysis': '解説$q',
                  'score': 5,
                  'correct': true,
                },
            ],
          });
        default:
          throw StateError('Unexpected endpoint $path');
      }
    });
    ItClassApi.instance = ItClassApi.forTesting(client);
    addTearDown(client.close);
  });
  tearDown(() {
    ItClassApi.instance = previous;
    ItClassSession.current = previousSession;
  });

  Future<void> tap(WidgetTester t, Finder finder) async {
    await t.ensureVisible(finder);
    await t.tap(finder);
    await t.pumpAndSettle();
  }

  Future<void> mount(WidgetTester t) async {
    t.view.physicalSize = const Size(1600, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(const MaterialApp(home: StudentHomePage()));
    await t.pumpAndSettle();
    await tap(t, find.text('テスト').first);
    expect(find.text('Flutter テスト'), findsOneWidget);
    await tap(t, find.text('テスト開始'));
  }

  Future<void> complete(WidgetTester t) async {
    for (var q = 1; q <= 20; q++) {
      await tap(t, find.text('A. 選択肢A$q'));
    }
    await tap(t, find.text('テストを提出'));
  }

  void expectHistory(WidgetTester t) {
    expect(
      t
          .widget<SegmentedButton<bool>>(find.byType(SegmentedButton<bool>))
          .selected,
      {true},
    );
    expect(find.text('採点結果').hitTestable(), findsOneWidget);
    expect(t.getTopLeft(find.text('採点結果')).dy, lessThan(400));
    final historyRows = find.ancestor(
      of: find.byTooltip('採点結果を表示'),
      matching: find.byType(ListTile),
    );
    final tabRect = t.getRect(find.byType(SegmentedButton<bool>));
    expect(historyRows, findsWidgets);
    for (final row in historyRows.evaluate()) {
      final rowRect = t.getRect(find.byWidget(row.widget));
      expect(rowRect.left, greaterThanOrEqualTo(tabRect.left));
      expect(rowRect.right, lessThanOrEqualTo(tabRect.right));
    }
    expect(
      t.widgetList<ListTile>(historyRows).any((row) => row.selected),
      isTrue,
    );
    expect(find.text('結果を再確認'), findsNothing);
    expect(find.text('もう一度受験する'), findsNothing);
    expect(find.textContaining('第08回'), findsNothing);
    expect(find.textContaining('第1〜17回'), findsNothing);
    expect(find.byType(AlertDialog), findsNothing);
  }

  testWidgets(
    'submit from bottom opens history at top; taking tab resets and history reopens inline',
    (t) async {
      await mount(t);
      expect(find.text('第1問 · 問題1'), findsOneWidget);
      expect(find.text('第2問 · 問題文2'), findsOneWidget);
      expect(find.text('問題文2'), findsNothing);
      await complete(t);
      expectHistory(t);
      expect(
        find.textContaining(RegExp(r'100(?:\.0)? / 100(?:\.0)?点 · 合格')),
        findsOneWidget,
      );
      await tap(t, find.text('受験する'));
      expect(find.text('テスト開始').hitTestable(), findsOneWidget);
      expect(find.byType(CheckboxListTile), findsNothing);
      expect(startCalls, 1); // switching tabs must never create another attempt
      await tap(t, find.text('成績履歴').first);
      await tap(t, find.byTooltip('採点結果を表示'));
      expectHistory(t);
      expect(find.text('第2問 · 問題文2'), findsOneWidget);
      expect(find.text('問題文2'), findsNothing);
      expect(find.text('参考回答：A'), findsWidgets);
      await tap(t, find.text('受験する'));
      await tap(t, find.text('テスト開始'));
      expect(startCalls, 2);
      expect(attempts[1], hasLength(20));
      expect(attempts[2], isEmpty);
      expect(
        t
            .widgetList<CheckboxListTile>(find.byType(CheckboxListTile))
            .every((tile) => tile.value == false),
        isTrue,
      );
    },
  );

  testWidgets(
    'returning to take tab during an active attempt offers resume without losing choices',
    (t) async {
      await mount(t);
      await tap(t, find.text('B. 選択肢B1'));
      await tap(t, find.text('成績履歴').first);
      await tap(t, find.text('受験する'));
      expect(find.text('前回の続きから受験').hitTestable(), findsOneWidget);
      expect(find.byType(CheckboxListTile), findsNothing);
      expect(startCalls, 1);
      await tap(t, find.text('前回の続きから受験'));
      expect(startCalls, 1);
      expect(attempts[1]![1], 'B');
      expect(
        t
            .widgetList<CheckboxListTile>(find.byType(CheckboxListTile))
            .where((tile) => tile.value == true),
        hasLength(1),
      );
    },
  );

  testWidgets(
    'submitted answers awaiting grading open in history and can be left for a new exam',
    (t) async {
      pendingGrade = true;
      await mount(t);
      await complete(t);
      expectHistory(t);
      expect(find.text('提出済みです。採点結果の公開をお待ちください。'), findsOneWidget);
      expect(find.textContaining('採点結果を取得できませんでした'), findsNothing);
      await tap(t, find.text('受験する'));
      expect(find.text('テスト開始'), findsOneWidget);
    },
  );
  testWidgets('an archived exam can resume an already-started answer sheet', (
    t,
  ) async {
    await mount(t);
    await tap(t, find.text('A. 選択肢A1'));
    await t.pump(const Duration(milliseconds: 450));
    await t.pumpAndSettle();
    archived = true;
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpWidget(const MaterialApp(home: StudentHomePage()));
    await t.pumpAndSettle();
    await tap(t, find.text('テスト').first);
    await tap(t, find.text('前回の続きから受験'));
    expect(startCalls, 1);
    expect(attempts, hasLength(1));
    expect(attempts[1]?[1], 'A');
    for (var q = 2; q <= 20; q++) {
      await tap(t, find.text('A. 選択肢A$q'));
    }
    await tap(t, find.text('テストを提出'));
    expectHistory(t);
  });
}
