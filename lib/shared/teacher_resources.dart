part of '../main.dart';

enum _TeacherMaterialKind {
  video('course-video', 'video', '動画'),
  document('course-document', 'document', '文書教材');

  const _TeacherMaterialKind(this.path, this.filePrefix, this.label);
  final String path;
  final String filePrefix;
  final String label;
  bool get isVideo => this == video;
  String get urlField => '${filePrefix}Url';
  String get pathField => '${filePrefix}Path';
}

extension TeacherSharedResourceApi on ItClassApi {
  Future<List<ResourceTeacher>> simpleResourceTeachers() async {
    final data = await _get<List<dynamic>>(
      '/school/account/teacher/list-simple',
    );
    return data
        .map((item) => ResourceTeacher.fromJson(_asMap(item)))
        .where((teacher) => teacher.accountId > 0 && teacher.status == 0)
        .toList();
  }

  Future<ApiPage<Map<String, dynamic>>> _teacherMaterials(
    _TeacherMaterialKind kind, {
    int pageNo = 1,
    int? status,
    List<String>? languages,
  }) async {
    if (languages != null && languages.isEmpty) {
      return const ApiPage(list: [], total: 0);
    }
    final data = await _get<Map<String, dynamic>>(
      '/school/${kind.path}/teacher-page',
      query: {
        'pageNo': '$pageNo',
        'pageSize': '20',
        if (status != null) 'status': '$status',
        if (languages != null) 'programmingLanguages': languages.join(','),
      },
    );
    return _page(data, (item) => item);
  }

  Future<void> _createTeacherMaterial(
    _TeacherMaterialKind kind,
    Map<String, dynamic> payload,
  ) async {
    final id = await _post<dynamic>(
      '/school/${kind.path}/teacher-create',
      body: payload,
    );
    if ((_asInt(id) ?? 0) <= 0) {
      throw const ApiException('教材の保存結果を確認できませんでした。');
    }
  }

  Future<void> _updateTeacherMaterialStatus(
    _TeacherMaterialKind kind,
    int id,
    bool published,
  ) async {
    final updated = await _put<dynamic>(
      '/school/${kind.path}/teacher-update-status',
      body: {'id': id, 'status': published ? 0 : 1},
    );
    if (updated != true) {
      throw const ApiException('教材の公開状態を確認できませんでした。');
    }
  }
}

Set<int> _currentResponsibleTeacherIds() {
  final id = ItClassSession.current?.schoolAccountId;
  return {if (id != null && id > 0) id};
}

List<ResourceTeacher> _currentResponsibleTeachers() {
  final session = ItClassSession.current;
  return [
    if (session != null && session.schoolAccountId > 0)
      ResourceTeacher(
        accountId: session.schoolAccountId,
        realName: session.displayName,
      ),
  ];
}

String _responsibleTeacherLabel(ResourceTeacher teacher) {
  final name = teacher.realName.trim();
  final account = teacher.accountNo.trim();
  return [
    if (name.isNotEmpty) name,
    if (account.isNotEmpty) account,
    if (name.isEmpty && account.isEmpty) '担当講師',
  ].join(' · ');
}

/// Uses school-account IDs, never member user IDs or login names.
class _ResponsibleTeacherPicker extends StatefulWidget {
  const _ResponsibleTeacherPicker({
    required this.selectedIds,
    required this.onChanged,
    this.existingTeachers = const [],
    this.enabled = true,
  });

  final Set<int> selectedIds;
  final ValueChanged<Set<int>> onChanged;
  final List<ResourceTeacher> existingTeachers;
  final bool enabled;

  @override
  State<_ResponsibleTeacherPicker> createState() =>
      _ResponsibleTeacherPickerState();
}

