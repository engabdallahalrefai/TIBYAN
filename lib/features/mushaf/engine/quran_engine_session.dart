import 'package:flutter/services.dart';
import 'package:qvp_flutter/qvp_flutter.dart';

import '../data/quran_page_repository.dart';

/// Owns the QVP engine, ornament set, repository and all loaded pages
/// for one active Mushaf reading session.
///
/// Pages returned by [loadPage] remain owned by this session.
/// Consumers must call [releasePage] when they no longer need a page.
class QuranEngineSession {
  QuranEngineSession({QuranPageRepository? repository})
    : _repository = repository ?? QuranPageRepository();

  static const int firstPage = 1;
  static const int lastPage = 604;

  static const String ornamentsAsset = 'assets/data/quran/ornaments.qvo';

  static const String ornamentStyle = 'mushaf-hafs-madinah-mumtaza';

  final QuranPageRepository _repository;
  final Set<QvpPage> _ownedPages = <QvpPage>{};

  QvpEngine? _engine;
  QvpOrnaments? _ornaments;
  Future<void>? _initialization;

  bool _disposed = false;

  bool get isInitialized => _engine != null && _ornaments != null;

  bool get isDisposed => _disposed;

  /// Initializes the engine and ornaments once per session.
  Future<void> initialize() {
    _ensureNotDisposed();
    return _initialization ??= _initialize();
  }

  Future<void> _initialize() async {
    final data = await rootBundle.load(ornamentsAsset);
    _ensureNotDisposed();

    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );

    final engine = QvpEngine.open();
    QvpOrnaments? loadedOrnaments;

    try {
      loadedOrnaments = engine.loadOrnaments(bytes);

      final matchingStyles = loadedOrnaments
          .styles()
          .where((item) => item.style == ornamentStyle)
          .toList(growable: false);

      if (matchingStyles.length != 1 || !matchingStyles.single.isComplete) {
        throw StateError(
          'QVP ornaments do not contain a complete style: '
          '$ornamentStyle.',
        );
      }

      _engine = engine;
      _ornaments = loadedOrnaments;
    } catch (_) {
      loadedOrnaments?.dispose();
      engine.dispose();
      rethrow;
    }
  }

  /// Loads and dresses one Mushaf page.
  ///
  /// The returned page is tracked by this session and must eventually be
  /// released with [releasePage], or it will be released by [dispose].
  Future<QvpPage> loadPage(int pageNumber) async {
    if (pageNumber < firstPage || pageNumber > lastPage) {
      throw RangeError.range(pageNumber, firstPage, lastPage, 'pageNumber');
    }

    await initialize();
    _ensureNotDisposed();

    final bytes = await _repository.loadPage(pageNumber);
    _ensureNotDisposed();

    final engine = _engine;
    final ornaments = _ornaments;

    if (engine == null || ornaments == null) {
      throw StateError('Quran Engine session is not initialized.');
    }

    final page = engine.loadPage(bytes);

    try {
      if (page.page != pageNumber) {
        throw StateError(
          'Loaded page ${page.page} instead of requested page $pageNumber.',
        );
      }

      final dressInfo = page.dress(
        ornaments,
        const QvpDressSpec(style: ornamentStyle),
      );

      if (dressInfo == null) {
        throw StateError(
          'QVP rejected ornament style "$ornamentStyle" '
          'for page $pageNumber.',
        );
      }

      _ownedPages.add(page);
      return page;
    } catch (_) {
      page.dispose();
      rethrow;
    }
  }

  /// Prefetches a page without creating a QvpPage instance.
  Future<void> prefetchPage(int pageNumber) async {
    if (pageNumber < firstPage || pageNumber > lastPage) return;

    _ensureNotDisposed();
    await _repository.prefetchPage(pageNumber);
    _ensureNotDisposed();
  }

  /// Releases a page previously returned by [loadPage].
  ///
  /// Releasing the same page more than once is safe.
  void releasePage(QvpPage page) {
    if (_ownedPages.remove(page)) {
      page.dispose();
    }
  }

  void _ensureNotDisposed() {
    if (_disposed) {
      throw StateError('QuranEngineSession has been disposed.');
    }
  }

  /// Releases all pages before releasing ornaments and the engine.
  void dispose() {
    if (_disposed) return;
    _disposed = true;

    for (final page in _ownedPages.toList(growable: false)) {
      page.dispose();
    }
    _ownedPages.clear();

    _repository.dispose();
    _ornaments?.dispose();
    _engine?.dispose();

    _ornaments = null;
    _engine = null;
  }
}
