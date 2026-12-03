enum SurahProgressStatus {
  remaining('remaining'),
  inProgress('in_progress'),
  readyForTest('ready_for_test'),
  completed('completed');

  final String dbValue;

  const SurahProgressStatus(this.dbValue);

  static SurahProgressStatus fromDb(String value) {
    return SurahProgressStatus.values.firstWhere(
      (status) => status.dbValue == value,
      orElse: () =>
          throw FormatException('Unknown surah progress status: $value'),
    );
  }
}

class SurahProgressModel {
  final String studentId;
  final int surahNumber;
  final int cycleNumber;
  final SurahProgressStatus status;
  final double progressPercent;
  final int? lastPage;
  final DateTime? startedAt;
  final DateTime? readyAt;
  final DateTime? completedAt;
  final DateTime updatedAt;

  const SurahProgressModel({
    required this.studentId,
    required this.surahNumber,
    this.cycleNumber = 1,
    required this.status,
    required this.progressPercent,
    this.lastPage,
    this.startedAt,
    this.readyAt,
    this.completedAt,
    required this.updatedAt,
  });

  factory SurahProgressModel.fromMap(Map<String, dynamic> map) {
    return SurahProgressModel(
      studentId: map['student_id'] as String,
      surahNumber: map['surah_number'] as int,
      cycleNumber: map['cycle_number'] as int? ?? 1,
      status: SurahProgressStatus.fromDb(map['status'] as String),
      progressPercent: (map['progress_percent'] as num).toDouble(),
      lastPage: map['last_page'] as int?,
      startedAt: _parseProgressDate(map['started_at']),
      readyAt: _parseProgressDate(map['ready_at']),
      completedAt: _parseProgressDate(map['completed_at']),
      updatedAt: DateTime.parse(map['updated_at'] as String),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'student_id': studentId,
      'surah_number': surahNumber,
      'cycle_number': cycleNumber,
      'status': status.dbValue,
      'progress_percent': progressPercent,
      'last_page': lastPage,
      'started_at': startedAt?.toIso8601String(),
      'ready_at': readyAt?.toIso8601String(),
      'completed_at': completedAt?.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }
}

DateTime? _parseProgressDate(Object? value) {
  if (value == null) return null;
  return DateTime.parse(value as String);
}
