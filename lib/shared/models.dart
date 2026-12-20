part of '../main.dart';

class MenuItem {
  const MenuItem(this.icon, this.label, this.color);

  final IconData icon;
  final String label;
  final Color color;
}

class ChatMessage {
  const ChatMessage(
    this.author,
    this.text, {
    this.id,
    this.conversationId,
    this.senderAccountId,
    this.senderName = '',
  });

  factory ChatMessage.student(String text) {
    return ChatMessage(MessageAuthor.student, text);
  }

  factory ChatMessage.ai(String text) {
    return ChatMessage(MessageAuthor.ai, text);
  }

  factory ChatMessage.teacher(
    String text, {
    int? id,
    int? senderAccountId,
    String senderName = '',
  }) {
    return ChatMessage(
      MessageAuthor.teacher,
      text,
      id: id,
      senderAccountId: senderAccountId,
      senderName: senderName,
    );
  }

  final MessageAuthor author;
  final String text;
  final int? id;
  final int? conversationId;
  final int? senderAccountId;
  final String senderName;
}

enum MessageAuthor { student, ai, teacher }

class ResourceTeacher {
  const ResourceTeacher({
    required this.accountId,
    required this.realName,
    this.accountNo = '',
    this.avatar = '',
    this.status = 0,
    this.programmingLanguages = const [],
  });
  factory ResourceTeacher.fromJson(Map<String, dynamic> json) =>
      ResourceTeacher(
        accountId: _asInt(json['accountId'] ?? json['id']) ?? 0,
        realName: _asString(json['realName']),
        accountNo: _asString(json['accountNo']),
        avatar: _asString(json['avatar']),
        status: _asInt(json['status']) ?? 0,
        programmingLanguages: _asList(json['programmingLanguages'])
            .map((value) => _asString(value).trim())
            .where((value) => value.isNotEmpty)
            .toList(),
      );
  final List<String> programmingLanguages;
  final int accountId;
  final String realName;
  final String accountNo;
  final String avatar;
  final int status;
}

class Topic {
  const Topic(
    this.title,
    this.category,
    this.question,
    this.answer, {
    this.id,
    this.unreadTeacherReply = false,
  });

  final int? id;
  final String title;
  final String category;
  final String question;
  final String answer;
  final bool unreadTeacherReply;
}

class Lesson {
  const Lesson({
    this.id,
    this.classroomId,
    this.chapterNo,
    required this.title,
    required this.level,
    required this.summary,
    required this.content,
    required this.code,
    required this.sections,
    required this.exercise,
    required this.aiSummary,
    this.documentUrl = '',
    this.fileName = '',
    this.teachers = const [],
  });

  final int? id;
  final int? classroomId;
  final int? chapterNo;
  final String title;
  final String level;
  final String summary;
  final String content;
  final String code;
  final List<LessonSection> sections;
  final LessonExercise exercise;
  final String aiSummary;
  final String documentUrl;
  final String fileName;
  final List<ResourceTeacher> teachers;
}

class LessonSection {
  const LessonSection({
    required this.heading,
    required this.body,
    required this.keyPoints,
  });

  final String heading;
  final String body;
  final List<String> keyPoints;
}

class LessonExercise {
  const LessonExercise({
    required this.question,
    required this.options,
    required this.answerIndex,
    required this.correctReason,
    required this.wrongReason,
    required this.standardAnswer,
  });

  final String question;
  final List<String> options;
  final int answerIndex;
  final String correctReason;
  final String wrongReason;
  final String standardAnswer;
}

class LearningVideo {
  const LearningVideo({
    this.id,
    this.classroomId,
    required this.title,
    required this.category,
    required this.duration,
    required this.progress,
    required this.description,
    required this.videoUrl,
    this.durationSeconds = 0,
    this.lastPositionSeconds = 0,
    this.contentVersion = 0,
    this.teachers = const [],
  });

  final int? id;
  final int? classroomId;
  final String title;
  final String category;
  final String duration;
  final double progress;
  final String description;
  final String videoUrl;
  final int durationSeconds;
  final int lastPositionSeconds;
  final int contentVersion;
  final List<ResourceTeacher> teachers;
}

class ExamResult {
  const ExamResult({
    required this.attemptId,
    required this.totalScore,
    required this.paperTotalScore,
    required this.passed,
    required this.answersVisible,
    required this.answers,
  });

  final int attemptId;
  final double totalScore;
  final double paperTotalScore;
  final bool? passed;
  final bool answersVisible;
  final List<ExamAnswerResult> answers;

