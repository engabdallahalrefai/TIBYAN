import 'dart:ui' as ui;

/// منطقة النص التابعة لسورة واحدة على صفحة محددة من المصحف.
///
/// جميع المستطيلات تستخدم إحداثيات الصورة الأصلية بالبكسل، لا إحداثيات
/// الشاشة أو مساحة الرسم. أبعاد ملفات المصحف المعتمدة هي 1920 × 3106.
class SurahRegion {
  static const int sourceImageWidth = 1920;
  static const int sourceImageHeight = 3106;

  final int surahNumber;
  final int pageNumber;

  /// مناطق النص المسموح بالرسم داخلها.
  ///
  /// قد تتكون منطقة السورة من عدة مستطيلات منفصلة. يجب أن تبقى الرسمة
  /// الواحدة داخل مستطيل واحد؛ فلا يسمح بربط منطقتين عبر الفراغ بينهما.
  final List<ui.Rect> allowedRects;

  /// مستطيلات محايدة مستثناة من الرسم، مثل فواصل أو عناوين لا تتبع
  /// نص السورة. وجودها يمنع الرسم حتى لو وقعت داخل مستطيل مسموح.
  final List<ui.Rect> neutralRects;

  SurahRegion({
    required this.surahNumber,
    required this.pageNumber,
    required List<ui.Rect> allowedRects,
    List<ui.Rect> neutralRects = const [],
  }) : allowedRects = List.unmodifiable(allowedRects),
       neutralRects = List.unmodifiable(neutralRects) {
    if (surahNumber < 1 || surahNumber > 114) {
      throw ArgumentError.value(surahNumber, 'surahNumber');
    }
    if (pageNumber < 1 || pageNumber > 604) {
      throw ArgumentError.value(pageNumber, 'pageNumber');
    }
    if (this.allowedRects.isEmpty) {
      throw ArgumentError('A surah region needs at least one allowed rect.');
    }

    for (final rect in [...this.allowedRects, ...this.neutralRects]) {
      _validateSourceRect(rect);
    }
  }

  /// يتحقق من أن نقطة في إحداثيات الصورة تقع ضمن منطقة مسموحة
  /// ولا تقع على منطقة محايدة.
  bool allowsPoint(ui.Offset point) {
    if (!point.dx.isFinite || !point.dy.isFinite) return false;

    final inAllowedRect = allowedRects.any(
      (rect) => _containsPointInclusive(rect, point),
    );
    if (!inAllowedRect) return false;

    return !neutralRects.any(
      (rect) => _containsPointInclusive(rect, point),
    );
  }

  /// يتحقق من كامل حدود الرسمة، مع احتساب نصف سماكة الخط.
  ///
  /// يشترط أن يقع المستطيل المحيط بالرسمة كاملاً داخل مستطيل مسموح واحد.
  /// هذا الشرط متحفظ عمداً، ويمنع الخطوط والأشكال من عبور الفجوات بين
  /// المستطيلات أو ملامسة المناطق المحايدة.
  bool allowsStroke(
    List<ui.Offset> points, {
    required double strokeWidth,
  }) {
    if (points.isEmpty ||
        !strokeWidth.isFinite ||
        strokeWidth < 0 ||
        points.any(
          (point) => !point.dx.isFinite || !point.dy.isFinite,
        )) {
      return false;
    }

    double minX = points.first.dx;
    double maxX = points.first.dx;
    double minY = points.first.dy;
    double maxY = points.first.dy;

    for (final point in points.skip(1)) {
      if (point.dx < minX) minX = point.dx;
      if (point.dx > maxX) maxX = point.dx;
      if (point.dy < minY) minY = point.dy;
      if (point.dy > maxY) maxY = point.dy;
    }

    final strokeBounds = ui.Rect.fromLTRB(minX, minY, maxX, maxY)
        .inflate(strokeWidth / 2);

    if (!_containsSourceRect(strokeBounds)) return false;

    // لا نسمح لرسمة واحدة بالانتقال من مستطيل مسموح إلى آخر.
    final fitsOneAllowedRect = allowedRects.any(
      (rect) => _containsRectInclusive(rect, strokeBounds),
    );
    if (!fitsOneAllowedRect) return false;

    // حتى لو كان المستطيل المحيط داخل المنطقة المسموحة، يجب ألا يلامس
    // أو يتقاطع مع أي مساحة محايدة.
    return !neutralRects.any(
      (rect) => _intersectsOrTouches(rect, strokeBounds),
    );
  }

  void _validateSourceRect(ui.Rect rect) {
    if (!rect.left.isFinite ||
        !rect.top.isFinite ||
        !rect.right.isFinite ||
        !rect.bottom.isFinite ||
        rect.width <= 0 ||
        rect.height <= 0 ||
        rect.left < 0 ||
        rect.top < 0 ||
        rect.right > sourceImageWidth ||
        rect.bottom > sourceImageHeight) {
      throw ArgumentError.value(
        rect,
        'rect',
        'Region rectangles must be finite, non-empty, and inside the source image.',
      );
    }
  }

  bool _containsSourceRect(ui.Rect rect) {
    return rect.left >= 0 &&
        rect.top >= 0 &&
        rect.right <= sourceImageWidth &&
        rect.bottom <= sourceImageHeight;
  }

  bool _containsPointInclusive(ui.Rect rect, ui.Offset point) {
    return point.dx >= rect.left &&
        point.dx <= rect.right &&
        point.dy >= rect.top &&
        point.dy <= rect.bottom;
  }

  bool _containsRectInclusive(ui.Rect outer, ui.Rect inner) {
    return inner.left >= outer.left &&
        inner.top >= outer.top &&
        inner.right <= outer.right &&
        inner.bottom <= outer.bottom;
  }

  bool _intersectsOrTouches(ui.Rect a, ui.Rect b) {
    return a.left <= b.right &&
        a.right >= b.left &&
        a.top <= b.bottom &&
        a.bottom >= b.top;
  }
}
