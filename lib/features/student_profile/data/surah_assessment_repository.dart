import '../../../core/database/app_database.dart';
import '../models/surah_assessment_model.dart';

class SurahAssessmentRepository {
  final AppDatabase _database;

  SurahAssessmentRepository({AppDatabase? database})
      : _database = database ?? AppDatabase.instance;

  /// إضافة نتيجة سبر جديدة.
  Future<void> addAssessment(
    SurahAssessmentModel assessment,
  ) async {
    assessment.validate();

    final db = await _database.database;

    await db.insert(
      'surah_assessments',
      assessment.toMap(),
    );
  }

  /// استرجاع جميع اختبارات الطالب.
  Future<List<SurahAssessmentModel>> getStudentAssessments(
    String studentId,
  ) async {
    final db = await _database.database;

    final result = await db.query(
      'surah_assessments',
      where: 'student_id = ?',
      whereArgs: [studentId],
      orderBy: 'assessed_at DESC',
    );

    return result.map(SurahAssessmentModel.fromMap).toList();
  }

  /// استرجاع تاريخ اختبارات سورة معينة.
  Future<List<SurahAssessmentModel>> getSurahAssessmentHistory({
    required String studentId,
    required int surahNumber,
  }) async {
    final db = await _database.database;

    final result = await db.query(
      'surah_assessments',
      where: 'student_id = ? AND surah_number = ?',
      whereArgs: [studentId, surahNumber],
      orderBy: 'assessed_at DESC',
    );

    return result.map(SurahAssessmentModel.fromMap).toList();
  }

  /// آخر نتيجة سبر لسورة محددة.
  Future<SurahAssessmentModel?> getLatestAssessment({
    required String studentId,
    required int surahNumber,
  }) async {
    final db = await _database.database;

    final result = await db.query(
      'surah_assessments',
      where: 'student_id = ? AND surah_number = ?',
      whereArgs: [studentId, surahNumber],
      orderBy: 'assessed_at DESC',
      limit: 1,
    );

    if (result.isEmpty) return null;

    return SurahAssessmentModel.fromMap(result.first);
  }
}
