enum PageAttemptStatus {
  inProgress('in_progress'),
  accepted('accepted'),
  rejected('rejected');

  final String dbValue;

  const PageAttemptStatus(this.dbValue);

  static PageAttemptStatus fromDb(String value) {
    return PageAttemptStatus.values.firstWhere(
      (status) => status.dbValue == value,
      orElse: () =>
          throw FormatException('Unknown page attempt status: $value'),
    );
  }
}

enum RecitationType {
  newRecitation('new'),
  oldRecitation('old'),
  link('link');

  final String dbValue;

  const RecitationType(this.dbValue);

  static RecitationType fromDb(String value) {
    return RecitationType.values.firstWhere(
      (type) => type.dbValue == value,
      orElse: () => throw FormatException('Unknown recitation type: $value'),
    );
  }
}

class PageAttemptModel {
  final String id;
  final String studentId;
  final int surahNumber;
  final int pageNumber;
  final int cycleNumber;
  final int attemptNumber;
  final PageAttemptStatus status;
  final int? score;
  final RecitationType? recitationType;
  final String? teacherId;
  final DateTime startedAt;
  final DateTime? submittedAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  const PageAttemptModel({
    required this.id,
    required this.studentId,
    required this.surahNumber,
    required this.pageNumber,
    this.cycleNumber = 1,
    required this.attemptNumber,
    required this.status,
    this.score,
    this.recitationType,
    this.teacherId,
    required this.startedAt,
    this.submittedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  void validate() {
    if (cycleNumber < 1) {
      throw ArgumentError('cycleNumber must be at least 1.');
    }

    if (attemptNumber < 1) {
      throw ArgumentError('attemptNumber must be at least 1.');
    }

    if (score != null && (score! < 0 || score! > 100)) {
      throw ArgumentError('Score must be between 0 and 100.');
    }

    if (status == PageAttemptStatus.accepted) {
      if (score == null || recitationType == null) {
        throw ArgumentError(
          'An accepted attempt requires score and recitation type.',
        );
      }

      if (score! < 80) {
        throw ArgumentError(
          'An accepted page must meet the passing score of 80.',
        );
      }
    } else if (recitationType != null) {
      throw ArgumentError(
        'Recitation type is only assigned to accepted attempts.',
      );
    }
  }

  factory PageAttemptModel.fromMap(Map<String, dynamic> map) {
    final type = map['recitation_type'] as String?;

    return PageAttemptModel(
      id: map['id'] as String,
      studentId: map['student_id'] as String,
      surahNumber: map['surah_number'] as int,
      pageNumber: map['page_number'] as int,
      cycleNumber: map['cycle_number'] as int? ?? 1,
      attemptNumber: map['attempt_number'] as int,
      status: PageAttemptStatus.fromDb(map['status'] as String),
      score: map['score'] as int?,
      recitationType: type == null ? null : RecitationType.fromDb(type),
      teacherId: map['teacher_id'] as String?,
      startedAt: DateTime.parse(map['started_at'] as String),
      submittedAt: _parseAttemptDate(map['submitted_at']),
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: DateTime.parse(map['updated_at'] as String),
    );
  }

  Map<String, dynamic> toMap() {
    validate();

    return {
      'id': id,
      'student_id': studentId,
      'surah_number': surahNumber,
      'page_number': pageNumber,
      'cycle_number': cycleNumber,
      'attempt_number': attemptNumber,
      'status': status.dbValue,
      'score': score,
      'recitation_type': recitationType?.dbValue,
      'teacher_id': teacherId,
      'started_at': startedAt.toIso8601String(),
      'submitted_at': submittedAt?.toIso8601String(),
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }
}

DateTime? _parseAttemptDate(Object? value) {
  if (value == null) return null;
  return DateTime.parse(value as String);
}
