part of '../main.dart';

class TeacherHomePage extends StatefulWidget {
  const TeacherHomePage({super.key});

  @override
  State<TeacherHomePage> createState() => _TeacherHomePageState();
}

class _TeacherHomePageState extends State<TeacherHomePage> {
  TeacherSection _section = TeacherSection.pendingAi;
  int? _selectedAiConversationId;
  int? _selectedQuestionId;
  int _selectedStudent = 0;
  UploadMaterialType _uploadType = UploadMaterialType.video;
  ProfileSettingSection _settingSection = ProfileSettingSection.profile;
  SystemManagementSection _systemSection =
      SystemManagementSection.createStudent;
  final _replyInput = TextEditingController();
  List<SchoolClassroom> _classrooms = const [];
  List<StudentProfile> _studentsFromApi = const [];
  List<StudentProfile> _allStudentsFromApi = const [];
  bool _loading = false;
  int _navigationRevision = 0;
  final _navigationReads = _NavigationRefreshQueue();
  late final Future<void> _initialLoad;
  bool _replySending = false;
  String? _apiError;
  StreamSubscription<ChatMessage>? _chatMessageSubscription;
  StreamSubscription<void>? _aiQuestionSubscription;
  bool _questionsLoading = false;
  bool _questionsReloadQueued = false;
  String? _aiQuestionsError;
  String? _aiHistoryError;
  bool _aiHistoryLoading = false;
  int _aiHistoryGeneration = 0;
  int _questionWriteVersion = 0;

  final List<TeacherAiConversation> _aiConversations = [];
  final List<TeacherRequest> _requests = [];
  final Map<int, String> _replyDrafts = {};

  List<StudentProfile> get _teacherStudents => _studentsFromApi;
  TeacherAiConversation? get _selectedAiConversation => _aiConversations
      .where((item) => item.id == _selectedAiConversationId)
      .firstOrNull;
  TeacherRequest? get _selectedRequest => _requests
      .where((item) => item.questionId == _selectedQuestionId)
      .firstOrNull;

  void _sortAiConversations() {
    _aiConversations.sort((a, b) {
      if ((a.waitingCount > 0) != (b.waitingCount > 0)) {
        return a.waitingCount > 0 ? -1 : 1;
      }
      final latest = (b.lastMessageTime?.millisecondsSinceEpoch ?? 0).compareTo(
        a.lastMessageTime?.millisecondsSinceEpoch ?? 0,
      );
      return latest == 0 ? b.id.compareTo(a.id) : latest;
    });
  }

  String _aiStudentName(TeacherAiConversation conversation) {
    if (conversation.studentNickname.isNotEmpty) {
      return conversation.studentNickname;
    }
    if (conversation.studentAccountId == null) return conversation.student;
    final nickname = _allStudentsFromApi
        .where((student) => student.accountId == conversation.studentAccountId)
        .firstOrNull
        ?.nickname;
    return nickname == null || nickname.isEmpty
        ? conversation.student
        : nickname;
  }

  void _setReplyTarget(int? id) {
    if (_selectedQuestionId == id) return;
    final previous = _selectedQuestionId;
    if (previous != null) _replyDrafts[previous] = _replyInput.text;
    _selectedQuestionId = id;
    _replyInput.text = _replyDrafts[id] ?? '';
  }

  void _setAiConversation(int? id) {
    if (_selectedAiConversationId == id) return;
    _selectedAiConversationId = id;
    _setReplyTarget(null);
    _requests.clear();
    _aiHistoryError = null;
    _aiHistoryLoading = false;
    _aiHistoryGeneration++;
  }

  Future<void> _selectAiConversation(int id) async {
    if (_replySending) return;
    setState(() => _setAiConversation(id));
    await _loadAiHistory(id);
  }

  @override
  void initState() {
    super.initState();
    _chatMessageSubscription = SchoolChatRealtime.instance.messages.listen(
      _handleRealtimeChatMessage,
    );
    _aiQuestionSubscription = SchoolChatRealtime.instance.aiQuestionChanges
        .listen((_) => unawaited(_reloadAiQuestions()));
    _initialLoad = _loadTeacherData();
  }

