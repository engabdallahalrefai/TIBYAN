import 'dart:async';

import 'package:flutter/material.dart';
import 'package:qvp_flutter/qvp_flutter.dart';

import '../data/quran_page_repository.dart';

/// Isolated renderer spike. It does not replace the production Mushaf reader.
class QuranEnginePreviewScreen extends StatefulWidget {
  const QuranEnginePreviewScreen({super.key, this.initialPage = 1});

  final int initialPage;

  @override
  State<QuranEnginePreviewScreen> createState() =>
      _QuranEnginePreviewScreenState();
}

class _QuranEnginePreviewScreenState extends State<QuranEnginePreviewScreen> {
  final QuranPageRepository _repository = QuranPageRepository();
  final QvpViewController _viewController = QvpViewController();
  final TextEditingController _pageNumberController =
      TextEditingController();

  QvpEngine? _engine;
  QvpPage? _page;

  int _currentPage = 1;
  int _lastLoadedBytes = 0;
  int _loadRequest = 0;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _currentPage = widget.initialPage.clamp(1, 604).toInt();
    _pageNumberController.text = '$_currentPage';
    unawaited(_initialize());
  }

  Future<void> _initialize() async {
    try {
      _engine = QvpEngine.open();
      await _loadPage(_currentPage);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = error.toString();
      });
    }
  }

  Future<void> _loadPage(int pageNumber) async {
    if (pageNumber < 1 || pageNumber > 604) return;

    final request = ++_loadRequest;
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final bytes = await _repository.loadPage(pageNumber);
      if (!mounted || request != _loadRequest) return;

      final engine = _engine;
      if (engine == null) {
        throw StateError('Quran Engine is not initialized.');
      }

      final nextPage = engine.loadPage(bytes);
      final previousPage = _page;

      setState(() {
        _page = nextPage;
        _currentPage = pageNumber;
        _lastLoadedBytes = bytes.length;
        _pageNumberController.text = '$pageNumber';
      });

      if (previousPage != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          previousPage.dispose();
        });
      }

      // Prepare exactly one adjacent page. No other pages are downloaded.
      if (pageNumber < 604) {
        unawaited(
          _repository.prefetchPage(pageNumber + 1).catchError((Object error) {
            debugPrint('QVP prefetch failed for page ${pageNumber + 1}: $error');
          }),
        );
      }
    } catch (error) {
      if (!mounted || request != _loadRequest) return;
      setState(() {
        _error = error.toString();
      });
    } finally {
      if (mounted && request == _loadRequest) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  void _submitPageNumber(String value) {
    final pageNumber = int.tryParse(value.trim());
    if (pageNumber == null || pageNumber < 1 || pageNumber > 604) {
      setState(() {
        _error = 'أدخل رقم صفحة بين 1 و604.';
      });
      return;
    }
    unawaited(_loadPage(pageNumber));
  }

  void _handleSwipe(int delta) {
    if (delta == 0) return;
    unawaited(_loadPage(_currentPage + delta));
  }

  @override
  void dispose() {
    _loadRequest++;
    _page?.dispose();
    _engine?.dispose();
    _viewController.dispose();
    _pageNumberController.dispose();
    _repository.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;

    return Scaffold(
      appBar: AppBar(
        title: const Text('معاينة محرك المصحف'),
        actions: [
          IconButton(
            tooltip: 'الصفحة السابقة',
            onPressed: _currentPage > 1 && !_isLoading
                ? () => _loadPage(_currentPage - 1)
                : null,
            icon: const Icon(Icons.chevron_left),
          ),
          SizedBox(
            width: 76,
            child: TextField(
              controller: _pageNumberController,
              textAlign: TextAlign.center,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                isDense: true,
                hintText: 'صفحة',
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 8,
                ),
              ),
              onSubmitted: _submitPageNumber,
            ),
          ),
          IconButton(
            tooltip: 'انتقال',
            onPressed: _isLoading
                ? null
                : () => _submitPageNumber(_pageNumberController.text),
            icon: const Icon(Icons.arrow_forward),
          ),
          IconButton(
            tooltip: 'الصفحة التالية',
            onPressed: _currentPage < 604 && !_isLoading
                ? () => _loadPage(_currentPage + 1)
                : null,
            icon: const Icon(Icons.chevron_right),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            color: const Color(0xFFEAF0EC),
            child: Text(
              'QVP data ${QuranPageRepository.dataVersion} • '
              '$_currentPage / 604 • $_lastLoadedBytes bytes',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFF526F60),
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Stack(
              children: [
                if (page != null)
                  Positioned.fill(
                    child: Container(
                      color: const Color(0xFFF7F6F0),
                      padding: const EdgeInsets.all(8),
                      child: QvpPageView(
                        key: ValueKey(_currentPage),
                        page: page,
                        controller: _viewController,
                        layout: const QvpViewLayout(
                          padTop: 18,
                          padBottom: 18,
                          padSide: 12,
                          lineSpacing: 1,
                          fillHeight: false,
                        ),
                        paper: const Color(0xFFFFFEFA),
                        defaultInk: '#29251f',
                        onSwipe: _handleSwipe,
                      ),
                    ),
                  )
                else
                  const Center(child: CircularProgressIndicator()),
                if (_isLoading && page != null)
                  const Positioned(
                    top: 10,
                    right: 10,
                    child: Card(
                      child: Padding(
                        padding: EdgeInsets.all(8),
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    ),
                  ),
                if (_error != null)
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 12,
                    child: Card(
                      color: const Color(0xFFFFF0ED),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _error!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Color(0xFF9E3328),
                              ),
                            ),
                            const SizedBox(height: 8),
                            OutlinedButton.icon(
                              onPressed: _isLoading
                                  ? null
                                  : () => _loadPage(_currentPage),
                              icon: const Icon(Icons.refresh),
                              label: const Text('إعادة المحاولة'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
