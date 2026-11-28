part of '../main.dart';

const _examSaveFailedMessage = '回答を保存できませんでした。通信状況を確認して、もう一度提出してください。';

// One queue per question: a slow response must never overwrite a later choice.
// Failed writes are retried by a new selection or an explicit submit, not a timer.
class _ExamAnswerAutosaver {
  _ExamAnswerAutosaver({required this.attempt, required this.onChanged}) {
    for (final entry in attempt.questions.indexed) {
      final answer = entry.$2.savedAnswer;
      if (answer.isNotEmpty) {
        answers[entry.$1] = answer;
        saved[entry.$1] = answer;
      }
    }
  }

  final ExamAttemptPayload attempt;
  final VoidCallback onChanged;
  final answers = <int, String>{};
  final saved = <int, String>{};
  final failed = <int>{};
  final _pending = <int, Future<void>>{};
  final _timers = <int, Timer>{};
  bool _disposed = false;

  Set<int> get saving => {..._pending.keys, ..._timers.keys};

  void change(int index, String answer) {
    if (_disposed) return;
    answers[index] = answer;
    failed.remove(index);
    _timers.remove(index)?.cancel();
    if (attempt.questions[index].options.isEmpty) {
      _timers[index] = Timer(const Duration(milliseconds: 400), () {
        _timers.remove(index);
        unawaited(_saveLatest(index));
      });
    } else {
      unawaited(_saveLatest(index));
    }
    _notify();
  }

  Future<void> _saveLatest(int index) {
    final pending = _pending[index];
    if (pending != null) return pending;
    if (_disposed || answers[index] == null || answers[index] == saved[index]) {
      return Future.value();
    }
    final completion = Completer<void>();
    _pending[index] = completion.future;
    failed.remove(index);
    _notify();
    unawaited(() async {
      try {
        while (!_disposed && answers[index] != saved[index]) {
          if (_timers.containsKey(index)) break;
          final answer = answers[index]!;
          try {
            await ItClassApi.instance.saveExamAnswer(
              attemptId: attempt.attemptId,
              paperQuestionId: attempt.questions[index].paperQuestionId!,
              answerContent: answer,
            );
          } catch (_) {
            if (!_disposed) {
              // A failed response can still mean the server accepted the write.
              // Force the next retry to send the current choice even if it was
              // the previously acknowledged value.
              saved.remove(index);
              failed.add(index);
            }
            break;
          }
          if (_disposed) break;
          saved[index] = answer;
          failed.remove(index);
        }
      } finally {
        _pending.remove(index);
        _notify();
        completion.complete();
      }
    }());
    return completion.future;
  }

  Future<bool> flush() async {
    for (final timer in _timers.values) {
      timer.cancel();
    }
    _timers.clear();
    await Future.wait(answers.keys.toList().map(_saveLatest));
    return !_disposed &&
        answers.entries.every((entry) => saved[entry.key] == entry.value);
  }

  void _notify() {
    if (!_disposed) onChanged();
  }

  void dispose() {
    _disposed = true;
    for (final timer in _timers.values) {
      timer.cancel();
    }
    _timers.clear();
  }
}
