import 'package:flutter/foundation.dart';

/// بيانات السور وفق مصحف المدينة النبوية (604 صفحة، رواية حفص).
/// بيانات الاسم وعدد الآيات وصفحة البداية مستندة إلى مجموعة metadata منشورة،
/// ومشتقة من بيانات المصحف؛ راجع المصدر والترخيص في نهاية الملف.
@immutable
class SurahInfo {
  final int number;
  final String name;
  final int verseCount;
  final int startPage;
  final String revelationPlace;

  const SurahInfo({
    required this.number,
    required this.name,
    required this.verseCount,
    required this.startPage,
    required this.revelationPlace,
  });

  /// نهايات السور وفق صفحات مصحف المدينة (604 صفحة).
  /// فهرس القائمة يساوي رقم السورة ناقص 1.
  static const List<int> _endPagesBySurah = [
    1, 49, 76, 106, 127, 150, 176, 186, 207, 221,
    235, 248, 255, 261, 267, 281, 293, 304, 312, 321,
    331, 341, 349, 359, 366, 376, 385, 396, 404, 410,
    414, 417, 427, 434, 440, 445, 452, 458, 467, 476,
    482, 489, 495, 498, 502, 506, 510, 515, 517, 520,
    523, 525, 528, 531, 534, 537, 541, 545, 548, 551,
    552, 554, 555, 557, 559, 561, 564, 566, 568, 570,
    571, 573, 575, 577, 578, 580, 581, 583, 584, 585,
    586, 587, 589, 589, 590, 591, 592, 592, 594, 594,
    595, 596, 596, 596, 597, 597, 598, 599, 599, 600,
    600, 600, 601, 601, 601, 602, 602, 602, 603, 603,
    603, 604, 604, 604,
  ];

  /// آخر صفحة تحتوي على مقطع تابع لهذه السورة.
  int get endPage => _endPagesBySurah[number - 1];

  int get pageCount => endPage - startPage + 1;
  String get pageRange =>
      startPage == endPage ? '$startPage' : '$startPage–$endPage';
  String get fullName => 'سورة $name';

