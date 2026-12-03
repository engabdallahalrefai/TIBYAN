import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../data/surah_info.dart';
import '../data/surah_progress_repository.dart';
import '../domain/surah_lifecycle_service.dart';
import '../models/surah_progress_model.dart';
import '../../mushaf/screens/mushaf_screen.dart';

class StudentProfileScreen extends StatefulWidget {
  final String studentId;
  final String studentName;

  const StudentProfileScreen({
    super.key,
    required this.studentId,
    required this.studentName,
  });

  @override
  State<StudentProfileScreen> createState() => _StudentProfileScreenState();
}

class _StudentProfileScreenState extends State<StudentProfileScreen> {
  final SurahProgressRepository _repository = SurahProgressRepository();

  List<SurahProgressModel> _progressRecords = [];

  bool _isLoading = true;
  String? _loadError;

  Map<int, SurahProgressModel> get _progressBySurah {
    return {for (final item in _progressRecords) item.surahNumber: item};
  }

  List<SurahInfo> get _currentSurahs {
    return _surahsForStatus(SurahProgressStatus.inProgress);
  }

  List<SurahInfo> get _readySurahs {
    return _surahsForStatus(SurahProgressStatus.readyForTest);
  }

  List<SurahInfo> get _completedSurahs {
    return _surahsForStatus(SurahProgressStatus.completed);
  }

  List<SurahInfo> get _remainingSurahs {
    final progressByNumber = _progressBySurah;

    return SurahInfo.all.where((surah) {
      final progress = progressByNumber[surah.number];

      return progress == null ||
          progress.status == SurahProgressStatus.remaining;
    }).toList();
  }

  List<SurahInfo> _surahsForStatus(SurahProgressStatus status) {
    final numbers = _progressRecords
        .where((item) => item.status == status)
        .map((item) => item.surahNumber)
        .toList();

    return numbers.map(SurahInfo.byNumber).toList()
      ..sort((a, b) => a.number.compareTo(b.number));
  }

  @override
  void initState() {
    super.initState();
    _loadProgress();
  }

