// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_license/src/license_tier.dart';
import 'package:meta/meta.dart';

/// The tier a withheld notice names and badges for an item that needs
/// [requiredTier].
///
/// Enterprise stays Enterprise. Pro, Educational and Open Core all read as
/// Pro: Educational is feature-equivalent to Pro and is never a feature's
/// required tier, and an Open Core item is never withheld, so a caller that
/// passes either has made a mistake that must not reach the screen as a
/// sentence with a tier and a badge that collapsed to nothing. The upgrade
/// dialog's body reads them the same way.
///
/// The badge and the tier name both come from this one function, so they
/// cannot disagree.
LicenseTier cruxWithheldNoticeTier(LicenseTier requiredTier) =>
    switch (requiredTier) {
      LicenseTier.enterprise => LicenseTier.enterprise,
      LicenseTier.pro ||
      LicenseTier.edu ||
      LicenseTier.openCore => LicenseTier.pro,
    };

/// The words a GUI says when the licence left something out: the one shape
/// of "withheld" that every product draws (`CruxWithheldNotice`,
/// `CruxWithheldBanner`).
///
/// They mean what the agent form means (a `licence.withheld` warning: the
/// item needs a tier, it was left out, the rest of the answer stands), and
/// they open with the upgrade dialog's verb, so a product's dialog, locked
/// Settings panel and withheld notice all start with the same clause.
///
/// ## The copy contract
///
/// In English:
///
/// * [item]: `“<feature>” requires <tier> and was left out; the rest stands.`
/// * [list]: `Left out: these require <tier>; the rest stands.`
/// * [dismissLabel]: `Dismiss`.
///
/// `<tier>` is the product-qualified prose name the product's upgrade
/// dialog binding gives (`WaveCrux Pro`), never the badge abbreviation. One
/// sentence each.
///
/// [CruxWithheldNoticeStrings.forLanguage] gives the suite's wording in
/// English, Simplified Chinese, Japanese and Korean (English otherwise), so
/// the products keep no copies; `cruxWithheldNoticeStringsOf(context)` picks
/// it for the ambient locale.
@immutable
abstract class CruxWithheldNoticeStrings {
  /// Const constructor for subclasses.
  const CruxWithheldNoticeStrings();

  /// The suite's strings for [locale]: a language code (`ja`) or a locale
  /// name or tag whose first subtag is one (`zh_CN`, `zh-Hans-CN`,
  /// `en_US`). Chinese, Japanese and Korean have their own sets; every other
  /// language gets English.
  ///
  /// Takes a string rather than a `Locale` so this file stays free of
  /// `dart:ui`.
  factory CruxWithheldNoticeStrings.forLanguage(String locale) {
    final language = locale.split(RegExp('[-_]')).first.toLowerCase();
    return switch (language) {
      'zh' => _zh,
      'ja' => _ja,
      'ko' => _ko,
      _ => const CruxWithheldNoticeStringsEn(),
    };
  }

  static const CruxWithheldNoticeStrings _zh = _CruxWithheldNoticeStringsTable(
    itemOf: _zhItem,
    listOf: _zhList,
    dismissLabel: '忽略',
  );

  static const CruxWithheldNoticeStrings _ja = _CruxWithheldNoticeStringsTable(
    itemOf: _jaItem,
    listOf: _jaList,
    dismissLabel: '閉じる',
  );

  static const CruxWithheldNoticeStrings _ko = _CruxWithheldNoticeStringsTable(
    itemOf: _koItem,
    listOf: _koList,
    dismissLabel: '닫기',
  );

  /// One withheld item: `“$featureName” requires $tierName and was left
  /// out; the rest stands.`
  String item(String featureName, String tierName);

  /// The title over several withheld items, each listed beneath it:
  /// `Left out: these require $tierName; the rest stands.`
  String list(String tierName);

  /// The button that hides a withheld banner for the session.
  String get dismissLabel;
}

/// English [CruxWithheldNoticeStrings].
class CruxWithheldNoticeStringsEn extends CruxWithheldNoticeStrings {
  /// Creates the English string set.
  const CruxWithheldNoticeStringsEn();

  @override
  String item(String featureName, String tierName) =>
      '“$featureName” requires $tierName and was left out; the rest stands.';

  @override
  String list(String tierName) =>
      'Left out: these require $tierName; the rest stands.';

  @override
  String get dismissLabel => 'Dismiss';
}

String _zhItem(String feature, String tier) =>
    '“$feature”需要 $tier，已略去；其余内容不受影响。';
String _zhList(String tier) => '已略去：以下功能需要 $tier；其余内容不受影响。';
String _jaItem(String feature, String tier) =>
    '「$feature」には$tierが必要なため省略しました。その他はそのままです。';
String _jaList(String tier) => '省略: 以下の機能には$tierが必要です。その他はそのままです。';
String _koItem(String feature, String tier) =>
    '“$feature”에는 $tier이(가) 필요하여 제외되었습니다. 나머지는 그대로입니다.';
String _koList(String tier) => '제외됨: 다음 기능에는 $tier이(가) 필요합니다. 나머지는 그대로입니다.';

final class _CruxWithheldNoticeStringsTable extends CruxWithheldNoticeStrings {
  const _CruxWithheldNoticeStringsTable({
    required this.itemOf,
    required this.listOf,
    required this.dismissLabel,
  });

  final String Function(String feature, String tier) itemOf;
  final String Function(String tier) listOf;

  @override
  final String dismissLabel;

  @override
  String item(String featureName, String tierName) =>
      itemOf(featureName, tierName);

  @override
  String list(String tierName) => listOf(tierName);
}