class _ResponsibleTeacherPickerState extends State<_ResponsibleTeacherPicker> {
  List<ResourceTeacher> _teachers = const [];
  bool _loading = true;
  String? _error;
  String _search = '';

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final teachers = await ItClassApi.instance.simpleResourceTeachers();
      if (!mounted) return;
      setState(() => _teachers = teachers);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = '講師一覧を取得できませんでした：${userFacingError(error)}');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final known = {
      for (final teacher in widget.existingTeachers) teacher.accountId: teacher,
      for (final teacher in _teachers) teacher.accountId: teacher,
    };
    final choices = _teachers
        .where(
          (teacher) => _responsibleTeacherLabel(
            teacher,
          ).toLowerCase().contains(_search.toLowerCase()),
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          '担当講師（1名以上・複数選択可）',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final id in widget.selectedIds)
              InputChip(
                label: Text(
                  known[id] == null
                      ? '担当講師（詳細未取得）'
                      : _responsibleTeacherLabel(known[id]!),
                ),
                onDeleted: widget.enabled
                    ? () =>
                          widget.onChanged({...widget.selectedIds}..remove(id))
                    : null,
              ),
          ],
        ),
        if (widget.selectedIds.isEmpty)
          const Text('担当講師を選択してください。', style: TextStyle(color: Colors.red)),
        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: LinearProgressIndicator(),
          )
        else if (_error != null) ...[
          Text('$_error\n選択済みの担当講師は保持されています。'),
          TextButton.icon(
            onPressed: widget.enabled ? _load : null,
            icon: const Icon(Icons.refresh),
            label: const Text('講師一覧を再取得'),
          ),
        ] else if (_teachers.isEmpty)
          const Text('選択できる有効な講師がいません。')
        else ...[
          const SizedBox(height: 8),
          TextField(
            enabled: widget.enabled,
            decoration: const InputDecoration(
              labelText: '講師名・アカウントで検索',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (value) => setState(() => _search = value),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 190),
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final teacher in choices)
                  CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(_responsibleTeacherLabel(teacher)),
                    value: widget.selectedIds.contains(teacher.accountId),
                    onChanged: widget.enabled
                        ? (selected) {
                            final ids = {...widget.selectedIds};
                            if (selected == true) {
                              if (ids.length >= 100) return;
                              ids.add(teacher.accountId);
                            } else {
                              ids.remove(teacher.accountId);
                            }
                            widget.onChanged(ids);
                          }
                        : null,
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _TeacherMaterialManagement extends StatefulWidget {
  const _TeacherMaterialManagement({
    super.key,
    required this.kind,
    required this.languages,
  });
  final _TeacherMaterialKind kind;
  final List<String> languages;

  @override
  State<_TeacherMaterialManagement> createState() =>
      _TeacherMaterialManagementState();
}

class _TeacherMaterialManagementState extends State<_TeacherMaterialManagement>
    with _NavigationRefresh<_TeacherMaterialManagement> {
  @override
  Future<void> onNavigationRefresh() async {
    await _load();
  }

  final _statusUpdates = <int>{};
  List<Map<String, dynamic>> _items = const [];
  int _page = 1;
  int _total = 0;
  int? _status;
  bool _loading = true;
  String? _error;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    unawaited(refreshFromNavigation());
  }

  @override
  void didUpdateWidget(covariant _TeacherMaterialManagement oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.languages.join(',') != widget.languages.join(',')) {
      unawaited(_load(page: 1));
    }
  }

  Future<void> _load({int? page}) async {
    final request = ++_request;
    setState(() {
      _page = page ?? _page;
      _loading = true;
      _error = null;
    });
    try {
      final result = await ItClassApi.instance._teacherMaterials(
        widget.kind,
        pageNo: _page,
        status: _status,
        languages: widget.languages,
      );
      if (!mounted || request != _request) return;
      setState(() {
        _items = result.list;
        _total = result.total;
      });
    } catch (error) {
      if (!mounted || request != _request) return;
      setState(() => _error = userFacingError(error));
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
  }

  Future<bool> _register(PlatformFile file) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _TeacherMaterialRegistrationDialog(
        kind: widget.kind,
        file: file,
        defaultLanguage: widget.languages.firstOrNull,
      ),
    );
    if (saved != true) return false;
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('教材を保存しました。')));
      await _load(page: 1);
    }
    return true;
  }

  Future<void> _setPublished(int id, bool published) async {
    if (_statusUpdates.contains(id)) return;
    setState(() => _statusUpdates.add(id));
    try {
      await ItClassApi.instance._updateTeacherMaterialStatus(
        widget.kind,
        id,
        published,
      );
      if (mounted) await _load();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('公開状態を変更できませんでした：${userFacingError(error)}')),
        );
      }
    } finally {
      if (mounted) setState(() => _statusUpdates.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final video = widget.kind.isVideo;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _UploadDropZone(
          icon: video ? Icons.video_file_rounded : Icons.description_rounded,
          title: '${widget.kind.label}をアップロード',
          subtitle: video
              ? 'MP4 / MOV を登録します。'
              : 'PDF / PPT / PPTX / DOC / DOCX を登録します。',
          buttonLabel: 'ファイルを選択',
          allowedExtensions: video
              ? const ['mp4', 'mov']
              : const ['pdf', 'ppt', 'pptx', 'doc', 'docx'],
          fileType: FileType.custom,
          onUpload: _register,
        ),
        const SizedBox(height: 24),
        Text(
          '共有${widget.kind.label}一覧',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final entry in const {-1: 'すべて', 0: '公開中', 1: '停用中'}.entries)
              ChoiceChip(
                label: Text(entry.value),
                selected: (_status ?? -1) == entry.key,
                onSelected: (_) {
                  setState(() => _status = entry.key == -1 ? null : entry.key);
                  unawaited(_load(page: 1));
                },
              ),
            IconButton(
              tooltip: '一覧を再読み込み',
              onPressed: _loading ? null : () => _load(),
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        if (_loading)
          const LinearProgressIndicator()
        else if (_error != null)
          _InlineNotice(
            tone: _NoticeTone.warning,
            title: '教材一覧を取得できませんでした',
            message: _error!,
          )
        else if (_items.isEmpty)
          const Text('該当する教材がありません。')
        else
          for (final item in _items)
            Card(
              child: ListTile(
                isThreeLine: true,
                title: Text(_asString(item['title'])),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _MaterialStatus(_asInt(item['status']) == 0),
                        Text(
                          '${_learningLanguageLabel(_asString(item['programmingLanguage']))} · '
                          '第${item['chapterNo']}章',
                        ),
                      ],
                    ),
                    Text(
                      _asList(item['teachers'])
                          .map(
                            (teacher) => _responsibleTeacherLabel(
                              ResourceTeacher.fromJson(_asMap(teacher)),
                            ),
                          )
                          .join('、'),
                    ),
                  ],
                ),
                trailing: _statusButton(item),
              ),
            ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton(
              onPressed: _loading || _page <= 1
                  ? null
                  : () => _load(page: _page - 1),
              child: const Text('前へ'),
            ),
            Text('$_page ページ / 全 $_total 件'),
            OutlinedButton(
              onPressed: _loading || _page * 20 >= _total
                  ? null
                  : () => _load(page: _page + 1),
              child: const Text('次へ'),
            ),
          ],
        ),
      ],
    );
  }

  Widget? _statusButton(Map<String, dynamic> item) {
    final id = _asInt(item['id']);
    final status = _asInt(item['status']);
    if (id == null || (status != 0 && status != 1)) return null;
    final published = status == 0;
    final updating = _statusUpdates.contains(id);
    return TextButton(
      onPressed: updating ? null : () => _setPublished(id, !published),
      child: Text(updating ? '更新中' : (published ? '公開を停止' : '公開する')),
    );
  }
}

