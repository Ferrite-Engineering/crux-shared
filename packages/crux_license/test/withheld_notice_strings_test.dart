// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

// The words and the tier decision of the one "withheld" shape.
//
// The tier decision maps an item's required tier to the tier the notice names
// and badges. Its oracle is a table derived by hand from the rule (Enterprise
// stays Enterprise; Pro, Educational and Open Core read as Pro, as the
// upgrade dialog's body does), never from the function under test. Mutation
// proof: the same oracle runs against two broken variants and must fail.

import 'package:crux_license/crux_license.dart';
import 'package:flutter_test/flutter_test.dart';

/// Hand-derived: required tier in, the tier the notice names out.
const Map<LicenseTier, LicenseTier> _expectedTier = <LicenseTier, LicenseTier>{
  LicenseTier.openCore: LicenseTier.pro,
  LicenseTier.edu: LicenseTier.pro,
  LicenseTier.pro: LicenseTier.pro,
  LicenseTier.enterprise: LicenseTier.enterprise,
};

/// Every disagreement between [mapping] and the hand-derived table, plus
/// any named tier the feature badge would draw as nothing.
List<String> _tierOracle(LicenseTier Function(LicenseTier) mapping) {
  final failures = <String>[];
  for (final entry in _expectedTier.entries) {
    final named = mapping(entry.key);
    if (named != entry.value) {
      failures.add(
        '${entry.key.name}: named ${named.name}, '
        'expected ${entry.value.name}',
      );
    }
    if (named == LicenseTier.edu || named == LicenseTier.openCore) {
      failures.add('${entry.key.name}: the badge for ${named.name} is empty');
    }
  }
  return failures;
}

/// Broken variant 1: an Enterprise item is said to need only Pro.
LicenseTier _understatesEnterprise(LicenseTier tier) =>
    tier == LicenseTier.enterprise
    ? LicenseTier.pro
    : cruxWithheldNoticeTier(tier);

/// Broken variant 2: the required tier is passed through, so EDU and Open
/// Core reach the badge, which draws nothing for them.
LicenseTier _passesThrough(LicenseTier tier) => tier;

const _languages = <String>['en', 'zh', 'ja', 'ko'];

void main() {
  group('cruxWithheldNoticeTier', () {
    test('matches the hand-derived table', () {
      expect(_tierOracle(cruxWithheldNoticeTier), isEmpty);
    });

    group('mutation proof: the oracle fails against broken variants', () {
      test('Enterprise understated as Pro', () {
        expect(_tierOracle(_understatesEnterprise), hasLength(1));
      });

      test('the required tier passed through', () {
        // openCore and edu each disagree with the table and each draw an
        // empty badge: four failures.
        expect(_tierOracle(_passesThrough), hasLength(4));
      });
    });

    test('the tier name follows the decision, from the dialog binding', () {
      const dialog = _ProductDialogStrings();
      expect(
        cruxWithheldNoticeTierName(LicenseTier.enterprise, dialog),
        'WaveCrux Enterprise',
      );
      for (final tier in <LicenseTier>[
        LicenseTier.pro,
        LicenseTier.edu,
        LicenseTier.openCore,
      ]) {
        expect(cruxWithheldNoticeTierName(tier, dialog), 'WaveCrux Pro');
      }
    });
  });

  group('CruxWithheldNoticeStrings', () {
    test('English says the contract', () {
      const en = CruxWithheldNoticeStringsEn();
      expect(
        en.item('SPI', 'WaveCrux Pro'),
        '“SPI” requires WaveCrux Pro and was left out; the rest stands.',
      );
      expect(
        en.list('LintCrux Pro'),
        'Left out: these require LintCrux Pro; the rest stands.',
      );
      expect(en.dismissLabel, 'Dismiss');
    });

    test('locale names pick their set; anything else is English', () {
      String item(String locale) =>
          CruxWithheldNoticeStrings.forLanguage(locale).item('F', 'T');
      expect(item('zh_CN'), item('zh'));
      expect(item('zh-Hans-CN'), item('zh'));
      expect(item('ja_JP'), item('ja'));
      expect(item('ko-KR'), item('ko'));
      expect(item('en_US'), const CruxWithheldNoticeStringsEn().item('F', 'T'));
      expect(item('de'), const CruxWithheldNoticeStringsEn().item('F', 'T'));
      expect(item('zh'), isNot(item('en')));
      expect(item('ja'), isNot(item('en')));
      expect(item('ko'), isNot(item('en')));
    });

    for (final language in _languages) {
      test('$language carries the feature and the tier, one rule of copy', () {
        final strings = CruxWithheldNoticeStrings.forLanguage(language);
        final item = strings.item('FEATURE', 'TIER');
        final list = strings.list('TIER');
        expect(item, contains('FEATURE'));
        expect(item, contains('TIER'));
        expect(list, contains('TIER'));
        expect(strings.dismissLabel, isNotEmpty);
        for (final text in <String>[item, list, strings.dismissLabel]) {
          expect(text, isNot(contains('—')), reason: 'no em dash: $text');
          expect(text.trim(), text);
        }
        expect(item, matches(RegExp(r'[.。]$')));
        expect(list, matches(RegExp(r'[.。]$')));
      });
    }
  });
}

class _ProductDialogStrings extends CruxUpgradeDialogStrings {
  const _ProductDialogStrings();
  @override
  String get title => 'Upgrade Required';
  @override
  String body(String featureName, String tierName) =>
      '“$featureName” requires $tierName.';
  @override
  String get tierNamePro => 'WaveCrux Pro';
  @override
  String get tierNameEnterprise => 'WaveCrux Enterprise';
  @override
  String get dismissLabel => 'OK';
  @override
  String get seePricingLabel => 'See pricing';
}
