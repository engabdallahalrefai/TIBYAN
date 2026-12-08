import 'dart:math' as math;

import 'package:qvp_flutter/qvp_flutter.dart';

/// Validates the relationship between QVP layout hit areas and semantic word records.
///
/// This is a developer diagnostic only. Its output is never persisted.
class QvpGeometryReport {
  const QvpGeometryReport({
    required this.resolvedAreas,
    required this.totalAreas,
    required this.invalidWordIndexes,
    required this.wordIndexMismatches,
    required this.invalidHitBounds,
    required this.invalidInkBounds,
    required this.inkOutsideHitBounds,
    required this.duplicateWordIndexes,
  });

  final List<QvpResolvedWordArea> resolvedAreas;
  final int totalAreas;
  final int invalidWordIndexes;
  final int wordIndexMismatches;
  final int invalidHitBounds;
  final int invalidInkBounds;
  final int inkOutsideHitBounds;
  final int duplicateWordIndexes;

  int get errorCount =>
      invalidWordIndexes +
      wordIndexMismatches +
      invalidHitBounds +
      invalidInkBounds +
      inkOutsideHitBounds +
      duplicateWordIndexes;

  bool get isValid => errorCount == 0;

  factory QvpGeometryReport.inspect({
    required List<QvpWordInfo> words,
    required List<QvpHitArea> areas,
  }) {
    final resolved = <QvpResolvedWordArea>[];
    final seenWordIndexes = <int>{};

    var invalidWordIndexes = 0;
    var wordIndexMismatches = 0;
    var invalidHitBounds = 0;
    var invalidInkBounds = 0;
    var inkOutsideHitBounds = 0;
    var duplicateWordIndexes = 0;

    for (final area in areas) {
      if (!seenWordIndexes.add(area.word)) {
        duplicateWordIndexes++;
      }

      if (area.word < 0 || area.word >= words.length) {
        invalidWordIndexes++;
        continue;
      }

      final word = words[area.word];
      if (word.index != area.word) {
        wordIndexMismatches++;
        continue;
      }

      final hitIsValid = _isValidRect(
        area.x0,
        area.y0,
        area.x1,
        area.y1,
      );
      if (!hitIsValid) {
        invalidHitBounds++;
        continue;
      }

      final inkIsValid = _isValidRect(
        area.inkX0,
        area.inkY0,
        area.inkX1,
        area.inkY1,
      );
      if (!inkIsValid) {
        invalidInkBounds++;
        continue;
      }

      if (!_containsRect(
        area.x0,
        area.y0,
        area.x1,
        area.y1,
        area.inkX0,
        area.inkY0,
        area.inkX1,
        area.inkY1,
      )) {
        inkOutsideHitBounds++;
        continue;
      }

      resolved.add(
        QvpResolvedWordArea(
          wordIndex: word.index,
          wordKey: word.wordKey,
          area: area,
        ),
      );
    }

    return QvpGeometryReport(
      resolvedAreas: List.unmodifiable(resolved),
      totalAreas: areas.length,
      invalidWordIndexes: invalidWordIndexes,
      wordIndexMismatches: wordIndexMismatches,
      invalidHitBounds: invalidHitBounds,
      invalidInkBounds: invalidInkBounds,
      inkOutsideHitBounds: inkOutsideHitBounds,
      duplicateWordIndexes: duplicateWordIndexes,
    );
  }

  static bool _isValidRect(double x0, double y0, double x1, double y1) {
    return x0.isFinite &&
        y0.isFinite &&
        x1.isFinite &&
        y1.isFinite &&
        x1 > x0 &&
        y1 > y0;
  }

  static bool _containsRect(
    double hitX0,
    double hitY0,
    double hitX1,
    double hitY1,
    double inkX0,
    double inkY0,
    double inkX1,
    double inkY1,
  ) {
    const epsilon = 0.001;
    return inkX0 >= hitX0 - epsilon &&
        inkY0 >= hitY0 - epsilon &&
        inkX1 <= hitX1 + epsilon &&
        inkY1 <= hitY1 + epsilon;
  }
}

/// A validated, ephemeral link between a QVP word and its current layout area.
class QvpResolvedWordArea {
  const QvpResolvedWordArea({
    required this.wordIndex,
    required this.wordKey,
    required this.area,
  });

  final int wordIndex;
  final String wordKey;
  final QvpHitArea area;
}