class _MaterialStatus extends StatelessWidget {
  const _MaterialStatus(this.published);

  final bool published;

  @override
  Widget build(BuildContext context) =>
      _StatusPill(published ? '公開中' : '停用中', warning: !published);
}

class _TeacherMaterialRegistrationDialog extends StatefulWidget {
  const _TeacherMaterialRegistrationDialog({
    required this.kind,
    required this.file,
    this.defaultLanguage,
  });
  final _TeacherMaterialKind kind;
  final PlatformFile file;
  final String? defaultLanguage;

  @override
  State<_TeacherMaterialRegistrationDialog> createState() =>
      _TeacherMaterialRegistrationDialogState();
}

class _TeacherMaterialRegistrationDialogState
    extends State<_TeacherMaterialRegistrationDialog> {
  final _form = GlobalKey<FormState>();
  final _scroll = ScrollController();
  String get _uploadLanguage => (widget.defaultLanguage ?? '').trim();
  late final _title = TextEditingController(text: widget.file.name);
  final _description = TextEditingController();
  final _chapter = TextEditingController(text: '1');
  final _sort = TextEditingController(text: '0');
  final _duration = TextEditingController(text: '0');
  final _cover = TextEditingController();
  Set<int> _teacherIds = _currentResponsibleTeacherIds();
  final _teachers = _currentResponsibleTeachers();
  late PlatformFile _file = widget.file;
  Map<String, dynamic>? _uploadedFile;
  bool _uploadingCover = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _scroll.dispose();
    for (final controller in [
      _title,
      _description,
      _chapter,
      _sort,
      _duration,
      _cover,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _showError(String message) {
    setState(() => _error = message);
    if (_scroll.hasClients) {
      unawaited(
        _scroll.animateTo(
          0,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        ),
      );
    }
  }

  Future<void> _pickReplacement() async {
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: widget.kind.isVideo
            ? ['mp4', 'mov']
            : ['pdf', 'ppt', 'pptx', 'doc', 'docx'],
        allowMultiple: false,
        withData: true,
      );
      if (!mounted || _saving || result == null || result.files.isEmpty) return;
      setState(() {
        _file = result.files.single;
        _uploadedFile = null;
        if (widget.kind.isVideo) _duration.text = '0';
      });
    } catch (error) {
      if (mounted) {
        _showError('ファイルを選択できませんでした：${userFacingError(error)}');
      }
    }
  }

  Future<void> _chooseCover() async {
    if (_uploadingCover || _saving) return;
    setState(() => _uploadingCover = true);
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.image,
        withData: true,
      );
      if (!mounted || result == null || result.files.isEmpty) return;
      final url = await ItClassApi.instance.uploadFile(
        result.files.single,
        directory: 'itclass/covers',
      );
      if (mounted) setState(() => _cover.text = url);
    } catch (error) {
      if (mounted) {
        _showError('表紙画像を変更できませんでした：${userFacingError(error)}');
      }
    } finally {
      if (mounted) setState(() => _uploadingCover = false);
    }
  }

  Future<void> _save() async {
    if (_saving || _uploadingCover) return;
    final invalidFields = _form.currentState!.validateGranularly();
    if (invalidFields.isNotEmpty) {
      unawaited(Scrollable.ensureVisible(invalidFields.first.context));
      return;
    }
    if (_uploadLanguage.isEmpty) {
      _showError('担当する学習言語を選択してください。');
      return;
    }
    if (_teacherIds.isEmpty || _teacherIds.length > 100) {
      _showError('担当講師を1〜100名選択してください。');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (_uploadedFile == null) {
        final file = _file;
        final url = await ItClassApi.instance.uploadFile(
          file,
          directory: widget.kind.path,
        );
        // Reuse a successful upload if registration needs to be retried.
        final permanentUrl = _permanentMaterialUrl(url);
        _uploadedFile = {
          widget.kind.urlField: permanentUrl,
          widget.kind.pathField: permanentUrl,
          'fileName': file.name,
          'fileSize': file.size,
          'contentType': _contentType(file),
        };
      }
      await ItClassApi.instance._createTeacherMaterial(widget.kind, {
        'classroomId': null,
        'programmingLanguage': _uploadLanguage,
        'teacherAccountIds': _teacherIds.toList(),
        'title': _title.text.trim(),
        'description': _description.text.trim(),
        'chapterNo': int.parse(_chapter.text.trim()),
        'sort': int.parse(_sort.text.trim()),
        if (widget.kind.isVideo) ...{
          'durationSeconds': int.parse(_duration.text.trim()),
          'coverUrl': _permanentMaterialUrl(_cover.text.trim()),
        },
        ..._uploadedFile!,
      });
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) _showError(userFacingError(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _saving || _uploadingCover;
    return PopScope(
      canPop: !_saving && !_uploadingCover,
      child: AlertDialog(
        title: Text('${widget.kind.label}を登録'),
        content: SizedBox(
          width: 720,
          child: SingleChildScrollView(
            controller: _scroll,
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_error != null) ...[
                  _InlineNotice(
                    tone: _NoticeTone.warning,
                    title: '処理を完了できませんでした',
                    message: _error!,
                  ),
                  const SizedBox(height: 12),
                ],
                AbsorbPointer(
                  absorbing: busy,
                  child: Form(
                    key: _form,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _textField(
                          _title,
                          'タイトル',
                          maxLength: 128,
                          required: true,
                          lines: null,
                        ),
                        _textField(
                          _description,
                          '説明',
                          maxLength: 1000,
                          lines: 3,
                        ),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _UploadLanguageDisplay(
                            language: _uploadLanguage,
                          ),
                        ),
                        _numberField(_chapter, '章番号', minimum: 1),
                        _numberField(_sort, '表示順'),
                        if (widget.kind.isVideo) ...[
                          _numberField(_duration, '動画の長さ（秒・0は未設定）'),
                          const Text('表紙画像（任意）'),
                          if (_cover.text.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Image.network(
                                _cover.text,
                                height: 90,
                                fit: BoxFit.contain,
                                errorBuilder: (_, _, _) =>
                                    const Text('画像を表示できませんでした。選び直してください。'),
                              ),
                            ),
                          Wrap(
                            spacing: 8,
                            children: [
                              OutlinedButton.icon(
                                onPressed: busy ? null : _chooseCover,
                                icon: const Icon(Icons.image_outlined),
                                label: Text(
                                  _uploadingCover ? 'アップロード中' : '表紙画像を選択',
                                ),
                              ),
                              if (_cover.text.isNotEmpty)
                                TextButton(
                                  onPressed: busy
                                      ? null
                                      : () => setState(_cover.clear),
                                  child: const Text('表紙画像を外す'),
                                ),
                            ],
                          ),
                          const SizedBox(height: 12),
                        ],
                        Text('ファイル：${_file.name}'),
                        OutlinedButton.icon(
                          onPressed: _pickReplacement,
                          icon: const Icon(Icons.upload_file),
                          label: const Text('教材ファイルを選び直す'),
                        ),
                        const SizedBox(height: 16),
                        _ResponsibleTeacherPicker(
                          selectedIds: _teacherIds,
                          existingTeachers: _teachers,
                          enabled: !busy,
                          onChanged: (ids) => setState(() => _teacherIds = ids),
                        ),
                        const SizedBox(height: 12),
                        const Text('保存が完了すると、すべての正常な学生に公開されます。'),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _saving || _uploadingCover
                ? null
                : () => Navigator.pop(context, false),
            child: const Text('閉じる'),
          ),
          FilledButton.icon(
            onPressed: busy ? null : _save,
            icon: _saving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.save_outlined),
            label: Text(_saving ? '保存中' : '保存'),
          ),
        ],
      ),
    );
  }

  Widget _textField(
    TextEditingController controller,
    String label, {
    required int maxLength,
    bool required = false,
    int? lines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        maxLines: lines,
        maxLength: maxLength,
        decoration: InputDecoration(labelText: label),
        validator: (value) =>
            required && (value ?? '').trim().isEmpty ? '入力してください。' : null,
      ),
    );
  }

  Widget _numberField(
    TextEditingController controller,
    String label, {
    int minimum = 0,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        decoration: InputDecoration(labelText: label),
        keyboardType: TextInputType.number,
        validator: (value) {
          final number = int.tryParse((value ?? '').trim());
          return number == null || number < minimum
              ? '$minimum 以上の整数を入力してください。'
              : null;
        },
      ),
    );
  }
}

