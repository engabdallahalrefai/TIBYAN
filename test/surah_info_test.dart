import 'package:flutter_test/flutter_test.dart';
import 'package:tibyan/features/student_profile/data/surah_info.dart';

void main() {
  const expectedEndPages = <int>[
    1,
    49,
    76,
    106,
    127,
    150,
    176,
    186,
    207,
    221,
    235,
    248,
    255,
    261,
    267,
    281,
    293,
    304,
    312,
    321,
    331,
    341,
    349,
    359,
    366,
    376,
    385,
    396,
    404,
    410,
    414,
    417,
    427,
    434,
    440,
    445,
    452,
    458,
    467,
    476,
    482,
    489,
    495,
    498,
    502,
    506,
    510,
    515,
    517,
    520,
    523,
    525,
    528,
    531,
    534,
    537,
    541,
    545,
    548,
    551,
    552,
    554,
    555,
    557,
    559,
    561,
    564,
    566,
    568,
    570,
    571,
    573,
    575,
    577,
    578,
    580,
    581,
    583,
    584,
    585,
    586,
    587,
    589,
    589,
    590,
    591,
    592,
    592,
    594,
    594,
    595,
    596,
    596,
    596,
    597,
    597,
    598,
    599,
    599,
    600,
    600,
    600,
    601,
    601,
    601,
    602,
    602,
    602,
    603,
    603,
    603,
    604,
    604,
    604,
  ];

  group('SurahInfo page boundaries', () {
    test('contains exactly 114 surahs', () {
      expect(SurahInfo.all, hasLength(114));
      expect(expectedEndPages, hasLength(114));
    });

    test('all surah end pages match the validated reference data', () {
      final actualEndPages = SurahInfo.all
          .map((surah) => surah.endPage)
          .toList();

      expect(actualEndPages, expectedEndPages);
    });

    test('surah numbering and page ranges are valid', () {
      for (var index = 0; index < SurahInfo.all.length; index++) {
        final surah = SurahInfo.all[index];

        expect(surah.number, index + 1);
        expect(surah.startPage, greaterThanOrEqualTo(1));
        expect(surah.startPage, lessThanOrEqualTo(604));

        expect(
          surah.endPage,
          greaterThanOrEqualTo(surah.startPage),
          reason: 'Invalid end page for surah ${surah.number}',
        );

        expect(surah.endPage, lessThanOrEqualTo(604));

        expect(
          surah.pageCount,
          surah.endPage - surah.startPage + 1,
          reason: 'Incorrect page count for surah ${surah.number}',
        );

        final expectedRange = surah.startPage == surah.endPage
            ? '${surah.startPage}'
            : '${surah.startPage}–${surah.endPage}';

        expect(surah.pageRange, expectedRange);
      }
    });

    test('women surah includes its shared ending page', () {
      final women = SurahInfo.all[3];
      final maidah = SurahInfo.all[4];

      expect(women.startPage, 77);
      expect(women.endPage, 106);
      expect(maidah.startPage, 106);
    });

    test('mutaffifin includes its shared ending page', () {
      final mutaffifin = SurahInfo.all[82];
      final inshiqaq = SurahInfo.all[83];

      expect(mutaffifin.startPage, 587);
      expect(mutaffifin.endPage, 589);
      expect(inshiqaq.startPage, 589);
    });

    test('page lookup identifies exclusive and shared surah segments', () {
      expect(
        SurahInfo.surahsOnPage(514).map((surah) => surah.number),
        [48],
      );
      expect(
        SurahInfo.surahsOnPage(515).map((surah) => surah.number),
        [48, 49],
      );
      expect(
        SurahInfo.surahsOnPage(604).map((surah) => surah.number),
        [112, 113, 114],
      );

      expect(SurahInfo.isSharedPage(514), isFalse);
      expect(SurahInfo.isSharedPage(515), isTrue);
      expect(SurahInfo.isSharedPage(604), isTrue);
    });

    test('shared-page overlap distribution remains consistent', () {
      final sharedPages = [
        for (var page = 1; page <= 604; page++)
          if (SurahInfo.isSharedPage(page)) page,
      ];

      expect(sharedPages, hasLength(51));
      expect(
        sharedPages.where(
          (page) => SurahInfo.surahsOnPage(page).length == 2,
        ),
        hasLength(44),
      );
      expect(
        sharedPages.where(
          (page) => SurahInfo.surahsOnPage(page).length == 3,
        ),
        hasLength(7),
      );
    });

    test('shared-page lookup rejects invalid page numbers', () {
      expect(() => SurahInfo.surahsOnPage(0), throwsRangeError);
      expect(() => SurahInfo.surahsOnPage(605), throwsRangeError);
    });

    test('last three surahs share page 604', () {
      for (final surahNumber in [112, 113, 114]) {
        final surah = SurahInfo.all[surahNumber - 1];

        expect(surah.startPage, 604);
        expect(surah.endPage, 604);
        expect(surah.pageCount, 1);
      }
    });
  });
}
