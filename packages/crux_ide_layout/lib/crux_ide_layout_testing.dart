// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

/// Widget-test finders for the owned Crux Desktop controls.
///
/// A `CruxButton` with an icon (or a busy one) and a selected `CruxChip` draw
/// their label as one `Text.rich` run with a `WidgetSpan`, so
/// `find.text(label)` and `find.widgetWithText(..., label)` find nothing.
/// [findCruxButton], [findCruxChip], [findCruxIconButton] and
/// [findCruxIconButtonWithIcon] match the control by the label, name or glyph
/// it was built with, and [findCruxButtonWithVariant] by its variant:
///
/// ```dart
/// import 'package:crux_ide_layout/crux_ide_layout_testing.dart';
///
/// await tester.tap(findCruxButton('Export', icon: Icons.download));
/// expect(findCruxChip('Errors'), findsOneWidget);
/// await tester.tap(findCruxIconButton('Close'));
/// ```
///
/// Import it from tests only: it depends on `flutter_test`.
library;

// Imported as well as exported so the library comment's [findCruxButton]
// references resolve (an export alone does not put names in scope).
import 'package:crux_ide_layout/src/testing/crux_control_finders.dart'
    show
        findCruxButton,
        findCruxButtonWithVariant,
        findCruxChip,
        findCruxIconButton,
        findCruxIconButtonWithIcon;

export 'src/testing/crux_control_finders.dart';
