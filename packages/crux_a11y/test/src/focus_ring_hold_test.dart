// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_a11y/crux_a11y.dart';
import 'package:crux_material/crux_material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// An app that opens on a restored project: no start screen, and a toolbar
/// control that holds focus from the first frame.
Widget _restoredProject() => MaterialApp(
  builder: (context, child) => CruxRoutedContent(child: child),
  home: Scaffold(
    body: Column(
      children: <Widget>[
        TextButton(
          autofocus: true,
          onPressed: () {},
          child: const Text('Open'),
        ),
        TextButton(onPressed: () {}, child: const Text('Save')),
      ],
    ),
  ),
);

void main() {
  group('on desktop', () {
    testWidgets(
      'a restored-project launch shows no ring until Tab',
      (tester) async {
        await tester.pumpWidget(_restoredProject());
        await tester.pump();

        expect(FocusManager.instance.primaryFocus, isNotNull);
        expect(FocusManager.instance.highlightMode, FocusHighlightMode.touch);

        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        expect(
          FocusManager.instance.highlightMode,
          FocusHighlightMode.traditional,
        );
        expect(
          FocusManager.instance.highlightStrategy,
          FocusHighlightStrategy.automatic,
        );
      },
      variant: TargetPlatformVariant.desktop(),
    );

    testWidgets(
      'Shift+Tab and the arrow keys bring the ring at once',
      (tester) async {
        for (final nav in <List<LogicalKeyboardKey>>[
          <LogicalKeyboardKey>[
            LogicalKeyboardKey.shift,
            LogicalKeyboardKey.tab,
          ],
          <LogicalKeyboardKey>[LogicalKeyboardKey.arrowRight],
          <LogicalKeyboardKey>[LogicalKeyboardKey.arrowUp],
        ]) {
          await tester.pumpWidget(const SizedBox());
          await tester.pumpWidget(_restoredProject());
          await tester.pump();
          expect(FocusManager.instance.highlightMode, FocusHighlightMode.touch);

          for (final key in nav) {
            await tester.sendKeyDownEvent(key);
          }
          for (final key in nav.reversed) {
            await tester.sendKeyUpEvent(key);
          }
          await tester.pump();
          expect(
            FocusManager.instance.highlightMode,
            FocusHighlightMode.traditional,
            reason: '$nav',
          );
        }
      },
      variant: TargetPlatformVariant.desktop(),
    );

    testWidgets(
      'a key that is not navigation leaves the ring off',
      (tester) async {
        await tester.pumpWidget(_restoredProject());
        await tester.pump();

        await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
        await tester.pump();
        expect(FocusManager.instance.highlightMode, FocusHighlightMode.touch);
      },
      variant: TargetPlatformVariant.desktop(),
    );

    testWidgets(
      'a click after Tab hides the ring again',
      (tester) async {
        await tester.pumpWidget(_restoredProject());
        await tester.pump();

        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        expect(
          FocusManager.instance.highlightMode,
          FocusHighlightMode.traditional,
        );

        await tester.tap(find.text('Save'));
        await tester.pump();
        expect(FocusManager.instance.highlightMode, FocusHighlightMode.touch);
      },
      variant: TargetPlatformVariant.desktop(),
    );

    testWidgets(
      'a click before any key leaves the ring off',
      (tester) async {
        await tester.pumpWidget(_restoredProject());
        await tester.pump();

        await tester.tap(find.text('Save'));
        await tester.pump();
        expect(FocusManager.instance.highlightMode, FocusHighlightMode.touch);
      },
      variant: TargetPlatformVariant.desktop(),
    );
  });

  testWidgets(
    'off desktop the strategy is left alone',
    (tester) async {
      await tester.pumpWidget(_restoredProject());
      await tester.pump();

      expect(
        FocusManager.instance.highlightStrategy,
        FocusHighlightStrategy.automatic,
      );
    },
    variant: TargetPlatformVariant.mobile(),
  );
}
