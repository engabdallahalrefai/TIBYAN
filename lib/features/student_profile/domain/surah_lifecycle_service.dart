import 'package:sqflite/sqflite.dart';

import '../../../core/database/app_database.dart';
import '../../mushaf/data/page_attempt_repository.dart';
import '../../mushaf/models/page_annotation_model.dart';
import '../../mushaf/models/page_attempt_model.dart';
import '../data/surah_info.dart';
import '../models/surah_assessment_model.dart';
import '../models/surah_progress_model.dart';

/// يدير دورة حياة السورة ودورات التسميع والاختبارات.
class SurahLifecycleService {
  final AppDatabase _database;
  final PageAttemptRepository _attemptRepository;

  SurahLifecycleService({
    AppDatabase? database,
    PageAttemptRepository? attemptRepository,
  }) : _database = database ?? AppDatabase.instance,
       _attemptRepository = attemptRepository ?? PageAttemptRepository();

  /// استرجاع سجل تقدم سورة محددة.
  /// عدم وجود سجل يعني أنها متبقية لأول مرة.
  Future<SurahProgressModel?> getProgress({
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

  /// بدء السورة أو استعادة حالتها الحالية.
  ///
  /// إذا كانت متبقية نتيجة إرجاع سابق، تبدأ دورة جديدة.
  /// أما الجاهزة للسبر أو المنجزة فلا تتغير حالتها عند فتحها.
  Future<SurahProgressModel> startSurah({
    required String studentId,
    required int surahNumber,
  }) async {
    final surah = SurahInfo.byNumber(surahNumber);
    final db = await _database.database;
    final now = DateTime.now();

    await db.transaction((transaction) async {
      final existing = await _findProgress(transaction, studentId, surahNumber);

      late final SurahProgressModel next;

      if (existing == null) {
        next = SurahProgressModel(
          studentId: studentId,
          surahNumber: surahNumber,
          cycleNumber: 1,
          status: SurahProgressStatus.inProgress,
          progressPercent: 0,
          lastPage: surah.startPage,
          startedAt: now,
          updatedAt: now,
        );
      } else if (existing.status == SurahProgressStatus.remaining) {
        next = SurahProgressModel(
          studentId: studentId,
          surahNumber: surahNumber,
          cycleNumber: existing.cycleNumber + 1,
          status: SurahProgressStatus.inProgress,
          progressPercent: 0,
          lastPage: surah.startPage,
          startedAt: now,
          updatedAt: now,
        );
      } else {
        next = SurahProgressModel(
          studentId: studentId,
          surahNumber: surahNumber,
          cycleNumber: existing.cycleNumber,
          status: existing.status,
          progressPercent: existing.progressPercent,
          lastPage: existing.lastPage ?? surah.startPage,
          startedAt: existing.startedAt ?? now,
          readyAt: existing.readyAt,
          completedAt: existing.completedAt,
          updatedAt: now,
        );
      }

      await _writeProgress(transaction, next);
    });

    final result = await getProgress(
      studentId: studentId,
      surahNumber: surahNumber,
    );

    if (result == null) {
      throw StateError('Failed to initialize surah progress.');
    }

    return result;
  }

  /// حفظ آخر صفحة زارها الطالب دون تغيير حالة السورة أو دورتها.
  Future<void> saveLastVisitedPage({
    required String studentId,
    required int surahNumber,
    required int pageNumber,
  }) async {
    final surah = SurahInfo.byNumber(surahNumber);

    if (pageNumber < surah.startPage || pageNumber > surah.endPage) {
      throw ArgumentError('Page $pageNumber is outside surah ${surah.name}.');
    }

    final db = await _database.database;
    final now = DateTime.now();

    await db.transaction((transaction) async {
      final existing = await _findProgress(transaction, studentId, surahNumber);

      if (existing?.status == SurahProgressStatus.remaining) {
        throw StateError('Start the surah before saving its visited page.');
      }

      final next = SurahProgressModel(
        studentId: studentId,
        surahNumber: surahNumber,
        cycleNumber: existing?.cycleNumber ?? 1,
        status: existing?.status ?? SurahProgressStatus.inProgress,
        progressPercent: existing?.progressPercent ?? 0,
        lastPage: pageNumber,
        startedAt: existing?.startedAt ?? now,
        readyAt: existing?.readyAt,
        completedAt: existing?.completedAt,
        updatedAt: now,
      );

      await _writeProgress(transaction, next);
    });
  }

  /// حفظ محاولة الصفحة ورسوماتها وإعادة حساب تقدم الدورة الحالية.
  Future<SurahProgressModel> savePageAttempt({
    required PageAttemptModel attempt,
    List<PageAnnotationModel> annotations = const [],
  }) async {
    final surah = SurahInfo.byNumber(attempt.surahNumber);

    if (attempt.pageNumber < surah.startPage ||
        attempt.pageNumber > surah.endPage) {
      throw ArgumentError(
        'Page ${attempt.pageNumber} is outside surah ${surah.name}.',
      );
    }

    final db = await _database.database;
    final now = DateTime.now();

    await db.transaction((transaction) async {
      final existing = await _findProgress(
        transaction,
        attempt.studentId,
        attempt.surahNumber,
      );

      if (existing == null) {
        throw StateError('The surah must be started before saving attempts.');
      }

      if (existing.status != SurahProgressStatus.inProgress) {
        throw StateError(
          'Page attempts can only be saved while the surah is in progress.',
        );
      }

      if (attempt.cycleNumber != existing.cycleNumber) {
        throw StateError(
          'The attempt belongs to an old or inactive recitation cycle.',
        );
      }

      // حفظ المحاولة والرسومات ضمن المعاملة نفسها.
      await _attemptRepository.saveAttemptInTransaction(
        transaction,
        attempt,
        annotations: annotations,
      );

      // لا نقرأ أي اعتماد من دورة سابقة.
      final latestAttempts = await _getLatestFinalizedAttempts(
        transaction,
        studentId: attempt.studentId,
        surahNumber: attempt.surahNumber,
        cycleNumber: attempt.cycleNumber,
      );

      final acceptedPages = latestAttempts
          .where((row) => row['status'] == 'accepted')
          .length;

      final totalPages = surah.pageCount;

      final percentage = (acceptedPages * 100.0 / totalPages).clamp(0.0, 100.0);

      final allPagesAccepted =
          latestAttempts.length == totalPages && acceptedPages == totalPages;

      // اعتماد الصفحة الأخيرة يحول السورة إلى الجاهز للسبر.
      // أما المسودة أو الصفحة المرفوضة فتبقيان السورة قيد التسميع.
      final nextStatus =
          attempt.status == PageAttemptStatus.accepted && allPagesAccepted
          ? SurahProgressStatus.readyForTest
          : SurahProgressStatus.inProgress;

      final next = SurahProgressModel(
        studentId: attempt.studentId,
        surahNumber: attempt.surahNumber,
        cycleNumber: attempt.cycleNumber,
        status: nextStatus,
        progressPercent: percentage,
        lastPage: attempt.pageNumber,
        startedAt: existing.startedAt ?? attempt.startedAt,
        readyAt: nextStatus == SurahProgressStatus.readyForTest
            ? existing.readyAt ?? now
            : null,
        completedAt: null,
        updatedAt: now,
      );

      await _writeProgress(transaction, next);
    });

    final result = await getProgress(
      studentId: attempt.studentId,
      surahNumber: attempt.surahNumber,
    );

    if (result == null) {
      throw StateError('Failed to retrieve updated surah progress.');
    }

    return result;
  }

  /// إرجاع السورة إلى المرحلة السابقة دون حذف المحاولات أو الاختبارات.
  ///
  /// inProgress -> remaining
  /// readyForTest -> inProgress (دورة جديدة)
  /// completed -> readyForTest (إعادة السبر)
  Future<SurahProgressModel> moveToPreviousStage({
    required String studentId,
    required int surahNumber,
  }) async {
    final surah = SurahInfo.byNumber(surahNumber);
    final db = await _database.database;
    final now = DateTime.now();

    late SurahProgressModel updated;

    await db.transaction((transaction) async {
      final existing = await _findProgress(transaction, studentId, surahNumber);

      if (existing == null ||
          existing.status == SurahProgressStatus.remaining) {
        throw StateError('The surah has no previous stage to return to.');
      }

      switch (existing.status) {
        case SurahProgressStatus.remaining:
          throw StateError('The surah is already remaining.');

        case SurahProgressStatus.inProgress:
          // الإرجاع إلى المتبقي.
          // تحتفظ محاولات الدورة الحالية بسجلها التاريخي.
          updated = SurahProgressModel(
            studentId: studentId,
            surahNumber: surahNumber,
            cycleNumber: existing.cycleNumber,
            status: SurahProgressStatus.remaining,
            progressPercent: 0,
            lastPage: surah.startPage,
            updatedAt: now,
          );

        case SurahProgressStatus.readyForTest:
          // دورة جديدة مستقلة عن الاعتمادات السابقة.
          updated = SurahProgressModel(
            studentId: studentId,
            surahNumber: surahNumber,
            cycleNumber: existing.cycleNumber + 1,
            status: SurahProgressStatus.inProgress,
            progressPercent: 0,
            lastPage: surah.startPage,
            startedAt: now,
            updatedAt: now,
          );

        case SurahProgressStatus.completed:
          // إعادة إتاحة السبر دون حذف نتائج السبر السابقة.
          updated = SurahProgressModel(
            studentId: studentId,
            surahNumber: surahNumber,
            cycleNumber: existing.cycleNumber,
            status: SurahProgressStatus.readyForTest,
            progressPercent: 100,
            lastPage: existing.lastPage ?? surah.endPage,
            startedAt: existing.startedAt,
            readyAt: now,
            completedAt: null,
            updatedAt: now,
          );
      }

      await _writeProgress(transaction, updated);
    });

    return updated;
  }

  /// تسجيل نتيجة السبر وتحديث حالة السورة ضمن معاملة واحدة.
  Future<SurahProgressModel> recordAssessment({
    required SurahAssessmentModel assessment,
  }) async {
    assessment.validate();

    final surah = SurahInfo.byNumber(assessment.surahNumber);
    final db = await _database.database;
    final now = assessment.assessedAt;

    await db.transaction((transaction) async {
      final existing = await _findProgress(
        transaction,
        assessment.studentId,
        assessment.surahNumber,
      );

      if (existing == null ||
          existing.status != SurahProgressStatus.readyForTest) {
        throw StateError(
          'The surah must be ready for testing before assessment.',
        );
      }

      if (assessment.cycleNumber != existing.cycleNumber) {
        throw StateError(
          'The assessment belongs to an old or inactive recitation cycle.',
        );
      }

      final latestAttempts = await _getLatestFinalizedAttempts(
        transaction,
        studentId: assessment.studentId,
        surahNumber: assessment.surahNumber,
        cycleNumber: assessment.cycleNumber,
      );

      final acceptedPages = latestAttempts
          .where((row) => row['status'] == 'accepted')
          .length;

      if (latestAttempts.length != surah.pageCount ||
          acceptedPages != surah.pageCount) {
        throw StateError(
          'All pages must be accepted in the current cycle before assessment.',
        );
      }

      await transaction.insert('surah_assessments', assessment.toMap());

      final passed = assessment.result == SurahAssessmentResult.passed;

      await _writeProgress(
        transaction,
        SurahProgressModel(
          studentId: assessment.studentId,
          surahNumber: assessment.surahNumber,
          cycleNumber: existing.cycleNumber,
          status: passed
              ? SurahProgressStatus.completed
              : SurahProgressStatus.readyForTest,
          progressPercent: 100,
          lastPage: existing.lastPage ?? surah.endPage,
          startedAt: existing.startedAt,
          readyAt: existing.readyAt ?? now,
          completedAt: passed ? now : null,
          updatedAt: now,
        ),
      );
    });

    final result = await getProgress(
      studentId: assessment.studentId,
      surahNumber: assessment.surahNumber,
    );

    if (result == null) {
      throw StateError('Failed to retrieve assessment result.');
    }

    return result;
  }

  /// إرجاع السورة إلى المرحلة السابقة دون حذف المحاولات أو الاختبارات.
  ///
  /// أحدث محاولة منتهية لكل صفحة ضمن دورة محددة فقط.
  Future<List<Map<String, Object?>>> _getLatestFinalizedAttempts(
    Transaction transaction, {
    required String studentId,
    required int surahNumber,
    required int cycleNumber,
  }) async {
    return transaction.rawQuery(
      '''
      SELECT current.page_number, current.status
      FROM page_attempts AS current
      WHERE current.student_id = ?
        AND current.surah_number = ?
        AND current.cycle_number = ?
        AND current.status IN ('accepted', 'rejected')
        AND current.attempt_number = (
          SELECT MAX(previous.attempt_number)
          FROM page_attempts AS previous
          WHERE previous.student_id = current.student_id
            AND previous.surah_number = current.surah_number
            AND previous.page_number = current.page_number
            AND previous.cycle_number = current.cycle_number
            AND previous.status IN ('accepted', 'rejected')
        )
      ORDER BY current.page_number ASC
      ''',
      [studentId, surahNumber, cycleNumber],
    );
  }

  Future<SurahProgressModel?> _findProgress(
    Transaction transaction,
    String studentId,
    int surahNumber,
  ) async {
    final result = await transaction.query(
      'surah_progress',
      where: 'student_id = ? AND surah_number = ?',
      whereArgs: [studentId, surahNumber],
      limit: 1,
    );

    if (result.isEmpty) return null;

    return SurahProgressModel.fromMap(result.first);
  }

  Future<void> _writeProgress(
    Transaction transaction,
    SurahProgressModel progress,
  ) async {
    if (progress.cycleNumber < 1) {
      throw ArgumentError('Invalid cycle number.');
    }

    if (!progress.progressPercent.isFinite ||
        progress.progressPercent < 0 ||
        progress.progressPercent > 100) {
      throw ArgumentError('Invalid progress percentage.');
    }

    final map = progress.toMap();

    final existing = await transaction.query(
      'surah_progress',
      columns: ['student_id'],
      where: 'student_id = ? AND surah_number = ?',
      whereArgs: [progress.studentId, progress.surahNumber],
      limit: 1,
    );

    if (existing.isEmpty) {
      await transaction.insert('surah_progress', map);
    } else {
      await transaction.update(
        'surah_progress',
        map,
        where: 'student_id = ? AND surah_number = ?',
        whereArgs: [progress.studentId, progress.surahNumber],
      );
    }
  }
}
