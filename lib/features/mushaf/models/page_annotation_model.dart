import 'dart:convert';

enum PageAnnotationTool {
  tracking('tracking'),
  note('note'),
  repetition('repetition'),
  tashkeelNote('tashkeel_note'),
  tashkeelError('tashkeel_error'),
  tajweedError('tajweed_error');

  final String dbValue;

  const PageAnnotationTool(this.dbValue);

  static PageAnnotationTool fromDb(String value) {
    return PageAnnotationTool.values.firstWhere(
      (tool) => tool.dbValue == value,
      orElse: () => throw FormatException(
        'Unknown annotation tool: $value',
      ),
    );
  }
}

enum AnnotationShape {
  freehand('freehand'),
  line('line'),
  circle('circle'),
  rectangle('rectangle');

  final String dbValue;

  const AnnotationShape(this.dbValue);

  static AnnotationShape fromDb(String value) {
    return AnnotationShape.values.firstWhere(
      (shape) => shape.dbValue == value,
      orElse: () => throw FormatException(
        'Unknown annotation shape: $value',
      ),
    );
  }
}

/// إحداثيات نسبية بين 0 و1 حتى لا تتأثر الرسومات بحجم الشاشة.
class AnnotationPoint {
  final double x;
  final double y;

  AnnotationPoint({
    required this.x,
    required this.y,
  }) {
    if (!x.isFinite || x < 0 || x > 1 ||
        !y.isFinite || y < 0 || y > 1) {
      throw ArgumentError(
        'Annotation coordinates must be between 0 and 1.',
      );
    }
  }

  factory AnnotationPoint.fromMap(Map<String, dynamic> map) {
    return AnnotationPoint(
      x: (map['x'] as num).toDouble(),
      y: (map['y'] as num).toDouble(),
    );
  }

  Map<String, dynamic> toMap() => {
    'x': x,
    'y': y,
  };
}

class PageAnnotationModel {
  final String id;
  final String pageAttemptId;
  final PageAnnotationTool tool;
  final AnnotationShape shape;
  final List<AnnotationPoint> points;
  final String? note;
  final int deduction;
  final int displayOrder;
  final DateTime createdAt;

  PageAnnotationModel({
    required this.id,
    required this.pageAttemptId,
    required this.tool,
    required this.shape,
    required this.points,
    this.note,
    required this.deduction,
    this.displayOrder = 0,
    required this.createdAt,
  }) {
    if (points.isEmpty) {
      throw ArgumentError('An annotation must contain points.');
    }

    if (deduction < 0) {
      throw ArgumentError('Deduction cannot be negative.');
    }
  }

  factory PageAnnotationModel.fromMap(
    Map<String, dynamic> map,
  ) {
    final decoded = jsonDecode(
      map['points_json'] as String,
    ) as List<dynamic>;

    final points = decoded.map((item) {
      return AnnotationPoint.fromMap(
        Map<String, dynamic>.from(item as Map),
      );
    }).toList();

    return PageAnnotationModel(
      id: map['id'] as String,
      pageAttemptId: map['page_attempt_id'] as String,
      tool: PageAnnotationTool.fromDb(
        map['tool'] as String,
      ),
      shape: AnnotationShape.fromDb(
        map['shape'] as String,
      ),
      points: points,
      note: map['note'] as String?,
      deduction: map['deduction'] as int,
      displayOrder: map['display_order'] as int,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'page_attempt_id': pageAttemptId,
      'tool': tool.dbValue,
      'shape': shape.dbValue,
      'points_json': jsonEncode(
        points.map((point) => point.toMap()).toList(),
      ),
      'note': note,
      'deduction': deduction,
      'display_order': displayOrder,
      'created_at': createdAt.toIso8601String(),
    };
  }
}
