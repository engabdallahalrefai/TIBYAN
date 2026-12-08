import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qvp_flutter/qvp_flutter.dart';

import '../data/quran_page_repository.dart';
import '../diagnostics/qvp_geometry_report.dart';

/// Isolated renderer spike. It does not replace the production Mushaf reader.
class QuranEnginePreviewScreen extends StatefulWidget {
  const QuranEnginePreviewScreen({super.key, this.initialPage = 1});

  final int initialPage;

  @override
  State<QuranEnginePreviewScreen> createState() =>
      _QuranEnginePreviewScreenState();
}

class _QuranEnginePreviewScreenState extends State<QuranEnginePreviewScreen> {
  static const QvpViewLayout _pageLayout = QvpViewLayout(
    padTop: 18,
    padBottom: 18,
    padSide: 12,
    lineSpacing: 1,
    fillHeight: false,
  );

  final QuranPageRepository _repository = QuranPageRepository();
  final QvpViewController _viewController = QvpViewController();
  GlobalKey<QvpPageViewState> _pageViewKey = GlobalKey<QvpPageViewState>();
  final TextEditingController _pageNumberController = TextEditingController();

  static const String _ornamentsAsset = 'assets/data/quran/ornaments.qvo';
  static const String _ornamentStyle = 'mushaf-hafs-madinah-mumtaza';

  QvpEngine? _engine;
  QvpOrnaments? _ornaments;
  QvpPage? _page;

  int _currentPage = 1;
  int _lastLoadedBytes = 0;
  int _loadRequest = 0;
  int _geometryRefreshGeneration = 0;
  bool _isLoading = true;
  String? _error;

  List<QvpResolvedWordArea> _hitAreas = const [];
  QvpGeometryReport? _geometryReport;
  Size _lastObservedViewportSize = Size.zero;
  String? _lastTappedWordKey;
  String? _lastTappedWordText;
  String? _lastTappedAyahKey;
  int? _lastTappedWordIndex;
  int? _tapHighlightHandle;
  bool? _lastTapIdentityMatches;
  List<String> _lastSelectedWordKeys = const [];
  String _lastSelectedText = '';
  String? _geometryError;

  bool _showGeometryOverlay = true;
  bool _showHitBounds = true;
  bool _showInkBounds = true;
  bool _showWordIndexes = false;

  @override
  void initState() {
    super.initState();
    _currentPage = widget.initialPage.clamp(1, 604).toInt();
    _pageNumberController.text = '$_currentPage';
    unawaited(_initialize());
  }

  Future<void> _initialize() async {
    try {
      final data = await rootBundle.load(_ornamentsAsset);
      if (!mounted) return;

      final ornamentBytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );

      final engine = QvpEngine.open();
      _engine = engine;

      final ornaments = engine.loadOrnaments(ornamentBytes);
      _ornaments = ornaments;

      final matchingStyles = ornaments
          .styles()
          .where((item) => item.style == _ornamentStyle)
          .toList(growable: false);

      if (matchingStyles.length != 1 || !matchingStyles.single.isComplete) {
        throw StateError(
          'QVP ornaments do not contain a complete style: $_ornamentStyle.',
        );
      }

      debugPrint(
        'QVP ornaments loaded: '
        'style=$_ornamentStyle, '
        'ornaments=${ornaments.count}, '
        'bytes=${ornamentBytes.length}',
      );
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

    final activePage = _page;
    final activeHighlight = _tapHighlightHandle;
    if (activePage != null &&
        !activePage.isDisposed &&
        activeHighlight != null) {
      activePage.removeHighlight(activeHighlight);
    }
    _tapHighlightHandle = null;

    setState(() {
      _isLoading = true;
      _error = null;
      _geometryError = null;
      _geometryReport = null;
      _hitAreas = const [];
      _lastObservedViewportSize = Size.zero;
      _lastTappedWordKey = null;
      _lastTappedWordText = null;
      _lastTappedAyahKey = null;
      _lastTappedWordIndex = null;
      _lastTapIdentityMatches = null;
      _lastSelectedWordKeys = const [];
      _lastSelectedText = '';
    });

    try {
      final bytes = await _repository.loadPage(pageNumber);
      if (!mounted || request != _loadRequest) return;

      final engine = _engine;
      if (engine == null) {
        throw StateError('Quran Engine is not initialized.');
      }

      final nextPage = engine.loadPage(bytes);

      try {
        final ornaments = _ornaments;

        if (ornaments == null) {
          throw StateError('QVP ornaments are not initialized.');
        }

        final dressInfo = nextPage.dress(
          ornaments,
          const QvpDressSpec(style: _ornamentStyle),
        );

        if (dressInfo == null) {
          throw StateError(
            'QVP rejected the ornament style "$_ornamentStyle" '
            'for page $pageNumber.',
          );
        }

        debugPrint(
          'QVP page $pageNumber dressed: '
          'ayah marks=${dressInfo.ayahMarks}, '
          'surah headers=${dressInfo.surahHeaders}, '
          'frame repeats=${dressInfo.frameRepeats}, '
          'draws=${dressInfo.draws}',
        );
      } catch (_) {
        nextPage.dispose();
        rethrow;
      }
      final previousPage = _page;

      setState(() {
        // A new page gets a fresh QVP view state and starts at its printed layout.
        _pageViewKey = GlobalKey<QvpPageViewState>();
        _page = nextPage;
        _currentPage = pageNumber;
        _lastLoadedBytes = bytes.length;
        _pageNumberController.text = '$pageNumber';
      });

      // The GlobalKey keeps the QVP view state stable while it attaches the new page.
      // The old handle is disposed after the frame in which the view switches pages.
      if (previousPage != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          previousPage.dispose();
        });
      }