String _permanentMaterialUrl(String value) {
  // The backend strips query strings from stored file URLs too. Avoid persisting
  // temporary access credentials.
  return value.split('?').first.split('#').first;
}

int? _parseExamDuration(String value) {
  final text = value.trim();
  return text.isEmpty ? 0 : int.tryParse(text);
}

String _teacherExamStatusLabel(int? status) => switch (status) {
  0 => '草稿',
  10 => '公開中',
  _ => '終了',
};

extension _TeacherExamManagementApi on ItClassApi {
  Future<ApiPage<Map<String, dynamic>>> _myTeacherExams(
    int page,
    List<String>? languages,
  ) async {
    if (languages?.isEmpty ?? false) return const ApiPage(list: [], total: 0);
    final data = await _get<Map<String, dynamic>>(
      '/school/exam-teacher/exam/page',
      query: {
        'pageNo': '$page',
        'pageSize': '20',
        'mine': 'true',
        if (languages != null) 'programmingLanguages': languages.join(','),
      },
    );
    return _page(data, (item) => item);
  }

  Future<Map<String, dynamic>> _teacherExamDetail(int id) =>
      _get<Map<String, dynamic>>(
        '/school/exam-teacher/exam/get',
        query: {'id': '$id'},
      );

  Future<void> _saveTeacherExam(Map<String, dynamic> payload) async {
    await _post<dynamic>('/school/exam-teacher/exam/save', body: payload);
  }

