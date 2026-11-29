import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:it_class/main.dart';

const warning = '未回答の問題があります。すべての問題に回答してから提出してください。';
http.Response ok(Object? data, {int code = 0, String msg = ''}) =>
    http.Response(
      jsonEncode({'code': code, 'data': data, 'msg': msg}),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
void main() {
  late ItClassApi previous;
  late AuthSession? session;
  final saved = <int, String>{};
  final submitted = <Map<String, dynamic>>[];
  final writes = <Map<String, dynamic>>[];
  final active = <int, int>{};
  var overlappingWrites = false;
  var secondType = 1;
  var failAfterWrite = false;
  var failSave = false;
  var failSubmit = false;
  var hasPrevious = false;
  var resumeCalls = 0;
  var attemptStatus = 0;
  DateTime? deadline;
  Completer<void>? saving;
  setUp(() {
    previous = ItClassApi.instance;
    session = ItClassSession.current;
    saved.clear();
    submitted.clear();
    writes.clear();
    active.clear();
    overlappingWrites = false;
    secondType = 1;
    failSave = false;
    failSubmit = false;
    hasPrevious = false;
    resumeCalls = 0;
    attemptStatus = 0;
    deadline = null;
    failAfterWrite = false;
    saving = null;
    ItClassSession.current = AuthSession.fromJson({
      'schoolAccountId': 1,
      'schoolAccountType': 2,
      'accessToken': 'fixture',
    });
    final client = MockClient((r) async {
      final path = r.url.path.replaceFirst('/app-api/school/', '');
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
          return ok({'list': [], 'total': 0});
        case 'exam/page':
          return ok({
            'list': [
              {
                'id': 1,
                'title': '保存確認テスト',
                'programmingLanguage': 'JAVA',
                'status': 10,
                'alwaysAvailable': true,
                'durationMinutes': 0,
                'maxAttempts': 0,
                if (hasPrevious) 'latestAttemptId': 1,
                if (hasPrevious) 'latestAttemptStatus': 0,
                'latestAttemptDeadlineTime': deadline?.millisecondsSinceEpoch,
              },
            ],
            'total': 1,
          });
        case 'exam/attempt':
        case 'exam/start':
          if (path == 'exam/attempt') {
            resumeCalls++;
            if (deadline != null && !DateTime.now().isBefore(deadline!)) {
              attemptStatus = 30;
            }
          }
          return ok({
            'attemptId': 1,
            'examId': 1,
            'status': attemptStatus,
            'autoSubmitted': attemptStatus == 30,
            'deadlineTime': deadline?.millisecondsSinceEpoch,
            'questions': [
              for (final id in [11, 12])
                {
                  'paperQuestionId': id,
                  'questionId': id,
                  'type': id == 12 ? secondType : 1,
                  'title': '問題$id',
                  'content': '選択してください$id',
                  'score': 5,
                  'savedAnswer': saved[id],
                  'options': id == 12 && secondType == 4
                      ? []
                      : [
                          {'optionKey': 'A', 'content': '選択肢A$id'},
                          {'optionKey': 'B', 'content': '選択肢B$id'},
                        ],
                },
            ],
          });
        case 'exam/save-answer':
          final body = Map<String, dynamic>.from(jsonDecode(r.body));
          writes.add(body);
          final id = body['paperQuestionId'] as int;
          active[id] = (active[id] ?? 0) + 1;
          if (active[id]! > 1) overlappingWrites = true;
          if (saving != null) await saving!.future;
          active[id] = active[id]! - 1;
          if (failSave) return ok(null, code: 500);
          saved[id] = body['answerContent'];
          if (failAfterWrite) return ok(null, code: 500);
          return ok(true);
        case 'exam/submit':
          if (failSubmit) return ok(null, code: 500);
          final body = Map<String, dynamic>.from(jsonDecode(r.body));
          for (final answer in body['answers']) {
            expect(saved[answer['paperQuestionId']], answer['answerContent']);
          }
          submitted.add(body);
          attemptStatus = 30;
          return ok({'attemptId': 1});
        case 'exam/result':
          return ok({
            'attemptId': 1,
            'status': 30,
            'passed': true,
            'totalScore': 10,
            'paperTotalScore': 10,
            'answers': [],
          });
        case 'exam/attempt/page':
          return ok({
            'list': [
              {
                'id': 1,
                'examId': 1,
                'examTitle': '保存確認テスト',
                'programmingLanguage': 'JAVA',
                'status': attemptStatus,
                'attemptNo': 1,
                'totalScore': 10,
                'paperTotalScore': 10,
              },
            ],
            'total': 1,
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
    ItClassSession.current = session;
  });
  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Future<void> mount(WidgetTester t) async {
    t.view.physicalSize = const Size(1600, 1200);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(const MaterialApp(home: StudentHomePage()));
    await t.pumpAndSettle();
    await tap(t, find.text('テスト').first);
    await tap(
      t,
      find.text(
        hasPrevious
            ? deadline != null && !DateTime.now().isBefore(deadline!)
                  ? '前回の提出結果を確認'
                  : '前回の続きから受験'
            : 'テスト開始',
      ),
    );
  }

  Finder card(int id) =>
      find.ancestor(of: find.text('選択してください$id'), matching: find.byType(Card));
  Future<void> choose(WidgetTester t, int id, {String key = 'A'}) =>
      tap(t, find.text('$key. 選択肢$key$id'));
  Future<void> rejected(WidgetTester t) async {
    await tap(t, find.text('テストを提出'));
    expect(find.text(warning).hitTestable(), findsOneWidget);
    expect(submitted, isEmpty);
  }

  testWidgets(
    'one pending save never disables other questions or changing the answer',
    (t) async {
      await mount(t);
      saving = Completer<void>();
      await choose(t, 11);
      expect(find.text('自動保存済み'), findsNothing);
      expect(find.text('保存中…'), findsNothing);
      expect(
        t
            .widgetList<CheckboxListTile>(find.byType(CheckboxListTile))
            .every((tile) => tile.onChanged != null),
        isTrue,
      );
      await choose(t, 12, key: 'B');
      await choose(t, 11, key: 'B');
      saving!.complete();
      await t.pumpAndSettle();
      expect(saved, {11: 'B', 12: 'B'});
    },
  );

  testWidgets(
    'unexpired previous attempt resumes saved answers and remains editable',
    (t) async {
      hasPrevious = true;
      deadline = DateTime.now().add(const Duration(minutes: 10));
      saved[11] = 'A';
      await mount(t);
      expect(resumeCalls, 1);
      expect(
        t
            .widgetList<CheckboxListTile>(find.byType(CheckboxListTile))
            .where((tile) => tile.value == true),
        hasLength(1),
      );
      await choose(t, 12, key: 'B');
      expect(saved, {11: 'A', 12: 'B'});
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'expired partial attempt automatically finalizes without missing-answer validation',
    (t) async {
      deadline = DateTime.now().subtract(const Duration(minutes: 1));
      saved[11] = 'A';
      await mount(t);
      expect(resumeCalls, 2);
      expect(
        submitted,
        isEmpty,
      ); // status check uses the server's saved answers
      expect(writes, isEmpty);
      expect(find.text(warning), findsNothing);
      expect(find.textContaining('保存済みの回答を自動提出しました'), findsOneWidget);
      expect(find.text('もう一度受験する'), findsNothing);
      expect(find.text('結果を再確認'), findsNothing);
      expect(
        t
            .widget<SegmentedButton<bool>>(find.byType(SegmentedButton<bool>))
            .selected,
        {true},
      );
      expect(find.text('採点結果').hitTestable(), findsOneWidget);
      expect(
        t
            .widgetList<CheckboxListTile>(find.byType(CheckboxListTile))
            .every((tile) => tile.onChanged == null),
        isTrue,
      );
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'stale resume button opens the completed previous attempt instead of starting another',
    (t) async {
      hasPrevious = true;
      deadline = DateTime.now().subtract(const Duration(minutes: 1));
      saved[11] = 'B';
      await mount(t);
      expect(resumeCalls, 2);
      expect(find.text('もう一度受験する'), findsNothing);
      expect(find.text('採点結果').hitTestable(), findsOneWidget);
      expect(writes, isEmpty);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets('submit failure still shows a toast and permits retry', (
    t,
  ) async {
    await mount(t);
    await choose(t, 11);
    await choose(t, 12);
    failSubmit = true;
    await tap(t, find.text('テストを提出'));
    expect(
      find
          .descendant(
            of: find.byType(SnackBar),
            matching: find.textContaining('提出に失敗しました'),
          )
          .hitTestable(),
      findsOneWidget,
    );
    expect(submitted, isEmpty);
    failSubmit = false;
    await tap(t, find.text('テストを提出'));
    expect(submitted, hasLength(1));
  });

  testWidgets(
    'selections auto-save; missing answers warn; final choice submits',
    (t) async {
      await mount(t);
      expect(find.text('回答を保存'), findsNothing);
      await rejected(t);
      await choose(t, 11);
      expect(saved, {11: 'A'});
      await rejected(t);
      await choose(t, 11, key: 'B');
      await choose(t, 12);
      await tap(t, find.text('テストを提出'));
      expect(saved, {11: 'B', 12: 'A'});
      expect(submitted.single['answers'], [
        {'paperQuestionId': 11, 'answerContent': 'B'},
        {'paperQuestionId': 12, 'answerContent': 'A'},
      ]);
      expect(find.text('テストを提出しました。採点結果は「成績履歴」で確認できます。'), findsOneWidget);
    },
  );

  testWidgets(
    'rapid changes serialize saves and submit waits for the latest choice',
    (t) async {
      await mount(t);
      saving = Completer<void>();
      await choose(t, 11);
      await choose(t, 11, key: 'B');
      await choose(t, 12);
      expect(writes.where((a) => a['paperQuestionId'] == 11), hasLength(1));
      await tap(t, find.text('テストを提出'));
      expect(submitted, isEmpty);
      expect(find.text(warning), findsNothing);
      expect(find.text('提出中…'), findsOneWidget);
      saving!.complete();
      await t.pumpAndSettle();
      expect(overlappingWrites, false);
      expect(saved, {11: 'B', 12: 'A'});
      expect(submitted.single['answers'][0]['answerContent'], 'B');
    },
  );

  testWidgets(
    'failed auto-save shows connection feedback and submit retries latest answers',
    (t) async {
      await mount(t);
      failSave = true;
      await choose(t, 11);
      await choose(t, 12);
      await tap(t, find.text('テストを提出'));
      expect(submitted, isEmpty);
      expect(find.text(warning), findsNothing);
      expect(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.text('回答を保存できませんでした。通信状況を確認して、もう一度提出してください。'),
        ),
        findsOneWidget,
      );
      failSave = false;
      await tap(t, find.text('テストを提出'));
      expect(saved, {11: 'A', 12: 'A'});
      expect(submitted, hasLength(1));
    },
  );

  testWidgets(
    'uncertain save retries even when reverting to an older acknowledged choice',
    (t) async {
      await mount(t);
      await choose(t, 11);
      failAfterWrite = true;
      await choose(t, 11, key: 'B');
      expect(saved[11], 'B');
      failAfterWrite = false;
      await choose(t, 11);
      expect(saved[11], 'A');
      await choose(t, 12);
      await tap(t, find.text('テストを提出'));
      expect(submitted.single['answers'][0]['answerContent'], 'A');
    },
  );

  testWidgets(
    'clearing single or multiple selections persists and blocks submission',
    (t) async {
      secondType = 2;
      await mount(t);
      await choose(t, 11);
      await choose(t, 12);
      await choose(t, 12, key: 'B');
      expect(saved[12], '["A","B"]');
      await choose(t, 11);
      expect(saved[11], '');
      await rejected(t);
      await choose(t, 11, key: 'B');
      await choose(t, 12);
      await choose(t, 12, key: 'B');
      expect(saved[12], '[]');
      await rejected(t);
      await choose(t, 12, key: 'B');
      await tap(t, find.text('テストを提出'));
      expect(submitted.single['answers'][1]['answerContent'], '["B"]');
    },
  );

  testWidgets(
    'reopening restores auto-saved choices and allows changing them',
    (t) async {
      await mount(t);
      await choose(t, 11);
      await choose(t, 12, key: 'B');
      await t.pumpWidget(const SizedBox());
      await mount(t);
      expect(find.text('自動保存済み'), findsNothing);
      expect(
        t
            .widgetList<CheckboxListTile>(find.byType(CheckboxListTile))
            .where((tile) => tile.value == true),
        hasLength(2),
      );
      await choose(t, 11, key: 'B');
      await tap(t, find.text('テストを提出'));
      expect(saved, {11: 'B', 12: 'B'});
      expect(submitted, hasLength(1));
    },
  );

  testWidgets(
    'written answers debounce saves and submit flushes the latest text',
    (t) async {
      secondType = 4;
      await mount(t);
      await choose(t, 11);
      final field = find.descendant(
        of: card(12),
        matching: find.byType(TextFormField),
      );
      await t.ensureVisible(field);
      await t.enterText(field, 'first');
      await t.pump(const Duration(milliseconds: 100));
      await t.enterText(field, 'latest');
      await t.pump(const Duration(milliseconds: 100));
      expect(writes.where((a) => a['paperQuestionId'] == 12), isEmpty);
      await tap(t, find.text('テストを提出'));
      expect(saved[12], 'latest');
      expect(submitted.single['answers'][1]['answerContent'], 'latest');
    },
  );
}
