import 'package:flutter/material.dart';

import 'core/database/app_database.dart';
import 'features/students/models/student_model.dart';
import 'features/students/data/student_repository.dart';
import 'features/student_profile/models/surah_progress_model.dart';
import 'features/student_profile/data/surah_progress_repository.dart';

const testStudentId = 'tibyan_repository_test_student';
const verifyPersistence = bool.fromEnvironment(
  'VERIFY_PERSISTENCE',
  defaultValue: false,
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final results = <String>[];
  var passed = true;

  void check(String name, bool condition) {
    results.add('${condition ? "PASS" : "FAIL"}  $name');
    if (!condition) passed = false;
  }

  try {
    final database = AppDatabase.instance;
    await database.initialize();

    final studentRepository = StudentRepository();
    final progressRepository = SurahProgressRepository();

    if (!verifyPersistence) {
      // إزالة أي بيانات متبقية من اختبار سابق.
      await studentRepository.deleteStudent(testStudentId);

      final now = DateTime.now();

      final student = StudentModel(
        id: testStudentId,
        fullName: 'محمد أحمد - اختبار تبيان',
        notes: 'بيانات اختبار مؤقتة',
        createdAt: now,
        updatedAt: now,
      );

      // اختبار إضافة الطالب.
      await studentRepository.addStudent(student);

      final savedStudent =
          await studentRepository.getStudentById(testStudentId);

      check(
        'إضافة الطالب واسترجاعه',
        savedStudent != null &&
            savedStudent.fullName == student.fullName,
      );

      // اختبار البحث.
      final searchResults =
          await studentRepository.searchStudents('محمد أحمد');

      check(
        'البحث عن الطالب بالاسم',
        searchResults.any((item) => item.id == testStudentId),
      );

      // اختبار حفظ تقدم سورة البقرة.
      final progress = SurahProgressModel(
        studentId: testStudentId,
        surahNumber: 2,
        status: SurahProgressStatus.inProgress,
        progressPercent: 35,
        lastPage: 18,
        startedAt: now,
        updatedAt: now,
      );

      await progressRepository.saveProgress(progress);

      final savedProgress =
          await progressRepository.getSurahProgress(
        studentId: testStudentId,
        surahNumber: 2,
      );

      check(
        'حفظ تقدم سورة البقرة',
        savedProgress != null &&
            savedProgress.progressPercent == 35 &&
            savedProgress.lastPage == 18,
      );

      check(
        'البيانات جاهزة لاختبار الاستمرارية',
        savedStudent != null && savedProgress != null,
      );
    } else {
      // التحقق من البيانات التي بقيت بعد إغلاق التطبيق.
      final student =
          await studentRepository.getStudentById(testStudentId);

      final progress =
          await progressRepository.getSurahProgress(
        studentId: testStudentId,
        surahNumber: 2,
      );

      check(
        'بقاء الطالب بعد إعادة تشغيل التطبيق',
        student?.fullName == 'محمد أحمد - اختبار تبيان',
      );

      check(
        'بقاء تقدم السورة بعد إعادة التشغيل',
        progress != null &&
            progress.progressPercent == 35 &&
            progress.lastPage == 18,
      );

      // تنظيف بيانات الاختبار فقط بعد التحقق.
      await studentRepository.deleteStudent(testStudentId);

      final deleted =
          await studentRepository.getStudentById(testStudentId);

      check(
        'تنظيف بيانات الاختبار',
        deleted == null,
      );
    }
  } catch (error, stackTrace) {
    passed = false;
    results.add('ERROR  $error');
    debugPrintStack(stackTrace: stackTrace);
  }

  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        appBar: AppBar(title: const Text('اختبار مستودعات تبيان')),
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
                        ? 'اختبار استمرارية البيانات'
                        : 'اختبار عمليات المستودعات',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 18),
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
                          fontSize: 13,
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  Text(
                    passed ? 'النتيجة: نجاح' : 'النتيجة: فشل',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 18,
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
