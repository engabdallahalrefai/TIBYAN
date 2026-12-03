import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// قاعدة البيانات المحلية الرئيسية لتطبيق تبيان.
class AppDatabase {
  AppDatabase._();

  static final AppDatabase instance = AppDatabase._();

  static const String _databaseName = 'tibyan.db';
  static const int _databaseVersion = 2;

  Database? _database;
  Future<Database>? _openingDatabase;

  /// الحصول على قاعدة البيانات مع منع فتح نسخ متعددة منها.
  Future<Database> get database async {
    final existing = _database;

    if (existing != null && existing.isOpen) {
      return existing;
    }

    final opening = _openingDatabase ??= _openDatabase();

    try {
      final opened = await opening;
      _database = opened;
      return opened;
    } catch (_) {
      _openingDatabase = null;
      rethrow;
    }
  }

  /// تهيئة قاعدة البيانات عند بدء التطبيق.
  Future<void> initialize() async {
    await database;
  }

  Future<Database> _openDatabase() async {
    final databaseDirectory = await getDatabasesPath();
    final databasePath = p.join(databaseDirectory, _databaseName);

    return openDatabase(
      databasePath,
      version: _databaseVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: _createSchema,
      onUpgrade: _upgradeSchema,
    );
  }

  /// إنشاء جميع جداول قاعدة البيانات.
  static Future<void> _createSchema(Database db, int version) async {
    final statements = <String>[
      // 1. حسابات المستخدمين.
      '''
      CREATE TABLE users (
        id TEXT PRIMARY KEY,
        auth_uid TEXT UNIQUE,
        email TEXT NOT NULL COLLATE NOCASE UNIQUE,
        display_name TEXT NOT NULL,
        is_active INTEGER NOT NULL DEFAULT 1
          CHECK (is_active IN (0, 1)),
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
      ''',

      // 2. أدوار المستخدمين.
      // يسمح للمستخدم بامتلاك دور الأستاذ وولي الأمر معاً.
      '''
      CREATE TABLE user_roles (
        user_id TEXT NOT NULL,
        role TEXT NOT NULL
          CHECK (role IN ('teacher', 'parent')),
        created_at TEXT NOT NULL,

        PRIMARY KEY (user_id, role),

        FOREIGN KEY (user_id)
          REFERENCES users(id)
          ON DELETE CASCADE
      )
      ''',

      // 3. بيانات الطلاب.
      '''
      CREATE TABLE students (
        id TEXT PRIMARY KEY,
        full_name TEXT NOT NULL
          CHECK (length(trim(full_name)) > 0),
        notes TEXT,
        is_active INTEGER NOT NULL DEFAULT 1
          CHECK (is_active IN (0, 1)),
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
      ''',

      // 4. ربط الأستاذ بالطلاب.
      '''
      CREATE TABLE teacher_students (
        teacher_id TEXT NOT NULL,
        student_id TEXT NOT NULL,
        assigned_at TEXT NOT NULL,

        PRIMARY KEY (teacher_id, student_id),

        FOREIGN KEY (teacher_id)
          REFERENCES users(id)
          ON DELETE CASCADE,

        FOREIGN KEY (student_id)
          REFERENCES students(id)
          ON DELETE CASCADE
      )
      ''',

      // 5. ربط أولياء الأمور بالطلاب.
      '''
      CREATE TABLE parent_students (
        parent_id TEXT NOT NULL,
        student_id TEXT NOT NULL,
        relationship TEXT,
        linked_at TEXT NOT NULL,

        PRIMARY KEY (parent_id, student_id),

        FOREIGN KEY (parent_id)
          REFERENCES users(id)
          ON DELETE CASCADE,

        FOREIGN KEY (student_id)
          REFERENCES students(id)
          ON DELETE CASCADE
      )
      ''',

      // 6. تقدم الطالب في السور.
      // عدم وجود سجل لسورة يعني أنها متبقية.
      '''
      CREATE TABLE surah_progress (
        student_id TEXT NOT NULL,
        surah_number INTEGER NOT NULL
          CHECK (surah_number BETWEEN 1 AND 114),

        cycle_number INTEGER NOT NULL DEFAULT 1
          CHECK (cycle_number >= 1),

        status TEXT NOT NULL
          CHECK (
            status IN (
              'remaining',
              'in_progress',
              'ready_for_test',
              'completed'
            )
          ),

        progress_percent REAL NOT NULL DEFAULT 0
          CHECK (
            progress_percent >= 0
            AND progress_percent <= 100
          ),

        last_page INTEGER
          CHECK (
            last_page IS NULL
            OR last_page BETWEEN 1 AND 604
          ),

        started_at TEXT,
        ready_at TEXT,
        completed_at TEXT,
        updated_at TEXT NOT NULL,

        PRIMARY KEY (student_id, surah_number),

        FOREIGN KEY (student_id)
          REFERENCES students(id)
          ON DELETE CASCADE
      )
      ''',

      // 7. محاولات تسميع صفحات المصحف.
      // يمكن الاحتفاظ بعدة محاولات للصفحة نفسها.
      '''
      CREATE TABLE page_attempts (
        id TEXT PRIMARY KEY,

        student_id TEXT NOT NULL,

        surah_number INTEGER NOT NULL
          CHECK (surah_number BETWEEN 1 AND 114),

        page_number INTEGER NOT NULL
          CHECK (page_number BETWEEN 1 AND 604),

        attempt_number INTEGER NOT NULL
          CHECK (attempt_number >= 1),

        cycle_number INTEGER NOT NULL DEFAULT 1
          CHECK (cycle_number >= 1),

        status TEXT NOT NULL
          CHECK (
            status IN (
              'in_progress',
              'accepted',
              'rejected'
            )
          ),

        score INTEGER
          CHECK (
            score IS NULL
            OR score BETWEEN 0 AND 100
          ),

        recitation_type TEXT
          CHECK (
            recitation_type IS NULL
            OR recitation_type IN ('new', 'old', 'link')
          ),

        teacher_id TEXT,

        started_at TEXT NOT NULL,
        submitted_at TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,

        UNIQUE (
          student_id,
          surah_number,
          page_number,
          attempt_number
        ),

        CHECK (
          (
            status = 'accepted'
            AND score IS NOT NULL
            AND recitation_type IS NOT NULL
          )
          OR
          (
            status IN ('in_progress', 'rejected')
            AND recitation_type IS NULL
          )
        ),

        FOREIGN KEY (student_id)
          REFERENCES students(id)
          ON DELETE CASCADE,

        FOREIGN KEY (teacher_id)
          REFERENCES users(id)
          ON DELETE SET NULL
      )
      ''',

      // 8. رسومات وملاحظات المصحف.
      // تحفظ إحداثيات الرسم بصيغة JSON نسبية.
      '''
      CREATE TABLE page_annotations (
        id TEXT PRIMARY KEY,

        page_attempt_id TEXT NOT NULL,

        tool TEXT NOT NULL
          CHECK (
            tool IN (
              'tracking',
              'note',
              'repetition',
              'tashkeel_note',
              'tashkeel_error',
              'tajweed_error'
            )
          ),

        shape TEXT NOT NULL
          CHECK (
            shape IN (
              'freehand',
              'line',
              'circle',
              'rectangle'
            )
          ),

        points_json TEXT NOT NULL,
        note TEXT,

        deduction INTEGER NOT NULL DEFAULT 0
          CHECK (deduction >= 0),

        display_order INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,

        FOREIGN KEY (page_attempt_id)
          REFERENCES page_attempts(id)
          ON DELETE CASCADE
      )
      ''',

      // 9. نتائج اختبار السور (السبر).
      // الاحتفاظ بتاريخ الاختبارات المتعددة.
      '''
      CREATE TABLE surah_assessments (
        id TEXT PRIMARY KEY,

        student_id TEXT NOT NULL,

        surah_number INTEGER NOT NULL
          CHECK (surah_number BETWEEN 1 AND 114),

        cycle_number INTEGER NOT NULL DEFAULT 1
          CHECK (cycle_number >= 1),

        teacher_id TEXT,

        result TEXT NOT NULL
          CHECK (result IN ('passed', 'failed')),

        score INTEGER NOT NULL
          CHECK (score BETWEEN 0 AND 100),

        notes TEXT,
        assessed_at TEXT NOT NULL,

        FOREIGN KEY (student_id)
          REFERENCES students(id)
          ON DELETE CASCADE,

        FOREIGN KEY (teacher_id)
          REFERENCES users(id)
          ON DELETE SET NULL
      )
      ''',

      // الفهارس لتحسين سرعة استعلامات التطبيق.
      '''
      CREATE INDEX idx_teacher_students_student
      ON teacher_students(student_id)
      ''',

      '''
      CREATE INDEX idx_parent_students_student
      ON parent_students(student_id)
      ''',

      '''
      CREATE INDEX idx_surah_progress_status
      ON surah_progress(student_id, status)
      ''',

      '''
      CREATE INDEX idx_page_attempts_lookup
      ON page_attempts(
        student_id,
        surah_number,
        page_number,
        started_at
      )
      ''',

      '''
      CREATE INDEX idx_page_attempts_cycle
      ON page_attempts(
        student_id,
        surah_number,
        cycle_number,
        page_number,
        attempt_number
      )
      ''',

      '''
      CREATE INDEX idx_page_attempts_teacher
      ON page_attempts(teacher_id)
      ''',

      '''
      CREATE INDEX idx_page_annotations_attempt
      ON page_annotations(page_attempt_id, display_order)
      ''',

      '''
      CREATE INDEX idx_surah_assessments_student
      ON surah_assessments(student_id, surah_number)
      ''',
    ];

    for (final statement in statements) {
      await db.execute(statement);
    }
  }

