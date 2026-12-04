import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../models/surah_region.dart';

/// يحوّل نقاط مساحة الرسم إلى إحداثيات صورة المصحف الأصلية.
///
/// Image.asset يستخدم BoxFit.contain؛ لذلك قد توجد هوامش فارغة أعلى وأسفل
/// الصفحة أو على جانبيها. هذه الهوامش ليست جزءاً من صورة المصحف ولا تقبل
/// نقاط الرسم.
class ImageCoordinateMapper {
  final ui.Size canvasSize;
  final ui.Size imageSize;
  final ui.Rect imageRect;
  final double pixelsPerCanvasUnit;

  ImageCoordinateMapper({
    required this.canvasSize,
    ui.Size imageSize = const ui.Size(
      SurahRegion.sourceImageWidth.toDouble(),
      SurahRegion.sourceImageHeight.toDouble(),
    ),
  }) : imageSize = imageSize,
       imageRect = _calculateImageRect(canvasSize, imageSize),
       pixelsPerCanvasUnit = _calculateScale(canvasSize, imageSize) {
    if (canvasSize.width <= 0 ||
        canvasSize.height <= 0 ||
        !canvasSize.width.isFinite ||
        !canvasSize.height.isFinite) {
      throw ArgumentError.value(canvasSize, 'canvasSize');
    }
    if (imageSize.width <= 0 ||
        imageSize.height <= 0 ||
        !imageSize.width.isFinite ||
        !imageSize.height.isFinite) {
      throw ArgumentError.value(imageSize, 'imageSize');
    }
  }

  static ui.Rect _calculateImageRect(
    ui.Size canvasSize,
    ui.Size imageSize,
  ) {
    if (canvasSize.width <= 0 ||
        canvasSize.height <= 0 ||
        imageSize.width <= 0 ||
        imageSize.height <= 0) {
      throw ArgumentError('Canvas and image dimensions must be positive.');
    }

    final fitted = applyBoxFit(
      ui.BoxFit.contain,
      imageSize,
      canvasSize,
    );

    return ui.Alignment.center.inscribe(
      fitted.destination,
      ui.Offset.zero & canvasSize,
    );
  }

  static double _calculateScale(
    ui.Size canvasSize,
    ui.Size imageSize,
  ) {
    if (canvasSize.width <= 0 ||
        canvasSize.height <= 0 ||
        imageSize.width <= 0 ||
        imageSize.height <= 0) {
      throw ArgumentError('Canvas and image dimensions must be positive.');
    }

    final fitted = applyBoxFit(
      ui.BoxFit.contain,
      imageSize,
      canvasSize,
    );
    return fitted.destination.width / imageSize.width;
  }

  /// يعيد null عندما تقع النقطة خارج الصورة الفعلية أو داخل الهوامش.
  ui.Offset? toImagePixels(ui.Offset canvasPoint) {
    if (!canvasPoint.dx.isFinite || !canvasPoint.dy.isFinite) return null;

    final insideImage =
        canvasPoint.dx >= imageRect.left &&
        canvasPoint.dx <= imageRect.right &&
        canvasPoint.dy >= imageRect.top &&
        canvasPoint.dy <= imageRect.bottom;

    if (!insideImage) return null;

    return ui.Offset(
      (canvasPoint.dx - imageRect.left) / pixelsPerCanvasUnit,
      (canvasPoint.dy - imageRect.top) / pixelsPerCanvasUnit,
    );
  }

  double toImageStrokeWidth(double canvasStrokeWidth) {
    if (!canvasStrokeWidth.isFinite || canvasStrokeWidth < 0) {
      throw ArgumentError.value(canvasStrokeWidth, 'canvasStrokeWidth');
    }
    return canvasStrokeWidth / pixelsPerCanvasUnit;
  }
}

/// بوابة رسم مستقلة عن الواجهة وقاعدة البيانات.
///
/// عدم توفر منطقة معتمدة، أو عدم تطابق السورة/الصفحة، يؤدي إلى الرفض
/// (fail closed). لا تُستخدم هذه البوابة للصفحات الحصرية التي لا تحتاج
/// إلى تقسيم مناطق؛ على المستدعي تحديد ذلك من بيانات السور.
class SurahDrawingGuard {
  const SurahDrawingGuard();

  bool allowsPoint({
    required SurahRegion? region,
    required int activeSurahNumber,
    required int pageNumber,
    required ImageCoordinateMapper mapper,
    required ui.Offset canvasPoint,
  }) {
    if (!_matches(region, activeSurahNumber, pageNumber)) return false;

    final imagePoint = mapper.toImagePixels(canvasPoint);
    if (imagePoint == null) return false;

    return region!.allowsPoint(imagePoint);
  }

  bool allowsStroke({
    required SurahRegion? region,
    required int activeSurahNumber,
    required int pageNumber,
    required ImageCoordinateMapper mapper,
    required List<ui.Offset> canvasPoints,
    required double canvasStrokeWidth,
  }) {
    if (!_matches(region, activeSurahNumber, pageNumber)) return false;
    if (canvasPoints.isEmpty) return false;

    final imagePoints = <ui.Offset>[];
    for (final point in canvasPoints) {
      final imagePoint = mapper.toImagePixels(point);
      if (imagePoint == null) return false;
      imagePoints.add(imagePoint);
    }

    return region!.allowsStroke(
      imagePoints,
      strokeWidth: mapper.toImageStrokeWidth(canvasStrokeWidth),
    );
  }

  bool _matches(
    SurahRegion? region,
    int activeSurahNumber,
    int pageNumber,
  ) {
    return region != null &&
        region.surahNumber == activeSurahNumber &&
        region.pageNumber == pageNumber;
  }
}
