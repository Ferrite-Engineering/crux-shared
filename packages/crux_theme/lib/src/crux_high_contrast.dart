// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_material/crux_material.dart';

/// The colour scheme of every product's high-contrast theme (the
/// `MaterialApp.highContrastTheme` and `highContrastDarkTheme` slots, used
/// when the operating system's "increase contrast" setting is on).
///
/// It is Material 3's maximum-contrast scheme for [seedColor]
/// (`ColorScheme.fromSeed` at `contrastLevel: 1`), with two borders fixed:
///
/// - `outline`: pure white on dark, pure black on light.
/// - `outlineVariant`: `#CCCCCC` on dark, `#333333` on light.
///
/// Each of those borders keeps more contrast against the surface than the
/// maximum-contrast scheme's own (about 18:1 and 11:1 on dark against about
/// 16:1 and 10:1). So against either way the products built high contrast
/// before (the maximum-contrast scheme alone, or the standard scheme with
/// these borders), text on the surface, the primary fill and both borders
/// keep at least the contrast they had, and every text pair of the scheme is
/// at least 7:1 (WCAG 2.1 success criterion 1.4.6).
///
/// A product keeps its own seed and canvas colours: pass its seed here and
/// lay its surfaces over the result with `copyWith`, as its standard theme
/// does.
ColorScheme cruxHighContrastColorScheme({
  required Color seedColor,
  required Brightness brightness,
}) {
  final isDark = brightness == Brightness.dark;
  return ColorScheme.fromSeed(
    seedColor: seedColor,
    brightness: brightness,
    contrastLevel: 1,
  ).copyWith(
    outline: isDark ? _darkOutline : _lightOutline,
    outlineVariant: isDark ? _darkOutlineVariant : _lightOutlineVariant,
  );
}

const Color _darkOutline = Color(0xFFFFFFFF);
const Color _lightOutline = Color(0xFF000000);
const Color _darkOutlineVariant = Color(0xFFCCCCCC);
const Color _lightOutlineVariant = Color(0xFF333333);
