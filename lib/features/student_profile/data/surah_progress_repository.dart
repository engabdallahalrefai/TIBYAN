import '../../../core/database/app_database.dart';
import '../models/surah_progress_model.dart';

class SurahProgressRepository {
  final AppDatabase _database;

  SurahProgressRepository({AppDatabase? database})
      : _database = database ?? AppDatabase.instance;

  /// حفظ تقدم السورة أو تحديثه.
  Future<void> saveProgress(
    SurahProgressModel progress,
  ) async {
    _validateProgress(progress);

    final db = await _database.database;

    await db.transaction((transaction) async {
      final existing = await transaction.query(
        'surah_progress',
        columns: ['student_id'],
        where: 'student_id = ? AND surah_number = ?',
        whereArgs: [
          progress.studentId,
          progress.surahNumber,
        ],
        limit: 1,
      );

      if (existing.isEmpty) {
        await transaction.insert(
          'surah_progress',
          progress.toMap(),
        );
      } else {
        await transaction.update(
          'surah_progress',
          progress.toMap(),
          where: 'student_id = ? AND surah_number = ?',
          whereArgs: [
            progress.studentId,
            progress.surahNumber,
          ],
        );
      }
    });
  }

  /// استرجاع جميع تقدم الطالب.
  Future<List<SurahProgressModel>> getStudentProgress(
    String studentId,
  ) async {
    final db = await _database.database;

    final result = await db.query(
      'surah_progress',
      where: 'student_id = ?',
      whereArgs: [studentId],
      orderBy: 'surah_number ASC',
    );

    return result.map(SurahProgressModel.fromMap).toList();
  }

  /// استرجاع تقدم سورة محددة لطالب.
  Future<SurahProgressModel?> getSurahProgress({
    required String studentId,
    required int surahNumber,
  }) async {
    final db = await _database.database;

    final result = await db.query(
      'surah_progress',
      where: 'student_id = ? AND surah_number = ?',
      whereArgs: [studentId, surahNumber],
      limit: 1,
    );

    if (result.isEmpty) return null;

    return SurahProgressModel.fromMap(result.first);
  }

  /// استرجاع السور حسب حالتها.
  Future<List<SurahProgressModel>> getProgressByStatus({
    required String studentId,
    required SurahProgressStatus status,
  }) async {
    final db = await _database.database;

    final result = await db.query(
      'surah_progress',
      where: 'student_id = ? AND status = ?',
      whereArgs: [studentId, status.dbValue],
      orderBy: 'surah_number ASC',
    );

    return result.map(SurahProgressModel.fromMap).toList();
  }

  /// حذف سجل تقدم سورة.
  Future<bool> deleteProgress({
    required String studentId,
    required int surahNumber,
  }) async {
    final db = await _database.database;

    final count = await db.delete(
      'surah_progress',
      where: 'student_id = ? AND surah_number = ?',
      whereArgs: [studentId, surahNumber],
    );

    return count > 0;
  }

  void _validateProgress(SurahProgressModel progress) {
    if (progress.surahNumber < 1 ||
        progress.surahNumber > 114) {
      throw ArgumentError('Invalid surah number.');
    }

    if (!progress.progressPercent.isFinite ||
        progress.progressPercent < 0 ||
        progress.progressPercent > 100) {
      throw ArgumentError('Invalid progress percentage.');
    }

    if (progress.lastPage != null &&
        (progress.lastPage! < 1 ||
            progress.lastPage! > 604)) {
      throw ArgumentError('Invalid last page.');
    }

    if (progress.status == SurahProgressStatus.completed &&
        progress.progressPercent != 100) {
      throw ArgumentError(
        'A completed surah must have 100% progress.',
      );
    }
  }
}
