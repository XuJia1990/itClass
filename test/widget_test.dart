import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:it_class/main.dart';
import 'session_test_support.dart';

void main() {
  late SessionStorage originalStorage;
  setUp(() {
    originalStorage = ItClassSession.storage;
    ItClassSession.storage = MemorySessionStorage();
  });
  tearDown(() async {
    await ItClassSession.pendingWrites;
    ItClassSession.storage = originalStorage;
  });
  test('AI history keeps the original answer before the teacher follow-up', () {
    final messages = chatMessagesFromAiQuestionJson({
      'questionContent': 'Javaの配列とは？',
      'aiAnswer': 'AIの説明',
      'teacherAnswer': '先生の補足',
      'effectiveAnswer': '先生の補足',
    });

    expect(messages.map((message) => message.author), [
      MessageAuthor.student,
      MessageAuthor.ai,
      MessageAuthor.teacher,
    ]);
    expect(messages.map((message) => message.text), [
      'Javaの配列とは？',
      'AIの説明',
      '先生の補足',
    ]);
  });

  test('AI history handles unanswered and teacher-only questions', () {
    final waiting = chatMessagesFromAiQuestionJson({
      'questionContent': '質問',
      'status': 20,
      'aiAnswer': '先生の確認前の草稿',
      'teacherAnswer': null,
      'effectiveAnswer': null,
    });
    final teacherOnly = chatMessagesFromAiQuestionJson({
      'questionContent': '質問',
      'teacherAnswer': '先生の回答',
      'effectiveAnswer': '先生の回答',
    });
    final aiOnly = chatMessagesFromAiQuestionJson({
      'questionContent': '質問',
      'aiAnswer': 'AIの回答',
      'effectiveAnswer': 'AIの回答',
    });

    expect(waiting.map((message) => message.author), [
      MessageAuthor.student,
      MessageAuthor.ai,
    ]);
    expect(waiting.last.text, aiAnswerPendingTeacherMessage);
    expect(aiOnly.map((message) => message.author), [
      MessageAuthor.student,
      MessageAuthor.ai,
    ]);
    expect(teacherOnly.map((message) => message.author), [
      MessageAuthor.student,
      MessageAuthor.teacher,
    ]);
  });

  test('AI ask distinguishes a real answer from teacher review', () {
    expect(
      aiAskAnswerFromJson({'status': 10, 'effectiveAnswer': 'AIの回答'}),
      'AIの回答',
    );
    expect(
      aiAskAnswerFromJson({
        'status': 10,
        'effectiveAnswer': '',
        'aiAnswer': 'AIの回答',
      }),
      'AIの回答',
    );
    expect(
      aiAskAnswerFromJson({
        'status': 20,
        'effectiveAnswer': null,
        'aiAnswer': null,
      }),
      aiAnswerPendingTeacherMessage,
    );
  });

  test('chat websocket URL uses the server root without a fragment', () {
    final uri = SchoolChatRealtime.webSocketUri('secret-token');

    expect(uri.scheme, anyOf('ws', 'wss'));
    expect(uri.path, '/infra/ws');
    expect(uri.queryParameters['token'], 'secret-token');
    expect(uri.toString(), isNot(contains('#')));
    expect(uri.path, isNot(contains('/app-api/')));
  });

  test('chat contacts are ordered by latest message and keep unread state', () {
    const contacts = [
      StudentProfile(
        '学生A',
        'JAVA教室',
        '会話履歴を開く',
        accountId: 1,
        classroomId: 10,
        email: '',
        phone: '',
      ),
      StudentProfile(
        '学生B',
        'JAVA教室',
        '会話履歴を開く',
        accountId: 2,
        classroomId: 10,
        email: '',
        phone: '',
      ),
      StudentProfile(
        '学生C',
        'JAVA教室',
        '会話履歴を開く',
        accountId: 3,
        classroomId: 10,
        email: '',
        phone: '',
      ),
    ];
    final conversations = [
      ChatConversationSummary(
        id: 100,
        classroomId: 10,
        peerAccountId: 1,
        lastMessageId: 1000,
        lastMessageContent: '古いメッセージ',
        lastMessageTime: DateTime(2026, 1, 1),
        unreadCount: 0,
      ),
      ChatConversationSummary(
        id: 200,
        classroomId: 10,
        peerAccountId: 2,
        lastMessageId: 2000,
        lastMessageContent: '新しいメッセージ',
        lastMessageTime: DateTime(2026, 1, 2),
        unreadCount: 2,
      ),
      ChatConversationSummary(
        id: 300,
        classroomId: 10,
        peerAccountId: 3,
        lastMessageId: null,
        lastMessageContent: '',
        lastMessageTime: DateTime(2026, 1, 3),
        unreadCount: 0,
      ),
    ];

    final result = mergeChatContactsWithConversations(contacts, conversations);

    expect(result.map((student) => student.name), ['学生B', '学生A', '学生C']);
    expect(result.first.lastQuestion, '新しいメッセージ');
    expect(result.first.conversationId, 200);
    expect(result.first.unreadCount, 2);
  });

  AuthSession fakeSession(int accountType) {
    return AuthSession(
      userId: accountType,
      accessToken: 'test-token',
      refreshToken: 'test-refresh-token',
      schoolAccountId: accountType,
      schoolAccountType: accountType,
      realName: accountType == schoolAccountTypeTeacher ? 'Admin' : '佐藤',
      nickname: accountType == schoolAccountTypeTeacher ? '先生A' : '学生A',
      avatar: '',
      email: accountType == schoolAccountTypeTeacher
          ? 'teacher@example.com'
          : 'student@example.com',
      mobile: '080-0000-0000',
      programmingLanguage: 'Java',
    );
  }

  test('profile updates replace session display fields', () {
    ItClassSession.current = fakeSession(schoolAccountTypeStudent);
    ItClassSession.updateProfile(
      const MemberProfile(
        realName: '佐藤',
        nickname: 'joke',
        avatar: 'https://example.com/avatar.png',
        mobile: '09012345678',
        email: 'joke@example.com',
        programmingLanguage: 'Python',
      ),
    );

    expect(ItClassSession.current?.displayName, 'joke');
    expect(ItClassSession.current?.email, 'joke@example.com');
    expect(ItClassSession.current?.programmingLanguage, 'Python');
  });

  test('practice question response keeps course and answer data', () {
    final question = SchoolPracticeQuestion.fromJson({
      'id': 11,
      'classroomId': 1,
      'courseVideoId': 4,
      'chapterNo': 1,
      'lessonTitle': 'Java入門 01',
      'programmingLanguage': 'JAVA',
      'title': 'JVMの役割',
      'content': 'JVMは何を実行しますか？',
      'options': [
        {'key': 'A', 'content': 'PDF'},
        {'key': 'B', 'content': 'バイトコード'},
      ],
      'correctOption': 'B',
      'analysis': 'JVMはバイトコードを実行します。',
      'difficulty': 1,
      'sort': 2,
    });

    expect(question.chapterNo, 1);
    expect(question.lessonTitle, 'Java入門 01');
    expect(question.options.map((option) => option.key), ['A', 'B']);
    expect(question.correctOption, 'B');
    expect(question.analysis, contains('バイトコード'));
  });

  test('classroom response keeps API language for the classroom selector', () {
    final classroom = SchoolClassroom.fromJson({
      'id': 7,
      'name': 'Webアプリ開発クラス',
      'programmingLanguage': 'PHP',
    });

    expect(classroom.id, 7);
    expect(classroom.name, 'Webアプリ開発クラス');
    expect(classroom.programmingLanguage, 'PHP');
  });

  void useDesktopViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  testWidgets('shows role login options', (tester) async {
    useDesktopViewport(tester);
    final previousStorage = ItClassSession.storage;
    ItClassSession.storage = MemorySessionStorage();
    addTearDown(() => ItClassSession.storage = previousStorage);
    ItClassSession.current = null;
    await tester.pumpWidget(const ItClassApp());
    await tester.pumpAndSettle();

    expect(find.text('IT教師'), findsOneWidget);
    expect(find.text('学生ログイン'), findsOneWidget);
    expect(find.text('先生ログイン'), findsOneWidget);
  });

  testWidgets('opens student workspace', (tester) async {
    useDesktopViewport(tester);
    ItClassSession.current = fakeSession(schoolAccountTypeStudent);
    await tester.pumpWidget(const MaterialApp(home: StudentHomePage()));
    await tester.pump();

    expect(find.text('AI会話'), findsWidgets);
    expect(find.text('コード採点'), findsWidgets);
    expect(find.text('AI教室'), findsWidgets);
    expect(find.text('テスト'), findsWidgets);
    expect(find.text('今日の学習を続けましょう'), findsOneWidget);
  });

  testWidgets('opens teacher workspace', (tester) async {
    useDesktopViewport(tester);
    ItClassSession.current = fakeSession(schoolAccountTypeTeacher);
    await tester.pumpWidget(const MaterialApp(home: TeacherHomePage()));
    await tester.pump();

    expect(find.text('学生のAI質問対応'), findsWidgets);
    expect(find.text('成績確認'), findsWidgets);
    expect(find.text('システム管理'), findsWidgets);
    expect(find.text('今日の学習を続けましょう'), findsNothing);
  });

  testWidgets('desktop side menu does not return to login page', (
    tester,
  ) async {
    useDesktopViewport(tester);
    ItClassSession.current = fakeSession(schoolAccountTypeStudent);
    await tester.pumpWidget(const MaterialApp(home: StudentHomePage()));
    await tester.pump();

    await tester.tap(find.text('AI教室'));
    await tester.pumpAndSettle();

    expect(find.text('学生ログイン'), findsNothing);
    expect(find.text('AI教室：動画学習'), findsOneWidget);
    expect(find.text('学習言語'), findsOneWidget);
    expect(find.text('教室'), findsNothing);

    expect(find.text('先生ログイン'), findsNothing);
  });
}
