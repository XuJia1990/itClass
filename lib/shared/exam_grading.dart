part of '../main.dart';

String _learningLanguageLabel(String value) =>
    value.trim().toUpperCase() == 'FLUTTER' ? 'Flutter' : value.trim();

List<String> _uniqueLanguages(Iterable<String> values) {
  final result = <String, String>{};
  for (final value in values) {
    if (value.trim().isNotEmpty) {
      result.putIfAbsent(value.trim().toUpperCase(), () => value.trim());
    }
  }
  return result.values.toList()
    ..sort((a, b) => a.toUpperCase().compareTo(b.toUpperCase()));
}

class _LearningLanguageFilter extends StatelessWidget {
  const _LearningLanguageFilter({
    required this.languages,
    required this.value,
    required this.onChanged,
    this.includeAll = true,
    this.decoration = const InputDecoration(labelText: '学習言語 / 教室'),
  });
  final List<String> languages;
  final String? value;
  final ValueChanged<String?> onChanged;
  final bool includeAll;
  final InputDecoration decoration;
  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String>(
    key: ValueKey('language-filter-$value'),
    initialValue: value ?? (includeAll ? '' : languages.firstOrNull),
    isExpanded: true,
    decoration: decoration,
    hint: const Text('選択できる学習言語はありません'),
    items: [
      if (includeAll) const DropdownMenuItem(value: '', child: Text('すべて')),
      for (final language in _uniqueLanguages([...languages, ?value]))
        DropdownMenuItem(
          value: language,
          child: Text(_learningLanguageLabel(language)),
        ),
    ],
    onChanged: !includeAll && languages.isEmpty
        ? null
        : (value) => onChanged(value == '' ? null : value),
  );
}

String _attemptStatus(dynamic value) => switch (_asInt(value)) {
  0 => '受験中',
  10 || 20 => '採点待ち',
  30 => '採点済み',
  _ => '未確認',
};

class _TeacherGradingWorkspace extends StatefulWidget {
  const _TeacherGradingWorkspace({this.onTotalChanged});
  final ValueChanged<int>? onTotalChanged;
  @override
  State<_TeacherGradingWorkspace> createState() =>
      _TeacherGradingWorkspaceState();
}

