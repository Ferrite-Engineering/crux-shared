// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/widgets.dart';

/// Styling for the `CruxIdeLayout` pane resizers.
///
/// Defaults match the suite-wide resizer convention: a 6dp visible bar,
/// tinted `outlineVariant` at rest and `primary` on hover/focus. Null colors
/// resolve at build time against the active theme: its `splitter` chrome token
/// at rest and its `splitter.hover` token on hover, drag and focus (both read
/// from `CruxChromeColors`), then the ambient `ColorScheme`. That way the
/// default adapts to light/dark and to a theme's own splitter colours without
/// each app passing colors, and an app that passes one opts out of the
/// theme's.
///
/// The visible bar is also the whole hit area. `panes` hit-tests a resizer
/// before the panes on both sides of it, so a hit area wider than the bar
/// would take clicks meant for the content beside every divider; a layout
/// that wants a larger grab target widens [resizerThickness].
@immutable
class CruxIdeLayoutTheme {
  /// Creates a resizer theme. Null colors fall back to the theme's
  /// `splitter` / `splitter.hover` chrome tokens, then to the ambient
  /// `ColorScheme` (`outlineVariant` at rest, `primary` on hover/focus).
  const CruxIdeLayoutTheme({
    this.resizerThickness = 6,
    this.resizerColor,
    this.resizerHoverColor,
    this.resizerFocusedColor,
  });

  /// Thickness of the resizer bar, in logical pixels: what is drawn and,
  /// exactly, what takes a click or a drag.
  final double resizerThickness;

  /// Resizer bar color at rest. Null → the theme's `splitter` token, then
  /// `ColorScheme.outlineVariant`.
  final Color? resizerColor;

  /// Resizer bar color while hovered or dragged. Null → the theme's
  /// `splitter.hover` token, then `ColorScheme.primary`.
  final Color? resizerHoverColor;

  /// Resizer bar color while focused. Null → the theme's `splitter.hover`
  /// token, then `ColorScheme.primary`.
  final Color? resizerFocusedColor;
}