  ExamAnswerResult? answerFor(int? paperQuestionId) {
    if (paperQuestionId == null) return null;
    for (final answer in answers) {
      if (answer.paperQuestionId == paperQuestionId) return answer;
    }
    return null;
  }
}

class ExamAnswerResult {
  const ExamAnswerResult({
    required this.paperQuestionId,
    required this.answerContent,
    required this.referenceAnswer,
    required this.analysis,
    required this.score,
    required this.correct,
    this.graderComment = '',
  });

  final int paperQuestionId;
  final String answerContent;
  final String referenceAnswer;
  final String analysis;
  final double score;
  final bool? correct;
  final String graderComment;
}

class MemberProfile {
  const MemberProfile({
    required this.realName,
    required this.nickname,
    required this.avatar,
    required this.mobile,
    required this.email,
    required this.programmingLanguage,
  });

  final String realName;
  final String nickname;
  final String avatar;
  final String mobile;
  final String email;
  final String programmingLanguage;
}

String _examQuestionTitleFromContent(String content) =>
    String.fromCharCodes(content.trim().split('\n').first.runes.take(80));

// A title derived from the question text is displayed as the full question.
String _examQuestionDisplayTitle(String title, String content) {
  final label = title.trim();
  if (content.trim().isNotEmpty &&
      (label.isEmpty ||
          label == content.trim() ||
          label == _examQuestionTitleFromContent(content).trim() ||
          // Older manual questions used the exam name plus a question number.
          RegExp(r'^.+ 第[1-9][0-9]*問$').hasMatch(label))) {
    return content;
  }
  return title;
}

class ExamQuestion {
  const ExamQuestion({
    this.paperQuestionId,
    this.questionId,
    this.type,
    this.optionKeys,
    this.score,
    this.savedAnswer = '',
    required this.topic,
    required this.question,
    required this.options,
    required this.answerIndex,
    required this.explanation,
  });

  final int? paperQuestionId;
  final int? questionId;
  final int? type;
  final List<String>? optionKeys;
  final int? score;
  final String savedAnswer;
  final String topic;
  final String question;
  final List<String> options;
  final int answerIndex;
  final String explanation;
}

class ScoreResult {
  const ScoreResult({
    this.gradingMethod = '',
    required this.score,
    required this.examTitle,
    required this.examDate,
    required this.correctItems,
    required this.deductions,
    required this.standardAnswer,
    required this.tips,
  });

  final int score;
  final String gradingMethod;
  final String examTitle;
  final String examDate;
  final List<String> correctItems;
  final List<ScoreDeduction> deductions;
  final String standardAnswer;
  final List<String> tips;
}

class ScoreDeduction {
  const ScoreDeduction({
    required this.points,
    required this.title,
    required this.reason,
    required this.fix,
  });

  final int points;
  final String title;
  final String reason;
  final String fix;
}

class CodeAssignment {
  const CodeAssignment({
    this.id,
    required this.title,
    required this.level,
    required this.status,
    required this.summary,
    required this.prompt,
    required this.requirements,
    required this.starterCode,
    required this.standardAnswer,
    required this.expectedKeywords,
  });

  final int? id;
  final String title;
  final String level;
  final String status;
  final String summary;
  final String prompt;
  final List<String> requirements;
  final String starterCode;
  final String standardAnswer;
  final List<String> expectedKeywords;
}

class TeacherAiConversation {
  const TeacherAiConversation({
    required this.id,
    required this.title,
    required this.student,
    this.studentNickname = '',
    this.studentAccountId,
    this.studentAccountNo = '',
    this.waitingCount = 0,
    this.lastMessageTime,
  });

  final int id;
  final String title;
  final String student;
  final String studentNickname;
  final int? studentAccountId;
  final String studentAccountNo;
  final int waitingCount;
  final DateTime? lastMessageTime;

  TeacherAiConversation copyWith({
    int? waitingCount,
    DateTime? lastMessageTime,
  }) => TeacherAiConversation(
    id: id,
    title: title,
    student: student,
    studentNickname: studentNickname,
    studentAccountId: studentAccountId,
    studentAccountNo: studentAccountNo,
    waitingCount: waitingCount ?? this.waitingCount,
    lastMessageTime: lastMessageTime ?? this.lastMessageTime,
  );
}

class TeacherRequest {
  const TeacherRequest({
    this.questionId,
    this.conversationId,
    this.classroomId,
    required this.student,
    required this.category,
    required this.question,
    required this.aiAnswer,
    this.waitingForTeacher = false,
    this.teacherAnswer,
    this.teacherReplies = const [],
  });