class _TeacherGradingWorkspaceState extends State<_TeacherGradingWorkspace>
    with _NavigationRefresh<_TeacherGradingWorkspace> {
  @override
  Future<void> onNavigationRefresh() async {
    await _loadClassrooms();
    if (!mounted) return;
    final languages = _uniqueLanguages(
      _classrooms.map((room) => room.programmingLanguage),
    );
    if (_language != null && !languages.contains(_language)) _language = null;
    await _load();
  }

  List<Map<String, dynamic>> _rows = [];
  List<SchoolClassroom> _classrooms = [];
  int _page = 1;
  int _total = 0;
  int? _status;
  String? _language;
  bool _loading = false;
  String? _error;
  int _generation = 0;
  @override
  void initState() {
    super.initState();
    unawaited(refreshFromNavigation());
  }

  Future<void> _loadClassrooms() async {
    try {
      final rooms = await ItClassApi.instance.myClassrooms();
      if (mounted) setState(() => _classrooms = rooms);
    } catch (_) {
      /* The attempt list can still be refreshed independently. */
    }
  }

  Future<void> _load({int? page}) async {
    final generation = ++_generation;
    setState(() {
      _page = page ?? _page;
      _loading = true;
      _error = null;
    });
    try {
      final result = await ItClassApi.instance.teacherAttemptPage(
        pageNo: _page,
        status: _status,
        programmingLanguage: _language,
      );
      if (mounted && generation == _generation) {
        setState(() {
          _rows = result.list;
          _total = result.total;
        });
        widget.onTotalChanged?.call(result.total);
      }
    } catch (error) {
      if (mounted && generation == _generation) {
        setState(() => _error = userFacingError(error));
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _open(Map<String, dynamic> row) async {
    final changed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _GradeAttemptDialog(
        attemptId: _asInt(row['id'])!,
        title:
            '${row['studentRealName'] ?? row['studentAccountNo'] ?? ''} · ${row['examTitle'] ?? ''}',
      ),
    );
    if (changed == true && mounted) await _load();
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      const _SectionHeader(
        icon: Icons.fact_check_outlined,
        title: '答案の採点',
        subtitle: '学生が提出した答案を確認・採点します。',
      ),
      const SizedBox(height: 24),
      Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final stacked = constraints.maxWidth < 540;
              return Wrap(
                spacing: 16,
                runSpacing: 16,
                crossAxisAlignment: WrapCrossAlignment.end,
                children: [
                  SizedBox(
                    width: stacked ? constraints.maxWidth : 240,
                    child: _GradingFilterField(
                      label: '学習言語',
                      child: _LearningLanguageFilter(
                        decoration: const InputDecoration(),
                        languages: _classrooms
                            .map((room) => room.programmingLanguage)
                            .toList(),
                        value: _language,
                        onChanged: (value) {
                          setState(() => _language = value);
                          unawaited(_load(page: 1));
                        },
                      ),
                    ),
                  ),
                  SizedBox(
                    width: stacked ? constraints.maxWidth : 180,
                    child: _GradingFilterField(
                      label: '採点状況',
                      child: DropdownButtonFormField<int>(
                        initialValue: _status ?? -1,
                        isExpanded: true,
                        decoration: const InputDecoration(),
                        items: const [
                          DropdownMenuItem(value: -1, child: Text('すべて')),
                          DropdownMenuItem(value: 20, child: Text('採点待ち')),
                          DropdownMenuItem(value: 30, child: Text('採点済み')),
                        ],
                        onChanged: (value) {
                          setState(() => _status = value == -1 ? null : value);
                          unawaited(_load(page: 1));
                        },
                      ),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: _loading ? null : () => _load(),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(96, 48),
                    ),
                    icon: const Icon(Icons.refresh),
                    label: const Text('更新'),
                  ),
                ],
              );
            },
          ),
        ),
      ),
      const SizedBox(height: 24),
      if (_loading) const LinearProgressIndicator(),
      if (_error != null)
        _InlineNotice(
          tone: _NoticeTone.warning,
          title: '答案を取得できませんでした',
          message: _error!,
        ),
      if (!_loading && _rows.isEmpty && _error == null)
        const Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 24, vertical: 40),
            child: Column(
              children: [
                Icon(
                  Icons.assignment_outlined,
                  size: 36,
                  color: _AppPalette.muted,
                ),
                SizedBox(height: 16),
                Text('該当する答案はありません。', textAlign: TextAlign.center),
                SizedBox(height: 8),
                Text(
                  '学習言語や採点状況を変更すると、ほかの答案を確認できます。',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: _AppPalette.muted),
                ),
              ],
            ),
          ),
        ),
      for (final row in _rows)
        Card(
          child: ListTile(
            title: Text(
              '${row['studentRealName'] ?? row['studentAccountNo'] ?? ''} · ${row['examTitle'] ?? ''}',
            ),
            subtitle: Text(
              '${_learningLanguageLabel(_asString(row['programmingLanguage']))} · 第${row['attemptNo'] ?? 1}回 · ${_attemptStatus(row['status'])}\n${row['totalScore'] ?? '-'} / ${row['paperTotalScore'] ?? '-'}点',
            ),
            trailing: IconButton(
              tooltip: _asInt(row['status']) == 20 ? '採点する' : '答案を確認',
              icon: const Icon(Icons.edit_note),
              onPressed: _asInt(row['status']) == 0 ? null : () => _open(row),
            ),
          ),
        ),
      if (_total > 0 && _error == null)
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              tooltip: '前へ',
              onPressed: _loading || _page <= 1
                  ? null
                  : () => _load(page: _page - 1),
              icon: const Icon(Icons.chevron_left),
            ),
            Flexible(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  '$_page / ${(_total / 20).ceil()}ページ · 全 $_total 件',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
            IconButton(
              tooltip: '次へ',
              onPressed: _loading || _page * 20 >= _total
                  ? null
                  : () => _load(page: _page + 1),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
    ],
  );
}

