import 'package:sqflite/sqflite.dart';

import '../../../core/database/app_database.dart';
import '../../../core/utils/id_generator.dart';
import '../../student_profile/data/surah_info.dart';
import '../domain/mushaf_scoring_policy.dart';
import '../models/page_annotation_model.dart';
import '../models/page_attempt_model.dart';

class PageAttemptRepository {
  final AppDatabase _database;

  PageAttemptRepository({AppDatabase? database})
    : _database = database ?? AppDatabase.instance;

  /// إنشاء محاولة جديدة دون حفظها حتى الآن.
  Future<PageAttemptModel> createDraft({
    required String studentId,
    required int surahNumber,
    required int pageNumber,
    int cycleNumber = 1,
    String? teacherId,
  }) async {
    if (cycleNumber < 1) {
      throw ArgumentError('cycleNumber must be at least 1.');
    }

    _validatePage(surahNumber, pageNumber);

    final db = await _database.database;

    final result = await db.rawQuery(
      '''
      SELECT COALESCE(MAX(attempt_number), 0) + 1 AS next_number
      FROM page_attempts
      WHERE student_id = ?
        AND surah_number = ?
        AND page_number = ?
      ''',
      [studentId, surahNumber, pageNumber],
    );

    final attemptNumber = result.first['next_number'] as int;
    final now = DateTime.now();

    return PageAttemptModel(
      id: IdGenerator.generate('attempt'),
      studentId: studentId,
      surahNumber: surahNumber,
      pageNumber: pageNumber,
      cycleNumber: cycleNumber,
      attemptNumber: attemptNumber,
      status: PageAttemptStatus.inProgress,
      teacherId: teacherId,
      startedAt: now,
      createdAt: now,
      updatedAt: now,
    );
  }

  /// حفظ المحاولة ورسوماتها بصورة ذرية.
  /// إذا فشل حفظ أي رسمة، يتم التراجع عن العملية كاملة.
  /// حفظ المحاولة ورسوماتها ضمن معاملة مستقلة.
  Future<void> saveAttempt(
    PageAttemptModel attempt, {
    List<PageAnnotationModel> annotations = const [],
  }) async {
    final db = await _database.database;

    await db.transaction((transaction) async {
      await saveAttemptInTransaction(
        transaction,
        attempt,
        annotations: annotations,
      );
    });
  }

  /// حفظ المحاولة ضمن معاملة خارجية مشتركة.
  /// تستخدمها خدمة دورة حياة السورة لتحديث المحاولة والتقدم معاً.
  Future<void> saveAttemptInTransaction(
    Transaction transaction,
    PageAttemptModel attempt, {
    List<PageAnnotationModel> annotations = const [],
  }) async {
    _validatePage(attempt.surahNumber, attempt.pageNumber);
    attempt.validate();

    for (final annotation in annotations) {
      if (annotation.pageAttemptId != attempt.id) {
        throw ArgumentError('Annotation does not belong to this attempt.');
      }
    }

    final score = MushafScoringPolicy.calculateScore(annotations);

    if (attempt.status == PageAttemptStatus.accepted) {
      if (!MushafScoringPolicy.canAccept(annotations)) {
        throw StateError(
          'The page requires tracking and a score of at least 80.',
        );
      }

      if (attempt.score != score) {
        throw ArgumentError(
          'Attempt score does not match annotation deductions.',
        );
      }
    }

    if (attempt.status == PageAttemptStatus.rejected) {
      if (attempt.score != score || score >= MushafScoringPolicy.passingScore) {
        throw ArgumentError(
          'Rejected attempt must have its calculated score below 80.',
        );
      }
    }

    final existing = await transaction.query(
      'page_attempts',
      columns: ['id', 'status'],
      where: 'id = ?',
      whereArgs: [attempt.id],
      limit: 1,
    );

    if (existing.isEmpty) {
      await transaction.insert('page_attempts', attempt.toMap());
    } else {
      final existingStatus = existing.first['status'] as String?;

      if (existingStatus != PageAttemptStatus.inProgress.dbValue) {
        throw StateError(
          'Finalized attempts are immutable. Create a new draft instead.',
        );
      }

      await transaction.update(
        'page_attempts',
        attempt.toMap(),
        where: 'id = ?',
        whereArgs: [attempt.id],
      );
    }

    await transaction.delete(
      'page_annotations',
      where: 'page_attempt_id = ?',
      whereArgs: [attempt.id],
    );

    for (final annotation in annotations) {
      final annotationMap = annotation.toMap();

      annotationMap['deduction'] = MushafScoringPolicy.deductionFor(
        annotation.tool,
      );

      await transaction.insert('page_annotations', annotationMap);
    }
  }

