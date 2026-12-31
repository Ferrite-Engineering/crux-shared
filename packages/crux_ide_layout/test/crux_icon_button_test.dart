// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

// Expected colours come from the Crux Desktop spec's icon-button row,
// written out here from the ColorScheme roles: a transparent face and an
// `onSurfaceVariant` glyph at rest; `onSurface` at 8 % and an `onSurface`
// glyph on hover; `onSurface` at 12 % on press; the secondary container as
// the face of a toggled-on button; a disabled glyph at 38 %.

import 'package:crux_a11y/crux_a11y.dart';
import 'package:crux_a11y/crux_a11y_testing.dart';
import 'package:crux_ide_layout/crux_ide_layout.dart';
import 'package:crux_material/crux_material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

ThemeData _theme(Brightness brightness) => ThemeData(
  colorScheme: ColorScheme.fromSeed(
    seedColor: const Color(0xFF5C6BC0),
    brightness: brightness,
  ),
  extensions: const <ThemeExtension<dynamic>>[CruxDesktopTokens()],
);

Widget _host({
  required Widget child,
  Brightness brightness = Brightness.dark,
}) => MaterialApp(
  theme: _theme(brightness),
  home: Scaffold(
    body: Center(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          TextButton(onPressed: () {}, child: const Text('Before')),
          const SizedBox(width: 8),
          child,
          const SizedBox(width: 8),
          TextButton(onPressed: () {}, child: const Text('After')),
        ],
      ),
    ),
  ),
);

Finder get _button => find.byType(CruxIconButton);

// Under the ring, not the button: the tooltip's overlay, once shown, is a
// descendant of the button too.
Container _box(WidgetTester tester) => tester.widget<Container>(
  find.descendant(
    of: find.byType(CruxFocusRing),
    matching: find.byType(Container),
  ),
);

Color _face(WidgetTester tester) =>
    (_box(tester).decoration! as BoxDecoration).color!;

IconThemeData _glyph(WidgetTester tester) =>
    IconTheme.of(tester.element(find.byType(Icon)));

CruxFocusRing _ring(WidgetTester tester) => tester.widget<CruxFocusRing>(
  find.descendant(of: _button, matching: find.byType(CruxFocusRing)),
);

ColorScheme _scheme(WidgetTester tester) =>
    Theme.of(tester.element(_button)).colorScheme;

void _traditionalHighlights() {
  FocusManager.instance.highlightStrategy =
      FocusHighlightStrategy.alwaysTraditional;
  addTearDown(
    () => FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.automatic,
  );
}

enum _State { rest, hover, pressed, focused, disabled }

Future<Future<void> Function()> _drive(
  WidgetTester tester,
  _State state,
) async {
  switch (state) {
    case _State.rest:
    case _State.disabled:
      return () async {};
    case _State.hover:
      _traditionalHighlights();
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(_button));
      await tester.pump();
      return mouse.removePointer;
    case _State.pressed:
      final touch = await tester.startGesture(tester.getCenter(_button));
      // The tooltip's long press shares the arena, so the tap down lands
      // after the press timeout.
      await tester.pump(kPressTimeout + const Duration(milliseconds: 10));
      return () async {
        await touch.up();
        await tester.pumpAndSettle();
      };
    case _State.focused:
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      return () async {};
  }
}

Color _over(double alpha, Color overlay, Color base) =>
    Color.alphaBlend(overlay.withValues(alpha: alpha), base);

({Color face, Color glyph}) _expected(
  ColorScheme s,
  _State state, {
  required bool toggled,
}) {
  const clear = Color(0x00000000);
  final base = toggled ? s.secondaryContainer : clear;
  final rest = toggled ? s.onSecondaryContainer : s.onSurfaceVariant;
  final lifted = toggled ? s.onSecondaryContainer : s.onSurface;
  return switch (state) {
    _State.rest || _State.focused => (face: base, glyph: rest),
    _State.hover => (face: _over(0.08, s.onSurface, base), glyph: lifted),
    _State.pressed => (face: _over(0.12, s.onSurface, base), glyph: lifted),
    _State.disabled => (
      face: toggled ? base.withValues(alpha: base.a * 0.5) : clear,
      glyph: s.onSurface.withValues(alpha: 0.38),
    ),
  };
}

