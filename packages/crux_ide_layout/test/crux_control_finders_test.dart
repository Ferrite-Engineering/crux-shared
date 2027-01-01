// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

// The finders products' tests use for the owned controls. The oracle is
// `find.text`: a CruxButton with an icon and a selected CruxChip draw their
// label as one Text.rich run with a WidgetSpan, so find.text misses them
// (asserted below, so the finders keep a reason to exist), while a plain
// button's label is a Text of its own.

import 'package:crux_ide_layout/crux_ide_layout.dart';
import 'package:crux_ide_layout/crux_ide_layout_testing.dart';
import 'package:crux_material/crux_material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(List<Widget> children) => MaterialApp(
  theme: ThemeData(
    extensions: const <ThemeExtension<dynamic>>[CruxDesktopTokens()],
  ),
  home: Scaffold(
    body: Center(
      child: Wrap(spacing: 8, children: children),
    ),
  ),
);

void main() {
  group('findCruxButton', () {
    testWidgets('finds a button with an icon, which find.text misses', (
      tester,
    ) async {
      var presses = 0;
      await tester.pumpWidget(
        _host(<Widget>[
          CruxButton(
            label: 'Export',
            icon: Icons.upload,
            onPressed: () => presses++,
          ),
        ]),
      );
      expect(find.text('Export'), findsNothing);
      expect(findCruxButton('Export'), findsOneWidget);
      await tester.tap(findCruxButton('Export'));
      expect(presses, 1);
    });

    testWidgets('finds a busy button, which find.text misses', (tester) async {
      await tester.pumpWidget(
        _host(<Widget>[
          CruxButton(
            label: 'Activate',
            busy: true,
            busyLabel: 'Activating',
            onPressed: () {},
          ),
        ]),
      );
      expect(find.text('Activate'), findsNothing);
      expect(findCruxButton('Activate'), findsOneWidget);
    });

    testWidgets('finds a plain button, and no other label', (tester) async {
      await tester.pumpWidget(
        _host(<Widget>[
          CruxButton(label: 'Save', onPressed: () {}),
          CruxButton(
            label: 'Save as',
            variant: CruxButtonVariant.primary,
            onPressed: () {},
          ),
        ]),
      );
      expect(findCruxButton('Save'), findsOneWidget);
      expect(findCruxButton('Sav'), findsNothing);
      expect(
        tester
            .widget<CruxButton>(
              findCruxButtonWithVariant(CruxButtonVariant.primary),
            )
            .label,
        'Save as',
      );
      expect(
        findCruxButtonWithVariant(CruxButtonVariant.destructive),
        findsNothing,
      );
    });

    testWidgets('icon tells two buttons with one label apart', (tester) async {
      var row = 0;
      var dialog = 0;
      await tester.pumpWidget(
        _host(<Widget>[
          CruxButton(
            label: 'Delete',
            icon: Icons.delete_outline,
            onPressed: () => row++,
          ),
          CruxButton(
            label: 'Delete',
            icon: Icons.delete_forever,
            onPressed: () => dialog++,
          ),
        ]),
      );
      expect(findCruxButton('Delete'), findsNWidgets(2));
      await tester.tap(findCruxButton('Delete', icon: Icons.delete_forever));
      expect((row, dialog), (0, 1));
      expect(findCruxButton('Delete', icon: Icons.upload), findsNothing);
    });
  });

  group('findCruxChip', () {
    testWidgets('finds a selected chip, which find.text misses', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(<Widget>[
          CruxChip.selectable(
            label: 'Errors',
            selected: true,
            onSelected: (_) {},
          ),
          CruxChip.selectable(
            label: 'Warnings',
            selected: false,
            onSelected: (_) {},
          ),
        ]),
      );
      expect(find.text('Errors'), findsNothing);
      expect(findCruxChip('Errors'), findsOneWidget);
      expect(findCruxChip('Warnings'), findsOneWidget);
      expect(findCruxChip('Infos'), findsNothing);
    });
  });

  group('findCruxIconButton', () {
    testWidgets('by name, with or without a shown tooltip, and by glyph', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(<Widget>[
          CruxIconButton(
            icon: const Icon(Icons.zoom_in),
            tooltip: 'Zoom in',
            onPressed: () {},
          ),
          CruxIconButton(
            icon: const Icon(Icons.close),
            tooltip: 'Dismiss',
            showTooltip: false,
            onPressed: () {},
          ),
        ]),
      );
      expect(findCruxIconButton('Zoom in'), findsOneWidget);
      expect(findCruxIconButton('Dismiss'), findsOneWidget);
      expect(findCruxIconButton('Zoom'), findsNothing);
      expect(findCruxIconButtonWithIcon(Icons.close), findsOneWidget);
      expect(
        tester.widget<CruxIconButton>(findCruxIconButtonWithIcon(Icons.close)),
        isA<CruxIconButton>().having((b) => b.tooltip, 'tooltip', 'Dismiss'),
      );
      expect(findCruxIconButtonWithIcon(Icons.undo), findsNothing);
    });
  });
}
