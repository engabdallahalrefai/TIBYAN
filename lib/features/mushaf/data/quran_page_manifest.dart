import 'dart:convert';

/// One file entry from the pinned Quran Engine CDN manifest.
class QuranPageAsset {
  const QuranPageAsset({
    required this.name,
    required this.bytes,
    required this.sha256,
  });

  final String name;
  final int bytes;
  final String sha256;

  factory QuranPageAsset.fromJson(Map<String, Object?> json) {
    final name = json['name'];
    final bytes = json['bytes'];
    final digest = json['sha256'];

    if (name is! String || !_isSafeRelativeName(name)) {
      throw const FormatException('Invalid Quran asset file name.');
    }
    if (bytes is! int || bytes <= 0) {
      throw const FormatException('Invalid Quran asset byte length.');
    }
    if (digest is! String || !RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(digest)) {
      throw const FormatException('Invalid Quran asset SHA-256 digest.');
    }

    return QuranPageAsset(
      name: name,
      bytes: bytes,
      sha256: digest.toLowerCase(),
    );
  }

  static bool _isSafeRelativeName(String value) {
    if (value.isEmpty ||
        value.startsWith('/') ||
        value.codeUnits.contains(92) ||
        value.split('/').contains('..')) {
      return false;
    }
    return true;
  }
}

/// Immutable index for one Quran Engine data release.
class QuranPageManifest {
  const QuranPageManifest({
    required this.version,
    required this.base,
    required this.files,
  });

  final String version;
  final Uri base;
  final Map<String, QuranPageAsset> files;

  factory QuranPageManifest.decode(String source) {
    final decoded = jsonDecode(source);
    if (decoded is! Map<String, Object?>) {
      throw const FormatException('Quran manifest root must be an object.');
    }
    return QuranPageManifest.fromJson(decoded);
  }

  factory QuranPageManifest.fromJson(Map<String, Object?> json) {
    final version = json['version'];
    final baseValue = json['base'];
    final rawFiles = json['files'];

    if (version is! String || version.isEmpty) {
      throw const FormatException('Quran manifest has no version.');
    }
    if (baseValue is! String) {
      throw const FormatException('Quran manifest has no base URL.');
    }

    final base = Uri.tryParse(baseValue);
    if (base == null ||
        base.scheme != 'https' ||
        base.host != 'cdn.quran.ws' ||
        !base.path.endsWith('/')) {
      throw const FormatException('Quran manifest base URL is not trusted.');
    }
    if (rawFiles is! List) {
      throw const FormatException('Quran manifest files must be a list.');
    }

    final files = <String, QuranPageAsset>{};
    for (final value in rawFiles) {
      if (value is! Map<String, Object?>) {
        throw const FormatException('Invalid entry in Quran manifest.');
      }
      final asset = QuranPageAsset.fromJson(value);
      if (files.containsKey(asset.name)) {
        throw FormatException('Duplicate Quran asset: ${asset.name}');
      }
      files[asset.name] = asset;
    }

    return QuranPageManifest(
      version: version,
      base: base,
      files: Map.unmodifiable(files),
    );
  }

  QuranPageAsset page(int pageNumber) {
    if (pageNumber < 1 || pageNumber > 604) {
      throw RangeError.range(pageNumber, 1, 604, 'pageNumber');
    }

    final fileName = '${pageNumber.toString().padLeft(3, '0')}.qvp';
    final asset = files[fileName];
    if (asset == null) {
      throw StateError(
        'Page $pageNumber is missing from Quran release $version.',
      );
    }
    return asset;
  }
}