class _GradingFilterField extends StatelessWidget {
  const _GradingFilterField({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(
          color: _AppPalette.muted,
          fontWeight: FontWeight.w600,
        ),
      ),
      const SizedBox(height: 8),
      Semantics(label: label, child: child),
    ],
  );
}

class _GradeAttemptDialog extends StatefulWidget {
  const _GradeAttemptDialog({required this.attemptId, required this.title});
  final int attemptId;
  final String title;
  @override
  State<_GradeAttemptDialog> createState() => _GradeAttemptDialogState();
}

class _GradeAttemptDialogState extends State<_GradeAttemptDialog> {
  final _form = GlobalKey<FormState>();
  final _scores = <int, TextEditingController>{};
  final _comments = <int, TextEditingController>{};
  List<Map<String, dynamic>> _answers = [];
  bool _loading = true;
  bool _saving = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    for (final controller in [..._scores.values, ..._comments.values]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final answers = await ItClassApi.instance.teacherAttemptAnswers(
        widget.attemptId,
      );
      if (!mounted) return;
      for (final controller in [..._scores.values, ..._comments.values]) {
        controller.dispose();
      }
      _scores.clear();
      _comments.clear();
      for (final answer in answers.where(
        (answer) => _asInt(answer['gradingStatus']) == 0,
      )) {
        final id = _asInt(answer['id'])!;
        _scores[id] = TextEditingController();
        _comments[id] = TextEditingController();
      }
      setState(() => _answers = answers);
    } catch (error) {
      if (mounted) setState(() => _error = userFacingError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    final entries = [
      for (final entry in _scores.entries)
        if (entry.value.text.trim().isNotEmpty)
          {
            'answerId': entry.key,
            'score': double.parse(entry.value.text),
            'comment': _comments[entry.key]!.text.trim(),
          },
    ];
    if (entries.isEmpty) {
      setState(() => _error = '点数を入力してください。');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ItClassApi.instance.gradeAttempt(widget.attemptId, entries);
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) setState(() => _error = userFacingError(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Dialog(
    child: SizedBox(
      width: 820,
      height: MediaQuery.sizeOf(context).height * .85,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: '最新の答案を取得',
                  onPressed: _loading || _saving ? null : _load,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            if (_loading) const LinearProgressIndicator(),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  _error!,
                  style: const TextStyle(color: _AppPalette.coral),
                ),
              ),
            Expanded(
              child: Form(
                key: _form,
                child: ListView(
                  children: [
                    for (var index = 0; index < _answers.length; index++)
                      _answer(index),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: _saving
                      ? null
                      : () => Navigator.of(context).pop(false),
                  child: const Text('閉じる'),
                ),
                const SizedBox(width: 12),
                if (_scores.isNotEmpty)
                  FilledButton.icon(
                    onPressed: _saving || _loading ? null : _save,
                    icon: const Icon(Icons.save_outlined),
                    label: Text(_saving ? '保存中…' : '採点を保存'),
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  Widget _answer(int index) {
    final answer = _answers[index];
    final id = _asInt(answer['id'])!;
    final pending = _scores.containsKey(id);
    final maxScore = double.tryParse('${answer['maxScore']}') ?? 0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '第${index + 1}問 · ${answer['questionTitle'] ?? ''}',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          SelectableText('${answer['questionContent'] ?? ''}'),
          const SizedBox(height: 8),
          Text('学生の回答', style: Theme.of(context).textTheme.labelLarge),
          SelectableText('${answer['answerContent'] ?? ''}'),
          const SizedBox(height: 8),
          Text('参考解答', style: Theme.of(context).textTheme.labelLarge),
          SelectableText('${answer['referenceAnswer'] ?? ''}'),
          if (pending) ...[
            TextFormField(
              controller: _scores[id],
              enabled: !_saving,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(labelText: '得点（0〜$maxScore）'),
              validator: (value) {
                if (value == null || value.trim().isEmpty) return null;
                final score = double.tryParse(value);
                return score == null ||
                        !score.isFinite ||
                        score < 0 ||
                        score > maxScore
                    ? '0〜$maxScore の範囲で入力してください。'
                    : null;
              },
            ),
            TextFormField(
              controller: _comments[id],
              enabled: !_saving,
              minLines: 2,
              maxLines: 4,
              maxLength: 2000,
              decoration: const InputDecoration(labelText: '先生コメント'),
            ),
          ] else ...[
            Text('得点 ${answer['score'] ?? 0} / $maxScore'),
            SelectableText('${answer['graderComment'] ?? ''}'),
          ],
          const Divider(),
        ],
      ),
    );
  }
}

class _StudentExamHistoryWorkspace extends StatefulWidget {
  const _StudentExamHistoryWorkspace({
    super.key,
    this.language,
    this.initialAttemptId,
  });
  final String? language;
  final int? initialAttemptId;
  @override
  State<_StudentExamHistoryWorkspace> createState() =>
      _StudentExamHistoryWorkspaceState();
}

class _StudentExamHistoryWorkspaceState
    extends State<_StudentExamHistoryWorkspace>
    with _NavigationRefresh<_StudentExamHistoryWorkspace> {
  @override
  Future<void> onNavigationRefresh() async {
    if (_selectedAttemptId == null) await _load();
  }

  List<Map<String, dynamic>> _rows = [];
  int _page = 1;
  int _total = 0;
  bool _loading = false;
  String? _error;
  int? _selectedAttemptId;
  @override
  void initState() {
    super.initState();
    _selectedAttemptId = widget.initialAttemptId;
    unawaited(refreshFromNavigation());
  }

  Future<void> _load({int? page}) async {
    setState(() {
      _page = page ?? _page;
      _loading = true;
      _error = null;
    });
    try {
      final result = await ItClassApi.instance.studentAttemptPage(
        pageNo: _page,
        programmingLanguage: widget.language,
      );
      if (mounted) {
        setState(() {
          _rows = result.list;
          _total = result.total;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = userFacingError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => _selectedAttemptId != null
      ? Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () {
                  setState(() => _selectedAttemptId = null);
                  unawaited(_load());
                },
                icon: const Icon(Icons.arrow_back),
                label: const Text('成績履歴の一覧'),
              ),
            ),
            Expanded(
              child: _StudentExamReview(
                key: ValueKey(_selectedAttemptId),
                attemptId: _selectedAttemptId!,
              ),
            ),
          ],
        )
      : ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    '成績履歴',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  tooltip: '更新',
                  onPressed: _loading ? null : () => _load(),
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            if (_loading) const LinearProgressIndicator(),
            if (_error != null)
              Text(_error!, style: const TextStyle(color: _AppPalette.coral)),
            if (!_loading && _rows.isEmpty && _error == null)
              const Text('受験履歴はありません。'),
            for (final row in _rows)
              Card(
                child: ListTile(
                  title: Text(_examDisplayTitle('${row['examTitle'] ?? ''}')),
                  subtitle: Text(
                    '${_learningLanguageLabel(_asString(row['programmingLanguage']))} · 受験 ${row['attemptNo'] ?? 1} · ${_attemptStatus(row['status'])}\n${_asInt(row['status']) == 30 ? '${row['totalScore']} / ${row['paperTotalScore']}点' : '最終得点は採点完了後に表示されます。'}',
                  ),
                  onTap: _asInt(row['status']) != 0
                      ? () => setState(
                          () => _selectedAttemptId = _asInt(row['id']),
                        )
                      : null,
                  trailing: IconButton(
                    tooltip: '採点結果を表示',
                    icon: const Icon(Icons.receipt_long_outlined),
                    onPressed: _asInt(row['status']) != 0
                        ? () => setState(
                            () => _selectedAttemptId = _asInt(row['id']),
                          )
                        : null,
                  ),
                ),
              ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  tooltip: '前へ',
                  onPressed: _loading || _page <= 1
                      ? null
                      : () => _load(page: _page - 1),
                  icon: const Icon(Icons.chevron_left),
                ),
                Text('$_page · 全 $_total 件'),
                IconButton(
                  tooltip: '次へ',
                  onPressed: _loading || _page * 20 >= _total
                      ? null
                      : () => _load(page: _page + 1),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ],
        );
}

// Course/chapter numbers belong to learning material, not exam display titles.
String _examDisplayTitle(String value) => value
    .replaceAll(
      RegExp(
        r'[（(]\s*第\s*[0-9０-９]+(?:\s*[〜～~\-–]\s*(?:第\s*)?[0-9０-９]+)?\s*回\s*[）)]',
      ),
      '',
    )
    .replaceFirst(RegExp(r'^\s*第\s*[0-9０-９]+\s*回\s*[:：・·\-]?\s*'), '')
    .trim();

class _StudentExamReview extends StatefulWidget {
  const _StudentExamReview({super.key, required this.attemptId});
  final int attemptId;
  @override
  State<_StudentExamReview> createState() => _StudentExamReviewState();
}

class _StudentExamReviewState extends State<_StudentExamReview>
    with _NavigationRefresh<_StudentExamReview> {
  ExamAttemptPayload? _attempt;
  ExamResult? _result;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(refreshFromNavigation());
  }

  @override
  Future<void> onNavigationRefresh() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final attempt = await ItClassApi.instance.resumeExam(widget.attemptId);
      ExamResult? result;
      try {
        result = await ItClassApi.instance.examResult(widget.attemptId);
      } on ApiException catch (error) {
        // Submitted written answers and unpublished results remain in history.
        if (error.code != 1004002033) rethrow;
      }
      if (!mounted) return;
      setState(() {
        _attempt = attempt;
        _result = result;
      });
    } catch (error) {
      if (mounted) {
        setState(() => _error = '採点結果を取得できませんでした。${userFacingError(error)}');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!),
            TextButton(
              onPressed: refreshFromNavigation,
              child: const Text('再試行'),
            ),
          ],
        ),
      );
    }
    final attempt = _attempt!;
    return _StudentExamWorkspace(
      key: ValueKey(('exam-review', attempt.attemptId)),
      title: attempt.examTitle,
      limitsLabel: '成績履歴',
      questions: attempt.questions,
      answers: {
        for (final entry in attempt.questions.indexed)
          entry.$1: entry.$2.savedAnswer,
      },
      deadline: null,
      submitting: false,
      submitted: true,
      result: _result,
      error: null,
      onChanged: (_, _) {},
      onSubmit: () {},
      onExpire: () {},
    );
  }
}