  static const List<SurahInfo> all = [
    SurahInfo(
      number: 1,
      name: 'الفاتحة',
      verseCount: 7,
      startPage: 1,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 2,
      name: 'البقرة',
      verseCount: 286,
      startPage: 2,
      revelationPlace: 'مدنية',
    ),
    SurahInfo(
      number: 3,
      name: 'آل عمران',
      verseCount: 200,
      startPage: 50,
      revelationPlace: 'مدنية',
    ),
    SurahInfo(
      number: 4,
      name: 'النساء',
      verseCount: 176,
      startPage: 77,
      revelationPlace: 'مدنية',
    ),
    SurahInfo(
      number: 5,
      name: 'المائدة',
      verseCount: 120,
      startPage: 106,
      revelationPlace: 'مدنية',
    ),
    SurahInfo(
      number: 6,
      name: 'الأنعام',
      verseCount: 165,
      startPage: 128,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 7,
      name: 'الأعراف',
      verseCount: 206,
      startPage: 151,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 8,
      name: 'الأنفال',
      verseCount: 75,
      startPage: 177,
      revelationPlace: 'مدنية',
    ),
    SurahInfo(
      number: 9,
      name: 'التوبة',
      verseCount: 129,
      startPage: 187,
      revelationPlace: 'مدنية',
    ),
    SurahInfo(
      number: 10,
      name: 'يونس',
      verseCount: 109,
      startPage: 208,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 11,
      name: 'هود',
      verseCount: 123,
      startPage: 221,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 12,
      name: 'يوسف',
      verseCount: 111,
      startPage: 235,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 13,
      name: 'الرعد',
      verseCount: 43,
      startPage: 249,
      revelationPlace: 'مدنية',
    ),
    SurahInfo(
      number: 14,
      name: 'إبراهيم',
      verseCount: 52,
      startPage: 255,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 15,
      name: 'الحجر',
      verseCount: 99,
      startPage: 262,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 16,
      name: 'النحل',
      verseCount: 128,
      startPage: 267,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 17,
      name: 'الإسراء',
      verseCount: 111,
      startPage: 282,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 18,
      name: 'الكهف',
      verseCount: 110,
      startPage: 293,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 19,
      name: 'مريم',
      verseCount: 98,
      startPage: 305,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 20,
      name: 'طه',
      verseCount: 135,
      startPage: 312,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 21,
      name: 'الأنبياء',
      verseCount: 112,
      startPage: 322,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 22,
      name: 'الحج',
      verseCount: 78,
      startPage: 332,
      revelationPlace: 'مدنية',
    ),
    SurahInfo(
      number: 23,
      name: 'المؤمنون',
      verseCount: 118,
      startPage: 342,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 24,
      name: 'النور',
      verseCount: 64,
      startPage: 350,
      revelationPlace: 'مدنية',
    ),
    SurahInfo(
      number: 25,
      name: 'الفرقان',
      verseCount: 77,
      startPage: 359,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 26,
      name: 'الشعراء',
      verseCount: 227,
      startPage: 367,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 27,
      name: 'النمل',
      verseCount: 93,
      startPage: 377,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 28,
      name: 'القصص',
      verseCount: 88,
      startPage: 385,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 29,
      name: 'العنكبوت',
      verseCount: 69,
      startPage: 396,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 30,
      name: 'الروم',
      verseCount: 60,
      startPage: 404,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 31,
      name: 'لقمان',
      verseCount: 34,
      startPage: 411,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 32,
      name: 'السجدة',
      verseCount: 30,
      startPage: 415,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 33,
      name: 'الأحزاب',
      verseCount: 73,
      startPage: 418,
      revelationPlace: 'مدنية',
    ),
    SurahInfo(
      number: 34,
      name: 'سبأ',
      verseCount: 54,
      startPage: 428,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 35,
      name: 'فاطر',
      verseCount: 45,
      startPage: 434,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 36,
      name: 'يس',
      verseCount: 83,
      startPage: 440,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 37,
      name: 'الصافات',
      verseCount: 182,
      startPage: 446,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 38,
      name: 'ص',
      verseCount: 88,
      startPage: 453,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 39,
      name: 'الزمر',
      verseCount: 75,
      startPage: 458,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 40,
      name: 'غافر',
      verseCount: 85,
      startPage: 467,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 41,
      name: 'فصلت',
      verseCount: 54,
      startPage: 477,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 42,
      name: 'الشورى',
      verseCount: 53,
      startPage: 483,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 43,
      name: 'الزخرف',
      verseCount: 89,
      startPage: 489,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 44,
      name: 'الدخان',
      verseCount: 59,
      startPage: 496,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 45,
      name: 'الجاثية',
      verseCount: 37,
      startPage: 499,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 46,
      name: 'الأحقاف',
      verseCount: 35,
      startPage: 502,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 47,
      name: 'محمد',
      verseCount: 38,
      startPage: 507,
      revelationPlace: 'مدنية',
    ),
    SurahInfo(
      number: 48,
      name: 'الفتح',
      verseCount: 29,
      startPage: 511,
      revelationPlace: 'مدنية',
    ),
    SurahInfo(
      number: 49,
      name: 'الحجرات',
      verseCount: 18,
      startPage: 515,
      revelationPlace: 'مدنية',
    ),
    SurahInfo(
      number: 50,
      name: 'ق',
      verseCount: 45,
      startPage: 518,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 51,
      name: 'الذاريات',
      verseCount: 60,
      startPage: 520,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 52,
      name: 'الطور',
      verseCount: 49,
      startPage: 523,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 53,
      name: 'النجم',
      verseCount: 62,
      startPage: 526,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 54,
      name: 'القمر',
      verseCount: 55,
      startPage: 528,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 55,
      name: 'الرحمن',
      verseCount: 78,
      startPage: 531,
      revelationPlace: 'مدنية',
    ),
    SurahInfo(
      number: 56,
      name: 'الواقعة',
      verseCount: 96,
      startPage: 534,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 57,
      name: 'الحديد',
      verseCount: 29,
      startPage: 537,
      revelationPlace: 'مدنية',
    ),
    SurahInfo(
      number: 58,
      name: 'المجادلة',
      verseCount: 22,
      startPage: 542,
      revelationPlace: 'مدنية',
    ),
    SurahInfo(
      number: 59,
      name: 'الحشر',
      verseCount: 24,
      startPage: 545,
      revelationPlace: 'مدنية',
    ),
    SurahInfo(
      number: 60,
      name: 'الممتحنة',
      verseCount: 13,
      startPage: 549,
      revelationPlace: 'مدنية',
    ),
    SurahInfo(
      number: 61,
      name: 'الصف',
      verseCount: 14,
      startPage: 551,
      revelationPlace: 'مدنية',
    ),
    SurahInfo(
      number: 62,
      name: 'الجمعة',
      verseCount: 11,
      startPage: 553,
      revelationPlace: 'مدنية',
    ),
    SurahInfo(
      number: 63,
      name: 'المنافقون',
      verseCount: 11,
      startPage: 554,
      revelationPlace: 'مدنية',
    ),
    SurahInfo(
      number: 64,
      name: 'التغابن',
      verseCount: 18,
      startPage: 556,
      revelationPlace: 'مدنية',
    ),
    SurahInfo(
      number: 65,
      name: 'الطلاق',
      verseCount: 12,
      startPage: 558,
      revelationPlace: 'مدنية',
    ),
    SurahInfo(
      number: 66,
      name: 'التحريم',
      verseCount: 12,
      startPage: 560,
      revelationPlace: 'مدنية',
    ),
    SurahInfo(
      number: 67,
      name: 'الملك',
      verseCount: 30,
      startPage: 562,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 68,
      name: 'القلم',
      verseCount: 52,
      startPage: 564,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 69,
      name: 'الحاقة',
      verseCount: 52,
      startPage: 566,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 70,
      name: 'المعارج',
      verseCount: 44,
      startPage: 568,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 71,
      name: 'نوح',
      verseCount: 28,
      startPage: 570,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 72,
      name: 'الجن',
      verseCount: 28,
      startPage: 572,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 73,
      name: 'المزمل',
      verseCount: 20,
      startPage: 574,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 74,
      name: 'المدثر',
      verseCount: 56,
      startPage: 575,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 75,
      name: 'القيامة',
      verseCount: 40,
      startPage: 577,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 76,
      name: 'الإنسان',
      verseCount: 31,
      startPage: 578,
      revelationPlace: 'مدنية',
    ),
    SurahInfo(
      number: 77,
      name: 'المرسلات',
      verseCount: 50,
      startPage: 580,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 78,
      name: 'النبأ',
      verseCount: 40,
      startPage: 582,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 79,
      name: 'النازعات',
      verseCount: 46,
      startPage: 583,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 80,
      name: 'عبس',
      verseCount: 42,
      startPage: 585,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 81,
      name: 'التكوير',
      verseCount: 29,
      startPage: 586,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 82,
      name: 'الانفطار',
      verseCount: 19,
      startPage: 587,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 83,
      name: 'المطففين',
      verseCount: 36,
      startPage: 587,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 84,
      name: 'الانشقاق',
      verseCount: 25,
      startPage: 589,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 85,
      name: 'البروج',
      verseCount: 22,
      startPage: 590,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 86,
      name: 'الطارق',
      verseCount: 17,
      startPage: 591,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 87,
      name: 'الأعلى',
      verseCount: 19,
      startPage: 591,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 88,
      name: 'الغاشية',
      verseCount: 26,
      startPage: 592,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 89,
      name: 'الفجر',
      verseCount: 30,
      startPage: 593,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 90,
      name: 'البلد',
      verseCount: 20,
      startPage: 594,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 91,
      name: 'الشمس',
      verseCount: 15,
      startPage: 595,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 92,
      name: 'الليل',
      verseCount: 21,
      startPage: 595,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 93,
      name: 'الضحى',
      verseCount: 11,
      startPage: 596,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 94,
      name: 'الشرح',
      verseCount: 8,
      startPage: 596,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 95,
      name: 'التين',
      verseCount: 8,
      startPage: 597,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 96,
      name: 'العلق',
      verseCount: 19,
      startPage: 597,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 97,
      name: 'القدر',
      verseCount: 5,
      startPage: 598,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 98,
      name: 'البينة',
      verseCount: 8,
      startPage: 598,
      revelationPlace: 'مدنية',
    ),
    SurahInfo(
      number: 99,
      name: 'الزلزلة',
      verseCount: 8,
      startPage: 599,
      revelationPlace: 'مدنية',
    ),
    SurahInfo(
      number: 100,
      name: 'العاديات',
      verseCount: 11,
      startPage: 599,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 101,
      name: 'القارعة',
      verseCount: 11,
      startPage: 600,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 102,
      name: 'التكاثر',
      verseCount: 8,
      startPage: 600,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 103,
      name: 'العصر',
      verseCount: 3,
      startPage: 601,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 104,
      name: 'الهمزة',
      verseCount: 9,
      startPage: 601,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 105,
      name: 'الفيل',
      verseCount: 5,
      startPage: 601,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 106,
      name: 'قريش',
      verseCount: 4,
      startPage: 602,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 107,
      name: 'الماعون',
      verseCount: 7,
      startPage: 602,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 108,
      name: 'الكوثر',
      verseCount: 3,
      startPage: 602,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 109,
      name: 'الكافرون',
      verseCount: 6,
      startPage: 603,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 110,
      name: 'النصر',
      verseCount: 3,
      startPage: 603,
      revelationPlace: 'مدنية',
    ),
    SurahInfo(
      number: 111,
      name: 'المسد',
      verseCount: 5,
      startPage: 603,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 112,
      name: 'الإخلاص',
      verseCount: 4,
      startPage: 604,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 113,
      name: 'الفلق',
      verseCount: 5,
      startPage: 604,
      revelationPlace: 'مكية',
    ),
    SurahInfo(
      number: 114,
      name: 'الناس',
      verseCount: 6,
      startPage: 604,
      revelationPlace: 'مكية',
    ),
  ];

