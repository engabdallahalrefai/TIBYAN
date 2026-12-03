import 'package:flutter/material.dart';

import 'core/database/app_database.dart';
import 'features/students/models/student_model.dart';
import 'features/students/data/student_repository.dart';
import 'features/mushaf/models/page_attempt_model.dart';
import 'features/mushaf/models/page_annotation_model.dart';
import 'features/mushaf/data/page_attempt_repository.dart';
import 'features/mushaf/domain/mushaf_scoring_policy.dart';
import 'core/utils/id_generator.dart';

const testStudentId = 'tibyan_mushaf_test_student';

const verifyPersistence = bool.fromEnvironment(
  'VERIFY_MUSHAF_PERSISTENCE',
  defaultValue: false,
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final results = <String>[];
  var passed = true;

  void check(String name, bool condition) {
    results.add('${condition ? "PASS" : "FAIL"}  $name');
    if (!condition) passed = false;
    debugPrint('${condition ? "PASS" : "FAIL"}  $name');
  }

  try {
    await AppDatabase.instance.initialize();

    final students = StudentRepository();
    final attempts = PageAttemptRepository();

    if (!verifyPersistence) {
      // تنظيف الاختبار السابق إن وجد.
      await students.deleteStudent(testStudentId);

      final now = DateTime.now();

      // إنشاء الطالب التجريبي.
      await students.addStudent(
        StudentModel(
          id: testStudentId,
          fullName: 'طالب اختبار المصحف',
          createdAt: now,
          updatedAt: now,
        ),
      );

      // إنشاء محاولة جديدة للصفحة الثانية من البقرة.
      final draft = await attempts.createDraft(
        studentId: testStudentId,
        surahNumber: 2,
        pageNumber: 2,
      );

      // تسجيل تتبع وملاحظة.
      final annotations = [
        PageAnnotationModel(
          id: IdGenerator.generate('annotation'),
          pageAttemptId: draft.id,
          tool: PageAnnotationTool.tracking,
          shape: AnnotationShape.line,
          points: [
            AnnotationPoint(x: 0.20, y: 0.30),
            AnnotationPoint(x: 0.80, y: 0.30),
          ],
          deduction: 0,
          displayOrder: 1,
          createdAt: now,
        ),
        PageAnnotationModel(
          id: IdGenerator.generate('annotation'),
          pageAttemptId: draft.id,
          tool: PageAnnotationTool.note,
          shape: AnnotationShape.freehand,
          points: [
            AnnotationPoint(x: 0.45, y: 0.55),
          ],
          note: 'ملاحظة اختبارية',
          deduction: 2,
          displayOrder: 2,
          createdAt: now,
        ),
      ];

      final score = MushafScoringPolicy.calculateScore(annotations);

      check('احتساب العلامة بشكل صحيح', score == 98);

      // تحويل المسودة إلى محاولة معتمدة.
      final acceptedAttempt = PageAttemptModel(
        id: draft.id,
        studentId: draft.studentId,
        surahNumber: draft.surahNumber,
        pageNumber: draft.pageNumber,
        attemptNumber: draft.attemptNumber,
        status: PageAttemptStatus.accepted,
        score: score,
        recitationType: RecitationType.newRecitation,
        teacherId: null,
        startedAt: draft.startedAt,
        submittedAt: now,
        createdAt: draft.createdAt,
        updatedAt: now,
      );

      await attempts.saveAttempt(
        acceptedAttempt,
        annotations: annotations,
      );

      // قراءة المحاولة من قاعدة البيانات.
      final savedAttempt =
          await attempts.getAttemptById(draft.id);

      check(
        'حفظ واسترجاع محاولة التسميع',
        savedAttempt != null &&
            savedAttempt.status == PageAttemptStatus.accepted &&
            savedAttempt.score == 98,
      );

      // قراءة الرسومات من قاعدة البيانات.
      final savedAnnotations =
          await attempts.getAnnotations(draft.id);

      check(
        'استرجاع رسم التتبع',
        savedAnnotations.any(
          (item) => item.tool == PageAnnotationTool.tracking,
        ),
      );

      check(
        'استرجاع الملاحظة النصية',
        savedAnnotations.any(
          (item) =>
              item.tool == PageAnnotationTool.note &&
              item.note == 'ملاحظة اختبارية',
        ),
      );

      check(
        'حفظ الخصومات بصورة صحيحة',
        savedAnnotations.length == 2 &&
            savedAnnotations.every(
              (item) =>
                  item.deduction ==
                  MushafScoringPolicy.deductionFor(item.tool),
            ),
      );

      debugPrint(
        'READY: Close the app and run the persistence test.',
      );
    } else {
      // اختبار الاستمرارية بعد إغلاق التطبيق.
      final student =
          await students.getStudentById(testStudentId);

      check(
        'بقاء الطالب بعد إعادة التشغيل',
        student != null &&
            student.fullName == 'طالب اختبار المصحف',
      );

      final savedAttempt =
          await attempts.getLatestPageAttempt(
        studentId: testStudentId,
        surahNumber: 2,
        pageNumber: 2,
      );

      check(
        'بقاء محاولة التسميع',
        savedAttempt != null &&
            savedAttempt.status == PageAttemptStatus.accepted &&
            savedAttempt.score == 98,
      );

      if (savedAttempt != null) {
        final savedAnnotations =
            await attempts.getAnnotations(savedAttempt.id);

        check(
          'بقاء رسومات التتبع والملاحظات',
          savedAnnotations.length == 2 &&
              savedAnnotations.any(
                (item) =>
                    item.tool == PageAnnotationTool.tracking,
              ) &&
              savedAnnotations.any(
                (item) =>
                    item.tool == PageAnnotationTool.note &&
                    item.note == 'ملاحظة اختبارية',
              ),
        );

        check(
          'استعادة الخصومات بعد إعادة التشغيل',
          MushafScoringPolicy.calculateScore(savedAnnotations) == 98,
        );
      } else {
        check('بقاء رسومات التتبع والملاحظات', false);
        check('استعادة الخصومات بعد إعادة التشغيل', false);
      }

      // حذف الطالب التجريبي وجميع البيانات المرتبطة به.
      await students.deleteStudent(testStudentId);

      final remainingStudent =
          await students.getStudentById(testStudentId);

      final remainingAttempts =
          await attempts.getStudentAttempts(testStudentId);

      check(
        'تنظيف بيانات الاختبار',
        remainingStudent == null && remainingAttempts.isEmpty,
      );
    }
  } catch (error, stackTrace) {
    passed = false;
    results.add('ERROR: $error');
    debugPrint('ERROR: $error');
    debugPrintStack(stackTrace: stackTrace);
  }

  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        appBar: AppBar(
          title: const Text('اختبار تسميع المصحف'),
        ),
        body: Padding(
          padding: const EdgeInsets.all(22),
          child: Center(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(
                    passed ? Icons.check_circle : Icons.error,
                    color: passed ? Colors.green : Colors.red,
                    size: 60,
                  ),
                  const SizedBox(height: 18),
                  Text(
                    verifyPersistence
                        ? 'اختبار استمرارية التسميع'
                        : 'اختبار حفظ محاولة التسميع',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 20),
                  for (final result in results)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Text(
                        result,
                        textDirection: TextDirection.ltr,
                        style: TextStyle(
                          color: result.startsWith('PASS')
                              ? Colors.green
                              : Colors.red,
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  const SizedBox(height: 15),
                  Text(
                    passed ? 'النتيجة: نجاح' : 'النتيجة: فشل',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