  @override
  void dispose() {
    unawaited(_chatMessageSubscription?.cancel());
    unawaited(_aiQuestionSubscription?.cancel());
    _navigationReads.dispose();
    _replyInput.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _ResponsiveShell(
      profileName: '${ItClassSession.current?.displayName ?? ''}（先生）',
      profileRole: '先生',
      profileAvatar: ItClassSession.current?.avatar ?? '',
      showLearningReminder: false,
      activeIndex: TeacherSection.values.indexOf(_section),
      items: _teacherMenu,
      notificationIndices: {
        if (_aiConversations.any(
          (conversation) => conversation.waitingCount > 0,
        ))
          TeacherSection.pendingAi.index,
        if (_teacherStudents.any((student) => student.unreadCount > 0))
          TeacherSection.studentMessages.index,
      },
      onSelect: (index) {
        final section = TeacherSection.values[index];
        setState(() {
          _section = section;
          _navigationRevision++;
        });
        unawaited(
          _navigationReads.run(section, () async {
            await _initialLoad;
            if (mounted) await _refreshSection(section);
          }),
        );
      },
      onLogout: _logout,
      middle: _teacherMiddlePanel(),
      content: _NavigationRefreshScope(
        revision: _navigationRevision,
        child: _teacherContent(),
      ),
    );
  }

  String _chatStudentEmail(StudentProfile contact) {
    if (contact.email.isNotEmpty) return contact.email;
    if (contact.accountId == null) return '';
    final student = _allStudentsFromApi
        .where((item) => item.accountId == contact.accountId)
        .firstOrNull;
    final email = student?.email.trim() ?? '';
    return email.contains('@') ? email : '';
  }

