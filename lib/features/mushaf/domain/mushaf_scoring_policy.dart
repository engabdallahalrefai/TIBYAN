import '../models/page_annotation_model.dart';

class MushafScoringPolicy {
  MushafScoringPolicy._();

  static const int passingScore = 80;
  static const int maximumScore = 100;

  static int deductionFor(PageAnnotationTool tool) {
    switch (tool) {
      case PageAnnotationTool.tracking:
        return 0;
      case PageAnnotationTool.note:
        return 2;
      case PageAnnotationTool.repetition:
        return 4;
      case PageAnnotationTool.tashkeelNote:
        return 4;
      case PageAnnotationTool.tashkeelError:
        return 8;
      case PageAnnotationTool.tajweedError:
        return 2;
    }
  }

  static int totalDeductions(
    Iterable<PageAnnotationModel> annotations,
  ) {
    return annotations.fold<int>(
      0,
      (total, annotation) => total + deductionFor(annotation.tool),
    );
  }

  static int calculateScore(
    Iterable<PageAnnotationModel> annotations,
  ) {
    return (maximumScore - totalDeductions(annotations))
        .clamp(0, maximumScore)
        .toInt();
  }

  static bool hasTracking(
    Iterable<PageAnnotationModel> annotations,
  ) {
    return annotations.any(
      (annotation) =>
          annotation.tool == PageAnnotationTool.tracking,
    );
  }

  static bool canAccept(
    Iterable<PageAnnotationModel> annotations,
  ) {
    return hasTracking(annotations) &&
        calculateScore(annotations) >= passingScore;
  }
}
