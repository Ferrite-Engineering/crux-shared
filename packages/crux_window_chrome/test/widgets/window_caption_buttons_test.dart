// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_material/crux_material.dart';
import 'package:crux_window_chrome/src/chrome_window.dart';
import 'package:crux_window_chrome/src/widgets/window_caption_buttons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nativeapi/nativeapi.dart' as native;
import 'package:window_manager/window_manager.dart';

import '../support/fake_window.dart';

void main() {
  group('WindowCaptionButtons', () {
    Widget wrap({Brightness brightness = Brightness.dark}) => MaterialApp(
      theme: ThemeData(brightness: brightness),
      home: const Scaffold(
        body: WindowCaptionButtons(),
      ),
    );

    testWidgets('renders minimize, maximize and close caption buttons', (
      tester,
    ) async {
      await tester.pumpWidget(wrap());
      await tester.pump();
      // Three caption buttons: minimize, maximize (default, not maximized),
      // close. (No window to drive in tests, so the maximized state
      // stays false and the maximize glyph is shown.)
      expect(find.byType(WindowCaptionButton), findsNWidgets(3));
    });

    testWidgets('builds with no window to drive (no exception)', (
      tester,
    ) async {
      await tester.pumpWidget(wrap());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('is exactly WindowCaptionButtons.width wide', (tester) async {
      // The title bar sizes the menu allowance from this constant, so it has
      // to be the real laid-out width, not an estimate.
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Row(
              children: [
                Spacer(),
                WindowCaptionButtons(),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      expect(
        tester.getSize(find.byType(WindowCaptionButtons)).width,
        WindowCaptionButtons.width,
      );
      for (final element in find.byType(WindowCaptionButton).evaluate()) {
        expect(
          tester.getSize(find.byWidget(element.widget)).width,
          WindowCaptionButtons.buttonWidth,
        );
      }
    });

    testWidgets('adapts caption glyph brightness to the theme', (tester) async {
      await tester.pumpWidget(wrap(brightness: Brightness.light));
      await tester.pump();
      final button = tester.widget<WindowCaptionButton>(
        find.byType(WindowCaptionButton).first,
      );
      expect(button.brightness, Brightness.light);
    });

    group('on the chrome window', () {
      late FakeWindow window;

      setUp(() {
        window = FakeWindow();
        debugChromeWindowOverride = () => window;
      });
      tearDown(() => debugChromeWindowOverride = null);

      String? glyph(WidgetTester tester) => tester
          .widgetList<WindowCaptionButton>(find.byType(WindowCaptionButton))
          .elementAt(1)
          .iconName;

      testWidgets('each button calls its window action', (tester) async {
        await tester.pumpWidget(wrap());
        final buttons = find.byType(WindowCaptionButton);
        await tester.tap(buttons.at(0));
        await tester.tap(buttons.at(1));
        // The window system reports the maximize, which swaps the glyph.
        window.emit(const native.WindowMaximizedEvent(windowId: 1));
        await tester.pump();
        await tester.tap(find.byType(WindowCaptionButton).at(1));
        await tester.tap(find.byType(WindowCaptionButton).at(2));
        expect(
          window.calls.where(
            (c) => const [
              'minimize',
              'maximize',
              'unmaximize',
              'close',
            ].contains(c),
          ),
          ['minimize', 'maximize', 'unmaximize', 'close'],
        );
      });

      testWidgets('the middle glyph follows maximized and restored events', (
        tester,
      ) async {
        await tester.pumpWidget(wrap());
        final maximizeGlyph = glyph(tester);

        window
          ..maximized = true
          ..emit(const native.WindowMaximizedEvent(windowId: 1));
        await tester.pump();
        final restoreGlyph = glyph(tester);
        expect(restoreGlyph, isNot(maximizeGlyph));

        window
          ..maximized = false
          ..emit(const native.WindowRestoredEvent(windowId: 1));
        await tester.pump();
        expect(glyph(tester), maximizeGlyph);
      });

      testWidgets('starts with the restore glyph on a maximized window', (
        tester,
      ) async {
        await tester.pumpWidget(wrap());
        final maximizeGlyph = glyph(tester);
        await tester.pumpWidget(const SizedBox.shrink());

        window.maximized = true;
        await tester.pumpWidget(wrap());
        expect(glyph(tester), isNot(maximizeGlyph));
      });

      testWidgets('stops listening when removed', (tester) async {
        await tester.pumpWidget(wrap());
        expect(window.listenerCount, 1);
        await tester.pumpWidget(const SizedBox.shrink());
        expect(window.listenerCount, 0);
      });

      testWidgets('a window system that refuses leaves the buttons working', (
        tester,
      ) async {
        await tester.pumpWidget(wrap());
        window.refuseWith = StateError('refused');
        await tester.tap(find.byType(WindowCaptionButton).at(0));
        await tester.pump();
        expect(tester.takeException(), isNull);
      });
    });
  });
}
