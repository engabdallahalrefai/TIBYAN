import 'package:flutter_test/flutter_test.dart';
import 'package:qvp_flutter/qvp_flutter.dart';
import 'package:tibyan/features/mushaf/diagnostics/qvp_geometry_report.dart';

QvpWordInfo _word({
  int index = 0,
  int surah = 1,
  int ayah = 1,
  int word = 1,
}) {
  return QvpWordInfo(
    index: index,
    surah: surah,
    ayah: ayah,
    word: word,
    line: 1,
    ayahIndex: 0,
    lineIndex: 0,
    x0: 10,
    y0: 20,
    x1: 30,
    y1: 40,
    text: 'test',
    firstPath: 0,
    nPaths: 1,
  );
}

QvpHitArea _area({
  int word = 0,
  int line = 0,
  double x0 = 8,
  double y0 = 18,
  double x1 = 32,
  double y1 = 42,
  double inkX0 = 10,
  double inkY0 = 20,
  double inkX1 = 30,
  double inkY1 = 40,
}) {
  return QvpHitArea(
    word: word,
    line: line,
    x0: x0,
    y0: y0,
    x1: x1,
    y1: y1,
    inkX0: inkX0,
    inkY0: inkY0,
    inkX1: inkX1,
    inkY1: inkY1,
  );
}

void main() {
  group('QvpGeometryReport', () {
    test('maps a hit area to its stable Quran word key', () {
      final report = QvpGeometryReport.inspect(
        words: [_word(surah: 2, ayah: 255, word: 3)],
        areas: [_area()],
      );

      expect(report.isValid, isTrue);
      expect(report.totalAreas, 1);
      expect(report.resolvedAreas, hasLength(1));
      expect(report.resolvedAreas.single.wordIndex, 0);
      expect(report.resolvedAreas.single.wordKey, '2:255:3');
    });

    test('rejects a hit area whose word index is outside the page', () {
      final report = QvpGeometryReport.inspect(
        words: [_word()],
        areas: [_area(word: 4)],
      );

      expect(report.invalidWordIndexes, 1);
      expect(report.resolvedAreas, isEmpty);
      expect(report.isValid, isFalse);
    });

    test('rejects a word record whose index disagrees with its list position', () {
      final report = QvpGeometryReport.inspect(
        words: [_word(index: 7)],
        areas: [_area(word: 0)],
      );

      expect(report.wordIndexMismatches, 1);
      expect(report.resolvedAreas, isEmpty);
    });

    test('rejects non-finite or zero-sized hit bounds', () {
      final report = QvpGeometryReport.inspect(
        words: [_word()],
        areas: [
          _area(x0: double.nan),
          _area(word: 0, x0: 4, x1: 4),
        ],
      );

      expect(report.invalidHitBounds, 2);
      expect(report.resolvedAreas, isEmpty);
    });

    test('keeps hit mapping when valid ink extends outside the hit band', () {
      final report = QvpGeometryReport.inspect(
        words: [_word()],
        areas: [
          _area(inkY0: 17.5),
        ],
      );

      expect(report.invalidInkBounds, 0);
      expect(report.inkOutsideHitBounds, 1);
      expect(report.warningCount, 1);
      expect(report.errorCount, 0);
      expect(report.isValid, isTrue);
      expect(report.resolvedAreas, hasLength(1));
      expect(report.resolvedAreas.single.hasValidInkBounds, isTrue);
      expect(report.resolvedAreas.single.inkWithinHitBounds, isFalse);
      expect(report.resolvedAreas.single.wordKey, '1:1:1');
    });

    test('keeps hit mapping but marks malformed ink bounds as a warning', () {
      final report = QvpGeometryReport.inspect(
        words: [_word()],
        areas: [
          _area(inkX0: double.infinity),
        ],
      );

      expect(report.invalidInkBounds, 1);
      expect(report.inkOutsideHitBounds, 0);
      expect(report.warningCount, 1);
      expect(report.errorCount, 0);
      expect(report.isValid, isTrue);
      expect(report.resolvedAreas, hasLength(1));
      expect(report.resolvedAreas.single.hasValidInkBounds, isFalse);
      expect(report.resolvedAreas.single.inkWithinHitBounds, isFalse);
    });

    test('counts duplicate word areas', () {
      final report = QvpGeometryReport.inspect(
        words: [_word()],
        areas: [_area(), _area()],
      );

      expect(report.duplicateWordIndexes, 1);
      expect(report.resolvedAreas, hasLength(2));
      expect(report.isValid, isFalse);
    });
  });
}
