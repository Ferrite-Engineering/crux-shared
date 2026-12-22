// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_material/crux_material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The family of JetBrains Mono as `crux_theme` bundles it, usable as a
/// `TextStyle.fontFamily` in any package of any product: Flutter names a
/// package's font `packages/<package>/<family>`.
///
/// The suite's one face for technical values: signal and net
/// names, values, times, paths, identifiers, code. Prefer
/// [kCruxTechnicalValueStyle] or [cruxTechnicalValueTextStyle], which add the
/// fallbacks; use this where only a family name is taken.
const String kCruxMonoFontFamily = 'packages/crux_theme/JetBrainsMono';

/// The faces tried, in order, for a character JetBrains Mono does not draw
/// (a CJK name in a path, say): each desktop's own monospace face, then
/// whatever the engine maps `monospace` to.
const List<String> kCruxMonoFontFamilyFallback = <String>[
  'Menlo',
  'Consolas',
  'DejaVu Sans Mono',
  'Liberation Mono',
  'monospace',
];

/// The technical-value text style: JetBrains Mono with its fallbacks, and
/// nothing else, so it merges onto any style and keeps that style's size,
/// weight and colour.
///
/// ```dart
/// Text(
///   path,
///   style: theme.textTheme.bodySmall?.merge(kCruxTechnicalValueStyle),
/// );
/// ```
const TextStyle kCruxTechnicalValueStyle = TextStyle(
  fontFamily: kCruxMonoFontFamily,
  fontFamilyFallback: kCruxMonoFontFamilyFallback,
);

/// The technical-value style at the ambient body size: the theme's
/// `bodyMedium` (13 px under `cruxDesktopTheme`) in JetBrains Mono, with
/// [fontSize], [fontWeight] and [color] applied when given.
///
/// For a value in a secondary slot, pass the secondary size, or merge
/// [kCruxTechnicalValueStyle] onto `bodySmall` instead.
TextStyle cruxTechnicalValueTextStyle(
  BuildContext context, {
  double? fontSize,
  FontWeight? fontWeight,
  Color? color,
}) {
  final base = Theme.of(context).textTheme.bodyMedium ?? const TextStyle();
  return base
      .merge(kCruxTechnicalValueStyle)
      .copyWith(fontSize: fontSize, fontWeight: fontWeight, color: color);
}

/// The asset holding the font's license, the SIL Open Font License 1.1.
@visibleForTesting
const String kCruxMonoFontLicenseAsset =
    'packages/crux_theme/assets/fonts/jetbrains_mono/OFL.txt';

bool _licensesRegistered = false;

/// Adds the bundled fonts' license to the app's license page
/// (`showLicensePage`, About ▸ Acknowledgments), as the SIL Open Font
/// License asks of every copy that bundles the font.
///
/// Each product calls it once from `bootstrap()`; a second call adds
/// nothing. [bundle] is for tests.
void cruxRegisterBundledFontLicenses({AssetBundle? bundle}) {
  if (_licensesRegistered) return;
  _licensesRegistered = true;
  LicenseRegistry.addLicense(() async* {
    final text = await (bundle ?? rootBundle).loadString(
      kCruxMonoFontLicenseAsset,
    );
    yield LicenseEntryWithLineBreaks(const <String>['JetBrains Mono'], text);
  });
}

/// Forgets that [cruxRegisterBundledFontLicenses] ran, for a test that
/// resets `LicenseRegistry`.
@visibleForTesting
void debugResetCruxBundledFontLicenses() => _licensesRegistered = false;
