// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_license/src/license_status.dart';
import 'package:crux_license/src/license_tier.dart';
import 'package:meta/meta.dart';

/// Strings that say an educational licence is for non-commercial use: on the
/// status-bar chip ([statusLabel], [statusTooltip]) and in the mark stamped
/// on exports ([exportMark]).
///
/// An educational licence is free and every product reads it offline, so a
/// key could be passed around and nothing on our side would notice. These
/// strings are the deterrent: the holder's own address is on their screen,
/// and work exported under the licence says what it was made with.
///
/// [CruxEduNoticeStrings.forLanguage] gives the suite's wording in English,
/// Simplified Chinese, Japanese and Korean (English otherwise), so the
/// products keep no copies; `cruxEduNoticeStringsOf(context)` in the Flutter
/// barrel picks it for the ambient locale. [CruxEduNoticeStringsEn] is the
/// English set. A product may still supply its own subclass.
@immutable
abstract class CruxEduNoticeStrings {
  /// Const constructor for subclasses.
  const CruxEduNoticeStrings();

  /// The suite's strings for [locale]: a language code (`ja`) or a locale
  /// name or tag whose first subtag is one (`zh_CN`, `zh-Hans-CN`,
  /// `en_US`). Chinese of either script, Japanese and Korean have their own
  /// sets; every other language gets English.
  ///
  /// Takes a string rather than a `Locale` so the headless core stays free
  /// of `dart:ui`.
  factory CruxEduNoticeStrings.forLanguage(String locale) {
    final language = locale.split(RegExp('[-_]')).first.toLowerCase();
    return switch (language) {
      'zh' => _zh,
      'ja' => _ja,
      'ko' => _ko,
      _ => const CruxEduNoticeStringsEn(),
    };
  }

  static const CruxEduNoticeStrings _zh = _CruxEduNoticeStringsTable(
    statusLabel: '非商业用途',
    holder: _zhHolder,
    noHolder: '教育版许可。',
    terms: '仅限非商业性质的教学、学习和研究使用。',
    validUntil: _zhValidUntil,
    joiner: '',
  );

  static const CruxEduNoticeStrings _ja = _CruxEduNoticeStringsTable(
    statusLabel: '非商用利用',
    holder: _jaHolder,
    noHolder: '教育用ライセンス。',
    terms: '非商用の教育・学習・研究目的でのみ使用できます。',
    validUntil: _jaValidUntil,
    joiner: '',
  );

  static const CruxEduNoticeStrings _ko = _CruxEduNoticeStringsTable(
    statusLabel: '비상업적 사용',
    holder: _koHolder,
    noHolder: '교육용 라이선스입니다.',
    terms: '비상업적 교육, 학습 및 연구 목적으로만 사용할 수 있습니다.',
    validUntil: _koValidUntil,
    joiner: ' ',
  );

  /// Text beside the EDU chip in the status bar, e.g. `Non-commercial use`.
  String get statusLabel;

  /// The chip's tooltip and screen-reader label. [email] and [validUntil]
  /// (`yyyy-MM-dd`) are each `null` when the licence does not record them.
  String statusTooltip({String? email, String? validUntil});

  /// The line stamped on an export made under an educational licence, e.g.
  /// `Made with WaveCrux Educational · Non-commercial use only`.
  String exportMark(String productName);
}

/// English [CruxEduNoticeStrings].
class CruxEduNoticeStringsEn extends CruxEduNoticeStrings {
  /// Creates the English string set.
  const CruxEduNoticeStringsEn();

  @override
  String get statusLabel => 'Non-commercial use';

  @override
  String statusTooltip({String? email, String? validUntil}) {
    final whom = email == null
        ? 'Educational license'
        : 'Educational license for $email';
    final until = validUntil == null ? '' : ' Valid until $validUntil.';
    return '$whom. For non-commercial teaching, learning and research '
        'only.$until';
  }

  @override
  String exportMark(String productName) =>
      'Made with $productName Educational · Non-commercial use only';
}

String _zhHolder(String email) => '$email 的教育版许可。';
String _zhValidUntil(String date) => '有效期至 $date。';
String _jaHolder(String email) => '$email の教育用ライセンス。';
String _jaValidUntil(String date) => '有効期限は $date です。';
String _koHolder(String email) => '$email의 교육용 라이선스입니다.';
String _koValidUntil(String date) => '$date까지 유효합니다.';

/// A translated set: the tooltip's sentences joined with [joiner] (nothing
/// after a full-width stop in Chinese and Japanese, a space in Korean).
/// The export mark stays English by design: it identifies the license to
/// whoever later reads the export, whatever language the holder used.
final class _CruxEduNoticeStringsTable extends CruxEduNoticeStrings {
  const _CruxEduNoticeStringsTable({
    required this.statusLabel,
    required this.holder,
    required this.noHolder,
    required this.terms,
    required this.validUntil,
    required this.joiner,
  });

  @override
  final String statusLabel;
  final String Function(String email) holder;
  final String noHolder;
  final String terms;
  final String Function(String date) validUntil;
  final String joiner;

  @override
  String statusTooltip({String? email, String? validUntil}) => [
    if (email == null) noHolder else holder(email),
    terms,
    if (validUntil != null) this.validUntil(validUntil),
  ].join(joiner);

  @override
  String exportMark(String productName) =>
      const CruxEduNoticeStringsEn().exportMark(productName);
}

/// Whether [status] runs on an educational licence, from Keygen or
/// self-issued alike. Grace counts: it keeps the licensed tier.
bool cruxIsEduLicense(CruxLicenseStatus status) =>
    status.tier == LicenseTier.edu;

/// The mark to stamp on an export made under [status], or `null` when the
/// licence is not educational and the export carries no mark.
///
/// For exports a person looks at: images, PDFs, SVGs, printed or HTML
/// reports. Never for data a tool reads back (waveform dumps, netlists, CSV,
/// JSON, SARIF, scripts), where a stray line would break the reader.
String? cruxEduExportMark(
  CruxLicenseStatus status,
  String productName, {
  CruxEduNoticeStrings strings = const CruxEduNoticeStringsEn(),
}) => cruxIsEduLicense(status) ? strings.exportMark(productName) : null;
