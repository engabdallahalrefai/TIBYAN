import 'package:flutter_test/flutter_test.dart';
import 'package:tibyan/features/mushaf/data/quran_page_manifest.dart';

void main() {
  const digest = '0123456789abcdef0123456789abcdef'
      '0123456789abcdef0123456789abcdef';

  group('QuranPageManifest', () {
    test('parses the release manifest and resolves a page file', () {
      final manifest = QuranPageManifest.fromJson({
        'version': 'v0.6.0',
        'base': 'https://cdn.quran.ws/qvp/v0.6.0/',
        'files': [
          {
            'name': '001.qvp',
            'bytes': 128,
            'sha256': digest,
          },
          {
            'name': '001.words.json',
            'bytes': 32,
            'sha256': digest,
          },
        ],
      });

      expect(manifest.version, 'v0.6.0');
      expect(manifest.page(1).name, '001.qvp');
      expect(manifest.page(1).bytes, 128);
      expect(manifest.files, hasLength(2));
    });

    test('rejects an untrusted manifest base URL', () {
      expect(
        () => QuranPageManifest.fromJson({
          'version': 'v0.6.0',
          'base': 'https://example.com/qvp/v0.6.0/',
          'files': <Object>[],
        }),
        throwsFormatException,
      );
    });

    test('rejects unsafe file paths', () {
      expect(
        () => QuranPageAsset.fromJson({
          'name': '../001.qvp',
          'bytes': 128,
          'sha256': digest,
        }),
        throwsFormatException,
      );
    });

    test('rejects malformed digests', () {
      expect(
        () => QuranPageAsset.fromJson({
          'name': '001.qvp',
          'bytes': 128,
          'sha256': 'not-a-sha256',
        }),
        throwsFormatException,
      );
    });

    test('rejects invalid page numbers', () {
      final manifest = QuranPageManifest.fromJson({
        'version': 'v0.6.0',
        'base': 'https://cdn.quran.ws/qvp/v0.6.0/',
        'files': [
          {
            'name': '001.qvp',
            'bytes': 128,
            'sha256': digest,
          },
        ],
      });

      expect(() => manifest.page(0), throwsRangeError);
      expect(() => manifest.page(605), throwsRangeError);
    });
  });
}