  Future<void> _deleteTeacherExam(int id) async {
    final deleted = await _send<bool>(
      'DELETE',
      '/school/exam-teacher/exam/delete',
      query: {'id': '$id'},
    );
    if (!deleted) throw const ApiException('試験の削除を確認できませんでした。');
  }

  Future<void> _closeTeacherExam(int id) async {
    final closed = await _put<dynamic>(
      '/school/exam-teacher/exam/close',
      query: {'id': '$id'},
    );
    if (closed != true) {
      throw const ApiException('試験の終了を確認できませんでした。');
    }
  }
}

class _TeacherExamManagement extends StatefulWidget {
  const _TeacherExamManagement({super.key, required this.languages});
  final List<String> languages;
  @override
  State<_TeacherExamManagement> createState() => _TeacherExamManagementState();
}

class _TeacherExamManagementState extends State<_TeacherExamManagement>
    with
        AutomaticKeepAliveClientMixin,
        _NavigationRefresh<_TeacherExamManagement> {
  @override
  Future<void> onNavigationRefresh() async {
    await _load();
  }

  @override
  bool get wantKeepAlive => true;
  List<Map<String, dynamic>> _items = const [];
  int _page = 1;
  int _total = 0;
  int _request = 0;
  bool _loading = false;
  bool _deleting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(refreshFromNavigation());
  }

  @override
  void didUpdateWidget(covariant _TeacherExamManagement oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.languages.join(',') != widget.languages.join(',')) {
      unawaited(_load(page: 1));
    }
  }

  Future<void> _load({int? page}) async {
    final request = ++_request;
    setState(() {
      _page = page ?? _page;
      _loading = true;
      _error = null;
    });
    try {
      final result = await ItClassApi.instance._myTeacherExams(
        _page,
        widget.languages,
      );
      if (!mounted || request != _request) return;
      final lastPage = max(1, (result.total + 19) ~/ 20);
      if (_page > lastPage) {
        await _load(page: lastPage);
        return;
      }
      setState(() {
        _items = result.list;
        _total = result.total;
      });
    } catch (error) {
      if (mounted && request == _request) {
        setState(() => _error = userFacingError(error));
      }
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
  }

  Future<void> _edit(int id) async {
    final changed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _TeacherExamEditor(id: id),
    );
    if (changed == true && mounted) await _load();
  }

  Future<void> _manageQuestions(int id, String title) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _TeacherExamQuestionList(examId: id, examTitle: title),
    );
  }

  Future<void> _addQuestion(int id, String title) async {
    final added = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _TeacherExamQuestionDialog(examId: id, examTitle: title),
    );
    if (added == true && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('試験に問題を追加しました。')));
      await _load();
    }
  }

  Future<void> _delete(int id, String title) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        final colors = Theme.of(context).colorScheme;
        return AlertDialog(
          title: const Text('試験を削除しますか？'),
          content: Text(
            '「$title」を一覧から削除します。新しい受験はできなくなります。受験中の答案と提出済みの成績は残ります。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('キャンセル'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: colors.error,
                foregroundColor: colors.onError,
              ),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('試験を削除'),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted || _deleting) return;
    setState(() => _deleting = true);
    try {
      await ItClassApi.instance._deleteTeacherExam(id);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('試験を削除しました。')));
      await _load();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('試験を削除できませんでした：${userFacingError(error)}')),
        );
      }
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  Widget _examCard(Map<String, dynamic> item) {
    final id = _asInt(item['id']);
    final title = _asString(item['title']);
    final status = _asInt(item['status']);
    final enabled = id != null && !_deleting;
    final teachers = _asList(item['teachers'])
        .map(
          (teacher) => _responsibleTeacherLabel(
            ResourceTeacher.fromJson(_asMap(teacher)),
          ),
        )
        .join('、');
    final actions = Wrap(
      alignment: WrapAlignment.end,
      children: [
        if (status == 10)
          IconButton(
            tooltip: '試しに受験',
            icon: const Icon(Icons.play_arrow_outlined),
            onPressed: enabled
                ? () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => _TeacherExamTrialPage(examId: id),
                    ),
                  )
                : null,
          ),
        if (item['editable'] == true) ...[
          IconButton(
            tooltip: '最新の内容を取得して編集',
            icon: const Icon(Icons.edit_outlined),
            onPressed: enabled ? () => _edit(id) : null,
          ),
          IconButton(
            tooltip: '問題を追加',
            icon: const Icon(Icons.add_circle_outline),
            onPressed: enabled ? () => _addQuestion(id, title) : null,
          ),
          IconButton(
            tooltip: '問題の一覧・削除',
            icon: const Icon(Icons.list_alt_outlined),
            onPressed: enabled ? () => _manageQuestions(id, title) : null,
          ),
          IconButton(
            tooltip: '試験を削除',
            icon: const Icon(Icons.delete_outline),
            onPressed: enabled ? () => _delete(id, title) : null,
          ),
        ] else
          const Padding(
            padding: EdgeInsets.all(12),
            child: Icon(Icons.lock_outline),
          ),
      ],
    );
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 460;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                title: Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(title),
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _StatusPill(_teacherExamStatusLabel(status)),
                    if (teachers.isNotEmpty) Text(teachers),
                  ],
                ),
                trailing: compact ? null : actions,
              ),
              if (compact)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                  child: actions,
                ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return _buildContent(context);
  }

  Widget _buildContent(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text('試験', style: Theme.of(context).textTheme.titleLarge),
          IconButton(
            tooltip: '一覧を再読み込み',
            onPressed: _loading || _deleting ? null : () => _load(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      const SizedBox(height: 12),
      if (_loading)
        const LinearProgressIndicator()
      else if (_error != null)
        _InlineNotice(
          tone: _NoticeTone.warning,
          title: '取得に失敗しました',
          message: _error!,
        )
      else if (_items.isEmpty)
        const Text('該当するデータがありません。')
      else
        for (final item in _items) _examCard(item),
      const SizedBox(height: 8),
      Wrap(
        spacing: 16,
        runSpacing: 12,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          OutlinedButton(
            style: OutlinedButton.styleFrom(minimumSize: const Size(80, 44)),
            onPressed: _loading || _deleting || _page <= 1
                ? null
                : () => _load(page: _page - 1),
            child: const Text('前へ'),
          ),
          Text('$_page ページ / 全 $_total 件'),
          OutlinedButton(
            style: OutlinedButton.styleFrom(minimumSize: const Size(80, 44)),
            onPressed: _loading || _deleting || _page * 20 >= _total
                ? null
                : () => _load(page: _page + 1),
            child: const Text('次へ'),
          ),
        ],
      ),
    ],
  );
}