class _TeacherExamTrialPage extends StatefulWidget {
  const _TeacherExamTrialPage({required this.examId});
  final int examId;
  @override
  State<_TeacherExamTrialPage> createState() => _TeacherExamTrialPageState();
}

class _TeacherExamTrialPageState extends State<_TeacherExamTrialPage> {
  ExamAttemptPayload? _attempt;
  ExamResult? _result;
  _ExamAnswerAutosaver? _autosave;
  Map<int, String> get _answers => _autosave?.answers ?? const {};
  bool _busy = false;
  bool _submitted = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  Future<void> _start() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final attempt = await ItClassApi.instance.startExam(widget.examId);
      if (mounted) {
        setState(() {
          _attempt = attempt;
          _submitted = attempt.status != 0;
          _result = null;
          _autosave?.dispose();
          _autosave = _ExamAnswerAutosaver(
            attempt: attempt,
            onChanged: () {
              if (mounted) setState(() {});
            },
          );
        });
        if (_submitted) await _refreshResult();
      }
    } catch (error) {
      if (mounted) setState(() => _error = userFacingError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _autosave?.dispose();
    super.dispose();
  }

  Future<void> _refreshResult() async {
    try {
      final result = await ItClassApi.instance.examResult(_attempt!.attemptId);
      if (mounted) {
        setState(() {
          _result = result;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = userFacingError(error));
    }
  }

  Future<void> _submit() async {
    if (_busy || _submitted || _attempt == null) return;
    if (_attempt!.deadlineTime != null &&
        !DateTime.now().isBefore(_attempt!.deadlineTime!)) {
      await _checkExpiry();
      return;
    }
    if (_attempt!.questions.isEmpty ||
        _attempt!.questions.indexed.any(
          (entry) => !_examAnswerIsAnswered(entry.$2, _answers[entry.$1]),
        )) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(
            content: Text(_examUnsavedMessage),
            behavior: SnackBarBehavior.floating,
            duration: Duration(seconds: 6),
          ),
        );
      return;
    }
    final answers = Map<int, String>.of(_answers);
    setState(() => _busy = true);
    try {
      if (!await _autosave!.flush()) {
        throw const ApiException(_examSaveFailedMessage);
      }
      if (!mounted) return;
      await ItClassApi.instance.submitExam(
        attemptId: _attempt!.attemptId,
        questions: _attempt!.questions,
        selectedAnswers: const {},
        writtenAnswers: answers,
      );
      if (!mounted) return;
      setState(() => _submitted = true);
      await _refreshResult();
    } catch (error) {
      if (mounted) setState(() => _error = userFacingError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _checkExpiry() async {
    if (_busy || _submitted || _attempt == null) return;
    setState(() => _busy = true);
    try {
      final attempt = await ItClassApi.instance.resumeExam(_attempt!.attemptId);
      if (!mounted) return;
      if (attempt.status != 0) {
        setState(() {
          _attempt = attempt;
          _submitted = true;
          _autosave?.dispose();
          _autosave = _ExamAnswerAutosaver(attempt: attempt, onChanged: () {});
        });
        await _refreshResult();
      }
    } catch (_) {
      if (mounted) setState(() => _error = '提出状況を確認できませんでした。もう一度お試しください。');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _selfGrade() async {
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => _GradeAttemptDialog(
        attemptId: _attempt!.attemptId,
        title: '試行答案の自己採点',
      ),
    );
    if (changed == true && mounted) await _refreshResult();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('試しに受験（学生の成績集計対象外）')),
    body: _attempt == null
        ? Center(
            child: _error != null
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_error!),
                      TextButton(
                        onPressed: _busy ? null : _start,
                        child: const Text('再試行'),
                      ),
                    ],
                  )
                : const CircularProgressIndicator(),
          )
        : Column(
            children: [
              if (_submitted && _result == null)
                TextButton.icon(
                  onPressed: _selfGrade,
                  icon: const Icon(Icons.edit_note),
                  label: const Text('記述答案を自己採点'),
                ),
              Expanded(
                child: _StudentExamWorkspace(
                  key: ValueKey(_attempt!.attemptId),
                  title: _attempt!.examTitle,
                  limitsLabel: '講師の試行',
                  questions: _attempt!.questions,
                  answers: _answers,
                  deadline: _attempt!.deadlineTime,
                  submitting: _busy,
                  submitted: _submitted,
                  result: _result,
                  error: _error,
                  onChanged: (index, answer) =>
                      _autosave?.change(index, answer),
                  onSubmit: () => unawaited(_submit()),
                  onExpire: () => unawaited(_checkExpiry()),
                ),
              ),
            ],
          ),
  );
}
