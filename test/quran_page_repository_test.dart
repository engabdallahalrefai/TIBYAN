import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tibyan/features/mushaf/data/quran_page_repository.dart';

void main() {
  group('QuranPageRepository', () {
    late Directory supportDirectory;
    late Uint8List pageBytes;
    late String manifestBody;

    setUp(() async {
      supportDirectory = await Directory.systemTemp.createTemp(
        'tibyan-quran-cache-test-',
      );
      pageBytes = Uint8List.fromList(utf8.encode('test-qvp-page-data'));
      final digest = sha256.convert(pageBytes).toString();

      manifestBody = jsonEncode({
        'version': QuranPageRepository.dataVersion,
        'base': 'https://cdn.quran.ws/qvp/v0.6.0/',
        'files': [
          {'name': '001.qvp', 'bytes': pageBytes.length, 'sha256': digest},
        ],
      });
    });

    tearDown(() async {
      if (await supportDirectory.exists()) {
        await supportDirectory.delete(recursive: true);
      }
    });

    test('downloads, verifies and caches only the requested page', () async {
      var manifestRequests = 0;
      var pageRequests = 0;

      final client = MockClient((request) async {
        if (request.url.path.endsWith('/manifest.json')) {
          manifestRequests++;
          return http.Response(manifestBody, 200);
        }
        if (request.url.path.endsWith('/001.qvp')) {
          pageRequests++;
          return http.Response.bytes(pageBytes, 200);
        }
        return http.Response('Not found', 404);
      });

      final repository = QuranPageRepository(
        client: client,
        supportDirectoryProvider: () async => supportDirectory,
      );

      try {
        final first = await repository.loadPage(1);
        final second = await repository.loadPage(1);

        expect(first, pageBytes);
        expect(second, pageBytes);
        expect(manifestRequests, 1);
        expect(pageRequests, 1);

        final pageFile = File(
          '${supportDirectory.path}/quran_engine/'
          '${QuranPageRepository.editionId}/'
          '${QuranPageRepository.dataVersion}/pages/001.qvp',
        );
        expect(await pageFile.exists(), isTrue);
      } finally {
        repository.dispose();
        client.close();
      }
    });

    test('opens a verified cached page offline after app restart', () async {
      final firstClient = MockClient((request) async {
        if (request.url.path.endsWith('/manifest.json')) {
          return http.Response(manifestBody, 200);
        }
        if (request.url.path.endsWith('/001.qvp')) {
          return http.Response.bytes(pageBytes, 200);
        }
        return http.Response('Not found', 404);
      });

      final firstRepository = QuranPageRepository(
        client: firstClient,
        supportDirectoryProvider: () async => supportDirectory,
      );

      await firstRepository.loadPage(1);
      firstRepository.dispose();
      firstClient.close();

      var offlineRequests = 0;
      final offlineClient = MockClient((request) async {
        offlineRequests++;
        throw const SocketException('Offline test');
      });

      final offlineRepository = QuranPageRepository(
        client: offlineClient,
        supportDirectoryProvider: () async => supportDirectory,
      );

      try {
        final cached = await offlineRepository.loadPage(1);
        expect(cached, pageBytes);
        expect(offlineRequests, 0);
      } finally {
        offlineRepository.dispose();
        offlineClient.close();
      }
    });

    test(
      'rejects a download whose digest does not match the manifest',
      () async {
        final wrongBytes = Uint8List.fromList(utf8.encode('corrupt-page'));
        final client = MockClient((request) async {
          if (request.url.path.endsWith('/manifest.json')) {
            return http.Response(manifestBody, 200);
          }
          if (request.url.path.endsWith('/001.qvp')) {
            return http.Response.bytes(wrongBytes, 200);
          }
          return http.Response('Not found', 404);
        });

        final repository = QuranPageRepository(
          client: client,
          supportDirectoryProvider: () async => supportDirectory,
        );

        try {
          await expectLater(
            repository.loadPage(1),
            throwsA(isA<FormatException>()),
          );

          final pageFile = File(
            '${supportDirectory.path}/quran_engine/'
            '${QuranPageRepository.editionId}/'
            '${QuranPageRepository.dataVersion}/pages/001.qvp',
          );
          expect(await pageFile.exists(), isFalse);
        } finally {
          repository.dispose();
          client.close();
        }
      },
    );
  });
}