class _TeacherExamQuestionList extends StatefulWidget {
  const _TeacherExamQuestionList({
    required this.examId,
    required this.examTitle,
  });

  final int examId;
  final String examTitle;

  @override
  State<_TeacherExamQuestionList> createState() =>
      _TeacherExamQuestionListState();
}

class _TeacherExamQuestionListState extends State<_TeacherExamQuestionList> {
  List<Map<String, dynamic>> _questions = const [];
  bool _loading = true;
  bool _deleting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final questions = await ItClassApi.instance.teacherExamQuestions(
        widget.examId,
      );
      if (mounted) setState(() => _questions = questions);
    } catch (error) {
      if (mounted) setState(() => _error = userFacingError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _remove(int id, String title) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('この問題を削除しますか？'),
        scrollable: true,
        content: Text('「$title」は新しい受験に出題されなくなります。作成済みの答案には残ります。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('削除する'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    setState(() {
      _deleting = true;
      _error = null;
    });
    try {
      await ItClassApi.instance.removeQuestionFromExam(widget.examId, id);
      if (!mounted) return;
      setState(() {
        _questions = _questions
            .where((question) => _asInt(question['id']) != id)
            .toList();
      });
      await _load();
    } catch (error) {
      if (mounted) setState(() => _error = userFacingError(error));
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  Widget _questionTile(int index, Map<String, dynamic> question) {
    final id = _asInt(question['id']);
    final content = _asString(question['questionContent']).trim();
    final title = _examQuestionDisplayTitle(
      _asString(question['questionTitle'], fallback: '問題 ${index + 1}'),
      content,
    );
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title),
      subtitle: content.isEmpty || content == title ? null : Text(content),
      trailing: IconButton(
        tooltip: '問題を削除',
        icon: const Icon(Icons.delete_outline),
        onPressed: _loading || _deleting || id == null
            ? null
            : () => _remove(id, title),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_deleting,
    child: AlertDialog(
      title: const Text('試験の問題'),
      content: SizedBox(
        width: 620,
        child: ListView(
          shrinkWrap: true,
          children: [
            Text(widget.examTitle),
            if (_loading) const LinearProgressIndicator(),
            if (_error != null)
              _InlineNotice(
                tone: _NoticeTone.warning,
                title: '処理できませんでした',
                message: _error!,
              ),
            if (!_loading && _error == null && _questions.isEmpty)
              const Text('試験に問題がありません。'),
            for (final (index, question) in _questions.indexed)
              _questionTile(index, question),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _deleting ? null : () => Navigator.pop(context),
          child: const Text('閉じる'),
        ),
      ],
    ),
  );
}

class _TeacherExamQuestionDialog extends StatefulWidget {
  const _TeacherExamQuestionDialog({
    required this.examId,
    required this.examTitle,
  });

  final int examId;
  final String examTitle;

  @override
  State<_TeacherExamQuestionDialog> createState() =>
      _TeacherExamQuestionDialogState();
}

class _TeacherExamQuestionDialogState
    extends State<_TeacherExamQuestionDialog> {
  ExamQuestion _question = _newExamQuestion;
  bool _saving = false;
  String? _error;

  Future<void> _save() async {
    if (_saving) return;
    if (!_isCompleteExamQuestion(_question)) {
      setState(() => _error = '問題文、すべての選択肢と正解を入力してください。');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final id = await ItClassApi.instance.addQuestionToExam(
        widget.examId,
        _question,
      );
      if (id <= 0) throw const ApiException('問題の追加を確認できませんでした。');
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error is ApiException && error.code == 404
              ? '既存の試験に問題を追加するには、サーバーの更新が必要です。'
              : userFacingError(error);
        });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      title: const Text('問題を追加'),
      content: SizedBox(
        width: 620,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.examTitle),
              const SizedBox(height: 12),
              AbsorbPointer(
                absorbing: _saving,
                child: _EditableQuestionDraft(
                  question: _question,
                  onChanged: (question) => setState(() => _question = question),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        if (_error != null)
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('閉じる'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? '保存中' : '追加する'),
        ),
      ],
    ),
  );
}