void main() {
  group('looks: every state, brightness and contrast, on and off', () {
    for (final brightness in Brightness.values) {
      for (final highContrast in <bool>[false, true]) {
        for (final toggled in <bool>[false, true]) {
          for (final state in _State.values) {
            final name =
                '${brightness.name}${highContrast ? ', high contrast' : ''}, '
                '${toggled ? 'on' : 'off'}, ${state.name}';
            testWidgets(name, (tester) async {
              if (highContrast) {
                tester.platformDispatcher.accessibilityFeaturesTestValue =
                    const FakeAccessibilityFeatures(highContrast: true);
                addTearDown(
                  tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
                );
              }
              await tester.pumpWidget(
                _host(
                  brightness: brightness,
                  child: CruxIconButton(
                    icon: const Icon(Icons.sensors),
                    tooltip: 'Cross-probe',
                    toggled: toggled,
                    onPressed: state == _State.disabled ? null : () {},
                  ),
                ),
              );
              final end = await _drive(tester, state);
              final want = _expected(
                _scheme(tester),
                state,
                toggled: toggled,
              );
              expect(_face(tester), want.face, reason: 'face');
              expect(_glyph(tester).color, want.glyph, reason: 'glyph');
              expect(_ring(tester).focused, state == _State.focused);
              await end();
            });
          }
        }
      }
    }
  });

  group('size', () {
    testWidgets('28 x 28 with an 18 px glyph by default', (tester) async {
      await tester.pumpWidget(
        _host(
          child: CruxIconButton(
            icon: const Icon(Icons.add),
            tooltip: 'Add',
            onPressed: () {},
          ),
        ),
      );
      expect(tester.getSize(find.byType(Container)), const Size(28, 28));
      expect(_glyph(tester).size, 18);
      expect(tester.getSize(find.byType(Icon)), const Size(18, 18));
    });

    testWidgets('size and iconSize override the defaults', (tester) async {
      await tester.pumpWidget(
        _host(
          child: CruxIconButton(
            icon: const Icon(Icons.add),
            tooltip: 'Add',
            size: 36,
            iconSize: 24,
            onPressed: () {},
          ),
        ),
      );
      expect(tester.getSize(find.byType(Container)), const Size(36, 36));
      expect(tester.getSize(find.byType(Icon)), const Size(24, 24));
    });

    testWidgets('an explicit glyph colour holds at rest and on hover', (
      tester,
    ) async {
      const tint = Color(0xFFB0127C);
      await tester.pumpWidget(
        _host(
          child: CruxIconButton(
            icon: const Icon(Icons.add),
            tooltip: 'Add',
            color: tint,
            onPressed: () {},
          ),
        ),
      );
      expect(_glyph(tester).color, tint);
      final end = await _drive(tester, _State.hover);
      expect(_glyph(tester).color, tint);
      await end();
    });
  });

  group('tooltip', () {
    testWidgets('shows on hover', (tester) async {
      _traditionalHighlights();
      await tester.pumpWidget(
        _host(
          child: CruxIconButton(
            icon: const Icon(Icons.add),
            tooltip: 'Add marker',
            onPressed: () {},
          ),
        ),
      );
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(_button));
      await tester.pumpAndSettle();
      expect(find.text('Add marker'), findsOneWidget);
    });

    testWidgets('a long press shows it, unless it is hover-only', (
      tester,
    ) async {
      Future<void> pump({required bool hoverOnly}) => tester.pumpWidget(
        _host(
          child: CruxIconButton(
            key: UniqueKey(),
            icon: const Icon(Icons.add),
            tooltip: 'Add marker',
            tooltipOnHoverOnly: hoverOnly,
            onPressed: () {},
          ),
        ),
      );
      await pump(hoverOnly: false);
      await tester.longPress(_button);
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Add marker'), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 2));

      await pump(hoverOnly: true);
      await tester.pumpAndSettle();
      await tester.longPress(_button);
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Add marker'), findsNothing);
    });
  });

  group('without a tooltip', () {
    // A strip that renders above the app's Navigator (in
    // `MaterialApp.builder`) has no Overlay above it, and a Tooltip needs
    // one: before showTooltip, the button threw "No Overlay widget found".
    Widget aboveTheNavigator(Widget child) => Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: const MediaQueryData(),
        child: Theme(
          data: _theme(Brightness.dark),
          child: Material(child: Center(child: child)),
        ),
      ),
    );

    testWidgets('builds and presses with no Overlay above it', (tester) async {
      var presses = 0;
      await tester.pumpWidget(
        aboveTheNavigator(
          CruxIconButton(
            icon: const Icon(Icons.close),
            tooltip: 'Dismiss',
            showTooltip: false,
            onPressed: () => presses++,
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(Overlay), findsNothing);
      expect(find.byType(Tooltip), findsNothing);
      await tester.tap(_button);
      expect(presses, 1);
    });

    testWidgets('the tooltip text stays its one accessible name', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        aboveTheNavigator(
          CruxIconButton(
            icon: const Icon(Icons.close),
            tooltip: 'Dismiss',
            showTooltip: false,
            onPressed: () {},
          ),
        ),
      );
      final node = tester.getSemantics(find.byType(CruxPressable));
      expect(
        node,
        matchesSemantics(
          label: 'Dismiss',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          isFocusable: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );
      expect(node.childrenCount, 0);
      expect(find.bySemanticsLabel('Dismiss'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('hovering shows nothing', (tester) async {
      _traditionalHighlights();
      await tester.pumpWidget(
        _host(
          child: CruxIconButton(
            icon: const Icon(Icons.close),
            tooltip: 'Dismiss',
            showTooltip: false,
            onPressed: () {},
          ),
        ),
      );
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(_button));
      await tester.pumpAndSettle();
      expect(find.text('Dismiss'), findsNothing);
    });

    testWidgets('a tooltip button still needs its Overlay', (tester) async {
      // The default stays a Tooltip: the oracle that the test above runs
      // without one.
      await tester.pumpWidget(
        aboveTheNavigator(
          CruxIconButton(
            icon: const Icon(Icons.close),
            tooltip: 'Dismiss',
            onPressed: () {},
          ),
        ),
      );
      expect(tester.takeException(), isNotNull);
    });
  });

  group('a compact size on a phone theme', () {
    // A 40 px menu row on a theme without CruxDesktopTokens: the default
    // takes the 48 px touch target, an explicit size holds.
    testWidgets('the default is 48 px, an explicit size holds', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: CruxIconButton(
              icon: const Icon(Icons.settings),
              tooltip: 'Configure',
              onPressed: () {},
            ),
          ),
        ),
      );
      expect(tester.getSize(_button), const Size.square(48));
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              height: 40,
              child: Row(
                children: <Widget>[
                  const Expanded(child: Text('Filter')),
                  CruxIconButton(
                    icon: const Icon(Icons.settings),
                    tooltip: 'Configure',
                    size: 28,
                    iconSize: 16,
                    onPressed: () {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(tester.getSize(_button), const Size.square(28));
      expect(tester.getSize(find.byType(Icon)), const Size.square(16));
    });
  });

  group('keyboard and pointer', () {
    testWidgets('a click, Space and Enter activate it', (tester) async {
      var presses = 0;
      await tester.pumpWidget(
        _host(
          child: CruxIconButton(
            icon: const Icon(Icons.add),
            tooltip: 'Add',
            onPressed: () => presses++,
          ),
        ),
      );
      await tester.tap(_button);
      expect(presses, 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(presses, 3);
    });

    testWidgets('a disabled button is no Tab stop and ignores clicks', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          child: const CruxIconButton(
            icon: Icon(Icons.add),
            tooltip: 'Add',
            onPressed: null,
          ),
        ),
      );
      await tester.tap(_button, warnIfMissed: false);
      final walk = await walkFocus(tester);
      expect(walk.stops.map((s) => s.line), isNot(contains(contains('Add'))));
    });

    testWidgets(
      'the click cursor on Windows and Linux',
      (tester) async {
        await tester.pumpWidget(
          _host(
            child: CruxIconButton(
              icon: const Icon(Icons.add),
              tooltip: 'Add',
              onPressed: () {},
            ),
          ),
        );
        final mouse = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
        );
        await mouse.addPointer(location: tester.getCenter(_button));
        addTearDown(mouse.removePointer);
        await tester.pump();
        expect(
          RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1),
          SystemMouseCursors.click,
        );
      },
      variant: const TargetPlatformVariant(<TargetPlatform>{
        TargetPlatform.windows,
        TargetPlatform.linux,
      }),
    );

    testWidgets(
      'the arrow on macOS',
      (tester) async {
        await tester.pumpWidget(
          _host(
            child: CruxIconButton(
              icon: const Icon(Icons.add),
              tooltip: 'Add',
              onPressed: () {},
            ),
          ),
        );
        final mouse = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
        );
        await mouse.addPointer(location: tester.getCenter(_button));
        addTearDown(mouse.removePointer);
        await tester.pump();
        expect(
          RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1),
          SystemMouseCursors.basic,
        );
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    testWidgets('the ring shows on keyboard focus only and never moves '
        'layout', (tester) async {
      await tester.pumpWidget(
        _host(
          child: CruxIconButton(
            icon: const Icon(Icons.add),
            tooltip: 'Add',
            onPressed: () {},
          ),
        ),
      );
      await tester.tap(_button);
      await tester.pump();
      expect(_ring(tester).focused, isFalse);
      final before = tester.getRect(_button);
      final after = tester.getRect(find.text('After'));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(_ring(tester).focused, isTrue);
      expect(_ring(tester).inset, isFalse);
      expect(tester.getRect(_button), before);
      expect(tester.getRect(find.text('After')), after);
    });
  });

  group('screen reader', () {
    testWidgets('one button named by its tooltip', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(
          child: CruxIconButton(
            icon: const Icon(Icons.add),
            tooltip: 'Add marker',
            onPressed: () {},
          ),
        ),
      );
      final node = tester.getSemantics(find.byType(CruxPressable));
      expect(
        node,
        matchesSemantics(
          label: 'Add marker',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          isFocusable: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );
      expect(node.childrenCount, 0);
      expect(find.bySemanticsLabel('Add marker'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('a toggle carries its selected state', (tester) async {
      final handle = tester.ensureSemantics();
      for (final on in <bool>[false, true]) {
        await tester.pumpWidget(
          _host(
            child: CruxIconButton(
              icon: const Icon(Icons.sensors),
              tooltip: 'Cross-probe',
              toggled: on,
              onPressed: () {},
            ),
          ),
        );
        expect(
          tester.getSemantics(find.byType(CruxPressable)),
          matchesSemantics(
            label: 'Cross-probe',
            isButton: true,
            hasSelectedState: true,
            isSelected: on,
            hasEnabledState: true,
            isEnabled: true,
            isFocusable: true,
            hasTapAction: true,
            hasFocusAction: true,
          ),
        );
      }
      handle.dispose();
    });

    testWidgets('focus walk: named buttons, a toggle, the disabled one '
        'skipped', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          theme: _theme(Brightness.dark),
          home: Scaffold(
            body: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  CruxIconButton(
                    icon: const Icon(Icons.zoom_in),
                    tooltip: 'Zoom in',
                    onPressed: () {},
                  ),
                  CruxIconButton(
                    icon: const Icon(Icons.sensors),
                    tooltip: 'Cross-probe',
                    toggled: true,
                    onPressed: () {},
                  ),
                  const CruxIconButton(
                    icon: Icon(Icons.undo),
                    tooltip: 'Undo',
                    onPressed: null,
                  ),
                  CruxIconButton(
                    icon: const Icon(Icons.more_horiz),
                    tooltip: 'More actions',
                    onPressed: () {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      final walk = await walkFocus(tester);
      expectCleanFocusWalk(walk);
      expectFocusWalkGolden(walk, 'test/goldens/crux_icon_button.txt');
      handle.dispose();
    });
  });

  group('CruxOverflowMenu', () {
    testWidgets('its trigger is a 28 px icon button with a 16 px glyph', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          child: CruxOverflowMenu(
            tooltip: 'More actions',
            entries: <CruxMenuEntry>[
              CruxMenuItem(label: 'Rename', onSelected: () {}),
            ],
          ),
        ),
      );
      expect(_button, findsOneWidget);
      expect(tester.getSize(_button), const Size(28, 28));
      expect(find.byIcon(Icons.more_horiz), findsOneWidget);
      expect(_glyph(tester).size, 16);
      expect(find.byType(IconButton), findsNothing);
    });

    testWidgets('without a desktop theme it keeps the touch target', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: CruxOverflowMenu(
              tooltip: 'More actions',
              entries: <CruxMenuEntry>[
                CruxMenuItem(label: 'Rename', onSelected: () {}),
              ],
            ),
          ),
        ),
      );
      expect(
        tester.getSize(_button),
        const Size.square(kMinInteractiveDimension),
      );
    });

    testWidgets('Space opens the menu from keyboard focus', (tester) async {
      await tester.pumpWidget(
        _host(
          child: CruxOverflowMenu(
            tooltip: 'More actions',
            entries: <CruxMenuEntry>[
              CruxMenuItem(label: 'Rename', onSelected: () {}),
            ],
          ),
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(_ring(tester).focused, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(find.text('Rename'), findsOneWidget);
    });
  });
}
