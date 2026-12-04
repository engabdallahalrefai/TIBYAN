import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/id_generator.dart';
import '../domain/mushaf_scoring_policy.dart';
import '../data/page_attempt_repository.dart';
import '../models/page_annotation_model.dart';
import '../models/page_attempt_model.dart';
import '../../student_profile/domain/surah_lifecycle_service.dart';
import '../../student_profile/models/surah_progress_model.dart';

enum MushafTool {
  tracking,
  note,
  repetition,
  tashkeelNote,
  tashkeelError,
  tajweedError,
  eraser,
}

enum _StrokeShape { freehand, line, circle, rectangle }

enum _PageStatus { pending, accepted, rejected }

class _MushafStroke {
  final MushafTool tool;
  final List<Offset> points;
  final _StrokeShape shape;
  final String? note;

  const _MushafStroke({
    required this.tool,
    required this.points,
    this.shape = _StrokeShape.freehand,
    this.note,
  });
}

class _PendingPageSave {
  final int pageNumber;
  final PageAttemptStatus status;
  final int? score;
  final RecitationType? recitationType;

  const _PendingPageSave({
    required this.pageNumber,
    required this.status,
    this.score,
    this.recitationType,
  });
}

class MushafScreen extends StatefulWidget {
  final String studentId;
  final String studentName;
  final String surahName;
  final int surahNumber;
  final int startPage;
  final int endPage;
  final int initialPage;

  const MushafScreen({
    super.key,
    required this.studentId,
    required this.studentName,
    required this.surahNumber,
    required this.surahName,
    this.startPage = 1,
    this.endPage = 604,
    this.initialPage = 1,
  }) : assert(startPage >= 1 && startPage <= 604),
       assert(endPage >= startPage && endPage <= 604);

  @override
  State<MushafScreen> createState() => _MushafScreenState();
}

