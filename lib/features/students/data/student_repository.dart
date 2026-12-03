import '../../../core/database/app_database.dart';
import '../models/student_model.dart';

class StudentRepository {
  final AppDatabase _database;

  StudentRepository({AppDatabase? database})
      : _database = database ?? AppDatabase.instance;

  /// إضافة طالب جديد.
  Future<void> addStudent(StudentModel student) async {
    if (student.fullName.trim().isEmpty) {
      throw ArgumentError('Student name cannot be empty.');
    }

    final db = await _database.database;

    await db.insert(
      'students',
      student.toMap(),
    );
  }

  /// استرجاع طالب حسب المعرف.
  Future<StudentModel?> getStudentById(String id) async {
    final db = await _database.database;

    final result = await db.query(
      'students',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );

    if (result.isEmpty) return null;

    return StudentModel.fromMap(result.first);
  }

  /// استرجاع قائمة الطلاب.
  Future<List<StudentModel>> getAllStudents({
    bool activeOnly = true,
  }) async {
    final db = await _database.database;

    final result = await db.query(
      'students',
      where: activeOnly ? 'is_active = ?' : null,
      whereArgs: activeOnly ? [1] : null,
      orderBy: 'full_name COLLATE NOCASE ASC',
    );

    return result.map(StudentModel.fromMap).toList();
  }

  /// البحث عن الطلاب بالاسم.
  Future<List<StudentModel>> searchStudents(
    String query, {
    bool activeOnly = true,
  }) async {
    final db = await _database.database;
    final trimmedQuery = query.trim();

    if (trimmedQuery.isEmpty) {
      return getAllStudents(activeOnly: activeOnly);
    }

    final result = await db.query(
      'students',
      where: activeOnly
          ? 'full_name LIKE ? AND is_active = ?'
          : 'full_name LIKE ?',
      whereArgs: activeOnly
          ? ['%$trimmedQuery%', 1]
          : ['%$trimmedQuery%'],
      orderBy: 'full_name COLLATE NOCASE ASC',
    );

    return result.map(StudentModel.fromMap).toList();
  }

  /// تحديث بيانات طالب.
  Future<void> updateStudent(StudentModel student) async {
    if (student.fullName.trim().isEmpty) {
      throw ArgumentError('Student name cannot be empty.');
    }

    final db = await _database.database;

    final count = await db.update(
      'students',
      student.toMap(),
      where: 'id = ?',
      whereArgs: [student.id],
    );

    if (count == 0) {
      throw StateError('Student does not exist: ${student.id}');
    }
  }

  /// تعطيل الطالب دون حذف سجله أو تاريخه.
  Future<void> deactivateStudent(String id) async {
    final db = await _database.database;

    final count = await db.update(
      'students',
      {
        'is_active': 0,
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );

    if (count == 0) {
      throw StateError('Student does not exist: $id');
    }
  }

  /// حذف طالب نهائياً.
  /// تنبيه: العلاقات المرتبطة به تحذف وفق قواعد Foreign Keys.
  Future<bool> deleteStudent(String id) async {
    final db = await _database.database;

    final count = await db.delete(
      'students',
      where: 'id = ?',
      whereArgs: [id],
    );

    return count > 0;
  }
}
