// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_ide_layout/src/crux_button.dart';
import 'package:crux_ide_layout/src/crux_chip.dart';
import 'package:crux_ide_layout/src/crux_icon_button.dart';
import 'package:crux_material/crux_material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The [CruxButton] whose label is [label], and whose icon is [icon] when one
/// is given (a dialog's "Delete" and a row's "Delete" can share a label).
///
/// A button with an icon, or a busy one, draws its glyph and label as one
/// `Text.rich` run with the glyph in a `WidgetSpan`, so `find.text(label)`
/// does not match it. This finds the button by its `label` instead.
Finder findCruxButton(String label, {IconData? icon}) => find.byWidgetPredicate(
  (widget) =>
      widget is CruxButton &&
      widget.label == label &&
      (icon == null || widget.icon == icon),
  description: icon == null
      ? 'CruxButton "$label"'
      : 'CruxButton "$label" with $icon',
);

/// Every [CruxButton] drawn as [variant], for a test that means "the dialog's
/// primary button" whatever its label says.
Finder findCruxButtonWithVariant(CruxButtonVariant variant) =>
    find.byWidgetPredicate(
      (widget) => widget is CruxButton && widget.variant == variant,
      description: 'CruxButton of $variant',
    );

/// The [CruxChip] whose label is [label], of any kind.
///
/// A selected chip draws its check mark and label as one `Text.rich` run, so
/// `find.text(label)` does not match it. This finds the chip by its `label`
/// instead.
Finder findCruxChip(String label) => find.byWidgetPredicate(
  (widget) => widget is CruxChip && widget.label == label,
  description: 'CruxChip "$label"',
);

/// The [CruxIconButton] whose tooltip (its accessible name) is [tooltip],
/// whether or not it shows the tooltip.
Finder findCruxIconButton(String tooltip) => find.byWidgetPredicate(
  (widget) => widget is CruxIconButton && widget.tooltip == tooltip,
  description: 'CruxIconButton "$tooltip"',
);

/// The [CruxIconButton] whose glyph is an [Icon] showing [icon].
Finder findCruxIconButtonWithIcon(IconData icon) => find.byWidgetPredicate(
  (widget) =>
      widget is CruxIconButton &&
      widget.icon is Icon &&
      (widget.icon as Icon).icon == icon,
  description: 'CruxIconButton with $icon',
);
