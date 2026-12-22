// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'dart:ui' as ui;

import 'package:crux_a11y/crux_a11y.dart' show CruxFocusRingPainter;
import 'package:crux_license/crux_license.dart';
import 'package:crux_license/src/widgets/license_date_format.dart';
import 'package:crux_material/crux_material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

// Japanese and Chinese sentences have no spaces between them, so a long
// expected value split across two literals is correctly joined without one.
// ignore_for_file: missing_whitespace_between_adjacent_strings

/// The status-bar EDU chip and the export mark: both say an educational
/// licence is for non-commercial use, and both are silent for every other
/// tier.
void main() {
  LicenseGrant grant(
    LicenseTier tier, {
    String? email = 'student@example.edu',
  }) => LicenseGrant(
    issuerId: kEduLicenseIssuerId,
    tier: tier,
    products: CruxProduct.values.toSet(),
    licenseId: 'lic-1',
    email: email,
    expiry: DateTime.utc(2027, 8, 2, 12),
  );

  CruxLicenseStatus status(
    LicenseTier tier, {
    CruxLicenseActivation activation = CruxLicenseActivation.active,
    String? email = 'student@example.edu',
  }) => CruxLicenseStatus(
    activation: activation,
    grant: grant(tier, email: email),
  );

  Widget host(CruxLicenseStatus s, {VoidCallback? onTap}) => ProviderScope(
    overrides: [licenseStatusProvider.overrideWithValue(s)],
    child: MaterialApp(
      home: Scaffold(
        body: Center(child: CruxEduStatusChip(onTap: onTap)),
      ),
    ),
  );

  group('CruxEduStatusChip', () {
    testWidgets('renders nothing at open core', (tester) async {
      await tester.pumpWidget(host(CruxLicenseStatus.openCore));
      expect(find.byType(EditionBadge), findsNothing);
      expect(find.textContaining('Non-commercial'), findsNothing);
    });

    for (final tier in [LicenseTier.pro, LicenseTier.enterprise]) {
      testWidgets('renders nothing at ${tier.name}', (tester) async {
        await tester.pumpWidget(host(status(tier)));
        expect(find.byType(EditionBadge), findsNothing);
        expect(find.textContaining('Non-commercial'), findsNothing);
      });
    }

    testWidgets('renders nothing once an EDU licence has expired', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          status(LicenseTier.edu, activation: CruxLicenseActivation.expired),
        ),
      );
      expect(find.byType(EditionBadge), findsNothing);
    });

    testWidgets('EDU: the chip, non-commercial use and the address', (
      tester,
    ) async {
      await tester.pumpWidget(host(status(LicenseTier.edu)));
      expect(find.text('EDU'), findsOneWidget);
      expect(
        find.text('Non-commercial use · student@example.edu'),
        findsOneWidget,
      );
    });

    testWidgets('EDU in grace still shows the chip', (tester) async {
      await tester.pumpWidget(
        host(status(LicenseTier.edu, activation: CruxLicenseActivation.grace)),
      );
      expect(find.text('EDU'), findsOneWidget);
    });

    testWidgets('EDU with no recorded address: the label alone', (
      tester,
    ) async {
      await tester.pumpWidget(host(status(LicenseTier.edu, email: null)));
      expect(find.text('Non-commercial use'), findsOneWidget);
    });

    testWidgets('the tooltip names the holder, the terms and the end date', (
      tester,
    ) async {
      await tester.pumpWidget(host(status(LicenseTier.edu)));
      final tooltip = tester.widget<Tooltip>(find.byType(Tooltip));
      expect(tooltip.message, contains('student@example.edu'));
      expect(tooltip.message, contains('non-commercial'));
      expect(
        tooltip.message,
        contains(formatLicenseDate(DateTime.utc(2027, 8, 2, 12))),
      );
    });

    testWidgets('screen readers hear the tooltip sentence, once', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(host(status(LicenseTier.edu)));
      expect(
        find.bySemanticsLabel(RegExp('Educational license for student@')),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Educational edition'), findsNothing);
      handle.dispose();
    });

    testWidgets('a click calls onTap', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        host(status(LicenseTier.edu), onTap: () => taps++),
      );
      await tester.tap(find.text('EDU'));
      expect(taps, 1);
    });

    for (final key in [LogicalKeyboardKey.enter, LogicalKeyboardKey.space]) {
      testWidgets('Tab reaches the chip and ${key.debugName} activates it', (
        tester,
      ) async {
        var taps = 0;
        await tester.pumpWidget(
          host(status(LicenseTier.edu), onTap: () => taps++),
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        await tester.sendKeyEvent(key);
        await tester.pump();
        expect(taps, 1);
      });
    }

    // The one keyboard ring every owned control draws (crux_a11y's
    // cruxFocusRingWidth): 1.5 px, and 2.5 px when the platform asks for
    // high contrast; none for a click.
    for (final (highContrast, width) in [(false, 1.5), (true, 2.5)]) {
      testWidgets('Tab draws the ${width}px focus ring '
          '(high contrast: $highContrast)', (tester) async {
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(highContrast: highContrast),
            child: host(status(LicenseTier.edu), onTap: () {}),
          ),
        );
        Iterable<CruxFocusRingPainter> rings() => tester
            .widgetList<CustomPaint>(
              find.descendant(
                of: find.byType(CruxEduStatusChip),
                matching: find.byType(CustomPaint),
              ),
            )
            .map((paint) => paint.foregroundPainter)
            .whereType<CruxFocusRingPainter>();
        expect(rings(), isEmpty, reason: 'no ring before focus');
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        expect(rings().map((ring) => ring.width), [width]);
      });
    }

    testWidgets('a click draws no focus ring', (tester) async {
      await tester.pumpWidget(host(status(LicenseTier.edu), onTap: () {}));
      await tester.tap(find.text('EDU'));
      await tester.pump();
      final painters = tester
          .widgetList<CustomPaint>(
            find.descendant(
              of: find.byType(CruxEduStatusChip),
              matching: find.byType(CustomPaint),
            ),
          )
          .map((paint) => paint.foregroundPainter)
          .whereType<CruxFocusRingPainter>();
      expect(painters, isEmpty);
    });

    testWidgets('without onTap the chip takes no focus', (tester) async {
      await tester.pumpWidget(host(status(LicenseTier.edu)));
      expect(find.byType(FocusableActionDetector), findsNothing);
    });

    testWidgets('keeps its own 8 px inset on each side, start and end', (
      tester,
    ) async {
      for (final direction in TextDirection.values) {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              licenseStatusProvider.overrideWithValue(status(LicenseTier.edu)),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: Center(
                  child: Directionality(
                    textDirection: direction,
                    child: const CruxEduStatusChip(),
                  ),
                ),
              ),
            ),
          ),
        );
        final chip = tester.getRect(find.byType(CruxEduStatusChip));
        final badge = tester.getRect(find.byType(EditionBadge));
        final label = tester.getRect(
          find.text('Non-commercial use · student@example.edu'),
        );
        final content = badge.expandToInclude(label);
        expect(content.left - chip.left, 8, reason: direction.name);
        expect(chip.right - content.right, 8, reason: direction.name);
      }
      expect(
        CruxEduStatusChip.inset,
        const EdgeInsetsDirectional.only(start: 8, end: 8),
      );
    });

    testWidgets('takes no space at all when it shows nothing', (tester) async {
      await tester.pumpWidget(host(status(LicenseTier.pro)));
      expect(tester.getSize(find.byType(CruxEduStatusChip)), Size.zero);
    });

    testWidgets('speaks the ambient locale when given no strings', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            licenseStatusProvider.overrideWithValue(status(LicenseTier.edu)),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Center(
                child: Builder(
                  builder: (context) => Localizations.override(
                    context: context,
                    locale: const Locale('ja'),
                    child: const CruxEduStatusChip(),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.text('非商用利用 · student@example.edu'), findsOneWidget);
      final tooltip = tester.widget<Tooltip>(find.byType(Tooltip));
      expect(
        tooltip.message,
        'student@example.edu の教育用ライセンス。'
        '非商用の教育・学習・研究目的でのみ使用できます。'
        '有効期限は ${formatLicenseDate(DateTime.utc(2027, 8, 2, 12))} です。',
      );
    });

    testWidgets('given strings win over the locale', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            licenseStatusProvider.overrideWithValue(status(LicenseTier.edu)),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Center(
                child: CruxEduStatusChip(
                  strings: CruxEduNoticeStrings.forLanguage('ko'),
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.text('비상업적 사용 · student@example.edu'), findsOneWidget);
    });

    testWidgets('a long address is ellipsized, not overflowed', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          status(
            LicenseTier.edu,
            email: '${'a' * 120}@engineering.example.edu',
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      final label = find.textContaining('Non-commercial use ·');
      expect(tester.getSize(label).width, lessThanOrEqualTo(320));
    });
  });

  group('CruxEduNoticeStrings.forLanguage', () {
    // Expected text: the suite's EDU notice wording and its translations as
    // WaveCrux ships them (its eduNotice* ARB keys in en, zh, zh_CN, ja and
    // ko), sentences joined with a space in English and Korean and with
    // nothing after a full-width stop in Chinese and Japanese.
    const expected = <String, (String, String, String, String)>{
      // label, holder + terms + date, no holder + terms, holder + terms
      'en': (
        'Non-commercial use',
        'Educational license for a@b.edu. For non-commercial teaching, '
            'learning and research only. Valid until 2027-08-02.',
        'Educational license. For non-commercial teaching, learning and '
            'research only.',
        'Educational license for a@b.edu. For non-commercial teaching, '
            'learning and research only.',
      ),
      'zh': (
        '非商业用途',
        'a@b.edu 的教育版许可。仅限非商业性质的教学、学习和研究使用。有效期至 2027-08-02。',
        '教育版许可。仅限非商业性质的教学、学习和研究使用。',
        'a@b.edu 的教育版许可。仅限非商业性质的教学、学习和研究使用。',
      ),
      'ja': (
        '非商用利用',
        'a@b.edu の教育用ライセンス。非商用の教育・学習・研究目的でのみ使用できます。'
            '有効期限は 2027-08-02 です。',
        '教育用ライセンス。非商用の教育・学習・研究目的でのみ使用できます。',
        'a@b.edu の教育用ライセンス。非商用の教育・学習・研究目的でのみ使用できます。',
      ),
      'ko': (
        '비상업적 사용',
        'a@b.edu의 교육용 라이선스입니다. 비상업적 교육, 학습 및 연구 목적으로만 '
            '사용할 수 있습니다. 2027-08-02까지 유효합니다.',
        '교육용 라이선스입니다. 비상업적 교육, 학습 및 연구 목적으로만 사용할 수 '
            '있습니다.',
        'a@b.edu의 교육용 라이선스입니다. 비상업적 교육, 학습 및 연구 목적으로만 '
            '사용할 수 있습니다.',
      ),
    };

    for (final MapEntry(key: code, value: (label, full, bare, noDate))
        in expected.entries) {
      test('$code: label and every tooltip shape', () {
        final s = CruxEduNoticeStrings.forLanguage(code);
        expect(s.statusLabel, label);
        expect(
          s.statusTooltip(email: 'a@b.edu', validUntil: '2027-08-02'),
          full,
        );
        expect(s.statusTooltip(), bare);
        expect(s.statusTooltip(email: 'a@b.edu'), noDate);
        expect(
          s.exportMark('WaveCrux'),
          'Made with WaveCrux Educational · Non-commercial use only',
          reason: 'the export mark is English in every locale',
        );
        for (final line in [label, full, bare, noDate]) {
          expect(line, isNot(contains('—')));
        }
      });
    }

    test('a locale name or tag picks its language; anything else is '
        'English', () {
      String labelFor(String locale) =>
          CruxEduNoticeStrings.forLanguage(locale).statusLabel;
      expect(labelFor('zh_CN'), '非商业用途');
      expect(labelFor('zh-Hant-TW'), '非商业用途');
      expect(labelFor('ZH'), '非商业用途');
      expect(labelFor('ja_JP'), '非商用利用');
      expect(labelFor('ko-KR'), '비상업적 사용');
      expect(labelFor('en_US'), 'Non-commercial use');
      expect(labelFor('fr'), 'Non-commercial use');
      expect(labelFor(''), 'Non-commercial use');
      expect(
        CruxEduNoticeStrings.forLanguage('de'),
        isA<CruxEduNoticeStringsEn>(),
      );
    });
  });

  group('cruxFeatureNameInProse', () {
    test('drops one trailing ellipsis, either spelling, and the space '
        'before it', () {
      expect(cruxFeatureNameInProse('Switch Project…'), 'Switch Project');
      expect(cruxFeatureNameInProse('Switch Project...'), 'Switch Project');
      expect(cruxFeatureNameInProse('Export Report …  '), 'Export Report');
      expect(cruxFeatureNameInProse('Waivers'), 'Waivers');
      expect(cruxFeatureNameInProse('Waivers  '), 'Waivers');
      expect(cruxFeatureNameInProse('Wait… what'), 'Wait… what');
      expect(cruxFeatureNameInProse(''), '');
    });
  });

  group('cruxEduExportMark', () {
    test('null for every tier but EDU', () {
      expect(cruxEduExportMark(CruxLicenseStatus.openCore, 'WaveCrux'), isNull);
      expect(cruxEduExportMark(status(LicenseTier.pro), 'WaveCrux'), isNull);
      expect(
        cruxEduExportMark(status(LicenseTier.enterprise), 'WaveCrux'),
        isNull,
      );
    });

    test('EDU: names the product and the terms, never the address', () {
      final mark = cruxEduExportMark(status(LicenseTier.edu), 'NetCrux');
      expect(mark, 'Made with NetCrux Educational · Non-commercial use only');
      expect(mark, isNot(contains('@')));
    });
  });

  group('paintCruxEduExportMark', () {
    test('paints inside the export without throwing', () {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      paintCruxEduExportMark(
        canvas,
        const Size(800, 400),
        'Made with WaveCrux Educational · Non-commercial use only',
      );
      final picture = recorder.endRecording();
      expect(picture.approximateBytesUsed, greaterThan(0));
      picture.dispose();
    });

    test('a canvas narrower than the mark still paints', () {
      final recorder = ui.PictureRecorder();
      paintCruxEduExportMark(
        Canvas(recorder),
        const Size(40, 20),
        'Made with WaveCrux Educational · Non-commercial use only',
      );
      recorder.endRecording().dispose();
    });
  });
}