  final int? questionId;
  final int? conversationId;
  final int? classroomId;
  final String student;
  final String category;
  final String question;
  final String aiAnswer;
  final bool waitingForTeacher;
  final String? teacherAnswer;
  final List<ChatMessage> teacherReplies;

  TeacherRequest copyWith({
    bool? waitingForTeacher,
    String? aiAnswer,
    String? teacherAnswer,
    List<ChatMessage>? teacherReplies,
  }) {
    return TeacherRequest(
      questionId: questionId,
      conversationId: conversationId,
      classroomId: classroomId,
      student: student,
      category: category,
      question: question,
      aiAnswer: aiAnswer ?? this.aiAnswer,
      waitingForTeacher: waitingForTeacher ?? this.waitingForTeacher,
      teacherAnswer: teacherAnswer ?? this.teacherAnswer,
      teacherReplies: teacherReplies ?? this.teacherReplies,
    );
  }
}

class StudentProfile {
  const StudentProfile(
    this.name,
    this.status,
    this.lastQuestion, {
    this.accountId,
    this.classroomId,
    this.accountNo,
    this.conversationId,
    this.unreadCount = 0,
    this.lastMessageTime,
    this.resourceType,
    this.resourceId,
    this.resourceName = '',
    this.nickname = '',
    required this.email,
    required this.phone,
  });

  final int? accountId;
  final int? classroomId;
  final String? accountNo;
  final int? conversationId;
  final int unreadCount;
  final DateTime? lastMessageTime;
  final String? resourceType;
  final int? resourceId;
  final String resourceName;
  final String name;
  final String nickname;
  final String status;
  final String lastQuestion;
  final String email;
  final String phone;

  StudentProfile copyWith({
    String? lastQuestion,
    int? conversationId,
    int? unreadCount,
    DateTime? lastMessageTime,
  }) {
    return StudentProfile(
      name,
      status,
      lastQuestion ?? this.lastQuestion,
      accountId: accountId,
      classroomId: classroomId,
      accountNo: accountNo,
      conversationId: conversationId ?? this.conversationId,
      unreadCount: unreadCount ?? this.unreadCount,
      lastMessageTime: lastMessageTime ?? this.lastMessageTime,
      resourceType: resourceType,
      resourceId: resourceId,
      resourceName: resourceName,
      nickname: nickname,
      email: email,
      phone: phone,
    );
  }
}

class ChatConversationSummary {
  const ChatConversationSummary({
    required this.id,
    required this.classroomId,
    required this.peerAccountId,
    required this.lastMessageId,
    required this.lastMessageContent,
    required this.lastMessageTime,
    required this.unreadCount,
  });

  final int id;
  final int classroomId;
  final int peerAccountId;
  final int? lastMessageId;
  final String lastMessageContent;
  final DateTime? lastMessageTime;
  final int unreadCount;
}

List<StudentProfile> mergeChatContactsWithConversations(
  List<StudentProfile> contacts,
  List<ChatConversationSummary> conversations,
) {
  final conversationByContact = <String, ChatConversationSummary>{
    for (final conversation in conversations)
      '${conversation.classroomId}:${conversation.peerAccountId}': conversation,
  };
  final merged = contacts.map((contact) {
    final conversation =
        conversationByContact['${contact.classroomId}:${contact.accountId}'];
    if (conversation == null) return contact;
    return contact.copyWith(
      lastQuestion: conversation.lastMessageContent.isEmpty
          ? contact.lastQuestion
          : conversation.lastMessageContent,
      conversationId: conversation.id,
      unreadCount: conversation.unreadCount,
      lastMessageTime: conversation.lastMessageId == null
          ? null
          : conversation.lastMessageTime,
    );
  }).toList();
  merged.sort((left, right) {
    final leftTime = left.lastMessageTime;
    final rightTime = right.lastMessageTime;
    if (leftTime == null && rightTime == null) return 0;
    if (leftTime == null) return 1;
    if (rightTime == null) return -1;
    return rightTime.compareTo(leftTime);
  });
  return merged;
}

class ExamReport {
  const ExamReport(
    this.student,
    this.score,
    this.weakness,
    this.recommendation,
  );

  final String student;
  final int score;
  final String weakness;
  final String recommendation;
}

class CodeReviewItem {
  const CodeReviewItem(this.student, this.title, this.score, this.feedback);

  final String student;
  final String title;
  final int score;
  final String feedback;
}

enum LearningMode { video, document, questionBank }

enum UploadMaterialType { video, pdf, test }

enum ProfileSettingSection { profile, avatar, password, contact }

enum SystemManagementSection { createStudent, allStudents }
