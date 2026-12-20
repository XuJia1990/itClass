import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:it_class/main.dart';

void main() {
  late ItClassApi originalApi;
  late AuthSession? originalSession;
  late MockClient client;
  final requests = <http.Request>[];
  var languages = <String>[];
  var documents = <Map<String, Object>>[];
  Completer<void>? documentsGate;
  int? examStatus;
  var examTitle = '公開済みのテスト';
  var titleExists = false;
  var legacyExamApi = false;
  var examQuestions = <Map<String, Object>>[];
  setUp(() {
    originalApi = ItClassApi.instance;
    originalSession = ItClassSession.current;
    languages = ['Flutter', 'PHP'];
    documentsGate = null;
    examStatus = null;
    examTitle = '公開済みのテスト';
    titleExists = false;
    legacyExamApi = false;
    examQuestions = [
      {'id': 71, 'questionTitle': '最初の問題'},
      {'id': 72, 'questionTitle': '残す問題'},
    ];
    documents = [
      {'id': 1, 'title': 'JAVA講義資料', 'programmingLanguage': 'JAVA'},
      {'id': 2, 'title': 'PHP講義資料', 'programmingLanguage': 'PHP'},
      {'id': 3, 'title': 'Flutter講義資料1', 'programmingLanguage': ' FLUTTER '},
      {'id': 4, 'title': 'Flutter講義資料2', 'programmingLanguage': 'Flutter'},
    ];
    requests.clear();
    ItClassSession.current = AuthSession.fromJson({
      'userId': 27,
      'schoolAccountId': 27,
      'schoolAccountType': 1,
      'accessToken': 'test-only',
      'realName': '担当先生',
    });
    client = MockClient((request) async {
      requests.add(request);
      final path = request.url.path;
      if (legacyExamApi &&
          (path.endsWith('/exam-teacher/exam/title-exists') ||
              path.endsWith('/exam-teacher/exam/add-question'))) {
        return http.Response(
          jsonEncode({'code': 404, 'msg': 'Endpoint not found'}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      Object data;
      if (path.endsWith('/classroom/my-list')) {
        data = [
          for (var i = 0; i < languages.length; i++)
            {
              'id': i + 1,
              'name': languages[i],
              'programmingLanguage': languages[i],
            },
        ];
      } else if (path.endsWith('/classroom/available-list')) {
        fail('Upload filters must not use the global classroom catalog');
      } else if (path.endsWith('/course-document/page')) {
        await documentsGate?.future;
        data = {'list': documents, 'total': documents.length};
      } else if (path.endsWith('/question/generate')) {
        data = [
          {
            'title': 'Flutter確認問題',
            'content': 'Widgetとは？',
            'options': [
              {'optionKey': 'A', 'content': 'UIの構成要素', 'correct': true},
              {'optionKey': 'B', 'content': 'データベース', 'correct': false},
            ],
          },
        ];
      } else if (path.endsWith('/exam-teacher/exam/title-exists')) {
        data = titleExists;
      } else if (path.endsWith('/exam-teacher/exam/add-question')) {
        data = 73;
      } else if (path.endsWith('/exam/start')) {
        data = {
          'attemptId': 1,
          'examId': 31,
          'examTitle': examTitle,
          'status': 0,
          'questions': [
            for (final question in examQuestions)
              {
                'paperQuestionId': question['id'],
                'questionId': question['id'],
                'title': question['questionTitle'],
                'content': question['questionContent'],
                'type': 1,
                'score': 10,
                'options': [
                  for (final key in ['A', 'B', 'C', 'D'])
                    {'optionKey': key, 'content': key.toLowerCase()},
                ],
              },
          ],
        };
      } else if (path.endsWith('/exam-teacher/exam/save') &&
          examStatus != null) {
        final exam = jsonDecode(request.body) as Map<String, dynamic>;
        examTitle = exam['title'] as String;
        data = 31;
      } else if (path.endsWith('/save')) {
        data = 999;
      } else if (path.endsWith('/infra/file/upload')) {
        data = 'https://example.invalid/uploaded-resource';
      } else if (path.endsWith('/teacher-create')) {
        data = 901;
      } else if (path.endsWith('/teacher-page')) {
        data = {
          'list': [
            for (final language
                in request.url.queryParameters['programmingLanguages']!.split(
                  ',',
                ))
              {
                'id': language.hashCode.abs(),
                'title': '$language教材',
                'programmingLanguage': language,
                'status': 0,
                'chapterNo': 1,
              },
          ],
          'total': 41,
        };
      } else if (path.endsWith('/exam-teacher/exam/questions')) {
        data = examQuestions;
      } else if (path.endsWith('/exam-teacher/exam/question')) {
        examQuestions.removeWhere(
          (question) =>
              '${question['id']}' ==
              request.url.queryParameters['paperQuestionId'],
        );
        data = true;
      } else if (path.endsWith('/exam-teacher/exam/delete')) {
        examStatus = null;
        data = true;
      } else if (path.endsWith('/exam-teacher/exam/close')) {
        examStatus = 20;
        data = true;
      } else if (path.endsWith('/exam-teacher/exam/get') &&
          examStatus != null) {
        data = {
          'id': 31,
          'title': examTitle,
          'status': examStatus,
          'editable': true,
          'version': 2,
          'paperId': 23,
          'durationMinutes': 15,
          'passScore': 5,
          'maxAttempts': 3,
          'shuffleOptions': true,
        };
      } else if (path.endsWith('/exam-teacher/exam/page') &&
          examStatus != null) {
        data = {
          'list': [
            {
              'id': 31,
              'title': examTitle,
              'status': examStatus,
              'editable': true,
            },
          ],
          'total': 1,
        };
      } else if (path.endsWith('/page')) {
        data = {'list': [], 'total': 0};
      } else if (path.endsWith('/list-simple')) {
        data = [];
      } else {
        fail('Unexpected endpoint $path');
      }
      return http.Response(
        jsonEncode({'code': 0, 'data': data, 'msg': ''}),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    ItClassApi.instance = ItClassApi.forTesting(client);
  });
  tearDown(() {
    ItClassApi.instance = originalApi;
    ItClassSession.current = originalSession;
    client.close();
  });

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    if (find.byType(AlertDialog).evaluate().isNotEmpty) {
      // The queued upload stays busy behind its metadata dialog.
      await tester.pump(const Duration(milliseconds: 400));
    } else {
      await tester.pumpAndSettle();
    }
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        finder,
        350,
        scrollable: find
            .descendant(
              of: find.byType(ListView).last,
              matching: find.byType(Scrollable),
            )
            .first,
      );
    }
    await tester.ensureVisible(finder);
    await settle(tester);
    await tester.tap(finder);
    await settle(tester);
    expect(tester.takeException(), isNull);
  }

  Future<void> mount(WidgetTester tester, double width) async {
    tester.view.physicalSize = Size(width, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: TeacherHomePage()));
    await tester.pumpAndSettle();
    if (width < 980) await tap(tester, find.byTooltip('Open navigation menu'));
    await tap(tester, find.text('教材管理・テスト作成'));
  }

  Future<void> selectLanguage(WidgetTester tester, String language) async {
    if (find.byType(DropdownButtonFormField<String>).evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        find.byType(DropdownButtonFormField<String>),
        -350,
        scrollable: find
            .descendant(
              of: find.byType(ListView).last,
              matching: find.byType(Scrollable),
            )
            .first,
      );
    }
    await tap(tester, find.byType(DropdownButtonFormField<String>));
    await tap(tester, find.text(language).last);
  }

  Future<void> selectType(
    WidgetTester tester,
    String type,
    double width,
  ) async {
    if (width < 980) await tap(tester, find.byTooltip('一覧・絞り込み'));
    await tap(tester, find.text(type));
    if (width < 980) await tap(tester, find.byTooltip('一覧を閉じる'));
  }

  http.Request last(String ending) =>
      requests.lastWhere((request) => request.url.path.endsWith(ending));

  Finder field(String label) => find.byWidgetPredicate(
    (widget) => widget is TextField && widget.decoration?.labelText == label,
  );
  String fieldValue(WidgetTester tester, String label) =>
      tester.widget<TextField>(field(label)).controller!.text;
  Finder lessonPicker() => find.byWidgetPredicate(
    (widget) =>
        widget is DropdownButtonFormField<int> &&
        widget.decoration.labelText == 'AI生成の参考教材（任意）',
  );

  Future<void> reveal(WidgetTester tester, Finder finder) async {
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        finder,
        300,
        scrollable: find
            .descendant(
              of: find.byType(ListView).last,
              matching: find.byType(Scrollable),
            )
            .first,
      );
    }
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
  }

  Future<void> pickMaterial(WidgetTester tester, String extension) async {
    const channel = MethodChannel('miguelruivo.flutter.plugins.filepicker');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      expect(call.method, 'custom');
      expect(call.arguments['allowedExtensions'], contains(extension));
      return [
        {
          'name': 'lesson.$extension',
          'size': 4,
          'bytes': Uint8List.fromList([116, 101, 115, 116]),
        },
      ];
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    await tap(tester, find.text('ファイルを選択'));
    await tester.pumpAndSettle();
    await tap(tester, find.text('アップロード'));
  }

  void expectUploadLanguage(String language) {
    final display = find.byKey(const ValueKey('upload-language-display'));
    expect(
      find.descendant(of: display, matching: find.text(language)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: display, matching: find.byType(EditableText)),
      findsNothing,
    );
  }

  Future<void> expectMaterialLanguage(
    WidgetTester tester,
    String language,
  ) async {
    final input = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byKey(const ValueKey('upload-language-display')),
    );
    await tester.ensureVisible(input);
    await settle(tester);
    expect(
      find.descendant(of: input, matching: find.text(language)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: input, matching: find.byType(EditableText)),
      findsNothing,
    );
  }

  for (final material in [
    ('動画アップロード', 'mp4', 'course-video'),
    ('文書教材アップロード', 'pdf', 'course-document'),
  ]) {
    testWidgets(
      '${material.$1} defaults and create payload use current filter',
      (tester) async {
        languages = ['Flutter', 'JAVA', 'PHP'];
        await mount(tester, 1280);
        await selectType(tester, material.$1, 1280);
        // All defaults to the first assigned language, not a hardcoded Java.
        await pickMaterial(tester, material.$2);
        await expectMaterialLanguage(tester, 'Flutter');
        await tap(tester, find.text('閉じる'));
        expect(
          requests.where((r) => r.url.path.endsWith('/infra/file/upload')),
          isEmpty,
        );

        for (final language in ['PHP', 'Flutter', 'JAVA']) {
          await selectLanguage(tester, language);
          // Opening the same queued file again must use the latest filter.
          await tap(tester, find.text('アップロード'));
          await expectMaterialLanguage(tester, language);
          await tap(tester, find.widgetWithText(FilledButton, '保存'));
          final payload =
              jsonDecode(last('/${material.$3}/teacher-create').body) as Map;
          expect(payload['programmingLanguage'], language);
          expect(payload['teacherAccountIds'], [27]);
          expect(payload['fileName'], 'lesson.${material.$2}');
          expect(payload['classroomId'], isNull);
          expect(find.byType(AlertDialog), findsNothing);
          if (language != 'JAVA') {
            await pickMaterial(tester, material.$2);
            await tap(tester, find.text('閉じる'));
          }
        }
        expect(
          requests
              .where((r) => r.url.path.endsWith('/infra/file/upload'))
              .length,
          3,
        );
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  for (final width in [1280.0, 390.0]) {
    testWidgets(
      'upload language scope follows teacher courses across tabs at $width',
      (tester) async {
        await mount(tester, width);
        final dropdown = tester.widget<DropdownButton<String>>(
          find.byType(DropdownButton<String>),
        );
        expect(dropdown.value, '');
        expect(dropdown.items!.map((item) => item.value), [
          '',
          'Flutter',
          'PHP',
        ]);
        expect(
          last(
            '/course-video/teacher-page',
          ).url.queryParameters['programmingLanguages'],
          'Flutter,PHP',
        );
        await tap(tester, find.widgetWithText(OutlinedButton, '次へ'));
        expect(
          last('/course-video/teacher-page').url.queryParameters['pageNo'],
          '2',
        );
        await selectLanguage(tester, 'Flutter');
        expect(
          last(
            '/course-video/teacher-page',
          ).url.queryParameters['programmingLanguages'],
          'Flutter',
        );
        expect(
          last('/course-video/teacher-page').url.queryParameters['pageNo'],
          '1',
        );
        expect(find.text('PHP教材'), findsNothing);
        await selectType(tester, '文書教材アップロード', width);
        expect(
          last(
            '/course-document/teacher-page',
          ).url.queryParameters['programmingLanguages'],
          'Flutter',
        );
        await selectType(tester, 'テスト作成', width);
        await reveal(tester, find.text('試験'));
        expect(find.text('試験'), findsOneWidget);
        expect(find.byType(SegmentedButton<bool>), findsNothing);
        expect(
          last(
            '/exam-teacher/exam/page',
          ).url.queryParameters['programmingLanguages'],
          'Flutter',
        );
        expect(find.widgetWithText(ChoiceChip, '問題'), findsNothing);
        expect(find.widgetWithText(ChoiceChip, '試験用紙'), findsNothing);
        expect(find.text('タイトルで検索'), findsNothing);
        await tap(tester, find.byTooltip('一覧を再読み込み'));
        await selectLanguage(tester, 'すべて');
        expect(
          last(
            '/exam-teacher/exam/page',
          ).url.queryParameters['programmingLanguages'],
          'Flutter,PHP',
        );
        final examReads = requests.where(
          (r) => r.url.path.endsWith('/exam-teacher/exam/page'),
        );
        expect(examReads.length, greaterThanOrEqualTo(3));
        expect(
          examReads.map((r) => r.url.queryParameters['mine']),
          everyElement('true'),
        );
        expect(
          requests.where(
            (r) => RegExp(
              r'/exam-teacher/(paper|question)/page$',
            ).hasMatch(r.url.path),
          ),
          isEmpty,
        );
        final count = requests.length;
        await tester.pump(const Duration(seconds: 30));
        expect(requests.length, count, reason: 'No background request loop');
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets('a published exam can be edited and ended from the editor', (
    tester,
  ) async {
    examStatus = 10;
    await mount(tester, 1280);
    await selectType(tester, 'テスト作成', 1280);
    await reveal(tester, find.text('公開済みのテスト'));
    expect(find.byTooltip('試しに受験'), findsOneWidget);

    final edit = find.byTooltip('最新の内容を取得して編集');
    await tap(tester, edit);
    expect(find.text('試験を編集'), findsOneWidget);
    expect(find.text('選択肢をランダムにする'), findsNothing);
    expect(fieldValue(tester, 'タイトル'), '公開済みのテスト');
    await tester.enterText(field('タイトル'), '更新したテスト');
    await tap(tester, find.widgetWithText(FilledButton, '保存'));
    final payload =
        jsonDecode(last('/exam-teacher/exam/save').body)
            as Map<String, dynamic>;
    expect(payload['title'], '更新したテスト');
    expect(payload['paperId'], 23);
    expect(payload['maxAttempts'], 3);
    expect(payload['shuffleOptions'], isFalse);
    expect(find.text('更新したテスト'), findsOneWidget);

    await tap(tester, edit);
    final close = find.widgetWithText(TextButton, '試験を終了');
    final writes = requests.where((r) => r.method == 'PUT');
    await tap(tester, close);
    expect(find.text('試験を終了しますか？'), findsOneWidget);
    await tap(tester, find.widgetWithText(TextButton, '戻る'));
    expect(writes, isEmpty);

    await tap(tester, close);
    await tap(tester, find.widgetWithText(FilledButton, '試験を終了'));
    final request = writes.single;
    expect(request.url.path, endsWith('/exam-teacher/exam/close'));
    expect(request.url.queryParameters['id'], '31');
    expect(find.text('終了'), findsOneWidget);
    expect(close, findsNothing);
    expect(find.byTooltip('試しに受験'), findsNothing);
    expect(edit, findsOneWidget);
  });

  testWidgets(
    'teacher with no teaching languages never loads all shared resources',
    (tester) async {
      languages = [];
      await mount(tester, 1280);
      expect(find.text('担当する学習言語が登録されていません。'), findsOneWidget);
      expect(
        requests.where((r) => r.url.path.endsWith('/teacher-page')),
        isEmpty,
      );
      await selectType(tester, 'テスト作成', 1280);
      expect(
        requests.where((r) => r.url.path.endsWith('/exam-teacher/exam/page')),
        isEmpty,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('adds a multiline question to the selected exam', (tester) async {
    examStatus = 10;
    await mount(tester, 1280);
    await selectType(tester, 'テスト作成', 1280);
    await reveal(tester, find.text('公開済みのテスト'));
    await tap(tester, find.byTooltip('問題を追加'));
    expect(find.text('問題を追加'), findsOneWidget);
    await tester.enterText(field('問題文'), 'コードの出力は？');
    final answer = field('選択肢 1');
    expect(tester.widget<TextField>(answer).maxLines, isNull);
    await tester.enterText(answer, '1行目\n2行目');
    for (var i = 2; i <= 4; i++) {
      await tester.enterText(field('選択肢 $i'), '他の回答 $i');
    }
    await tap(tester, find.widgetWithText(FilledButton, '追加する'));

    final request = last('/exam-teacher/exam/add-question');
    expect(request.url.queryParameters['id'], '31');
    final payload = jsonDecode(request.body) as Map;
    expect(payload['title'], 'コードの出力は？');
    expect(payload['content'], 'コードの出力は？');
    expect((payload['options'] as List).first['content'], '1行目\n2行目');
    expect(find.text('試験に問題を追加しました。'), findsOneWidget);
    expect(find.byTooltip('最新の内容を取得して編集'), findsOneWidget);
  });

  testWidgets('manual test creation saves the question text as its title', (
    tester,
  ) async {
    const fullTitle = 'Flutter入門 01：講義資料 テスト3回';
    await mount(tester, 1280);
    await selectType(tester, 'テスト作成', 1280);
    await reveal(tester, field('テスト名'));
    await tester.enterText(field('テスト名'), fullTitle);
    await tap(tester, find.text('先生の問題を追加'));
    await reveal(tester, field('問題文'));
    await tester.enterText(field('問題文'), 'aaaa');
    for (var i = 1; i <= 4; i++) {
      await reveal(tester, field('選択肢 $i'));
      await tester.enterText(field('選択肢 $i'), '回答 $i');
    }
    await tap(tester, find.text('確認済みテストを保存'));
    final payload = jsonDecode(last('/question/save').body) as Map;
    expect(payload['title'], 'aaaa');
    expect(payload['content'], 'aaaa');
    expect((jsonDecode(last('/exam/save').body) as Map)['title'], fullTitle);
  });

  testWidgets('teacher trial displays manual question content only once', (
    tester,
  ) async {
    examStatus = 10;
    examTitle = 'Flutter入門 01：講義資料 テスト3回';
    final longContent = '${List.filled(100, 'c').join()}\n次の行も全文表示する';
    examQuestions = [
      {'id': 71, 'questionTitle': '$examTitle 第1問', 'questionContent': 'aaaa'},
      {'id': 72, 'questionTitle': 'bbbb', 'questionContent': 'bbbb'},
      {
        'id': 73,
        'questionTitle': longContent.substring(0, 80),
        'questionContent': longContent,
      },
      {'id': 74, 'questionTitle': 'Flutterの基本', 'questionContent': 'Widgetとは？'},
    ];
    await mount(tester, 1280);
    await selectType(tester, 'テスト作成', 1280);
    await reveal(tester, find.text(examTitle));
    await tap(tester, find.byTooltip('試しに受験'));
    expect(find.text('第1問 · aaaa'), findsOneWidget);
    expect(find.text('第2問 · bbbb'), findsOneWidget);
    expect(find.text('aaaa'), findsNothing);
    expect(find.text('bbbb'), findsNothing);
    expect(find.textContaining('$examTitle 第1問'), findsNothing);
    expect(find.text('A. a'), findsWidgets);
    await reveal(tester, find.text('第3問 · $longContent'));
    expect(find.text('第3問 · $longContent'), findsOneWidget);
    expect(find.text('第3問 · ${longContent.substring(0, 80)}'), findsNothing);
    expect(find.text(longContent), findsNothing);
    await reveal(tester, find.text('第4問 · Flutterの基本'));
    expect(find.text('第4問 · Flutterの基本'), findsOneWidget);
    expect(find.text('Widgetとは？'), findsOneWidget);
  });

  testWidgets('removes a selected question from the existing exam', (
    tester,
  ) async {
    examStatus = 10;
    await mount(tester, 1280);
    await selectType(tester, 'テスト作成', 1280);
    await reveal(tester, find.text('公開済みのテスト'));
    await tap(tester, find.byTooltip('問題の一覧・削除'));
    expect(find.text('最初の問題'), findsOneWidget);
    await tap(tester, find.byTooltip('問題を削除').first);
    expect(find.text('この問題を削除しますか？'), findsOneWidget);
    await tap(tester, find.text('削除する'));
    final request = last('/exam-teacher/exam/question');
    expect(request.method, 'DELETE');
    expect(request.url.queryParameters, {'id': '31', 'paperQuestionId': '71'});
    expect(find.text('最初の問題'), findsNothing);
    expect(find.text('残す問題'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final width in [1280.0, 390.0]) {
    testWidgets('owner can delete the whole published exam at $width', (
      tester,
    ) async {
      examStatus = 10;
      await mount(tester, width);
      await selectType(tester, 'テスト作成', width);
      final delete = find.byTooltip('試験を削除');
      await reveal(tester, delete);
      expect(find.byTooltip('問題の一覧・削除'), findsOneWidget);

      await tap(tester, delete);
      expect(find.text('試験を削除しますか？'), findsOneWidget);
      expect(find.textContaining('「公開済みのテスト」'), findsOneWidget);
      await tap(tester, find.text('キャンセル'));
      expect(requests.where((r) => r.method == 'DELETE'), isEmpty);

      await tap(tester, delete);
      await tap(tester, find.widgetWithText(FilledButton, '試験を削除'));
      final request = last('/exam-teacher/exam/delete');
      expect(request.method, 'DELETE');
      expect(request.url.queryParameters, {'id': '31'});
      expect(find.text('試験を削除しました。'), findsOneWidget);
      expect(find.text('公開済みのテスト'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('regenerated questions cannot save under a duplicate test name', (
    tester,
  ) async {
    titleExists = true;
    await mount(tester, 1280);
    await selectType(tester, 'テスト作成', 1280);
    final generate = find.text('AIで選択問題を生成');
    await tap(tester, generate);
    await tap(tester, generate);
    final save = find.text('確認済みテストを保存');
    await tap(tester, save);

    expect(
      last('/exam-teacher/exam/title-exists').url.queryParameters['title'],
      'Flutter講義資料1 テスト',
    );
    expect(find.text('同じテスト名がすでに使われています。\n「Flutter講義資料1 テスト」'), findsOneWidget);
    expect(save, findsOneWidget);
    expect(requests.where((r) => r.url.path.endsWith('/save')), isEmpty);
  });

  testWidgets(
    'changing reference material keeps the complete typed test name',
    (tester) async {
      const fullTitle = 'Flutter入門 01：講義資料 テスト3回';
      await mount(tester, 1280);
      await selectType(tester, 'テスト作成', 1280);
      await reveal(tester, field('テスト名'));
      await tester.enterText(field('テスト名'), fullTitle);
      await tap(tester, lessonPicker());
      await tap(tester, find.text('Flutter講義資料2').last);
      await tap(tester, find.text('AIで選択問題を生成'));
      await tap(tester, find.text('確認済みテストを保存'));

      expect(
        last('/exam-teacher/exam/title-exists').url.queryParameters['title'],
        fullTitle,
      );
      expect(
        (jsonDecode(last('/exam-teacher/exam/save').body) as Map)['title'],
        fullTitle,
      );
    },
  );

  testWidgets('older servers still check own test names and save new names', (
    tester,
  ) async {
    legacyExamApi = true;
    examStatus = 10;
    examTitle = 'FLUTTER講義資料1 テスト';
    await mount(tester, 1280);
    await selectType(tester, 'テスト作成', 1280);
    await tap(tester, find.text('AIで選択問題を生成'));
    final save = find.text('確認済みテストを保存');
    await tap(tester, save);

    final fallback = last('/exam-teacher/exam/page').url.queryParameters;
    expect(fallback['mine'], 'true');
    expect(fallback.containsKey('programmingLanguages'), isFalse);
    expect(find.text('同じテスト名がすでに使われています。\n「Flutter講義資料1 テスト」'), findsOneWidget);
    expect(requests.where((r) => r.url.path.endsWith('/save')), isEmpty);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await reveal(tester, field('テスト名'));
    await tester.enterText(field('テスト名'), '別のテスト名');
    await tap(tester, save);
    final payload = jsonDecode(last('/exam-teacher/exam/save').body) as Map;
    expect(payload['title'], '別のテスト名');
  });

  testWidgets(
    'All uses first assigned language for test materials and saved payload',
    (tester) async {
      await mount(tester, 1280);
      await selectType(tester, 'テスト作成', 1280);
      expectUploadLanguage('Flutter');
      expect(fieldValue(tester, '制限時間（分・任意）'), isEmpty);
      expect(find.textContaining('受験可能回数'), findsNothing);
      expect(find.textContaining('制限なし'), findsNothing);
      expect(find.text('担当講師（1名以上・複数選択可）'), findsNothing);
      await reveal(tester, lessonPicker());
      expect(fieldValue(tester, 'テスト名'), 'Flutter講義資料1 テスト');
      expect(fieldValue(tester, '分類'), 'Flutter');
      await tap(tester, lessonPicker());
      expect(find.text('JAVA講義資料'), findsNothing);
      expect(find.text('PHP講義資料'), findsNothing);
      await tap(tester, find.text('Flutter講義資料2').last);
      expect(fieldValue(tester, 'テスト名'), 'Flutter講義資料2 テスト');
      await tap(tester, find.text('AIで選択問題を生成'));
      final generate = jsonDecode(last('/question/generate').body) as Map;
      expect(generate['programmingLanguage'], 'Flutter');
      expect(generate['topic'], 'Flutter講義資料2');
      expect(generate['requirements'], 'itClass 先生画面から生成');
      await tap(tester, find.text('確認済みテストを保存'));
      final question = jsonDecode(last('/question/save').body) as Map;
      final paper = jsonDecode(last('/paper/save').body) as Map;
      final exam = jsonDecode(last('/exam/save').body) as Map;
      expect(question['programmingLanguage'], 'Flutter');
      expect(paper['programmingLanguage'], 'Flutter');
      expect(paper['description'], 'Flutter');
      expect(exam['paperId'], 999);
      expect(exam['title'], 'Flutter講義資料2 テスト');
      expect(exam['description'], 'Flutter');
      expect(exam['durationMinutes'], 0);
      expect(exam['maxAttempts'], 0);
      for (final payload in [question, paper, exam]) {
        expect(payload.containsKey('teacherAccountIds'), isFalse);
      }
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'all course materials send every chapter of the selected language to AI',
    (tester) async {
      documents = [
        for (var chapter = 1; chapter <= 17; chapter++)
          {
            'id': 100 + chapter,
            'title': 'Flutter講義資料$chapter',
            'description': 'Flutter第$chapter回の内容',
            'chapterNo': chapter,
            'programmingLanguage': 'Flutter',
          },
        {
          'id': 90,
          'title': 'PHP講義資料',
          'chapterNo': 1,
          'programmingLanguage': 'PHP',
        },
      ];
      await mount(tester, 1280);
      await selectType(tester, 'テスト作成', 1280);
      await tap(tester, lessonPicker());
      await tap(tester, find.text('全教材（第1〜17回）'));
      expect(fieldValue(tester, 'テスト名'), 'Flutter 総合テスト（第1〜17回）');

      await tap(tester, find.text('AIで選択問題を生成'));
      final payload = jsonDecode(last('/question/generate').body) as Map;
      expect(payload['programmingLanguage'], 'Flutter');
      expect(payload['topic'], 'Flutter 全教材（第1〜17回）');
      expect(payload['count'], 3);
      final requirements = payload['requirements'] as String;
      final references =
          jsonDecode(requirements.split('\n参考教材一覧：').last) as List;
      expect(references, [
        for (var chapter = 1; chapter <= 17; chapter++)
          {
            'chapterNo': chapter,
            'title': 'Flutter講義資料$chapter',
            'description': 'Flutter第$chapter回の内容',
          },
      ]);
      expect(find.text('確認済みテストを保存'), findsOneWidget);
    },
  );

  testWidgets(
    'language changes reset defaults and no-material language never uses Java',
    (tester) async {
      languages = ['Flutter', 'PHP', 'Ruby'];
      await mount(tester, 1280);
      await selectType(tester, 'テスト作成', 1280);
      await selectLanguage(tester, 'Flutter');
      await reveal(tester, lessonPicker());
      expect(fieldValue(tester, 'テスト名'), 'Flutter講義資料1 テスト');
      await selectLanguage(tester, 'PHP');
      expectUploadLanguage('PHP');
      await reveal(tester, lessonPicker());
      expect(fieldValue(tester, 'テスト名'), 'PHP講義資料 テスト');
      expect(fieldValue(tester, '分類'), 'PHP');
      await selectLanguage(tester, 'Ruby');
      expectUploadLanguage('Ruby');
      await reveal(tester, lessonPicker());
      expect(fieldValue(tester, 'テスト名'), 'Ruby テスト');
      expect(fieldValue(tester, '分類'), 'Ruby');
      expect(
        tester.widget<DropdownButtonFormField<int>>(lessonPicker()).onChanged,
        isNull,
      );
      await reveal(tester, find.text('AIで選択問題を生成'));
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'AIで選択問題を生成'),
            )
            .onPressed,
        isNull,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'late material response uses current language and tab reload preserves edits',
    (tester) async {
      await mount(tester, 1280);
      documentsGate = Completer<void>();
      // Keep the document request pending while changing the filter.
      await tester.tap(find.text('テスト作成'));
      await tester.pump();
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Flutter').last);
      await tester.pump();
      documentsGate!.complete();
      await tester.pumpAndSettle();
      await reveal(tester, lessonPicker());
      expect(fieldValue(tester, 'テスト名'), 'Flutter講義資料1 テスト');
      await tester.enterText(field('テスト名'), 'カスタム試験名');
      await tester.enterText(field('分類'), '第1章');
      await selectType(tester, '動画アップロード', 1280);
      await selectType(tester, 'テスト作成', 1280);
      await reveal(tester, lessonPicker());
      expect(fieldValue(tester, 'テスト名'), 'カスタム試験名');
      expect(fieldValue(tester, '分類'), '第1章');
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'changing language protects unsaved questions and cancel restores filter',
    (tester) async {
      await mount(tester, 1280);
      await selectLanguage(tester, 'Flutter');
      await selectType(tester, 'テスト作成', 1280);
      await tap(tester, find.text('AIで選択問題を生成'));
      await selectLanguage(tester, 'PHP');
      expect(find.text('学習言語を変更しますか？'), findsOneWidget);
      await tap(tester, find.text('キャンセル'));
      expect(
        tester
            .widget<DropdownButton<String>>(find.byType(DropdownButton<String>))
            .value,
        'Flutter',
      );
      await selectLanguage(tester, 'PHP');
      await tap(tester, find.text('変更する'));
      expectUploadLanguage('PHP');
      await reveal(tester, lessonPicker());
      expect(fieldValue(tester, 'テスト名'), 'PHP講義資料 テスト');
      expect(find.text('確認済みテストを保存'), findsNothing);
      await tap(tester, find.text('AIで選択問題を生成'));
      await selectLanguage(tester, 'すべて');
      expect(find.text('学習言語を変更しますか？'), findsOneWidget);
      await tap(tester, find.text('変更する'));
      expectUploadLanguage('Flutter');
      await reveal(tester, lessonPicker());
      expect(fieldValue(tester, 'テスト名'), 'Flutter講義資料1 テスト');
      expect(find.text('確認済みテストを保存'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