  /// يعيد جميع السور التي يقع لها مقطع على صفحة محددة.
  ///
  /// يفيد ذلك في اكتشاف الصفحات المشتركة دون افتراض أن الصفحة تتبع
  /// سورة واحدة فقط. ترتيب النتائج مطابق لترتيب السور في المصحف.
  static List<SurahInfo> surahsOnPage(int pageNumber) {
    if (pageNumber < 1 || pageNumber > 604) {
      throw RangeError.range(pageNumber, 1, 604, 'pageNumber');
    }

    return all
        .where(
          (surah) =>
              pageNumber >= surah.startPage && pageNumber <= surah.endPage,
        )
        .toList(growable: false);
  }

  /// تكون الصفحة مشتركة عندما تحتوي مقاطع من أكثر من سورة.
  static bool isSharedPage(int pageNumber) {
    return surahsOnPage(pageNumber).length > 1;
  }

  static SurahInfo byNumber(int number) {
    if (number < 1 || number > all.length) {
      throw RangeError.range(number, 1, all.length, 'number');
    }
    return all[number - 1];
  }

  static SurahInfo? findByName(String value) {
    var normalized = value.trim();
    normalized = normalized.replaceFirst(RegExp(r'^سورة\s+'), '').trim();
    for (final surah in all) {
      if (surah.name == normalized || surah.fullName == value.trim()) {
        return surah;
      }
    }
    return null;
  }
}

/// المصدر: https://github.com/ouryhamdalaye/madinah-mushaf-json/blob/main/pages/meta.json
/// ترخيص بيانات المجموعة: CC BY-SA 4.0 (مع مراعاة شروط النسب والمشاركة بالمثل).

