import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import 'quran_page_manifest.dart';

/// Downloads only the requested QVP page and keeps verified files on device.
///
/// The manifest is small and cached locally. Page files are stored separately,
/// keyed by edition and immutable data release.
class QuranPageRepository {
  QuranPageRepository({
    http.Client? client,
    Future<Directory> Function()? supportDirectoryProvider,
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null,
       _supportDirectoryProvider =
           supportDirectoryProvider ?? getApplicationSupportDirectory;

  static const String editionId = 'hafs-kfgqpc';
  static const String dataVersion = 'v0.6.0';
  static const String _manifestUrl =
      'https://cdn.quran.ws/qvp/v0.6.0/manifest.json';
  static const String _expectedBaseUrl =
      'https://cdn.quran.ws/qvp/v0.6.0/';
  static const Duration _requestTimeout = Duration(seconds: 30);

  final http.Client _client;
  final bool _ownsClient;
  final Future<Directory> Function() _supportDirectoryProvider;

  final Map<int, Future<Uint8List>> _inFlightPages = {};
  Future<Directory>? _dataDirectoryFuture;
  Future<QuranPageManifest>? _manifestFuture;
  bool _disposed = false;

  /// Returns verified bytes for one page, from disk when already cached.
  ///
  /// Concurrent requests for the same page share one future and one transfer.
  Future<Uint8List> loadPage(int pageNumber) {
    _ensureUsable();
    _validatePageNumber(pageNumber);

    final active = _inFlightPages[pageNumber];
    if (active != null) return active;

    late final Future<Uint8List> tracked;
    tracked = _loadPage(pageNumber).whenComplete(() {
      if (identical(_inFlightPages[pageNumber], tracked)) {
        _inFlightPages.remove(pageNumber);
      }
    });
    _inFlightPages[pageNumber] = tracked;
    return tracked;
  }

  /// Low-priority callers can use this for adjacent-page prefetching.
  Future<void> prefetchPage(int pageNumber) async {
    await loadPage(pageNumber);
  }

  Future<Uint8List> _loadPage(int pageNumber) async {
    final directory = await _dataDirectory();
    final manifest = await _getManifest();
    if (manifest.version != dataVersion) {
      throw StateError(
        'Expected Quran data $dataVersion, received ${manifest.version}.',
      );
    }

    final asset = manifest.page(pageNumber);
    final pagesDirectory = Directory(path.join(directory.path, 'pages'));
    await pagesDirectory.create(recursive: true);

    final target = File(path.join(pagesDirectory.path, asset.name));
    if (await target.exists()) {
      final cachedBytes = await target.readAsBytes();
      if (_matchesAsset(cachedBytes, asset)) {
        return cachedBytes;
      }
      await target.delete();
    }

    final uri = manifest.base.resolve(asset.name);
    final response = await _client.get(uri).timeout(_requestTimeout);
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException(
        'Quran page download failed (HTTP ${response.statusCode}).',
        uri: uri,
      );
    }

    final bytes = response.bodyBytes;
    if (!_matchesAsset(bytes, asset)) {
      throw const FormatException(
        'Downloaded Quran page failed size or SHA-256 verification.',
      );
    }

    final temporary = File('${target.path}.part');
    if (await temporary.exists()) {
      await temporary.delete();
    }

    try {
      await temporary.writeAsBytes(bytes, flush: true);
      if (await target.exists()) {
        await target.delete();
      }
      await temporary.rename(target.path);
    } catch (_) {
      if (await temporary.exists()) {
        await temporary.delete();
      }
      rethrow;
    }

    return Uint8List.fromList(bytes);
  }

  bool _matchesAsset(Uint8List bytes, QuranPageAsset asset) {
    if (bytes.length != asset.bytes) return false;
    return sha256.convert(bytes).toString() == asset.sha256;
  }

  Future<QuranPageManifest> _getManifest() async {
    final existing = _manifestFuture;
    if (existing != null) return existing;

    final loading = _loadManifest();
    _manifestFuture = loading;
    try {
      return await loading;
    } catch (_) {
      _manifestFuture = null;
      rethrow;
    }
  }

  Future<QuranPageManifest> _loadManifest() async {
    final directory = await _dataDirectory();
    final cacheFile = File(path.join(directory.path, 'manifest.json'));

    // This release is pinned and immutable. Prefer the local manifest so a
    // cached page never waits for a network timeout when the device is offline.
    if (await cacheFile.exists()) {
      try {
        final cached = QuranPageManifest.decode(
          await cacheFile.readAsString(),
        );
        _validateManifest(cached);
        return cached;
      } catch (_) {
        await cacheFile.delete();
      }
    }

    final response = await _client
        .get(Uri.parse(_manifestUrl))
        .timeout(_requestTimeout);
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException(
        'Quran manifest request failed (HTTP ${response.statusCode}).',
        uri: Uri.parse(_manifestUrl),
      );
    }

    final manifest = QuranPageManifest.decode(response.body);
    _validateManifest(manifest);

    await directory.create(recursive: true);
    await cacheFile.writeAsString(response.body, flush: true);
    return manifest;
  }

  void _validateManifest(QuranPageManifest manifest) {
    if (manifest.version != dataVersion) {
      throw FormatException(
        'Expected Quran data $dataVersion, received ${manifest.version}.',
      );
    }
    if (manifest.base.toString() != _expectedBaseUrl) {
      throw FormatException(
        'Unexpected Quran CDN base URL: ${manifest.base}.',
      );
    }
  }

  Future<Directory> _dataDirectory() {
    return _dataDirectoryFuture ??= _resolveDataDirectory();
  }

  Future<Directory> _resolveDataDirectory() async {
    final support = await _supportDirectoryProvider();
    return Directory(
      path.join(
        support.path,
        'quran_engine',
        editionId,
        dataVersion,
      ),
    );
  }

  void _validatePageNumber(int pageNumber) {
    if (pageNumber < 1 || pageNumber > 604) {
      throw RangeError.range(pageNumber, 1, 604, 'pageNumber');
    }
  }

  void _ensureUsable() {
    if (_disposed) {
      throw StateError('QuranPageRepository has been disposed.');
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    if (_ownsClient) {
      _client.close();
    }
  }
}