class _MushafScreenState extends State<MushafScreen>
    with TickerProviderStateMixin {
  static const int passingScore = 80;

  late int currentPage;
  late final PageController _pageController;

  MushafTool selectedTool = MushafTool.tracking;
  bool _toolsOpen = false;

  // موضع الزر العائم: المسافة من اليمين والأسفل.
  double _fabRight = 16;
  double _fabBottom = 108;
  Size _floatingAreaSize = Size.zero;

  // رسومات كل صفحة مستقلة خلال الجلسة الحالية.
  final Map<int, List<_MushafStroke>> pageStrokes = {};

  // حالة التسميع ونوعه لكل صفحة خلال الجلسة الحالية.
  final Map<int, _PageStatus> pageStatuses = {};
  final Map<int, String> pageRecitationTypes = {};

  final PageAttemptRepository _attemptRepository = PageAttemptRepository();

  final SurahLifecycleService _surahLifecycleService = SurahLifecycleService();

  int _cycleNumber = 1;
  SurahProgressModel? _progress;
  bool _isLoadingPersistedData = true;
  bool _isEditable = false;
  bool _isStartingSurah = false;
  bool _hasLoadError = false;

  Future<void> _saveQueue = Future<void>.value();
  final Map<int, _PendingPageSave> _failedPageSaves = {};
  int? _pendingLastVisitedPage;
  bool _isPreparingToClose = false;
  bool _allowPop = false;

  // سجل التراجع والإعادة مستقل لكل صفحة.
  final Map<int, List<List<_MushafStroke>>> _undoHistory = {};
  final Map<int, List<List<_MushafStroke>>> _redoHistory = {};

  _MushafStroke? activeStroke;
  Size _canvasSize = Size.zero;

  // حالة الممحاة: لقطة تراجع واحدة لكل حركة مسح متصلة.
  bool _eraserSnapshotSaved = false;
  Offset? _lastEraserHitPosition;
  final List<_MushafStroke> _erasedDuringGesture = [];

  late final AnimationController _notePulseController;
  late final Animation<double> _notePulse;
  late final AnimationController _snapController;
  Animation<Offset>? _snapAnimation;

  List<_MushafStroke> get currentStrokes =>
      pageStrokes.putIfAbsent(currentPage, () => []);

  _PageStatus get currentPageStatus =>
      pageStatuses[currentPage] ?? _PageStatus.pending;

  String get imagePath {
    final number = currentPage.toString().padLeft(3, '0');
    return 'assets/images/mushaf/page$number.png';
  }

  // الخصم يطبق مرة واحدة لكل رسمة مكتملة.
  int _deductionForTool(MushafTool tool) {
    switch (tool) {
      case MushafTool.tracking:
        return 0;
      case MushafTool.note:
        return 2;
      case MushafTool.repetition:
        return 4;
      case MushafTool.tashkeelNote:
        return 4;
      case MushafTool.tashkeelError:
        return 8;
      case MushafTool.tajweedError:
        return 2;
      case MushafTool.eraser:
        return 0;
    }
  }

  int get currentScore {
    final deductions = currentStrokes.fold<int>(
      0,
      (total, stroke) => total + _deductionForTool(stroke.tool),
    );
    return (100 - deductions).clamp(0, 100).toInt();
  }

  void _invalidatePageReview() {
    pageStatuses[currentPage] = _PageStatus.pending;
    pageRecitationTypes.remove(currentPage);
  }

  void _constrainFloatingTools() {
    final width = _floatingAreaSize.width;
    final height = _floatingAreaSize.height;
    if (width <= 0 || height <= 0) return;

    // الشبكة أصبحت تضم سبع أدوات موزعة على ثلاثة صفوف.
    // نمنحها ارتفاعاً إضافياً مع إبقاء موضعها داخل الشاشة.
    const menuWidth = 232.0;
    const menuHeight = 270.0;
    final effectiveWidth = _toolsOpen ? menuWidth : 54.0;
    final effectiveHeight = _toolsOpen ? menuHeight : 54.0;
    final maxRight = (width - effectiveWidth - 8).clamp(8.0, double.infinity);
    final maxBottom = (height - effectiveHeight - 8).clamp(
      8.0,
      double.infinity,
    );

    _fabRight = _fabRight.clamp(8.0, maxRight).toDouble();
    _fabBottom = _fabBottom.clamp(8.0, maxBottom).toDouble();
  }

  void _moveFloatingTools(Offset delta) {
    if (_floatingAreaSize == Size.zero) return;
    setState(() {
      _fabRight -= delta.dx;
      _fabBottom -= delta.dy;
      _constrainFloatingTools();
    });
  }

  void _saveUndoSnapshot() {
    final history = _undoHistory.putIfAbsent(currentPage, () => []);
    history.add(List<_MushafStroke>.from(currentStrokes));

    if (history.length > 50) {
      history.removeAt(0);
    }
    _redoHistory.remove(currentPage);
  }

  void _undo() {
    if (_isLoadingPersistedData || !_isEditable) return;
    final history = _undoHistory[currentPage];
    if (history == null || history.isEmpty) return;

    setState(() {
      final redo = _redoHistory.putIfAbsent(currentPage, () => []);
      redo.add(List<_MushafStroke>.from(currentStrokes));
      if (redo.length > 50) {
        redo.removeAt(0);
      }

      final previous = history.removeLast();
      pageStrokes[currentPage] = List<_MushafStroke>.from(previous);
      _invalidatePageReview();
    });

    unawaited(_persistPage(pageNumber: currentPage));
  }

  void _redo() {
    if (_isLoadingPersistedData || !_isEditable) return;
    final history = _redoHistory[currentPage];
    if (history == null || history.isEmpty) return;

    setState(() {
      final undo = _undoHistory.putIfAbsent(currentPage, () => []);
      undo.add(List<_MushafStroke>.from(currentStrokes));
      if (undo.length > 50) {
        undo.removeAt(0);
      }

      final next = history.removeLast();
      pageStrokes[currentPage] = List<_MushafStroke>.from(next);
      _invalidatePageReview();
    });

    unawaited(_persistPage(pageNumber: currentPage));
  }

  Color _colorForTool(MushafTool tool) {
    switch (tool) {
      case MushafTool.tracking:
        return const Color(0xFF79A987);
      case MushafTool.note:
        return const Color(0xFFE6C34D);
      case MushafTool.repetition:
        return const Color(0xFFE99A45);
      case MushafTool.tashkeelNote:
        return const Color(0xFF5B8DEF);
      case MushafTool.tashkeelError:
        return const Color(0xFFD95B55);
      case MushafTool.tajweedError:
        return const Color(0xFF4D9B70);
      case MushafTool.eraser:
        return const Color(0xFF7B8790);
    }
  }

  String _nameForTool(MushafTool tool) {
    switch (tool) {
      case MushafTool.tracking:
        return 'تتبع';
      case MushafTool.note:
        return 'نقرة';
      case MushafTool.repetition:
        return 'ردة';
      case MushafTool.tashkeelNote:
        return 'نقرة تشكيل';
      case MushafTool.tashkeelError:
        return 'ردة تشكيل';
      case MushafTool.tajweedError:
        return 'خطأ تجويد';
      case MushafTool.eraser:
        return 'ممحاة';
    }
  }

  IconData _iconForTool(MushafTool tool) {
    switch (tool) {
      case MushafTool.tracking:
        return Icons.highlight_alt_rounded;
      case MushafTool.note:
        return Icons.edit_rounded;
      case MushafTool.repetition:
        return Icons.replay_rounded;
      case MushafTool.tashkeelNote:
        return Icons.bookmark_add_rounded;
      case MushafTool.tashkeelError:
        return Icons.spellcheck_rounded;
      case MushafTool.tajweedError:
        return Icons.rule_rounded;
      case MushafTool.eraser:
        return Icons.cleaning_services_rounded;
    }
  }

  void _startDrawing(Offset position, Size size) {
    if (_isLoadingPersistedData || !_isEditable) return;
    if (size.width <= 0 || size.height <= 0) return;
    _canvasSize = size;

    final normalized = Offset(
      (position.dx / size.width).clamp(0.0, 1.0),
      (position.dy / size.height).clamp(0.0, 1.0),
    );

    setState(() {
      activeStroke = _MushafStroke(tool: selectedTool, points: [normalized]);
    });
  }

  void _continueDrawing(Offset position, Size size) {
    if (activeStroke == null || size.width <= 0 || size.height <= 0) return;

    final normalized = Offset(
      (position.dx / size.width).clamp(0.0, 1.0),
      (position.dy / size.height).clamp(0.0, 1.0),
    );

    setState(() {
      activeStroke = _MushafStroke(
        tool: activeStroke!.tool,
        points: [...activeStroke!.points, normalized],
      );
    });
  }

  void _finishDrawing() {
    if (_isLoadingPersistedData || !_isEditable) return;
    if (activeStroke == null) return;

    final stroke = activeStroke!;
    final recognizedShape = _recognizeShape(stroke, _canvasSize);
    _saveUndoSnapshot();

    setState(() {
      pageStrokes.putIfAbsent(currentPage, () => []);
      pageStrokes[currentPage]!.add(
        _MushafStroke(
          tool: stroke.tool,
          points: stroke.points,
          shape: recognizedShape,
        ),
      );
      activeStroke = null;
      _invalidatePageReview();
    });

    unawaited(_persistPage(pageNumber: currentPage));
  }

  void _beginEraserGesture(Offset position, Size size) {
    if (_isLoadingPersistedData || !_isEditable) return;
    _eraserSnapshotSaved = false;
    _lastEraserHitPosition = null;
    _erasedDuringGesture.clear();
    _eraseAt(position, size);
  }

  void _eraseAt(Offset position, Size size) {
    if (_isLoadingPersistedData || !_isEditable) return;
    if (size.width <= 0 || size.height <= 0) return;

    // يمنع حذف رسومات متراكبة متعددة من الموضع نفسه أثناء ثبات الإصبع.
    final lastHit = _lastEraserHitPosition;
    if (lastHit != null && (position - lastHit).distance < 24) return;

    for (int i = currentStrokes.length - 1; i >= 0; i--) {
      final stroke = currentStrokes[i];
      if (_erasedDuringGesture.contains(stroke)) continue;

      if (_isPointOnStroke(position, stroke, size, hitRadius: 28)) {
        // لقطة واحدة للحركة كاملة، حتى يعيد التراجع كل ما مُسح في هذه الحركة.
        if (!_eraserSnapshotSaved) {
          _saveUndoSnapshot();
          _eraserSnapshotSaved = true;
        }

        _erasedDuringGesture.add(stroke);
        _lastEraserHitPosition = position;

        setState(() {
          currentStrokes.removeAt(i);
          _invalidatePageReview();
        });
        return;
      }
    }
  }

  void _endEraserGesture() {
    final pageNumber = currentPage;
    final didErase = _erasedDuringGesture.isNotEmpty;

    _eraserSnapshotSaved = false;
    _lastEraserHitPosition = null;
    _erasedDuringGesture.clear();

    if (didErase) {
      unawaited(_persistPage(pageNumber: pageNumber));
    }
  }

  _StrokeShape _recognizeShape(_MushafStroke stroke, Size size) {
    if (stroke.points.length < 2) {
      return _StrokeShape.freehand;
    }
    if (stroke.tool == MushafTool.tracking) {
      return _StrokeShape.line;
    }

    final points = stroke.points.map((point) {
      return Offset(point.dx * size.width, point.dy * size.height);
    }).toList();

    double distance(Offset a, Offset b) => (a - b).distance;

    double pathLength = 0;
    for (int i = 1; i < points.length; i++) {
      pathLength += distance(points[i - 1], points[i]);
    }

    final first = points.first;
    final last = points.last;
    final directDistance = distance(first, last);
    final minSide = size.shortestSide;
    final bounds = _strokeBounds(points);
    final width = bounds.width;
    final height = bounds.height;

    if (width < 2 || height < 2) {
      return _StrokeShape.line;
    }

    final closed =
        directDistance < minSide * 0.13 && pathLength > minSide * 0.30;
    final ratio = width / height;

    if (closed) {
      final center = bounds.center;
      final radiusX = width / 2;
      final radiusY = height / 2;
      double error = 0;

      for (final point in points) {
        final dx = (point.dx - center.dx) / radiusX;
        final dy = (point.dy - center.dy) / radiusY;
        final radialDistance = dx * dx + dy * dy;
        error += (radialDistance - 1).abs();
      }

      error /= points.length;
      if (error < 0.65 && ratio > 0.55 && ratio < 1.8) {
        return _StrokeShape.circle;
      }
      return _StrokeShape.rectangle;
    }

    final straightness = directDistance > 0
        ? pathLength / directDistance
        : double.infinity;
    if (straightness < 1.12) {
      return _StrokeShape.line;
    }
    return _StrokeShape.freehand;
  }

  Rect _strokeBounds(List<Offset> points) {
    double minX = points.first.dx;
    double maxX = points.first.dx;
    double minY = points.first.dy;
    double maxY = points.first.dy;

    for (final point in points) {
      if (point.dx < minX) minX = point.dx;
      if (point.dx > maxX) maxX = point.dx;
      if (point.dy < minY) minY = point.dy;
      if (point.dy > maxY) maxY = point.dy;
    }
    return Rect.fromLTRB(minX, minY, maxX, maxY);
  }

  double _distanceToSegment(Offset point, Offset a, Offset b) {
    final segment = b - a;
    final lengthSquared = segment.dx * segment.dx + segment.dy * segment.dy;
    if (lengthSquared == 0) return (point - a).distance;

    final projection =
        (((point.dx - a.dx) * segment.dx) + ((point.dy - a.dy) * segment.dy)) /
        lengthSquared;
    final t = projection.clamp(0.0, 1.0);
    final nearest = Offset(a.dx + t * segment.dx, a.dy + t * segment.dy);
    return (point - nearest).distance;
  }

  bool _isPointOnStroke(
    Offset position,
    _MushafStroke stroke,
    Size size, {
    double hitRadius = 22,
  }) {
    if (stroke.points.isEmpty) return false;

    final points = stroke.points.map((point) {
      return Offset(point.dx * size.width, point.dy * size.height);
    }).toList();

    if (stroke.shape == _StrokeShape.rectangle ||
        stroke.shape == _StrokeShape.circle) {
      final bounds = _strokeBounds(points).inflate(hitRadius);
      if (!bounds.contains(position)) return false;

      if (stroke.shape == _StrokeShape.rectangle) {
        final inner = _strokeBounds(points).deflate(hitRadius);
        return bounds.contains(position) &&
            (!inner.contains(position) || stroke.note != null);
      }

      final original = _strokeBounds(points);
      final center = original.center;
      final rx = original.width / 2;
      final ry = original.height / 2;
      if (rx <= 0 || ry <= 0) return false;

      final dx = (position.dx - center.dx) / rx;
      final dy = (position.dy - center.dy) / ry;
      final value = dx * dx + dy * dy;
      return value >= 0.55 && value <= 1.65;
    }

    if (points.length == 1) {
      return (position - points.first).distance <= hitRadius;
    }

    for (int i = 1; i < points.length; i++) {
      if (_distanceToSegment(position, points[i - 1], points[i]) <= hitRadius) {
        return true;
      }
    }
    return false;
  }

  Future<void> _handleShapeTap(Offset position, Size size) async {
    if (_isLoadingPersistedData || !_isEditable) return;
    for (int i = currentStrokes.length - 1; i >= 0; i--) {
      final stroke = currentStrokes[i];
      if (_isPointOnStroke(position, stroke, size)) {
        await _showShapeNote(i, stroke);
        return;
      }
    }
  }

  Future<void> _showShapeNote(int index, _MushafStroke stroke) async {
    final pageNumber = currentPage;
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return _ShapeNoteDialog(
          initialNote: stroke.note,
          hasNote: stroke.note != null && stroke.note!.isNotEmpty,
        );
      },
    );

    if (!mounted || result == null) return;
    if (index < 0 || index >= currentStrokes.length) return;

    if (result == _deleteShapeCommand) {
      _saveUndoSnapshot();
      setState(() {
        currentStrokes.removeAt(index);
        _invalidatePageReview();
      });

      unawaited(_persistPage(pageNumber: pageNumber));
      return;
    }

    final updatedNote =
        result == _deleteShapeNoteCommand || result.trim().isEmpty
        ? null
        : result.trim();

    _saveUndoSnapshot();

    setState(() {
      currentStrokes[index] = _MushafStroke(
        tool: stroke.tool,
        points: stroke.points,
        shape: stroke.shape,
        note: updatedNote,
      );

      _invalidatePageReview();
    });

    unawaited(_persistPage(pageNumber: pageNumber));
  }

  Future<void> _finishRecitation() async {
    if (_isLoadingPersistedData || !_isEditable) return;

    // إنهاء أي رسمة لم ينتهِ المعلم منها.
    if (activeStroke != null) {
      _finishDrawing();
    }

    final scoringAnnotations = _annotationsForStrokes(
      List<_MushafStroke>.from(currentStrokes),
      'score-validation',
    );

    final score = MushafScoringPolicy.calculateScore(scoringAnnotations);

    // الصفحة التي تقل علامتها عن الحد تحفظ كمحاولة مرفوضة.
    if (score < MushafScoringPolicy.passingScore) {
      final saved = await _persistPage(
        pageNumber: currentPage,
        status: PageAttemptStatus.rejected,
        score: score,
      );

      if (!saved || !mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'الصفحة مرفوضة: العلامة $score/100، '
            'والحد الأدنى للقبول هو $passingScore.',
          ),
          backgroundColor: const Color(0xFFD95B55),
          behavior: SnackBarBehavior.floating,
        ),
      );

      return;
    }

    // لا يمكن اعتماد الصفحة دون وجود تتبع فعلي.
    if (!MushafScoringPolicy.hasTracking(scoringAnnotations)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'لا يمكن اعتماد الصفحة قبل إضافة علامة تتبع واحدة على الأقل.',
          ),
          backgroundColor: Color(0xFFD95B55),
          behavior: SnackBarBehavior.floating,
        ),
      );

      return;
    }

    final recitationType = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('اعتماد الصفحة'),
          content: const Text('اختر نوع التسميع لهذه الصفحة:'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, 'جديد'),
              child: const Text('جديد'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, 'قديم'),
              child: const Text('قديم'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, 'ربط'),
              child: const Text('ربط'),
            ),
          ],
        );
      },
    );

    if (!mounted || recitationType == null) return;

    final selectedType = switch (recitationType) {
      'جديد' => RecitationType.newRecitation,
      'قديم' => RecitationType.oldRecitation,
      'ربط' => RecitationType.link,
      _ => null,
    };

    if (selectedType == null) return;

    // لن تظهر حالة الاعتماد إلا بعد نجاح الحفظ في قاعدة البيانات.
    final saved = await _persistPage(
      pageNumber: currentPage,
      status: PageAttemptStatus.accepted,
      score: score,
      recitationType: selectedType,
    );

    if (!saved || !mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('تم اعتماد الصفحة كـ $recitationType بعلامة $score/100.'),
        backgroundColor: const Color(0xFF47745B),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  bool get _needsExplicitStart {
    final progress = _progress;

    return !_isLoadingPersistedData &&
        !_hasLoadError &&
        (progress == null ||
            progress.status == SurahProgressStatus.remaining);
  }

  Future<void> _loadPersistedData() async {
    try {
      final progress = await _surahLifecycleService.getProgress(
        studentId: widget.studentId,
        surahNumber: widget.surahNumber,
      );

      // No progress row, or a returned-to-remaining surah: show a clean,
      // read-only preview. Starting a new cycle is an explicit user action.
      if (progress == null ||
          progress.status == SurahProgressStatus.remaining) {
        if (!mounted) return;

        setState(() {
          _progress = progress;
          _cycleNumber = progress?.cycleNumber ?? 1;
          pageStrokes.clear();
          pageStatuses.clear();
          pageRecitationTypes.clear();
          _isEditable = false;
          _isLoadingPersistedData = false;
        });

        return;
      }

      final restoredStrokes = <int, List<_MushafStroke>>{};
      final restoredStatuses = <int, _PageStatus>{};
      final restoredRecitationTypes = <int, String>{};

      for (int page = widget.startPage; page <= widget.endPage; page++) {
        final attempt = await _attemptRepository.getLatestPageAttempt(
          studentId: widget.studentId,
          surahNumber: widget.surahNumber,
          pageNumber: page,
          cycleNumber: progress.cycleNumber,
        );

        if (attempt == null) continue;

        final annotations = await _attemptRepository.getAnnotations(attempt.id);

        restoredStrokes[page] = annotations.map(_strokeFromAnnotation).toList();

        if (attempt.status == PageAttemptStatus.accepted) {
          restoredStatuses[page] = _PageStatus.accepted;

          if (attempt.recitationType != null) {
            restoredRecitationTypes[page] = _recitationLabel(
              attempt.recitationType!,
            );
          }
        } else if (attempt.status == PageAttemptStatus.rejected) {
          restoredStatuses[page] = _PageStatus.rejected;
        }
      }

      final savedPage = progress.lastPage;

      final targetPage =
          savedPage != null &&
              savedPage >= widget.startPage &&
              savedPage <= widget.endPage
          ? savedPage
          : currentPage;

      if (!mounted) return;

      setState(() {
        _progress = progress;
        pageStrokes
          ..clear()
          ..addAll(restoredStrokes);

        pageStatuses
          ..clear()
          ..addAll(restoredStatuses);

        pageRecitationTypes
          ..clear()
          ..addAll(restoredRecitationTypes);

        _cycleNumber = progress.cycleNumber;
        _isEditable = progress.status == SurahProgressStatus.inProgress;
        _isLoadingPersistedData = false;
        currentPage = targetPage;
      });

      final targetIndex = targetPage - widget.startPage;

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_pageController.hasClients) return;

        if (_pageController.page?.round() != targetIndex) {
          _pageController.jumpToPage(targetIndex);
        }
      });
    } catch (error, stackTrace) {
      debugPrint('Mushaf data restoration failed: $error');
      debugPrintStack(stackTrace: stackTrace);

      if (!mounted) return;

      setState(() {
        _hasLoadError = true;
        _isLoadingPersistedData = false;
        _isEditable = false;
      });

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تعذرت استعادة بيانات المصحف: $error'),
            duration: const Duration(seconds: 6),
          ),
        );
      });
    }
  }

  Future<void> _startSurah() async {
    if (!_needsExplicitStart || _isStartingSurah) return;

    final isNewCycle =
        _progress?.status == SurahProgressStatus.remaining;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(isNewCycle ? 'بدء دورة تسميع جديدة' : 'بدء تسميع السورة'),
          content: Text(
            isNewCycle
                ? 'ستبدأ دورة تسميع جديدة من الصفحة الأولى. ستبقى محاولات الدورة السابقة محفوظة في السجل.'
                : 'ستبدأ الآن دورة تسميع جديدة لهذه السورة، وستُحفظ العلامات والمحاولات التي يضيفها الأستاذ.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('ليس الآن'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('بدء التسميع'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    setState(() {
      _isStartingSurah = true;
    });

    try {
      final startedProgress = await _surahLifecycleService.startSurah(
        studentId: widget.studentId,
        surahNumber: widget.surahNumber,
      );

      if (!mounted) return;

      setState(() {
        _progress = startedProgress;
        _cycleNumber = startedProgress.cycleNumber;
        _isEditable =
            startedProgress.status == SurahProgressStatus.inProgress;
        _isStartingSurah = false;
        _toolsOpen = false;
        currentPage = widget.startPage;
        activeStroke = null;
        pageStrokes.clear();
        pageStatuses.clear();
        pageRecitationTypes.clear();
        _undoHistory.clear();
        _redoHistory.clear();
      });

      if (_pageController.hasClients) {
        _pageController.jumpToPage(0);
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('بدأ تسميع ${widget.surahName}.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _isStartingSurah = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تعذر بدء تسميع السورة: $error'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  _MushafStroke _strokeFromAnnotation(PageAnnotationModel annotation) {
    return _MushafStroke(
      tool: switch (annotation.tool) {
        PageAnnotationTool.tracking => MushafTool.tracking,
        PageAnnotationTool.note => MushafTool.note,
        PageAnnotationTool.repetition => MushafTool.repetition,
        PageAnnotationTool.tashkeelNote => MushafTool.tashkeelNote,
        PageAnnotationTool.tashkeelError => MushafTool.tashkeelError,
        PageAnnotationTool.tajweedError => MushafTool.tajweedError,
      },
      shape: switch (annotation.shape) {
        AnnotationShape.freehand => _StrokeShape.freehand,
        AnnotationShape.line => _StrokeShape.line,
        AnnotationShape.circle => _StrokeShape.circle,
        AnnotationShape.rectangle => _StrokeShape.rectangle,
      },
      points: annotation.points
          .map((point) => Offset(point.x, point.y))
          .toList(),
      note: annotation.note,
    );
  }

  String _recitationLabel(RecitationType type) {
    return switch (type) {
      RecitationType.newRecitation => 'جديد',
      RecitationType.oldRecitation => 'قديم',
      RecitationType.link => 'ربط',
    };
  }

  PageAnnotationTool _annotationToolFor(MushafTool tool) {
    return switch (tool) {
      MushafTool.tracking => PageAnnotationTool.tracking,
      MushafTool.note => PageAnnotationTool.note,
      MushafTool.repetition => PageAnnotationTool.repetition,
      MushafTool.tashkeelNote => PageAnnotationTool.tashkeelNote,
      MushafTool.tashkeelError => PageAnnotationTool.tashkeelError,
      MushafTool.tajweedError => PageAnnotationTool.tajweedError,
      MushafTool.eraser => throw StateError(
        'The eraser cannot be persisted as an annotation.',
      ),
    };
  }

  AnnotationShape _annotationShapeFor(_StrokeShape shape) {
    return switch (shape) {
      _StrokeShape.freehand => AnnotationShape.freehand,
      _StrokeShape.line => AnnotationShape.line,
      _StrokeShape.circle => AnnotationShape.circle,
      _StrokeShape.rectangle => AnnotationShape.rectangle,
    };
  }

  List<PageAnnotationModel> _annotationsForStrokes(
    List<_MushafStroke> strokes,
    String attemptId,
  ) {
    final now = DateTime.now();

    return List.generate(strokes.length, (index) {
      final stroke = strokes[index];
      final tool = _annotationToolFor(stroke.tool);

      return PageAnnotationModel(
        id: IdGenerator.generate('annotation'),
        pageAttemptId: attemptId,
        tool: tool,
        shape: _annotationShapeFor(stroke.shape),
        points: stroke.points.map((point) {
          return AnnotationPoint(x: point.dx, y: point.dy);
        }).toList(),
        note: stroke.note,
        deduction: MushafScoringPolicy.deductionFor(tool),
        displayOrder: index,
        createdAt: now,
      );
    });
  }

  Future<PageAttemptModel> _getOrCreateEditableAttempt(int pageNumber) async {
    final latest = await _attemptRepository.getLatestPageAttempt(
      studentId: widget.studentId,
      surahNumber: widget.surahNumber,
      pageNumber: pageNumber,
      cycleNumber: _cycleNumber,
    );

    if (latest != null && latest.status == PageAttemptStatus.inProgress) {
      return latest;
    }

    return _attemptRepository.createDraft(
      studentId: widget.studentId,
      surahNumber: widget.surahNumber,
      pageNumber: pageNumber,
      cycleNumber: _cycleNumber,
    );
  }

  Future<void> _persistPageNow({
    required int pageNumber,
    PageAttemptStatus status = PageAttemptStatus.inProgress,
    int? score,
    RecitationType? recitationType,
  }) async {
    if (!mounted) {
      throw StateError('The Mushaf screen is no longer active.');
    }

    if (!_isEditable || _isLoadingPersistedData) {
      throw StateError('The current surah is not editable.');
    }

    final draft = await _getOrCreateEditableAttempt(pageNumber);

    final strokes = List<_MushafStroke>.from(
      pageStrokes[pageNumber] ?? const <_MushafStroke>[],
    );

    final annotations = _annotationsForStrokes(strokes, draft.id);

    final now = DateTime.now();

    final attemptToSave = PageAttemptModel(
      id: draft.id,
      studentId: draft.studentId,
      surahNumber: draft.surahNumber,
      pageNumber: draft.pageNumber,
      cycleNumber: draft.cycleNumber,
      attemptNumber: draft.attemptNumber,
      status: status,
      score: status == PageAttemptStatus.inProgress ? null : score,
      recitationType: status == PageAttemptStatus.accepted
          ? recitationType
          : null,
      teacherId: draft.teacherId,
      startedAt: draft.startedAt,
      submittedAt: status == PageAttemptStatus.inProgress ? null : now,
      createdAt: draft.createdAt,
      updatedAt: now,
    );

    final progress = await _surahLifecycleService.savePageAttempt(
      attempt: attemptToSave,
      annotations: annotations,
    );

    if (!mounted) return;

    setState(() {
      _progress = progress;

      if (status == PageAttemptStatus.accepted) {
        pageStatuses[pageNumber] = _PageStatus.accepted;

        if (recitationType != null) {
          pageRecitationTypes[pageNumber] = _recitationLabel(recitationType);
        }
      } else if (status == PageAttemptStatus.rejected) {
        pageStatuses[pageNumber] = _PageStatus.rejected;
        pageRecitationTypes.remove(pageNumber);
      }

      _isEditable = progress.status == SurahProgressStatus.inProgress;
    });
  }

  Future<void> _runQueuedPageSave({
    required int pageNumber,
    PageAttemptStatus status = PageAttemptStatus.inProgress,
    int? score,
    RecitationType? recitationType,
  }) async {
    try {
      await _persistPageNow(
        pageNumber: pageNumber,
        status: status,
        score: score,
        recitationType: recitationType,
      );
      _failedPageSaves.remove(pageNumber);
    } catch (_) {
      _failedPageSaves[pageNumber] = _PendingPageSave(
        pageNumber: pageNumber,
        status: status,
        score: score,
        recitationType: recitationType,
      );
      rethrow;
    }
  }

  Future<bool> _persistPage({
    required int pageNumber,
    PageAttemptStatus status = PageAttemptStatus.inProgress,
    int? score,
    RecitationType? recitationType,
  }) async {
    final operation = _saveQueue.then<void>(
      (_) => _runQueuedPageSave(
        pageNumber: pageNumber,
        status: status,
        score: score,
        recitationType: recitationType,
      ),
      onError: (Object error) => _runQueuedPageSave(
        pageNumber: pageNumber,
        status: status,
        score: score,
        recitationType: recitationType,
      ),
    );

    _saveQueue = operation.then<void>((_) {}, onError: (Object error) {});

    try {
      await operation;
      return true;
    } catch (error, stackTrace) {
      debugPrint('Page persistence failed: $error');
      debugPrintStack(stackTrace: stackTrace);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تعذر حفظ الصفحة: $error'),
            duration: const Duration(seconds: 5),
          ),
        );
      }

      return false;
    }
  }

  Future<void> _runQueuedLastVisitedPageSave(int pageNumber) async {
    await _surahLifecycleService.saveLastVisitedPage(
      studentId: widget.studentId,
      surahNumber: widget.surahNumber,
      pageNumber: pageNumber,
    );

    if (_pendingLastVisitedPage == pageNumber) {
      _pendingLastVisitedPage = null;
    }
  }

  Future<bool> _persistLastVisitedPage(int pageNumber) async {
    if (_isLoadingPersistedData ||
        _progress == null ||
        _progress!.status == SurahProgressStatus.remaining) {
      return true;
    }

    _pendingLastVisitedPage = pageNumber;

    final operation = _saveQueue.then<void>(
      (_) => _runQueuedLastVisitedPageSave(pageNumber),
      onError: (Object error) =>
          _runQueuedLastVisitedPageSave(pageNumber),
    );

    _saveQueue = operation.then<void>((_) {}, onError: (Object error) {});

    try {
      await operation;
      return true;
    } catch (error, stackTrace) {
      debugPrint('Saving last visited page failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      return false;
    }
  }

  /// Waits for every queued write and retries any page save that failed.
  /// Navigation must remain blocked if a write still cannot be confirmed.
  Future<bool> prepareForNavigation() async {
    if (_isLoadingPersistedData || _isStartingSurah) {
      return false;
    }

    if (activeStroke != null) {
      _finishDrawing();
    }

    // The queue tail deliberately remains recoverable after individual errors.
    await _saveQueue;

    final failedPages = _failedPageSaves.values.toList()
      ..sort((a, b) => a.pageNumber.compareTo(b.pageNumber));

    for (final pendingSave in failedPages) {
      final saved = await _persistPage(
        pageNumber: pendingSave.pageNumber,
        status: pendingSave.status,
        score: pendingSave.score,
        recitationType: pendingSave.recitationType,
      );
      if (!saved) return false;
    }

    if (_progress != null &&
        _progress!.status != SurahProgressStatus.remaining) {
      final savedLastPage = await _persistLastVisitedPage(currentPage);
      if (!savedLastPage) return false;
    }

    await _saveQueue;

    return _failedPageSaves.isEmpty && _pendingLastVisitedPage == null;
  }

  Future<void> _requestClose() async {
    if (_isPreparingToClose) return;

    setState(() {
      _isPreparingToClose = true;
    });

    final canLeave = await prepareForNavigation();

    if (!mounted) return;

    if (!canLeave) {
      setState(() {
        _isPreparingToClose = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'لم يتم إغلاق المصحف لأن حفظ بعض البيانات لم يُؤكَّد. '
            'تحقق من الاتصال ثم حاول الإغلاق مجدداً.',
          ),
          duration: Duration(seconds: 5),
        ),
      );
      return;
    }

    setState(() {
      _allowPop = true;
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        Navigator.of(context).pop();
      }
    });
  }

  @override
  void initState() {
    super.initState();
    // يبدأ المصحف من صفحة السورة الفعلية، ويظل ضمن نطاقها فقط.
    currentPage = widget.initialPage
        .clamp(widget.startPage, widget.endPage)
        .toInt();
    _pageController = PageController(
      initialPage: currentPage - widget.startPage,
    );

    _notePulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    );
    _notePulse = CurvedAnimation(
      parent: _notePulseController,
      curve: Curves.easeInOut,
    );

    _snapController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    _snapController.addListener(() {
      if (!mounted || _snapAnimation == null) return;
      setState(() {
        _fabRight = _snapAnimation!.value.dx;
        _fabBottom = _snapAnimation!.value.dy;
        _constrainFloatingTools();
      });
    });

    _notePulseController.repeat(reverse: true);
    _loadPersistedData();
  }

  @override
  void dispose() {
    _pageController.dispose();
    _snapController.dispose();
    _notePulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          unawaited(_requestClose());
        }
      },
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppBar(
            titleSpacing: 0,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.surahName,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  widget.studentName,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'إغلاق المصحف',
                onPressed: _isPreparingToClose ? null : _requestClose,
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          body: SafeArea(
            child: Stack(
              children: [
                Positioned.fill(child: _buildInteractivePage()),
                if (_isPreparingToClose)
                  Positioned.fill(
                    child: AbsorbPointer(
                      child: ColoredBox(
                        color: Colors.black12,
                        child: Center(
                          child: CircularProgressIndicator(
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInteractivePage() {
    return LayoutBuilder(
      builder: (context, constraints) {
        _floatingAreaSize = constraints.biggest;

        return Stack(
          fit: StackFit.expand,
          children: [
            _toolsOpen ? _buildDrawingPage() : _buildPageSwiper(),
            if (_needsExplicitStart)
              Positioned(
                left: 12,
                right: 12,
                bottom: 12,
                child: _buildStartSurahBar(),
              )
            else
              Positioned(
                left: 8,
                right: 8,
                bottom: 8,
                child: _buildPageReviewBar(),
              ),
            if (_isEditable)
              Positioned(
                right: _fabRight,
                bottom: _fabBottom,
                child: _buildFloatingTools(),
              ),
          ],
        );
      },
    );
  }

  Widget _buildStartSurahBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFEFA).withValues(alpha: 0.98),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFD8D1C0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          const Expanded(
            child: Text(
              'وضع المعاينة · لم يبدأ التسميع بعد',
              maxLines: 2,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            onPressed: _isStartingSurah ? null : _startSurah,
            icon: const Icon(Icons.play_arrow_rounded, size: 18),
            label: Text(_isStartingSurah ? 'جارٍ البدء' : 'بدء التسميع'),
          ),
        ],
      ),
    );
  }

  Widget _buildPageReviewBar() {
    final status = currentPageStatus;
    final recitationType = pageRecitationTypes[currentPage];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFEFA).withValues(alpha: 0.97),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: const Color(0xFFD8D1C0), width: 0.8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.07),
            blurRadius: 9,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          // رقم الصفحة فقط؛ لا نعرض العلامة أثناء التسميع.
          _buildInfoBadge(
            icon: Icons.menu_book_rounded,
            text: 'ص $currentPage',
          ),
          const SizedBox(width: 5),
          _buildPendingIndicator(active: status == _PageStatus.pending),
          const SizedBox(width: 4),
          _buildStatusIcon(
            icon: Icons.check_circle_rounded,
            tooltip: recitationType == null
                ? 'مقبولة'
                : 'مقبولة · $recitationType',
            active: status == _PageStatus.accepted,
            color: const Color(0xFF47745B),
          ),
          const SizedBox(width: 4),
          _buildStatusIcon(
            icon: Icons.cancel_rounded,
            tooltip: 'مرفوضة',
            active: status == _PageStatus.rejected,
            color: const Color(0xFFD95B55),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: SizedBox(
              height: 34,
              child: ElevatedButton.icon(
                onPressed: (!_isLoadingPersistedData && _isEditable)
                    ? _finishRecitation
                    : null,
                icon: const Icon(Icons.task_alt_rounded, size: 15),
                label: const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'إنهاء التسميع',
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 11.5,
                    ),
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(9),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoBadge({
    required IconData icon,
    required String text,
    Color foreground = const Color(0xFF47745B),
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
      decoration: BoxDecoration(
        color: foreground.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: foreground),
          const SizedBox(width: 3),
          Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: foreground,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  // مؤشر نصي صغير لحالة قيد التسميع.
  Widget _buildPendingIndicator({required bool active}) {
    const color = Color(0xFF5B8DEF);
    return Container(
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 7),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: active ? color.withValues(alpha: 0.13) : Colors.grey.shade100,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: active ? color.withValues(alpha: 0.5) : Colors.grey.shade300,
          width: active ? 1 : 0.7,
        ),
      ),
      child: Text(
        'قيد التسميع',
        maxLines: 1,
        softWrap: false,
        style: TextStyle(
          color: active ? color : Colors.grey.shade500,
          fontSize: 9.5,
          fontWeight: active ? FontWeight.w800 : FontWeight.w500,
        ),
      ),
    );
  }

  // علامتا القبول والرفض للعرض فقط، وليستا زرين.
  Widget _buildStatusIcon({
    required IconData icon,
    required String tooltip,
    required bool active,
    required Color color,
  }) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        label: tooltip,
        child: Container(
          width: 29,
          height: 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active
                ? color.withValues(alpha: 0.13)
                : Colors.grey.shade100,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: active
                  ? color.withValues(alpha: 0.5)
                  : Colors.grey.shade300,
              width: active ? 1 : 0.7,
            ),
          ),
          child: Icon(
            icon,
            size: 18,
            color: active ? color : Colors.grey.shade400,
          ),
        ),
      ),
    );
  }

  Widget _buildPageSwiper() {
    return PageView.builder(
      controller: _pageController,
      // عدد الصفحات محصور في السورة المحددة، وليس صفحات المصحف كلها.
      itemCount: widget.endPage - widget.startPage + 1,
      onPageChanged: (index) {
        final pageNumber = widget.startPage + index;

        setState(() {
          currentPage = pageNumber;
        });

        unawaited(_persistLastVisitedPage(pageNumber));
      },
      itemBuilder: (context, index) {
        final page = widget.startPage + index;
        final number = page.toString().padLeft(3, '0');

        return Padding(
          padding: const EdgeInsets.all(5),
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: const Color(0xFFFFFEFA),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFD8D1C0)),
            ),
            child: Image.asset(
              'assets/images/mushaf/page$number.png',
              fit: BoxFit.contain,
              errorBuilder: (context, error, stackTrace) {
                return const Center(
                  child: Text(
                    'تعذر تحميل صورة الصفحة',
                    style: TextStyle(color: AppColors.error),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }

  Widget _buildDrawingPage() {
    return Padding(
      padding: const EdgeInsets.all(5),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: const Color(0xFFFFFEFA),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFD8D1C0)),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = constraints.biggest;

            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: (details) {
                if (selectedTool == MushafTool.eraser) {
                  _beginEraserGesture(details.localPosition, size);
                } else {
                  _startDrawing(details.localPosition, size);
                }
              },
              onPanUpdate: (details) {
                if (selectedTool == MushafTool.eraser) {
                  _eraseAt(details.localPosition, size);
                } else {
                  _continueDrawing(details.localPosition, size);
                }
              },
              onPanEnd: (_) {
                if (selectedTool == MushafTool.eraser) {
                  _endEraserGesture();
                } else {
                  _finishDrawing();
                }
              },
              onPanCancel: () {
                if (selectedTool == MushafTool.eraser) {
                  _endEraserGesture();
                } else {
                  _finishDrawing();
                }
              },
              onTapUp: (details) {
                if (selectedTool == MushafTool.eraser) {
                  _beginEraserGesture(details.localPosition, size);
                  _endEraserGesture();
                } else {
                  _handleShapeTap(details.localPosition, size);
                }
              },
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.asset(
                    imagePath,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) {
                      return const Center(
                        child: Text(
                          'تعذر تحميل صورة الصفحة',
                          style: TextStyle(color: AppColors.error),
                        ),
                      );
                    },
                  ),
                  AnimatedBuilder(
                    animation: _notePulse,
                    builder: (context, child) {
                      return CustomPaint(
                        painter: _MushafDrawingPainter(
                          strokes: currentStrokes,
                          activeStroke: activeStroke,
                          glowOpacity: 0.06 + (_notePulse.value * 0.12),
                        ),
                        size: Size.infinite,
                      );
                    },
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  void _snapFloatingTools() {
    if (_floatingAreaSize == Size.zero) return;

    final menuWidth = _toolsOpen ? 232.0 : 54.0;
    final maxRight = (_floatingAreaSize.width - menuWidth - 8).clamp(
      8.0,
      double.infinity,
    );
    final currentLeft = _floatingAreaSize.width - _fabRight - menuWidth;
    final targetRight = currentLeft < _floatingAreaSize.width / 2
        ? maxRight
        : 8.0;
    final target = Offset(targetRight, _fabBottom);

    _snapAnimation =
        Tween<Offset>(
          begin: Offset(_fabRight, _fabBottom),
          end: target,
        ).animate(
          CurvedAnimation(parent: _snapController, curve: Curves.easeOutBack),
        );
    _snapController.forward(from: 0);
  }

  Widget _buildFloatingTools() {
    return SizedBox(
      width: _toolsOpen ? 232.0 : 54.0,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (_toolsOpen)
            Container(
              width: 232,
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.97),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: AppColors.border.withValues(alpha: 0.75),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.10),
                    blurRadius: 14,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      _buildHistoryButton(
                        tooltip: 'تراجع',
                        icon: Icons.undo_rounded,
                        onPressed: _undoHistory[currentPage]?.isNotEmpty == true
                            ? _undo
                            : null,
                      ),
                      const Expanded(
                        child: Center(
                          child: Text(
                            'أدوات المعلم',
                            style: TextStyle(
                              color: Color(0xFF29343B),
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                      _buildHistoryButton(
                        tooltip: 'إعادة',
                        icon: Icons.redo_rounded,
                        onPressed: _redoHistory[currentPage]?.isNotEmpty == true
                            ? _redo
                            : null,
                      ),
                    ],
                  ),
                  const SizedBox(height: 7),
                  GridView.count(
                    crossAxisCount: 3,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 5,
                    crossAxisSpacing: 5,
                    childAspectRatio: 1.15,
                    padding: EdgeInsets.zero,
                    children: MushafTool.values
                        .map(_buildToolGridItem)
                        .toList(),
                  ),
                ],
              ),
            ),
          Align(
            alignment: Alignment.centerRight,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: (_) {
                _snapController.stop();
              },
              onPanUpdate: (details) {
                _moveFloatingTools(details.delta);
              },
              onPanEnd: (_) {
                _snapFloatingTools();
              },
              child: Tooltip(
                message: _toolsOpen
                    ? 'إغلاق أدوات الأستاذ'
                    : 'فتح أدوات الأستاذ',
                child: Material(
                  color: AppColors.primary,
                  elevation: 5,
                  shadowColor: Colors.black.withValues(alpha: 0.18),
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () {
                      setState(() {
                        _toolsOpen = !_toolsOpen;
                        _constrainFloatingTools();
                        if (!_toolsOpen) {
                          activeStroke = null;
                        }
                      });
                    },
                    child: SizedBox(
                      width: 54,
                      height: 54,
                      child: Center(
                        child: AnimatedRotation(
                          turns: _toolsOpen ? 0.125 : 0,
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeOutBack,
                          child: Icon(
                            _toolsOpen
                                ? Icons.close_rounded
                                : Icons.edit_rounded,
                            color: Colors.white,
                            size: 25,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryButton({
    required String tooltip,
    required IconData icon,
    required VoidCallback? onPressed,
  }) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon),
      iconSize: 19,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 36, height: 36),
      visualDensity: VisualDensity.compact,
    );
  }

  Widget _buildToolGridItem(MushafTool tool) {
    final color = _colorForTool(tool);
    final selected = selectedTool == tool;

    return Tooltip(
      message: tool == MushafTool.eraser
          ? 'الممحاة: المس الخطأ لحذفه أو مرر فوقه'
          : _nameForTool(tool),
      child: Material(
        color: selected
            ? color.withValues(alpha: 0.14)
            : const Color(0xFFF6F8F9),
        borderRadius: BorderRadius.circular(11),
        child: InkWell(
          borderRadius: BorderRadius.circular(11),
          onTap: () {
            setState(() {
              selectedTool = tool;
            });
          },
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                color: selected
                    ? color.withValues(alpha: 0.65)
                    : Colors.black.withValues(alpha: 0.045),
                width: selected ? 1.2 : 0.7,
              ),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(_iconForTool(tool), color: color, size: 21),
                const SizedBox(height: 3),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _nameForTool(tool),
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      color: selected ? color : const Color(0xFF29343B),
                      fontSize: 10,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

const String _deleteShapeNoteCommand = '__DELETE_SHAPE_NOTE__';
const String _deleteShapeCommand = '__DELETE_SHAPE__';

class _ShapeNoteDialog extends StatefulWidget {
  final String? initialNote;
  final bool hasNote;

  const _ShapeNoteDialog({required this.initialNote, required this.hasNote});

  @override
  State<_ShapeNoteDialog> createState() => _ShapeNoteDialogState();
}

class _ShapeNoteDialogState extends State<_ShapeNoteDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialNote ?? '');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.hasNote ? 'ملاحظة الشكل' : 'إضافة ملاحظة'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLines: 4,
        minLines: 2,
        textDirection: TextDirection.rtl,
        decoration: const InputDecoration(
          hintText: 'اكتب ملاحظتك هنا...',
          border: OutlineInputBorder(),
        ),
      ),
      actions: [
        if (widget.hasNote)
          TextButton(
            onPressed: () {
              Navigator.pop(context, _deleteShapeNoteCommand);
            },
            child: const Text(
              'حذف الملاحظة',
              style: TextStyle(color: Colors.deepOrange),
            ),
          ),
        TextButton(
          onPressed: () {
            Navigator.pop(context, _deleteShapeCommand);
          },
          child: const Text('حذف الرسم', style: TextStyle(color: Colors.red)),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إلغاء'),
        ),
        ElevatedButton(
          onPressed: () {
            Navigator.pop(context, _controller.text.trim());
          },
          child: const Text('حفظ'),
        ),
      ],
    );
  }
}

class _MushafDrawingPainter extends CustomPainter {
  final List<_MushafStroke> strokes;
  final _MushafStroke? activeStroke;
  final double glowOpacity;

  const _MushafDrawingPainter({
    required this.strokes,
    required this.activeStroke,
    required this.glowOpacity,
  });

  Color _colorForTool(MushafTool tool) {
    switch (tool) {
      case MushafTool.tracking:
        return const Color(0xFF79A987);
      case MushafTool.note:
        return const Color(0xFFE6C34D);
      case MushafTool.repetition:
        return const Color(0xFFE99A45);
      case MushafTool.tashkeelNote:
        return const Color(0xFF5B8DEF);
      case MushafTool.tashkeelError:
        return const Color(0xFFD95B55);
      case MushafTool.tajweedError:
        return const Color(0xFF4D9B70);
      case MushafTool.eraser:
        return const Color(0xFF7B8790);
    }
  }

  Rect _strokeBounds(List<Offset> points) {
    double minX = points.first.dx;
    double maxX = points.first.dx;
    double minY = points.first.dy;
    double maxY = points.first.dy;

    for (final point in points) {
      if (point.dx < minX) minX = point.dx;
      if (point.dx > maxX) maxX = point.dx;
      if (point.dy < minY) minY = point.dy;
      if (point.dy > maxY) maxY = point.dy;
    }
    return Rect.fromLTRB(minX, minY, maxX, maxY);
  }

  void _drawShape(
    Canvas canvas,
    List<Offset> points,
    _MushafStroke stroke,
    Paint paint,
  ) {
    if (points.isEmpty) return;

    if (points.length == 1) {
      canvas.drawCircle(
        points.first,
        stroke.tool == MushafTool.tracking ? 12 : 3,
        Paint()
          ..color = paint.color
          ..style = PaintingStyle.fill
          ..isAntiAlias = true,
      );
      return;
    }

    final bounds = _strokeBounds(points);
    switch (stroke.shape) {
      case _StrokeShape.line:
        final first = points.first;
        final last = points.last;
        if (stroke.tool == MushafTool.tracking) {
          final dx = (last.dx - first.dx).abs();
          final dy = (last.dy - first.dy).abs();
          final end = dx >= dy
              ? Offset(last.dx, first.dy)
              : Offset(first.dx, last.dy);
          canvas.drawLine(first, end, paint);
        } else {
          canvas.drawLine(first, last, paint);
        }
        break;

      case _StrokeShape.circle:
        canvas.drawOval(bounds, paint);
        break;

      case _StrokeShape.rectangle:
        canvas.drawRect(bounds, paint);
        break;

      case _StrokeShape.freehand:
        final path = Path()..moveTo(points.first.dx, points.first.dy);
        if (points.length == 2) {
          path.lineTo(points.last.dx, points.last.dy);
        } else {
          for (int i = 1; i < points.length - 1; i++) {
            final current = points[i];
            final next = points[i + 1];
            final midpoint = Offset(
              (current.dx + next.dx) / 2,
              (current.dy + next.dy) / 2,
            );
            path.quadraticBezierTo(
              current.dx,
              current.dy,
              midpoint.dx,
              midpoint.dy,
            );
          }
          path.lineTo(points.last.dx, points.last.dy);
        }
        canvas.drawPath(path, paint);
        break;
    }
  }

  void _drawStroke(Canvas canvas, Size size, _MushafStroke stroke) {
    if (stroke.points.isEmpty) return;

    final isTracking = stroke.tool == MushafTool.tracking;
    final points = stroke.points.map((point) {
      return Offset(point.dx * size.width, point.dy * size.height);
    }).toList();
    final baseColor = _colorForTool(stroke.tool);

    // توهج نابض وناعم حول الشكل المرتبط بملاحظة.
    if (stroke.note != null && stroke.note!.isNotEmpty) {
      final glowPaint = Paint()
        ..color = baseColor.withValues(alpha: glowOpacity)
        ..strokeWidth = (isTracking ? 25 : 4) + 7
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.5)
        ..isAntiAlias = true;
      _drawShape(canvas, points, stroke, glowPaint);
    }

    // الرسم الأصلي مع شفافية 20%.
    final paint = Paint()
      ..color = baseColor.withValues(alpha: 0.20)
      ..strokeWidth = isTracking ? 25 : 4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke
      ..isAntiAlias = true;
    _drawShape(canvas, points, stroke, paint);
  }

  @override
  void paint(Canvas canvas, Size size) {
    for (final stroke in strokes) {
      _drawStroke(canvas, size, stroke);
    }
    if (activeStroke != null) {
      _drawStroke(canvas, size, activeStroke!);
    }
  }

  @override
  bool shouldRepaint(covariant _MushafDrawingPainter oldDelegate) {
    // القوائم تعدّل أحياناً in-place؛ لذلك نعيد الرسم لضمان ظهور الحذف والتراجع.
    return true;
  }
}