      _scheduleGeometryRefresh();

      // Prepare exactly one adjacent page. No other pages are downloaded.
      if (pageNumber < 604) {
        unawaited(
          _repository.prefetchPage(pageNumber + 1).catchError((Object error) {
            debugPrint(
              'QVP prefetch failed for page ${pageNumber + 1}: $error',
            );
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

  void _observeViewportSize(Size size) {
    if (size == _lastObservedViewportSize) return;
    _lastObservedViewportSize = size;
    _scheduleGeometryRefresh();
  }

  /// Coalesces geometry refreshes and waits until QvpPageView has completed its layout.
  void _scheduleGeometryRefresh() {
    final generation = ++_geometryRefreshGeneration;
    final request = _loadRequest;
    final expectedPage = _page;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          generation != _geometryRefreshGeneration ||
          request != _loadRequest ||
          expectedPage == null ||
          !identical(_page, expectedPage) ||
          expectedPage.isDisposed) {
        return;
      }
      _refreshGeometry(expectedPage);
    });
  }

  void _refreshGeometry(QvpPage page) {
    if (!mounted || page.isDisposed) return;

    try {
      if (page.currentLayout == null) {
        setState(() {
          _geometryError = 'تخطيط QVP غير جاهز بعد.';
        });
        return;
      }

      final areas = page.hitAreasView();
      final report = QvpGeometryReport.inspect(words: page.words, areas: areas);
      debugPrint(
        '[QVP GEOMETRY] '
        'page=$_currentPage '
        'words=${page.words.length} '
        'areas=${areas.length} '
        'resolved=${report.resolvedAreas.length} '
        'errors=${report.errorCount} '
        'invalidWordIndexes=${report.invalidWordIndexes} '
        'wordIndexMismatches=${report.wordIndexMismatches} '
        'invalidHitBounds=${report.invalidHitBounds} '
        'invalidInkBounds=${report.invalidInkBounds} '
        'inkOutsideHitBounds=${report.inkOutsideHitBounds} '
        'duplicateWordIndexes=${report.duplicateWordIndexes}',
      );

      for (var i = 0; i < areas.length && i < 12; i++) {
        final area = areas[i];
        final validIndex = area.word >= 0 && area.word < page.words.length;
        final word = validIndex ? page.words[area.word] : null;

        debugPrint(
          '[QVP AREA $i] '
          'wordIndex=${area.word} '
          'mappedIndex=${word?.index} '
          'wordKey=${word?.wordKey} '
          'hit=(${area.x0},${area.y0},${area.x1},${area.y1}) '
          'ink=(${area.inkX0},${area.inkY0},'
          '${area.inkX1},${area.inkY1})',
        );
      }

      setState(() {
        _geometryReport = report;
        // Invalid mappings are kept in the report but excluded from the overlay.
        _hitAreas = report.resolvedAreas;
        _geometryError = null;
      });
    } catch (error) {
      setState(() {
        _geometryError = error.toString();
        _geometryReport = null;
        _hitAreas = const [];
      });
    }
  }

  void _handleWordTap(QvpWordInfo word, QvpHit hit) {
    final page = _page;
    if (!mounted || page == null || page.isDisposed) return;

    final target = <int>[word.index];
    final currentHandle = _tapHighlightHandle;

    // Move the existing highlight when possible; otherwise create one.
    if (currentHandle == null || !page.moveHighlight(currentHandle, target)) {
      if (currentHandle != null) {
        page.removeHighlight(currentHandle);
      }

      _tapHighlightHandle = page.highlight(
        target,
        const QvpHighlightStyle(
          mode: 'band',
          band: 0xE9B9A766,
          padX: 1.2,
          padY: 0,
          ms: 140,
        ),
      );
    }

    setState(() {
      _lastTappedWordKey = word.wordKey;
      _lastTappedWordText = word.text;
      _lastTappedAyahKey = word.ayahKey;
      _lastTappedWordIndex = word.index;
      _lastTapIdentityMatches =
          hit.word == word.index && hit.wordKey == word.wordKey;
    });
  }

  void _clearTappedWord() {
    final page = _page;
    final handle = _tapHighlightHandle;

    if (page != null && !page.isDisposed && handle != null) {
      page.removeHighlight(handle);
    }

    _tapHighlightHandle = null;

    if (!mounted) return;
    setState(() {
      _lastTappedWordKey = null;
      _lastTappedWordText = null;
      _lastTappedAyahKey = null;
      _lastTappedWordIndex = null;
      _lastTapIdentityMatches = null;
    });
  }

  void _handleSelectionChanged(List<int> indexes) {
    final page = _page;
    if (page == null || page.isDisposed) return;

    final keys = <String>[];
    for (final index in indexes) {
      if (index < 0 || index >= page.words.length) continue;
      keys.add(page.words[index].wordKey);
    }

    final selectedText = keys.isEmpty
        ? ''
        : page.selectionText('rasmUthmani', true);

    if (!mounted) return;
    setState(() {
      _lastSelectedWordKeys = List.unmodifiable(keys);
      _lastSelectedText = selectedText;
    });
  }
  void _clearWordSelection() {
    _pageViewKey.currentState?.clearSelection();
  }

  void _moveToZoomStep(int requestedStep) {
    final page = _page;
    final viewState = _pageViewKey.currentState;
    final viewport = _viewController.viewport;

    if (page == null ||
        page.isDisposed ||
        viewState == null ||
        viewport.isEmpty) {
      return;
    }

    final spec = _pageLayout.toSpec(viewport.width, viewport.height);
    final maximumStep = page.zoomSteps(spec).length;
    final targetStep = requestedStep.clamp(0, maximumStep).toInt();

    if (targetStep == viewState.zoom.step) {
      if (requestedStep > viewState.zoom.step) {
        _showMessage(
          maximumStep == 0
              ? 'لا توجد مستويات Reflow إضافية لهذه الصفحة.'
              : 'وصلت إلى آخر مستوى Reflow متاح.',
        );
      }
      return;
    }

    viewState.zoomToStep(targetStep);
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  void _resetPrintedLayout() => _moveToZoomStep(0);

  void _increaseReflow() {
    final currentStep = _pageViewKey.currentState?.zoom.step ?? 0;
    _moveToZoomStep(currentStep + 1);
  }

  @override
  void dispose() {
    _loadRequest++;
    _geometryRefreshGeneration++;
    _page?.dispose();
    _ornaments?.dispose();
    _engine?.dispose();
    _viewController.dispose();
    _pageNumberController.dispose();
    _repository.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    final zoomStep = _pageViewKey.currentState?.zoom.step ?? 0;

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
          _buildGeometryToolbar(),
          _buildGeometryStatus(zoomStep),
          Expanded(
            child: Stack(
              children: [
                if (page != null)
                  Positioned.fill(
                    child: Container(
                      color: const Color(0xFFF7F6F0),
                      padding: const EdgeInsets.all(8),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          _observeViewportSize(constraints.biggest);
                          return Stack(
                            fit: StackFit.expand,
                            children: [
                              QvpPageView(
                                key: _pageViewKey,
                                page: page,
                                controller: _viewController,
                                layout: _pageLayout,
                                paper: const Color(0xFFFFFEFA),
                                defaultInk: '#29251f',
                                onSwipe: _handleSwipe,
                                onWordTap: _handleWordTap,
                                onSelectionChanged: _handleSelectionChanged,
                                onZoomChanged: (_) {
                                  _scheduleGeometryRefresh();
                                  if (mounted) setState(() {});
                                },
                              ),
                              if (_showGeometryOverlay &&
                                  (_showHitBounds || _showInkBounds) &&
                                  _hitAreas.isNotEmpty)
                                Positioned.fill(
                                  child: IgnorePointer(
                                    child: CustomPaint(
                                      painter: _QvpGeometryPainter(
                                        areas: _hitAreas,
                                        controller: _viewController,
                                        showHitBounds: _showHitBounds,
                                        showInkBounds: _showInkBounds,
                                        showWordIndexes: _showWordIndexes,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          );
                        },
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
                              style: const TextStyle(color: Color(0xFF9E3328)),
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

  Widget _buildGeometryToolbar() {
    return SizedBox(
      height: 46,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        child: Row(
          children: [
            FilterChip(
              label: const Text('حدود اللمس'),
              selected: _showHitBounds,
              onSelected: (value) => setState(() => _showHitBounds = value),
              visualDensity: VisualDensity.compact,
            ),
            const SizedBox(width: 6),
            FilterChip(
              label: const Text('حدود الحبر'),
              selected: _showInkBounds,
              onSelected: (value) => setState(() => _showInkBounds = value),
              visualDensity: VisualDensity.compact,
            ),
            const SizedBox(width: 6),
            FilterChip(
              label: const Text('أرقام الكلمات'),
              selected: _showWordIndexes,
              onSelected: (value) => setState(() => _showWordIndexes = value),
              visualDensity: VisualDensity.compact,
            ),
            const SizedBox(width: 6),
            FilterChip(
              label: const Text('إظهار الهندسة'),
              selected: _showGeometryOverlay,
              onSelected: (value) =>
                  setState(() => _showGeometryOverlay = value),
              visualDensity: VisualDensity.compact,
            ),
            const SizedBox(width: 6),
            ActionChip(
              avatar: const Icon(Icons.zoom_out_map, size: 16),
              label: const Text('Reflow +'),
              onPressed: _page == null || _isLoading ? null : _increaseReflow,
              visualDensity: VisualDensity.compact,
            ),
            const SizedBox(width: 6),
            ActionChip(
              avatar: const Icon(Icons.fit_screen, size: 16),
              label: const Text('صفحة مطبوعة'),
              onPressed: _page == null || _isLoading
                  ? null
                  : _resetPrintedLayout,
              visualDensity: VisualDensity.compact,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGeometryStatus(int zoomStep) {
    final report = _geometryReport;
    final summary = report == null
        ? 'هندسة الكلمات: قيد القياس'
        : 'المناطق: ${report.totalAreas} • '
              'مطابقة: ${report.resolvedAreas.length} • '
              'أخطاء: ${report.errorCount} • تحذيرات: ${report.warningCount}';

    final tap = _lastTappedWordKey == null
        ? 'انقر كلمة لاختبار هويتها'
        : 'النقرة: $_lastTappedWordKey • '
              '${_lastTapIdentityMatches == true ? 'متطابقة' : 'غير متطابقة'}';

    final selection = _lastSelectedWordKeys.isEmpty
        ? 'التحديد المطوّل: لا يوجد'
        : 'تحديد: ${_lastSelectedWordKeys.length} كلمة '
              '(${_lastSelectedWordKeys.take(3).join(', ')}'
              '${_lastSelectedWordKeys.length > 3 ? '…' : ''})';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
      color: const Color(0xFFF7F6F0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$summary • خطوة التخطيط: $zoomStep',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: report == null || report.isValid
                  ? const Color(0xFF526F60)
                  : const Color(0xFFB54735),
            ),
          ),
          Text(
            _geometryError ?? tap,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 10, color: Color(0xFF526F60)),
          ),
          Text(
            selection,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 10, color: Color(0xFF526F60)),
          ),
          if (_lastSelectedText.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      _lastSelectedText,
                      textDirection: TextDirection.rtl,
                      textAlign: TextAlign.right,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        height: 1.7,
                        color: Color(0xFF29251F),
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _clearWordSelection,
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: Size.zero,
                    ),
                    child: const Text(
                      '\u0645\u0633\u062D \u0627\u0644\u062A\u062D\u062F\u064A\u062F',
                      style: TextStyle(fontSize: 10),
                    ),
                  ),
                ],
              ),
            ),
          if (_lastTappedWordKey != null)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'الكلمة: ${_lastTappedWordText ?? ''} • '
                      'الآية: ${_lastTappedAyahKey ?? ''} • '
                      'فهرس الصفحة: ${_lastTappedWordIndex ?? ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF29251F),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _clearTappedWord,
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: Size.zero,
                    ),
                    child: const Text(
                      'إلغاء التحديد',
                      style: TextStyle(fontSize: 10),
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

/// Paints layout-space QVP hit/ink rectangles using the same camera transform as QvpPageView.
///
/// QvpHitArea values from hitAreasView() are layout viewport pixels. The controller maps
/// layout points into this overlay's widget-local pixels using offset + scale * point.
class _QvpGeometryPainter extends CustomPainter {
  _QvpGeometryPainter({
    required this.areas,
    required this.controller,
    required this.showHitBounds,
    required this.showInkBounds,
    required this.showWordIndexes,
  }) : super(repaint: controller);

  final List<QvpResolvedWordArea> areas;
  final QvpViewController controller;
  final bool showHitBounds;
  final bool showInkBounds;
  final bool showWordIndexes;

  @override
  void paint(Canvas canvas, Size size) {
    if (areas.isEmpty || controller.scale <= 0) return;

    final inverseScale = 1 / controller.scale;
    final hitPaint = Paint()
      ..color = const Color(0xFF168AAD)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2 * inverseScale
      ..isAntiAlias = true;
    final inkFillPaint = Paint()
      ..color = const Color(0x44E76F51)
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    final inkStrokePaint = Paint()
      ..color = const Color(0xFFE76F51)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4 * inverseScale
      ..isAntiAlias = true;

    canvas.save();
    canvas.translate(controller.offsetX, controller.offsetY);
    canvas.scale(controller.scale);

    final labelStride = areas.length < 36 ? 1 : areas.length ~/ 36;
    for (var i = 0; i < areas.length; i++) {
      final resolved = areas[i];
      final area = resolved.area;
      final hitRect = Rect.fromLTRB(area.x0, area.y0, area.x1, area.y1);
      if (showHitBounds) {
        canvas.drawRect(hitRect, hitPaint);
      }
      if (showInkBounds && resolved.hasValidInkBounds) {
        final inkRect = Rect.fromLTRB(
          area.inkX0,
          area.inkY0,
          area.inkX1,
          area.inkY1,
        );
        canvas.drawRect(inkRect, inkFillPaint);
        canvas.drawRect(inkRect, inkStrokePaint);
      }

      if (showWordIndexes && i % labelStride == 0) {
        final label = TextPainter(
          text: TextSpan(
            text: '${area.word}',
            style: TextStyle(
              color: Colors.white,
              fontSize: 10 * inverseScale,
              fontWeight: FontWeight.w700,
              backgroundColor: const Color(0xCC168AAD),
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        label.paint(
          canvas,
          Offset(
            hitRect.center.dx - label.width / 2,
            hitRect.center.dy - label.height / 2,
          ),
        );
      }
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _QvpGeometryPainter oldDelegate) {
    return oldDelegate.areas != areas ||
        oldDelegate.controller != controller ||
        oldDelegate.showHitBounds != showHitBounds ||
        oldDelegate.showInkBounds != showInkBounds ||
        oldDelegate.showWordIndexes != showWordIndexes;
  }
}
