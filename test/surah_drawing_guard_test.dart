import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:tibyan/features/mushaf/domain/surah_drawing_guard.dart';
import 'package:tibyan/features/mushaf/models/surah_region.dart';

void main() {
  group('ImageCoordinateMapper', () {
    test('maps the contained image and excludes letterboxed space', () {
      final mapper = ImageCoordinateMapper(
        canvasSize: const Size(360, 700),
      );

      expect(mapper.imageRect.left, closeTo(0, 0.001));
      expect(mapper.imageRect.width, closeTo(360, 0.001));
      expect(mapper.imageRect.top, greaterThan(0));
      expect(mapper.imageRect.bottom, lessThan(700));

      final topLeft = mapper.toImagePixels(
        Offset(mapper.imageRect.left, mapper.imageRect.top),
      );
      expect(topLeft!.dx, closeTo(0, 0.001));
      expect(topLeft.dy, closeTo(0, 0.001));

      final center = mapper.toImagePixels(mapper.imageRect.center);
      expect(center!.dx, closeTo(960, 0.001));
      expect(center.dy, closeTo(1553, 0.001));

      expect(
        mapper.toImagePixels(const Offset(180, 0)),
        isNull,
        reason: 'A point in the top letterbox must not map to the page.',
      );
    });

    test('scales drawing width into source-image pixels', () {
      final mapper = ImageCoordinateMapper(
        canvasSize: const Size(360, 700),
      );

      expect(
        mapper.toImageStrokeWidth(25),
        closeTo(25 / mapper.pixelsPerCanvasUnit, 0.001),
      );
    });
  });

  group('SurahRegion', () {
    test('allows a stroke wholly inside one allowed rectangle', () {
      final region = SurahRegion(
        surahNumber: 49,
        pageNumber: 515,
        allowedRects: [const Rect.fromLTRB(100, 100, 500, 500)],
      );

      expect(
        region.allowsStroke(
          [const Offset(150, 150), const Offset(300, 350)],
          strokeWidth: 20,
        ),
        isTrue,
      );
    });

    test('rejects a stroke crossing the gap between allowed rectangles', () {
      final region = SurahRegion(
        surahNumber: 49,
        pageNumber: 515,
        allowedRects: [
          const Rect.fromLTRB(100, 100, 450, 500),
          const Rect.fromLTRB(550, 100, 900, 500),
        ],
      );

      expect(
        region.allowsStroke(
          [const Offset(200, 250), const Offset(800, 250)],
          strokeWidth: 4,
        ),
        isFalse,
      );
    });

    test('includes half the stroke width when checking boundaries', () {
      final region = SurahRegion(
        surahNumber: 49,
        pageNumber: 515,
        allowedRects: [const Rect.fromLTRB(100, 100, 500, 500)],
      );

      expect(
        region.allowsStroke(
          [const Offset(110, 200), const Offset(300, 200)],
          strokeWidth: 24,
        ),
        isFalse,
        reason: 'The rendered stroke extends beyond the allowed left edge.',
      );
    });

    test('rejects geometry that touches a neutral rectangle', () {
      final region = SurahRegion(
        surahNumber: 49,
        pageNumber: 515,
        allowedRects: [const Rect.fromLTRB(100, 100, 900, 900)],
        neutralRects: [const Rect.fromLTRB(450, 100, 550, 900)],
      );

      expect(
        region.allowsStroke(
          [const Offset(300, 300), const Offset(700, 300)],
          strokeWidth: 2,
        ),
        isFalse,
      );
      expect(region.allowsPoint(const Offset(500, 500)), isFalse);
    });

    test('rejects rectangles outside the source image dimensions', () {
      expect(
        () => SurahRegion(
          surahNumber: 49,
          pageNumber: 515,
          allowedRects: [
            const Rect.fromLTRB(100, 100, 2000, 500),
          ],
        ),
        throwsArgumentError,
      );
    });
  });

  group('SurahDrawingGuard', () {
    final mapper = ImageCoordinateMapper(
      canvasSize: const Size(360, 700),
    );
    final region = SurahRegion(
      surahNumber: 49,
      pageNumber: 515,
      allowedRects: [const Rect.fromLTRB(200, 200, 1720, 2900)],
    );
    const guard = SurahDrawingGuard();

    test('accepts a stroke in the matching surah and page', () {
      final points = [
        mapper.imageRect.topLeft +
            Offset(600 * mapper.pixelsPerCanvasUnit,
                700 * mapper.pixelsPerCanvasUnit),
        mapper.imageRect.topLeft +
            Offset(1200 * mapper.pixelsPerCanvasUnit,
                1000 * mapper.pixelsPerCanvasUnit),
      ];

      expect(
        guard.allowsStroke(
          region: region,
          activeSurahNumber: 49,
          pageNumber: 515,
          mapper: mapper,
          canvasPoints: points,
          canvasStrokeWidth: 2,
        ),
        isTrue,
      );
    });

    test('fails closed when the region is missing or belongs elsewhere', () {
      expect(
        guard.allowsStroke(
          region: null,
          activeSurahNumber: 49,
          pageNumber: 515,
          mapper: mapper,
          canvasPoints: [mapper.imageRect.center],
          canvasStrokeWidth: 2,
        ),
        isFalse,
      );

      expect(
        guard.allowsStroke(
          region: region,
          activeSurahNumber: 48,
          pageNumber: 515,
          mapper: mapper,
          canvasPoints: [mapper.imageRect.center],
          canvasStrokeWidth: 2,
        ),
        isFalse,
      );

      expect(
        guard.allowsPoint(
          region: region,
          activeSurahNumber: 49,
          pageNumber: 514,
          mapper: mapper,
          canvasPoint: mapper.imageRect.center,
        ),
        isFalse,
      );
    });
  });
}