  Future<void> _loadProgress() async {
    if (!mounted) return;

    setState(() {
      _isLoading = true;
      _loadError = null;
    });

    try {
      final result = await _repository.getStudentProgress(widget.studentId);

      if (!mounted) return;

      setState(() {
        _progressRecords = result;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _loadError = error.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _openSurah(
    BuildContext context,
    SurahInfo surah, {
    SurahProgressModel? progress,
  }) async {
    try {
      final lifecycleService = SurahLifecycleService();

      final startedProgress = await lifecycleService.startSurah(
        studentId: widget.studentId,
        surahNumber: surah.number,
      );

      if (!context.mounted) return;

      final savedPage = startedProgress.lastPage ?? progress?.lastPage;

      final initialPage =
          savedPage != null &&
              savedPage >= surah.startPage &&
              savedPage <= surah.endPage
          ? savedPage
          : surah.startPage;

      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => MushafScreen(
            studentId: widget.studentId,
            studentName: widget.studentName,
            surahNumber: surah.number,
            surahName: surah.fullName,
            startPage: surah.startPage,
            endPage: surah.endPage,
            initialPage: initialPage,
          ),
        ),
      );

      if (mounted) {
        await _loadProgress();
      }
    } catch (error) {
      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تعذر فتح السورة: $error'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  String _previousStageActionLabel(SurahProgressStatus status) {
    switch (status) {
      case SurahProgressStatus.remaining:
        return '';

      case SurahProgressStatus.inProgress:
        return 'إرجاع إلى المتبقي';

      case SurahProgressStatus.readyForTest:
        return 'إعادة إلى قيد التسميع';

      case SurahProgressStatus.completed:
        return 'إعادة إلى الجاهز للسبر';
    }
  }

  Future<void> _confirmMoveToPreviousStage(
    BuildContext context,
    SurahInfo surah,
    SurahProgressModel progress,
  ) async {
    if (!context.mounted || progress.status == SurahProgressStatus.remaining) {
      return;
    }

    late String targetStage;
    late String explanation;

    switch (progress.status) {
      case SurahProgressStatus.remaining:
        return;

      case SurahProgressStatus.inProgress:
        targetStage = 'المتبقي';
        explanation =
            'ستعود السورة إلى قائمة المتبقي. ستبقى محاولات التسميع السابقة محفوظة، وعند فتح السورة مجدداً ستبدأ دورة جديدة.';

      case SurahProgressStatus.readyForTest:
        targetStage = 'قيد التسميع';
        explanation =
            'ستبدأ دورة تسميع جديدة بنسبة إنجاز صفر. ستظل محاولات الدورات السابقة ونتائجها محفوظة.';

      case SurahProgressStatus.completed:
        targetStage = 'الجاهز للسبر';
        explanation =
            'ستعود السورة إلى قائمة الجاهز للسبر. ستبقى نتيجة السبر السابقة محفوظة في سجل الاختبارات.';
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('إرجاع السورة إلى المرحلة السابقة'),
          content: Text(
            '${surah.fullName}\n\n$explanation\n\nهل تريد المتابعة؟',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('تأكيد الإرجاع'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !context.mounted) return;

    try {
      await SurahLifecycleService().moveToPreviousStage(
        studentId: widget.studentId,
        surahNumber: surah.number,
      );

      if (!context.mounted) return;

      await _loadProgress();

      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تم إرجاع ${surah.fullName} إلى $targetStage.'),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.primary,
        ),
      );
    } catch (error) {
      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تعذر إرجاع السورة: $error'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: DefaultTabController(
        length: 4,
        child: Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.studentName,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Text(
                  'ملف الطالب',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
            bottom: const TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelColor: AppColors.primary,
              unselectedLabelColor: AppColors.textSecondary,
              indicatorColor: AppColors.secondary,
              indicatorWeight: 3,
              labelStyle: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
              tabs: [
                Tab(text: 'جاري التسميع'),
                Tab(text: 'الجاهز للسبر'),
                Tab(text: 'المنجز'),
                Tab(text: 'المتبقي'),
              ],
            ),
          ),
          body: TabBarView(
            children: [
              _buildCurrentTab(context),
              _buildSurahList(
                context,
                _readySurahs,
                emptyMessage: 'لا توجد سور جاهزة للسبر حالياً',
                icon: Icons.fact_check_outlined,
              ),
              _buildSurahList(
                context,
                _completedSurahs,
                emptyMessage: 'لم يتم إنجاز أي سورة بعد',
                icon: Icons.check_circle_outline_rounded,
              ),
              _buildSurahList(
                context,
                _remainingSurahs,
                emptyMessage: 'لا توجد سور متبقية',
                icon: Icons.menu_book_outlined,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLoadingState() {
    return const Center(
      child: CircularProgressIndicator(color: AppColors.primary),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              size: 48,
              color: AppColors.error,
            ),
            const SizedBox(height: 12),
            const Text(
              'تعذر تحميل تقدم الطالب',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _loadError ?? '',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.textSecondary,
              ),
            ),
            TextButton(
              onPressed: _loadProgress,
              child: const Text('إعادة المحاولة'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCurrentTab(BuildContext context) {
    if (_isLoading) return _buildLoadingState();
    if (_loadError != null) return _buildErrorState();

    if (_currentSurahs.isEmpty) {
      return _buildEmptyState(
        'لا توجد سور قيد التسميع حالياً',
        Icons.menu_book_outlined,
      );
    }

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _loadProgress,
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          const Text(
            'السور قيد التسميع',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'اختر سورة لمتابعة تسميع الطالب',
            style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 18),
          ..._currentSurahs.map((surah) {
            final progress = _progressBySurah[surah.number]!;

            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _buildCurrentSurahCard(context, surah, progress),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildCurrentSurahCard(
    BuildContext context,
    SurahInfo surah,
    SurahProgressModel progress,
  ) {
    final percentage = '${progress.progressPercent.round()}%';

    final progressValue = (progress.progressPercent / 100).clamp(0.0, 1.0);

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _openSurah(context, surah, progress: progress),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.menu_book_rounded,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      surah.fullName,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  Text(
                    percentage,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primary,
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'إجراءات السورة',
                    icon: const Icon(
                      Icons.more_vert_rounded,
                      color: AppColors.textSecondary,
                    ),
                    onSelected: (value) {
                      if (value == 'previous') {
                        _confirmMoveToPreviousStage(context, surah, progress);
                      }
                    },
                    itemBuilder: (menuContext) => [
                      PopupMenuItem<String>(
                        value: 'previous',
                        child: Text(_previousStageActionLabel(progress.status)),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 18),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: LinearProgressIndicator(
                  value: progressValue,
                  minHeight: 8,
                  backgroundColor: AppColors.border,
                  valueColor: const AlwaysStoppedAnimation<Color>(
                    AppColors.primary,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _buildSurahMetadata(surah),
              const SizedBox(height: 8),
              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'نسبة الإنجاز',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  Icon(
                    Icons.chevron_left_rounded,
                    color: AppColors.textSecondary,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSurahList(
    BuildContext context,
    List<SurahInfo> surahs, {
    required String emptyMessage,
    required IconData icon,
  }) {
    if (_isLoading) return _buildLoadingState();
    if (_loadError != null) return _buildErrorState();

    if (surahs.isEmpty) {
      return _buildEmptyState(emptyMessage, icon);
    }

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _loadProgress,
      child: ListView.separated(
        padding: const EdgeInsets.all(18),
        itemCount: surahs.length,
        separatorBuilder: (_, index) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final surah = surahs[index];
          final progress = _progressBySurah[surah.number];

          return Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => _openSurah(context, surah, progress: progress),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 15,
                  vertical: 13,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    Icon(icon, color: AppColors.primary, size: 23),
                    const SizedBox(width: 13),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            surah.fullName,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 5),
                          _buildSurahMetadata(surah, compact: true),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    if (progress != null &&
                        progress.status != SurahProgressStatus.remaining)
                      PopupMenuButton<String>(
                        tooltip: 'إجراءات السورة',
                        icon: const Icon(
                          Icons.more_vert_rounded,
                          color: AppColors.textSecondary,
                        ),
                        onSelected: (value) {
                          if (value == 'previous') {
                            _confirmMoveToPreviousStage(
                              context,
                              surah,
                              progress,
                            );
                          }
                        },
                        itemBuilder: (menuContext) => [
                          PopupMenuItem<String>(
                            value: 'previous',
                            child: Text(
                              _previousStageActionLabel(progress.status),
                            ),
                          ),
                        ],
                      )
                    else
                      const Icon(
                        Icons.chevron_left_rounded,
                        color: AppColors.textSecondary,
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSurahMetadata(SurahInfo surah, {bool compact = false}) {
    final style = TextStyle(
      fontSize: compact ? 10.5 : 11,
      color: AppColors.textSecondary,
      fontWeight: FontWeight.w500,
    );

    return Wrap(
      spacing: compact ? 9 : 12,
      runSpacing: 4,
      children: [
        _metadataItem(
          Icons.format_list_numbered_rounded,
          '${surah.verseCount} آية',
          style,
        ),
        _metadataItem(
          Icons.auto_stories_rounded,
          '${surah.pageCount} صفحة',
          style,
        ),
        _metadataItem(
          Icons.bookmark_border_rounded,
          'ص ${surah.pageRange}',
          style,
        ),
      ],
    );
  }

  Widget _metadataItem(IconData icon, String label, TextStyle style) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: AppColors.textSecondary),
        const SizedBox(width: 3),
        Text(label, style: style),
      ],
    );
  }

  Widget _buildEmptyState(String message, IconData icon) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 50, color: AppColors.textSecondary),
            const SizedBox(height: 14),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
