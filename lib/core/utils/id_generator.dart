import 'dart:math';

class IdGenerator {
  IdGenerator._();

  static final Random _random = Random.secure();

  static String generate([String prefix = '']) {
    final timestamp =
        DateTime.now().microsecondsSinceEpoch.toRadixString(16);

    final randomPart = List.generate(
      32,
      (_) => _random.nextInt(16).toRadixString(16),
    ).join();

    final id = '${timestamp}_$randomPart';

    return prefix.isEmpty ? id : '${prefix}_$id';
  }
}