class _TeacherExamEditor extends StatefulWidget {
  const _TeacherExamEditor({required this.id});
  final int id;
  @override
  State<_TeacherExamEditor> createState() => _TeacherExamEditorState();
}

class _TeacherExamEditorState extends State<_TeacherExamEditor> {
  final _form = GlobalKey<FormState>();
  final _fields = <String, TextEditingController>{};
  Map<String, dynamic>? _original;
  bool _loading = true;
  bool _saving = false;
  bool _conflict = false;
  String? _error;

  static const _labels = {
    'title': 'タイトル',
    'description': '説明',
    'durationMinutes': '制限時間（分・任意）',
    'passScore': '合格点',
  };

  @override
  void initState() {
    super.initState();
    for (final name in _labels.keys) {
      _fields[name] = TextEditingController();
    }
    unawaited(_load());
  }

  @override
  void dispose() {
    for (final controller in _fields.values) {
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
      final data = await ItClassApi.instance._teacherExamDetail(widget.id);
      if (_asInt(data['id']) != widget.id || _asInt(data['version']) == null) {
        throw const ApiException('編集情報が不完全です。再取得してください。');
      }
      if (data['editable'] != true) {
        throw const ApiException('編集できるのは作成した講師のみです。');
      }
      if (!mounted) return;
      setState(() {
        _original = data;
        for (final entry in _fields.entries) {
          final value = data[entry.key];
          entry.value.text =
              entry.key == 'durationMinutes' && (_asInt(value) ?? 0) == 0
              ? ''
              : '${value ?? (_isNumber(entry.key) ? 0 : '')}';
        }
        _conflict = false;
      });
    } catch (error) {
      if (mounted) setState(() => _error = userFacingError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool _isNumber(String field) =>
      field == 'durationMinutes' || field == 'passScore';

  Future<void> _reload() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('最新の内容を読み込みますか？'),
        content: const Text('未保存の変更は破棄されます。再読み込み後、必要な変更を入力して保存してください。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('戻る'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('変更を破棄して再読み込み'),
          ),
        ],
      ),
    );
    if (discard == true && mounted) await _load();
  }

  Future<void> _save() async {
    if (_saving ||
        _loading ||
        _conflict ||
        _original == null ||
        !_form.currentState!.validate()) {
      return;
    }
    final payload = {
      for (final field in const [
        'id',
        'version',
        'paperId',
        'maxAttempts',
        'shuffleQuestions',
        'resultPublishType',
        'showAnswer',
      ])
        field: _original![field],
      'shuffleOptions': false,
    };
    for (final entry in _fields.entries) {
      final text = entry.value.text.trim();
      payload[entry.key] = entry.key == 'durationMinutes'
          ? _parseExamDuration(text)
          : _isNumber(entry.key)
          ? num.parse(text)
          : text;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ItClassApi.instance._saveTeacherExam(payload);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        if (error is ApiException && error.code == _duplicateExamTitleCode) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                _duplicateExamTitleMessage(payload['title'] as String),
              ),
            ),
          );
          return;
        }
        setState(() {
          _conflict = error is ApiException && error.code == 1004002045;
          _error = _conflict
              ? '他の講師が更新しました。最新の内容を再読み込みしてください。'
              : userFacingError(error);
        });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _closeExam() async {
    final close = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('試験を終了しますか？'),
        content: const Text('新しい受験を停止します。この画面の未保存の変更は保存されません。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('戻る'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('試験を終了'),
          ),
        ],
      ),
    );
    if (close != true || !mounted) return;
    setState(() => _saving = true);
    try {
      await ItClassApi.instance._closeTeacherExam(widget.id);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = userFacingError(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      title: const Text('試験を編集'),
      content: SizedBox(
        width: 680,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_loading) const LinearProgressIndicator(),
              if (_error != null) ...[
                _InlineNotice(
                  tone: _NoticeTone.warning,
                  title: _conflict ? '編集内容が競合しました' : '処理できませんでした',
                  message: _error!,
                ),
                if (_conflict || _original == null)
                  TextButton(
                    onPressed: _loading || _saving
                        ? null
                        : (_conflict ? _reload : _load),
                    child: const Text('最新の内容を再読み込み'),
                  ),
              ],
              if (_original != null)
                AbsorbPointer(
                  absorbing: _loading || _saving || _conflict,
                  child: Form(
                    key: _form,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: _StatusPill(
                            _teacherExamStatusLabel(
                              _asInt(_original!['status']),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        for (final entry in _labels.entries)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: TextFormField(
                              controller: _fields[entry.key],
                              decoration: InputDecoration(
                                labelText: entry.value,
                              ),
                              maxLines: entry.key == 'description' ? 3 : 1,
                              keyboardType: _isNumber(entry.key)
                                  ? TextInputType.number
                                  : TextInputType.multiline,
                              validator: (value) {
                                final text = (value ?? '').trim();
                                if (entry.key == 'title' && text.isEmpty) {
                                  return '入力してください。';
                                }
                                if (_isNumber(entry.key)) {
                                  final number = entry.key == 'durationMinutes'
                                      ? _parseExamDuration(text)
                                      : num.tryParse(text);
                                  if (number == null ||
                                      !number.isFinite ||
                                      number < 0) {
                                    return '0以上の${entry.key == 'passScore' ? '数値' : '整数'}を入力してください。';
                                  }
                                }
                                return null;
                              },
                            ),
                          ),
                        if (_asInt(_original!['status']) == 20)
                          const Text('終了済みの試験は保存後も終了状態を保持します。'),
                        for (final setting in const {
                          'shuffleQuestions': '出題順をランダムにする',
                          'showAnswer': '結果に参考解答を表示',
                        }.entries)
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(setting.value),
                            value: _original![setting.key] == true,
                            onChanged: (value) =>
                                setState(() => _original![setting.key] = value),
                          ),
                        const SizedBox(height: 16),
                        const Text('この学習言語を担当する有効な先生は、学生の成績を確認・採点できます。'),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        if (_asInt(_original?['status']) == 10)
          TextButton(
            onPressed: _saving || _loading || _conflict ? null : _closeExam,
            child: const Text('試験を終了'),
          ),
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('閉じる'),
        ),
        FilledButton(
          onPressed: _saving || _loading || _conflict || _original == null
              ? null
              : _save,
          child: Text(_saving ? '保存中' : '保存'),
        ),
      ],
    ),
  );
}