  /// ترحيل قاعدة البيانات من الإصدار الأول إلى الثاني.
  /// يحتفظ بجميع سجلات التسميع والاختبارات السابقة.
  static Future<void> _upgradeSchema(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2) {
      // المحاولات السابقة ونتائج السبر السابقة تنتمي إلى الدورة الأولى.
      await db.execute('''
        ALTER TABLE page_attempts
        ADD COLUMN cycle_number INTEGER NOT NULL DEFAULT 1
          CHECK (cycle_number >= 1)
      ''');

      await db.execute('''
        ALTER TABLE surah_assessments
        ADD COLUMN cycle_number INTEGER NOT NULL DEFAULT 1
          CHECK (cycle_number >= 1)
      ''');

      // إعادة إنشاء جدول تقدم السور لتوسيع الحالات المسموح بها.
      await db.execute('DROP INDEX IF EXISTS idx_surah_progress_status');

      await db.execute(
        'ALTER TABLE surah_progress RENAME TO surah_progress_v1',
      );

      await db.execute('''
        CREATE TABLE surah_progress (
          student_id TEXT NOT NULL,

          surah_number INTEGER NOT NULL
            CHECK (surah_number BETWEEN 1 AND 114),

          cycle_number INTEGER NOT NULL DEFAULT 1
            CHECK (cycle_number >= 1),

          status TEXT NOT NULL
            CHECK (
              status IN (
                'remaining',
                'in_progress',
                'ready_for_test',
                'completed'
              )
            ),

          progress_percent REAL NOT NULL DEFAULT 0
            CHECK (
              progress_percent >= 0
              AND progress_percent <= 100
            ),

          last_page INTEGER
            CHECK (
              last_page IS NULL
              OR last_page BETWEEN 1 AND 604
            ),

          started_at TEXT,
          ready_at TEXT,
          completed_at TEXT,
          updated_at TEXT NOT NULL,

          PRIMARY KEY (student_id, surah_number),

          FOREIGN KEY (student_id)
            REFERENCES students(id)
            ON DELETE CASCADE
        )
      ''');

      // نقل جميع السجلات السابقة دون تغيير بياناتها.
      await db.execute('''
        INSERT INTO surah_progress (
          student_id,
          surah_number,
          cycle_number,
          status,
          progress_percent,
          last_page,
          started_at,
          ready_at,
          completed_at,
          updated_at
        )
        SELECT
          student_id,
          surah_number,
          1,
          status,
          progress_percent,
          last_page,
          started_at,
          ready_at,
          completed_at,
          updated_at
        FROM surah_progress_v1
      ''');

      await db.execute('DROP TABLE surah_progress_v1');

      // إعادة إنشاء الفهارس.
      await db.execute('''
        CREATE INDEX idx_surah_progress_status
        ON surah_progress(student_id, status)
      ''');

      await db.execute('''
        CREATE INDEX idx_page_attempts_cycle
        ON page_attempts(
          student_id,
          surah_number,
          cycle_number,
          page_number,
          attempt_number
        )
      ''');
    }
  }

  /// إرجاع أسماء الجداول الموجودة، لاستخدامها في الفحص والاختبار.
  Future<List<String>> getTableNames() async {
    final db = await database;

    final result = await db.rawQuery('''
      SELECT name
      FROM sqlite_master
      WHERE type = 'table'
        AND name NOT LIKE 'sqlite_%'
        AND name != 'android_metadata'
      ORDER BY name
    ''');

    return result.map((row) => row['name'] as String).toList();
  }

  /// التحقق من تفعيل المفاتيح الأجنبية.
  Future<bool> areForeignKeysEnabled() async {
    final db = await database;
    final result = await db.rawQuery('PRAGMA foreign_keys');

    if (result.isEmpty) return false;

    return result.first.values.first == 1;
  }

  /// إغلاق الاتصال بقاعدة البيانات.
  Future<void> close() async {
    final db = _database;
    _database = null;

    if (db != null && db.isOpen) {
      await db.close();
    }
  }
}
