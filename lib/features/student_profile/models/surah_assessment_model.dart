enum SurahAssessmentResult {
  passed('passed'),
  failed('failed');

  final String dbValue;

  const SurahAssessmentResult(this.dbValue);

  static SurahAssessmentResult fromDb(String value) {
    return SurahAssessmentResult.values.firstWhere(
      (result) => result.dbValue == value,
      orElse: () => throw FormatException('Unknown assessment result: $value'),
    );
  }
}

class SurahAssessmentModel {
  final String id;
  final String studentId;
  final int surahNumber;
  final int cycleNumber;
  final String? teacherId;
  final SurahAssessmentResult result;
  final int score;
  final String? notes;
  final DateTime assessedAt;

  const SurahAssessmentModel({
    required this.id,
    required this.studentId,
    required this.surahNumber,
    this.cycleNumber = 1,
    this.teacherId,
    required this.result,
    required this.score,
    this.notes,
    required this.assessedAt,
  });

  void validate() {
    if (cycleNumber < 1) {
      throw ArgumentError('cycleNumber must be at least 1.');
    }

    if (score < 0 || score > 100) {
      throw ArgumentError('Assessment score must be 0-100.');
    }

    if (surahNumber < 1 || surahNumber > 114) {
      throw ArgumentError('Invalid surah number.');
    }

    if (result == SurahAssessmentResult.passed && score < 80) {
      throw ArgumentError(
        'A passed assessment requires a score of at least 80.',
      );
    }

    if (result == SurahAssessmentResult.failed && score >= 80) {
      throw ArgumentError('A failed assessment must have a score below 80.');
    }
  }

  factory SurahAssessmentModel.fromMap(Map<String, dynamic> map) {
    return SurahAssessmentModel(
      id: map['id'] as String,
      studentId: map['student_id'] as String,
      surahNumber: map['surah_number'] as int,
      cycleNumber: map['cycle_number'] as int? ?? 1,
      teacherId: map['teacher_id'] as String?,
      result: SurahAssessmentResult.fromDb(map['result'] as String),
      score: map['score'] as int,
      notes: map['notes'] as String?,
      assessedAt: DateTime.parse(map['assessed_at'] as String),
    );
  }

  Map<String, dynamic> toMap() {
    validate();

    return {
      'id': id,
      'student_id': studentId,
      'surah_number': surahNumber,
      'cycle_number': cycleNumber,
      'teacher_id': teacherId,
      'result': result.dbValue,
      'score': score,
      'notes': notes,
      'assessed_at': assessedAt.toIso8601String(),
    };
  }
}