  /// استرجاع محاولة بواسطة المعرف.
  Future<PageAttemptModel?> getAttemptById(String id) async {
    final db = await _database.database;

    final result = await db.query(
      'page_attempts',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );

    if (result.isEmpty) return null;

    return PageAttemptModel.fromMap(result.first);
  }

  /// استرجاع جميع محاولات صفحة محددة.
  Future<List<PageAttemptModel>> getPageAttempts({
    required String studentId,
    required int surahNumber,
    required int pageNumber,
    int? cycleNumber,
  }) async {
    final db = await _database.database;

    final where = StringBuffer(
      'student_id = ? AND surah_number = ? AND page_number = ?',
    );

    final whereArgs = <Object?>[studentId, surahNumber, pageNumber];

    if (cycleNumber != null) {
      where.write(' AND cycle_number = ?');
      whereArgs.add(cycleNumber);
    }

    final result = await db.query(
      'page_attempts',
      where: where.toString(),
      whereArgs: whereArgs,
      orderBy: 'attempt_number DESC',
    );

    return result.map(PageAttemptModel.fromMap).toList();
  }

  /// استرجاع آخر محاولة لصفحة.
  Future<PageAttemptModel?> getLatestPageAttempt({
    required String studentId,
    required int surahNumber,
    required int pageNumber,
    int? cycleNumber,
  }) async {
    final db = await _database.database;

    final where = StringBuffer(
      'student_id = ? AND surah_number = ? AND page_number = ?',
    );

    final whereArgs = <Object?>[studentId, surahNumber, pageNumber];

    if (cycleNumber != null) {
      where.write(' AND cycle_number = ?');
      whereArgs.add(cycleNumber);
    }

    final result = await db.query(
      'page_attempts',
      where: where.toString(),
      whereArgs: whereArgs,
      orderBy: 'attempt_number DESC',
      limit: 1,
    );

    if (result.isEmpty) return null;

    return PageAttemptModel.fromMap(result.first);
  }

  /// استرجاع جميع محاولات الطالب.
  Future<List<PageAttemptModel>> getStudentAttempts(String studentId) async {
    final db = await _database.database;

    final result = await db.query(
      'page_attempts',
      where: 'student_id = ?',
      whereArgs: [studentId],
      orderBy: 'started_at DESC',
    );

    return result.map(PageAttemptModel.fromMap).toList();
  }

  /// استرجاع رسومات وملاحظات محاولة معينة.
  Future<List<PageAnnotationModel>> getAnnotations(String attemptId) async {
    final db = await _database.database;

    final result = await db.query(
      'page_annotations',
      where: 'page_attempt_id = ?',
      whereArgs: [attemptId],
      orderBy: 'display_order ASC, created_at ASC',
    );

    return result.map(PageAnnotationModel.fromMap).toList();
  }

  /// حذف محاولة، وتحذف رسوماتها تلقائياً بواسطة Foreign Keys.
  Future<bool> deleteAttempt(String id) async {
    final db = await _database.database;

    final count = await db.delete(
      'page_attempts',
      where: 'id = ?',
      whereArgs: [id],
    );

    return count > 0;
  }

  /// استعادة محاولة التسميع المفتوحة أو إنشاء مسودة محفوظة جديدة.
  Future<PageAttemptModel> getOrCreateDraft({
    required String studentId,
    required int surahNumber,
    required int pageNumber,
    int cycleNumber = 1,
    String? teacherId,
  }) async {
    if (cycleNumber < 1) {
      throw ArgumentError('cycleNumber must be at least 1.');
    }

    final existing = await getLatestPageAttempt(
      studentId: studentId,
      surahNumber: surahNumber,
      pageNumber: pageNumber,
      cycleNumber: cycleNumber,
    );

    if (existing != null && existing.status == PageAttemptStatus.inProgress) {
      return existing;
    }

    final draft = await createDraft(
      studentId: studentId,
      surahNumber: surahNumber,
      pageNumber: pageNumber,
      cycleNumber: cycleNumber,
      teacherId: teacherId,
    );

    await saveAttempt(draft);

    return draft;
  }

  void _validatePage(int surahNumber, int pageNumber) {
    if (surahNumber < 1 || surahNumber > 114) {
      throw ArgumentError('Invalid surah number.');
    }

    final surah = SurahInfo.byNumber(surahNumber);

    if (pageNumber < surah.startPage || pageNumber > surah.endPage) {
      throw ArgumentError('Page $pageNumber is outside surah ${surah.name}.');
    }
  }
}