  Widget? _teacherMiddlePanel() {
    switch (_section) {
      case TeacherSection.pendingAi:
        return _HistoryPanel(
          title: '学生のAI会話',
          actionLabel:
              '${_aiConversations.fold(0, (sum, item) => sum + item.waitingCount)}件未対応',
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _questionsLoading || _replySending
                    ? null
                    : _reloadAiQuestions,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('会話一覧を更新'),
              ),
            ),
            if (_aiQuestionsError != null)
              Text(
                _aiQuestionsError!,
                style: const TextStyle(color: _AppPalette.coral),
              ),
            if (_apiError != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  _apiError!,
                  style: const TextStyle(color: _AppPalette.coral),
                ),
              ),
            if (_aiConversations.isEmpty)
              const _InlineNotice(
                tone: _NoticeTone.warning,
                title: 'AI会話はありません',
                message: '学生のAI会話がここに表示されます。',
              ),
            for (final conversation in _aiConversations)
              _CompactListCard(
                selected: _selectedAiConversationId == conversation.id,
                title: conversation.title,
                subtitle: [
                  _aiStudentName(conversation),
                  conversation.studentAccountNo,
                ].where((value) => value.isNotEmpty).join(' · '),
                detail: conversation.waitingCount > 0
                    ? '${conversation.waitingCount}件未回答'
                    : 'AI会話',
                showNotificationDot: conversation.waitingCount > 0,
                notificationLabel: '先生未回答の質問あり',
                onTap: () => unawaited(_selectAiConversation(conversation.id)),
              ),
          ],
        );
      case TeacherSection.studentMessages:
        return _HistoryPanel(
          title: '学生',
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _loading ? null : _reloadChatStudents,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('会話一覧を更新'),
              ),
            ),
            if (_teacherStudents.isEmpty)
              const _InlineNotice(
                tone: _NoticeTone.warning,
                title: '会話はありません',
                message: '学生からの相談はここに表示されます。',
              ),
            for (var i = 0; i < _teacherStudents.length; i++)
              _CompactListCard(
                selected: _selectedStudent == i,
                title: _teacherStudents[i].name,
                subtitle: [
                  _teacherStudents[i].status,
                  _chatStudentEmail(_teacherStudents[i]),
                ].where((value) => value.isNotEmpty).join('\n'),
                detail: _teacherStudents[i].lastQuestion,
                showNotificationDot: _teacherStudents[i].unreadCount > 0,
                onTap: () => _selectChatStudent(i),
              ),
          ],
        );
      case TeacherSection.codeScoring:
        return null;
      case TeacherSection.system:
        return _HistoryPanel(
          title: '学生管理',
          children: [
            _CompactListCard(
              selected: _systemSection == SystemManagementSection.createStudent,
              title: '新規学生作成',
              subtitle: 'アカウントとパスワード',
              detail: 'ここで学生名、メール、初期パスワード、連絡先を入力します。',
              onTap: () => setState(
                () => _systemSection = SystemManagementSection.createStudent,
              ),
            ),
            _CompactListCard(
              selected: _systemSection == SystemManagementSection.allStudents,
              title: '全学生',
              subtitle: 'アカウント一覧',
              detail: '全学生のアカウント、メール、連絡先を確認します。',
              onTap: () => setState(
                () => _systemSection = SystemManagementSection.allStudents,
              ),
            ),
          ],
        );
      case TeacherSection.settings:
        return _settingsMiddlePanel(
          selected: _settingSection,
          onSelect: (section) => setState(() => _settingSection = section),
        );
      case TeacherSection.relearning:
        return _HistoryPanel(
          title: '教材管理',
          children: [
            _CompactListCard(
              selected: _uploadType == UploadMaterialType.video,
              title: '動画アップロード',
              subtitle: '共通の授業動画',
              detail: '登録・公開状態の切り替え',
              onTap: () =>
                  setState(() => _uploadType = UploadMaterialType.video),
            ),
            _CompactListCard(
              selected: _uploadType == UploadMaterialType.pdf,
              title: '文書教材アップロード',
              subtitle: '文書教材',
              detail: 'PDF、PowerPoint、Word をアップロードし、文書学習に反映します。',
              onTap: () => setState(() => _uploadType = UploadMaterialType.pdf),
            ),
            _CompactListCard(
              selected: _uploadType == UploadMaterialType.test,
              title: 'テスト作成',
              subtitle: '選択問題',
              detail: '問題を作成・確認し、テストを公開します。',
              onTap: () =>
                  setState(() => _uploadType = UploadMaterialType.test),
            ),
          ],
        );
    }
  }

  Widget _teacherContent() {
    switch (_section) {
      case TeacherSection.pendingAi:
        final conversation = _selectedAiConversation;
        if (_loading && conversation == null) {
          return const Center(child: CircularProgressIndicator());
        }
        if (conversation == null) {
          return const Center(
            child: _InlineNotice(
              tone: _NoticeTone.warning,
              title: 'AI会話がありません',
              message: '学生のAI会話を選択すると、質問と回答の履歴を確認できます。',
            ),
          );
        }
        return _TeacherAiConversationWorkspace(
          conversation: conversation,
          student: _aiStudentName(conversation),
          questions: _requests,
          selectedQuestion: _selectedRequest,
          loading: _aiHistoryLoading,
          error: _aiHistoryError,
          controller: _replyInput,
          sending: _replySending,
          onSelectQuestion: (id) => setState(() => _setReplyTarget(id)),
          onReload: () => unawaited(_loadAiHistory(conversation.id)),
          onSubmit: () => unawaited(_answerRequest()),
        );
      case TeacherSection.codeScoring:
        return const _TeacherGradingWorkspace();
      case TeacherSection.studentMessages:
        if (_loading && _teacherStudents.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }
        if (_teacherStudents.isEmpty) {
          return const Center(
            child: _InlineNotice(
              tone: _NoticeTone.warning,
              title: '学生データがありません',
              message: '学生からの相談はここに表示されます。',
            ),
          );
        }
        final student =
            _teacherStudents[_selectedStudent.clamp(
              0,
              _teacherStudents.length - 1,
            )];
        return _TeacherChatWorkspace(
          student: student,
          email: _chatStudentEmail(student),
          onRead: (conversationId) {
            if (!mounted) return;
            setState(
              () => _studentsFromApi = _studentsFromApi
                  .map(
                    (student) => student.conversationId == conversationId
                        ? student.copyWith(unreadCount: 0)
                        : student,
                  )
                  .toList(),
            );
          },
        );
      case TeacherSection.relearning:
        return _LearningUploadWorkspace(
          type: _uploadType,
          classrooms: _classrooms,
        );
      case TeacherSection.system:
        return _UserRoleManagementWorkspace(
          section: _systemSection,
          allStudents: _allStudentsFromApi,
          onChanged: _loadTeacherData,
        );
      case TeacherSection.settings:
        return _ProfileSettingsWorkspace(
          roleTitle: '先生設定',
          roleSubtitle: 'プロフィール、アイコン、連絡先、パスワードを変更できます。',
          initialRealName: ItClassSession.current?.realName ?? '',
          initialNickname: ItClassSession.current?.nickname ?? '',
          initialEmail: ItClassSession.current?.email ?? '',
          initialPhone: ItClassSession.current?.mobile ?? '',
          initialAvatar: ItClassSession.current?.avatar ?? '',
          initialProgrammingLanguage:
              ItClassSession.current?.programmingLanguage ?? '',
          section: _settingSection,
          onProfileChanged: (profile) {
            setState(() => ItClassSession.updateProfile(profile));
          },
        );
    }
  }

  void _updateAiConversationCount(int id, {DateTime? lastMessageTime}) {
    final index = _aiConversations.indexWhere((item) => item.id == id);
    if (index < 0) return;
    _aiConversations[index] = _aiConversations[index].copyWith(
      waitingCount: _requests.where((item) => item.waitingForTeacher).length,
      lastMessageTime: lastMessageTime,
    );
    _sortAiConversations();
  }

  Future<void> _loadAiHistory(int conversationId) async {
    if (_replySending) {
      _questionsReloadQueued = true;
      return;
    }
    final generation = ++_aiHistoryGeneration;
    final writeVersion = _questionWriteVersion;
    setState(() {
      _aiHistoryLoading = true;
      _aiHistoryError = null;
    });
    try {
      final history = await ItClassApi.instance.teacherAiConversationQuestions(
        conversationId,
      );
      if (!mounted ||
          generation != _aiHistoryGeneration ||
          _selectedAiConversationId != conversationId) {
        return;
      }
      if (_replySending || writeVersion != _questionWriteVersion) {
        _questionsReloadQueued = true;
        return;
      }
      setState(() {
        _requests
          ..clear()
          ..addAll(history);
        if (!_requests.any((item) => item.questionId == _selectedQuestionId)) {
          final next =
              _requests.where((item) => item.waitingForTeacher).firstOrNull ??
              _requests.lastOrNull;
          _setReplyTarget(next?.questionId);
        }
        _updateAiConversationCount(conversationId);
      });
    } catch (error) {
      if (mounted && generation == _aiHistoryGeneration) {
        if (_aiConversationUnavailable(error)) {
          setState(() {
            _aiConversations.removeWhere((item) => item.id == conversationId);
            _setAiConversation(_aiConversations.firstOrNull?.id);
          });
          final next = _selectedAiConversationId;
          if (next != null) await _loadAiHistory(next);
        } else {
          setState(
            () => _aiHistoryError = '会話履歴を更新できませんでした：${userFacingError(error)}',
          );
        }
      }
    } finally {
      if (mounted && generation == _aiHistoryGeneration) {
        setState(() => _aiHistoryLoading = false);
      }
    }
  }

  bool _aiConversationUnavailable(Object error) =>
      error is ApiException &&
      (error.code == 1040012002 || error.code == 1040012004);

  Future<void> _answerRequest() async {
    final text = _replyInput.text.trim();
    final request = _selectedRequest;
    final conversationId = _selectedAiConversationId;
    if (text.isEmpty ||
        _replySending ||
        request?.questionId == null ||
        conversationId == null) {
      return;
    }
    final questionId = request!.questionId!;
    var saved = false;
    setState(() => _replySending = true);
    try {
      await ItClassApi.instance.replyAiQuestion(
        questionId: questionId,
        answer: text,
      );
      if (!mounted) return;
      saved = true;
      _questionWriteVersion++;
      setState(() {
        final index = _requests.indexWhere(
          (item) => item.questionId == questionId,
        );
        if (index >= 0) {
          _requests[index] = _requests[index].copyWith(
            waitingForTeacher: false,
            aiAnswer: request.waitingForTeacher ? '' : null,
            teacherAnswer: text,
            teacherReplies: [
              ..._requests[index].teacherReplies,
              ChatMessage.teacher(
                text,
                senderAccountId: ItClassSession.current?.schoolAccountId,
                senderName: ItClassSession.current?.displayName ?? '',
              ),
            ],
          );
          _updateAiConversationCount(
            conversationId,
            lastMessageTime: DateTime.now(),
          );
        }
        if (_selectedQuestionId == questionId &&
            _replyInput.text.trim() == text) {
          _replyInput.clear();
          _replyDrafts.remove(questionId);
        }
      });
      _showAiReplyNotice('学生への回答を保存しました。');
    } catch (error) {
      if (!mounted) return;
      _showAiReplyNotice('回答を保存できませんでした：${userFacingError(error)}');
      if (_aiConversationUnavailable(error)) _questionsReloadQueued = true;
    } finally {
      if (mounted) setState(() => _replySending = false);
    }
    if (!mounted) return;
    if (saved || _questionsReloadQueued) {
      await _reloadAiQuestions();
      if (saved &&
          mounted &&
          (_aiQuestionsError != null || _aiHistoryError != null)) {
        _showAiReplyNotice('回答は保存されました。履歴の更新に失敗しました。');
      }
    }
  }

  void _showAiReplyNotice(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 150),
        ),
      );
  }

  Future<void> _reloadAiQuestions() async {
    if (_questionsLoading || _replySending) {
      _questionsReloadQueued = true;
      return;
    }
    setState(() {
      _questionsLoading = true;
      _questionsReloadQueued = false;
      _aiQuestionsError = null;
    });
    try {
      final writeVersion = _questionWriteVersion;
      final conversations = await ItClassApi.instance.teacherAiConversations();
      if (!mounted) return;
      if (_replySending || writeVersion != _questionWriteVersion) {
        _questionsReloadQueued = true;
        return;
      }
      setState(() {
        _aiConversations
          ..clear()
          ..addAll(conversations);
        _sortAiConversations();
        if (_selectedAiConversation == null) {
          _setAiConversation(_aiConversations.firstOrNull?.id);
        }
      });
      final conversationId = _selectedAiConversationId;
      if (conversationId != null) await _loadAiHistory(conversationId);
    } catch (error) {
      if (mounted) {
        setState(
          () => _aiQuestionsError = 'AI会話を更新できませんでした：${userFacingError(error)}',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _questionsLoading = false);
        if (_questionsReloadQueued && !_replySending) {
          unawaited(_reloadAiQuestions());
        }
      }
    }
  }

  Future<void> _refreshSection(TeacherSection section) async {
    try {
      switch (section) {
        case TeacherSection.pendingAi:
          await _reloadAiQuestions();
        case TeacherSection.studentMessages:
          await _reloadChatStudents();
        case TeacherSection.relearning:
          final classrooms = await ItClassApi.instance.myClassrooms();
          if (mounted) setState(() => _classrooms = classrooms);
        case TeacherSection.system:
          final students = await ItClassApi.instance.simpleStudents();
          if (mounted) setState(() => _allStudentsFromApi = students);
        case TeacherSection.codeScoring:
        case TeacherSection.settings:
          // These workspaces refresh themselves through _NavigationRefreshScope.
          break;
      }
    } catch (error) {
      if (mounted && _section == section) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('更新できませんでした：${userFacingError(error)}')),
        );
      }
    }
  }

  Future<void> _loadTeacherData() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _apiError = null;
    });
    final errors = <String>[];
    Future<void> load<T>(
      String label,
      Future<T> Function() fetch,
      void Function(T) apply,
    ) async {
      try {
        final data = await fetch();
        if (mounted) setState(() => apply(data));
      } catch (error) {
        errors.add('$label：${userFacingError(error)}');
      }
    }

    await Future.wait([
      load(
        '教室',
        ItClassApi.instance.myClassrooms,
        (value) => _classrooms = value,
      ),
      _reloadAiQuestions(),
      load(
        '学生',
        ItClassApi.instance.simpleStudents,
        (value) => _allStudentsFromApi = value,
      ),
      load('会話', () => ItClassApi.instance.chatContacts(), (value) {
        final selected = _selectedChatConversationId;
        _studentsFromApi = value;
        _selectedStudent = _indexOfConversation(value, selected);
      }),
    ]);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _apiError = errors.isEmpty
          ? null
          : '一部のデータを読み込めませんでした。\n${errors.join('\n')}';
    });
  }

  int? get _selectedChatConversationId {
    if (_studentsFromApi.isEmpty) return null;
    return _studentsFromApi[_selectedStudent.clamp(
          0,
          _studentsFromApi.length - 1,
        )]
        .conversationId;
  }

  int _indexOfConversation(List<StudentProfile> students, int? conversationId) {
    if (students.isEmpty || conversationId == null) return 0;
    final index = students.indexWhere(
      (student) => student.conversationId == conversationId,
    );
    return index < 0 ? 0 : index;
  }

  void _selectChatStudent(int index) {
    setState(() {
      _selectedStudent = index;
    });
  }

  void _handleRealtimeChatMessage(ChatMessage message) {
    if (!mounted || message.author != MessageAuthor.student) return;
    final selectedConversationId = _selectedChatConversationId;
    final index = _studentsFromApi.indexWhere(
      (student) => student.conversationId == message.conversationId,
    );
    if (index < 0) {
      unawaited(_reloadChatStudents());
      return;
    }
    final current = _studentsFromApi[index];
    final updated = current.copyWith(
      lastQuestion: message.text,
      unreadCount: current.unreadCount + 1,
      lastMessageTime: DateTime.now(),
    );
    final students = List<StudentProfile>.of(_studentsFromApi)
      ..removeAt(index)
      ..insert(0, updated);
    setState(() {
      _studentsFromApi = students;
      _selectedStudent = _indexOfConversation(students, selectedConversationId);
    });
  }

  Future<void> _reloadChatStudents() async {
    try {
      final contacts = await ItClassApi.instance.chatContacts();
      if (!mounted) return;
      final selectedConversationId = _selectedChatConversationId;
      final students = contacts;
      setState(() {
        _studentsFromApi = students;
        _selectedStudent = _indexOfConversation(
          students,
          selectedConversationId,
        );
      });
    } catch (error) {
      debugPrint('[itClass chat] contact refresh failed: $error');
    }
  }

  Future<void> _logout() async {
    await ItClassApi.instance.logout();
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }
}
