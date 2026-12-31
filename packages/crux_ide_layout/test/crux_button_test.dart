// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

// Expected colours come from the Crux Desktop spec's control table, written
// out here from the ColorScheme roles: a normal face is
// `surfaceContainerHighest` (dark) or `surfaceContainerLowest` (light) under
// `onSurface` at 6 % on hover and 12 % on press, its border `outlineVariant`
// lifting to `outline` (one step up each in high contrast); a filled accent
// face darkens under black (light) or its own on-colour (dark) at the 8 % and
// 14 % `cruxDesktopTheme` gives `FilledButton`; disabled is the label at 38 %
// and the face at half alpha.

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

Finder get _button => find.byType(CruxButton);

Container _box(WidgetTester tester) => tester.widget<Container>(
  find.descendant(of: _button, matching: find.byType(Container)),
);

Color _face(WidgetTester tester) =>
    (_box(tester).decoration! as BoxDecoration).color!;

Color? _border(WidgetTester tester) =>
    ((_box(tester).foregroundDecoration as BoxDecoration?)?.border as Border?)
        ?.top
        .color;

Color _label(WidgetTester tester) => tester
    .widget<Text>(find.descendant(of: _button, matching: find.byType(Text)))
    .style!
    .color!;

CruxFocusRing _ring(WidgetTester tester) => tester.widget<CruxFocusRing>(
  find.descendant(of: _button, matching: find.byType(CruxFocusRing)),
);

ColorScheme _scheme(WidgetTester tester) =>
    Theme.of(tester.element(_button)).colorScheme;

enum _State { rest, hover, pressed, focused, disabled }

void _traditionalHighlights() {
  FocusManager.instance.highlightStrategy =
      FocusHighlightStrategy.alwaysTraditional;
  addTearDown(
    () => FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.automatic,
  );
}

/// Puts the button into [state] and returns a callback that ends a held
/// gesture.
Future<Future<void> Function()> _drive(
  WidgetTester tester,
  _State state,
) async {
  switch (state) {
    case _State.rest:
    case _State.disabled:
      return () async {};
    case _State.hover:
      // A desktop shows hover in the traditional highlight mode; the test
      // binding starts in touch mode.
      _traditionalHighlights();
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(_button));
      await tester.pump();
      return mouse.removePointer;
    case _State.pressed:
      final touch = await tester.startGesture(tester.getCenter(_button));
      await tester.pump();
      return touch.up;
    case _State.focused:
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      return () async {};
  }
}

Color _over(Color overlay, double alpha, Color base) =>
    Color.alphaBlend(overlay.withValues(alpha: alpha), base);

Color _half(Color c) => c.withValues(alpha: c.a * 0.5);

/// The spec's face, border and label for [variant] in [state].
({Color face, Color? border, Color label}) _expected(
  ColorScheme s,
  CruxButtonVariant variant,
  _State state, {
  required bool highContrast,
}) {
  final dark = s.brightness == Brightness.dark;
  final disabledLabel = s.onSurface.withValues(alpha: 0.38);
  const clear = Color(0x00000000);
  switch (variant) {
    case CruxButtonVariant.normal:
      final face = dark ? s.surfaceContainerHighest : s.surfaceContainerLowest;
      final rest = highContrast ? s.outline : s.outlineVariant;
      final lifted = highContrast ? s.onSurface : s.outline;
      return switch (state) {
        _State.rest || _State.focused => (
          face: face,
          border: rest,
          label: s.onSurface,
        ),
        _State.hover => (
          face: _over(s.onSurface, 0.06, face),
          border: lifted,
          label: s.onSurface,
        ),
        _State.pressed => (
          face: _over(s.onSurface, 0.12, face),
          border: lifted,
          label: s.onSurface,
        ),
        _State.disabled => (
          face: _half(face),
          border: _half(rest),
          label: disabledLabel,
        ),
      };
    case CruxButtonVariant.primary:
    case CruxButtonVariant.destructive:
      final primary = variant == CruxButtonVariant.primary;
      final base = primary ? s.primary : s.error;
      final on = primary ? s.onPrimary : s.onError;
      final darkener = dark ? on : Colors.black;
      return switch (state) {
        _State.rest || _State.focused => (face: base, border: null, label: on),
        _State.hover => (
          face: _over(darkener, 0.08, base),
          border: null,
          label: on,
        ),
        _State.pressed => (
          face: _over(darkener, 0.14, base),
          border: null,
          label: on,
        ),
        _State.disabled => (
          face: _half(base),
          border: null,
          label: disabledLabel,
        ),
      };
    case CruxButtonVariant.tertiary:
      return switch (state) {
        _State.rest || _State.focused => (
          face: clear,
          border: null,
          label: s.primary,
        ),
        _State.hover => (
          face: _over(s.onSurface, 0.06, clear),
          border: null,
          label: s.primary,
        ),
        _State.pressed => (
          face: _over(s.onSurface, 0.12, clear),
          border: null,
          label: s.primary,
        ),
        _State.disabled => (face: clear, border: null, label: disabledLabel),
      };
  }
}

void main() {
  group('looks: every variant, state, brightness and contrast', () {
    for (final brightness in Brightness.values) {
      for (final highContrast in <bool>[false, true]) {
        for (final variant in CruxButtonVariant.values) {
          for (final state in _State.values) {
            final name =
                '${brightness.name}${highContrast ? ', high contrast' : ''}, '
                '${variant.name}, ${state.name}';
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
                  child: CruxButton(
                    label: 'Save',
                    variant: variant,
                    onPressed: state == _State.disabled ? null : () {},
                  ),
                ),
              );
              final end = await _drive(tester, state);
              final want = _expected(
                _scheme(tester),
                variant,
                state,
                highContrast: highContrast,
              );
              expect(_face(tester), want.face, reason: 'face');
              expect(_border(tester), want.border, reason: 'border');
              expect(_label(tester), want.label, reason: 'label');
              final ring = _ring(tester);
              expect(ring.focused, state == _State.focused, reason: 'ring');
              await end();
            });
          }
        }
      }
    }
  });

  group('a filled face darkens on hover and darker still on press', () {
    for (final brightness in Brightness.values) {
      for (final variant in <CruxButtonVariant>[
        CruxButtonVariant.primary,
        CruxButtonVariant.destructive,
      ]) {
        testWidgets('${brightness.name}, ${variant.name}', (tester) async {
          Future<double> luminance(_State state) async {
            await tester.pumpWidget(
              _host(
                brightness: brightness,
                child: CruxButton(
                  key: UniqueKey(),
                  label: 'Save',
                  variant: variant,
                  onPressed: () {},
                ),
              ),
            );
            final end = await _drive(tester, state);
            final value = _face(tester).computeLuminance();
            await end();
            await tester.pump();
            return value;
          }

          final rest = await luminance(_State.rest);
          final hover = await luminance(_State.hover);
          final pressed = await luminance(_State.pressed);
          expect(hover, lessThan(rest));
          expect(pressed, lessThan(hover));
        });
      }
    }
  });

  group('size', () {
    testWidgets('28 px tall, 24 px dense', (tester) async {
      await tester.pumpWidget(
        _host(
          child: CruxButton(label: 'Save', onPressed: () {}),
        ),
      );
      expect(tester.getSize(_button).height, 28);
      await tester.pumpWidget(
        _host(
          child: CruxButton(label: 'Save', dense: true, onPressed: () {}),
        ),
      );
      expect(tester.getSize(_button).height, 24);
    });

    testWidgets('off a desktop theme: a 40 px face in a 48 px target', (
      tester,
    ) async {
      var presses = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: CruxButton(label: 'Save', onPressed: () => presses++),
          ),
        ),
      );
      expect(tester.getSize(_button).height, kMinInteractiveDimension);
      expect(
        tester
            .getSize(
              find.descendant(of: _button, matching: find.byType(Container)),
            )
            .height,
        40,
      );
      // The margin above the face is part of the target.
      await tester.tapAt(tester.getTopLeft(_button) + const Offset(20, 2));
      expect(presses, 1);
    });

    testWidgets('at least 64 px wide, 72 px as a dialog action', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          child: CruxButton(label: 'OK', onPressed: () {}),
        ),
      );
      expect(tester.getSize(_button).width, 64);
      await tester.pumpWidget(
        _host(
          child: CruxDialogAction(label: 'OK', onPressed: () {}),
        ),
      );
      expect(tester.getSize(_button).width, 72);
    });

    testWidgets('a long label is padded 12 px each side', (tester) async {
      const label = 'Export the waveform';
      await tester.pumpWidget(
        _host(
          child: CruxButton(label: label, onPressed: () {}),
        ),
      );
      final text = tester.getSize(
        find.descendant(of: _button, matching: find.text(label)),
      );
      expect(tester.getSize(_button).width, text.width + 24);
    });

    testWidgets('a leading icon is 16 px in the label colour, 6 px before '
        'it', (tester) async {
      await tester.pumpWidget(
        _host(
          child: CruxButton(
            label: 'Export',
            icon: Icons.upload,
            variant: CruxButtonVariant.primary,
            onPressed: () {},
          ),
        ),
      );
      final icon = tester.widget<Icon>(find.byIcon(Icons.upload));
      expect(icon.size, 16);
      expect(icon.color, _scheme(tester).onPrimary);
      final padding = tester.widget<Padding>(
        find
            .ancestor(
              of: find.byIcon(Icons.upload),
              matching: find.byType(Padding),
            )
            .first,
      );
      expect(padding.padding, const EdgeInsetsDirectional.only(end: 6));
    });

    testWidgets('a narrow slot ellipsizes the label', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: _theme(Brightness.dark),
          home: Center(
            child: SizedBox(
              width: 80,
              child: CruxButton(
                label: 'A label far too long for the slot',
                icon: Icons.upload,
                onPressed: () {},
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(tester.getSize(_button).width, 80);
    });
  });

  group('keyboard and pointer', () {
    testWidgets('a click, Space, Enter and numpad Enter activate it', (
      tester,
    ) async {
      var presses = 0;
      await tester.pumpWidget(
        _host(
          child: CruxButton(label: 'Save', onPressed: () => presses++),
        ),
      );
      await tester.tap(_button);
      expect(presses, 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      for (final key in <LogicalKeyboardKey>[
        LogicalKeyboardKey.space,
        LogicalKeyboardKey.enter,
        LogicalKeyboardKey.numpadEnter,
      ]) {
        await tester.sendKeyEvent(key);
        await tester.pump();
      }
      expect(presses, 4);
    });

    testWidgets('a disabled button is no Tab stop and ignores clicks', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          child: const CruxButton(label: 'Save', onPressed: null),
        ),
      );
      await tester.tap(_button, warnIfMissed: false);
      final walk = await walkFocus(tester);
      expect(walk.stops.map((s) => s.line), isNot(contains(contains('Save'))));
    });

    testWidgets('a click never draws the ring; the keyboard does', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          child: CruxButton(label: 'Save', onPressed: () {}),
        ),
      );
      await tester.tap(_button);
      await tester.pump();
      expect(_ring(tester).focused, isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(_ring(tester).focused, isTrue);
    });

    testWidgets(
      'the click cursor on Windows and Linux',
      (tester) async {
        await tester.pumpWidget(
          _host(
            child: CruxButton(label: 'Save', onPressed: () {}),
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
            child: CruxButton(label: 'Save', onPressed: () {}),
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
  });

  group('the focus ring', () {
    for (final highContrast in <bool>[false, true]) {
      testWidgets('is ${highContrast ? 2.5 : 1.5} px, 2 px outside, and '
          'never moves layout${highContrast ? ' (high contrast)' : ''}', (
        tester,
      ) async {
        if (highContrast) {
          tester.platformDispatcher.accessibilityFeaturesTestValue =
              const FakeAccessibilityFeatures(highContrast: true);
          addTearDown(
            tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
          );
        }
        await tester.pumpWidget(
          _host(
            child: CruxButton(label: 'Save', onPressed: () {}),
          ),
        );
        final before = tester.getRect(_button);
        final after = tester.getRect(find.text('After'));
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        final ring = _ring(tester);
        expect(ring.focused, isTrue);
        expect(ring.inset, isFalse);
        expect(tester.getRect(_button), before);
        expect(tester.getRect(find.text('After')), after);

        final painter =
            tester
                    .widget<CustomPaint>(
                      find
                          .descendant(
                            of: find.byType(CruxFocusRing),
                            matching: find.byType(CustomPaint),
                          )
                          .first,
                    )
                    .foregroundPainter!
                as CruxFocusRingPainter;
        final width = highContrast ? 2.5 : 1.5;
        expect(painter.width, width);
        expect(painter.color, _scheme(tester).primary);
        final size = before.size;
        // The stroke's outer edge: 2 px gap plus the full stroke outside.
        expect(
          painter.ringFor(size).outerRect.inflate(width / 2),
          (Offset.zero & size).inflate(2 + width),
        );
      });
    }
  });

  group('screen reader', () {
    testWidgets('one button node named by its label', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(
          child: CruxButton(
            label: 'Export',
            icon: Icons.upload,
            onPressed: () {},
          ),
        ),
      );
      final node = tester.getSemantics(_button);
      expect(
        node,
        matchesSemantics(
          label: 'Export',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          isFocusable: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );
      expect(node.childrenCount, 0);
      handle.dispose();
    });

    testWidgets('a disabled button is a disabled button', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(
          child: const CruxButton(label: 'Save', onPressed: null),
        ),
      );
      expect(
        tester.getSemantics(_button),
        matchesSemantics(
          label: 'Save',
          isButton: true,
          hasEnabledState: true,
        ),
      );
      handle.dispose();
    });

    testWidgets('semanticLabel replaces the name', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(
          child: CruxButton(
            label: '…',
            semanticLabel: 'More options',
            onPressed: () {},
          ),
        ),
      );
      expect(tester.getSemantics(_button).label, 'More options');
      handle.dispose();
    });

    testWidgets('focus walk: every variant, the disabled one skipped', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          theme: _theme(Brightness.dark),
          home: Scaffold(
            body: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  CruxButton(label: 'Cancel', onPressed: () {}),
                  CruxButton(
                    label: 'Save',
                    variant: CruxButtonVariant.primary,
                    onPressed: () {},
                  ),
                  CruxButton(
                    label: 'Delete',
                    variant: CruxButtonVariant.destructive,
                    onPressed: () {},
                  ),
                  const CruxButton(
                    label: 'Discard',
                    variant: CruxButtonVariant.destructive,
                    onPressed: null,
                  ),
                  CruxButton(
                    label: 'Learn more',
                    variant: CruxButtonVariant.tertiary,
                    onPressed: () {},
                  ),
                  CruxButton(
                    label: 'Export',
                    icon: Icons.upload,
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
      expectFocusWalkGolden(walk, 'test/goldens/crux_button.txt');
      handle.dispose();
    });
  });

  group('foregroundColor', () {
    // A strip on the tertiary container takes `onTertiaryContainer` for its
    // actions, as Material's `TextButton.styleFrom(foregroundColor:)` did.
    const tint = Color(0xFF7A1F5C);

    Color glyphColor(WidgetTester tester) =>
        tester.widget<Icon>(find.byIcon(Icons.download)).color!;

    for (final variant in CruxButtonVariant.values) {
      testWidgets('${variant.name}: replaces the label and glyph colour at '
          'rest and on hover', (tester) async {
        await tester.pumpWidget(
          _host(
            child: CruxButton(
              label: 'Download',
              icon: Icons.download,
              variant: variant,
              foregroundColor: tint,
              onPressed: () {},
            ),
          ),
        );
        expect(_label(tester), tint);
        expect(glyphColor(tester), tint);
        final end = await _drive(tester, _State.hover);
        expect(_label(tester), tint);
        expect(glyphColor(tester), tint);
        await end();
      });
    }

    testWidgets('leaves the face and border to the variant', (tester) async {
      await tester.pumpWidget(
        _host(
          child: CruxButton(label: 'Download', onPressed: () {}),
        ),
      );
      final face = _face(tester);
      final border = _border(tester);
      await tester.pumpWidget(
        _host(
          child: CruxButton(
            label: 'Download',
            foregroundColor: tint,
            onPressed: () {},
          ),
        ),
      );
      expect(_face(tester), face);
      expect(_border(tester), border);
    });

    testWidgets('a disabled button keeps the disabled label colour', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          child: const CruxButton(
            label: 'Download',
            variant: CruxButtonVariant.tertiary,
            foregroundColor: tint,
            onPressed: null,
          ),
        ),
      );
      expect(_label(tester), _scheme(tester).onSurface.withValues(alpha: 0.38));
    });
  });

  group('busy', () {
    Finder spinner() => find.descendant(
      of: _button,
      matching: find.byType(CircularProgressIndicator),
    );

    testWidgets('a 16 px spinner takes the glyph place, before the label', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          child: CruxButton(
            label: 'Activate',
            icon: Icons.key,
            variant: CruxButtonVariant.primary,
            busy: true,
            busyLabel: 'Activating',
            onPressed: () {},
          ),
        ),
      );
      expect(spinner(), findsOneWidget);
      expect(find.byIcon(Icons.key), findsNothing);
      expect(
        tester.getSize(find.byKey(const ValueKey<String>('cruxButtonBusy'))),
        const Size.square(16),
      );
      // The label stays, so the button keeps its width and its name.
      final text = tester.widget<RichText>(
        find.descendant(of: _button, matching: find.byType(RichText)).first,
      );
      expect(text.text.toPlainText(), contains('Activate'));
      final padding = tester.widget<Padding>(
        find.ancestor(of: spinner(), matching: find.byType(Padding)).first,
      );
      expect(padding.padding, const EdgeInsetsDirectional.only(end: 6));
    });

    testWidgets('a button without an icon shows the spinner too', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          child: CruxButton(
            label: 'Activate',
            busy: true,
            busyLabel: 'Activating',
            onPressed: () {},
          ),
        ),
      );
      expect(spinner(), findsOneWidget);
      await tester.pumpWidget(
        _host(
          child: CruxButton(label: 'Activate', onPressed: () {}),
        ),
      );
      expect(spinner(), findsNothing);
      expect(find.text('Activate'), findsOneWidget);
    });

    testWidgets('ignores a click, Space and Enter, and is no Tab stop', (
      tester,
    ) async {
      var presses = 0;
      await tester.pumpWidget(
        _host(
          child: CruxButton(
            label: 'Activate',
            busy: true,
            busyLabel: 'Activating',
            onPressed: () => presses++,
          ),
        ),
      );
      await tester.tap(_button, warnIfMissed: false);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(presses, 0);
      expect(_ring(tester).focused, isFalse);
      // It draws disabled.
      expect(_label(tester), _scheme(tester).onSurface.withValues(alpha: 0.38));
    });

    testWidgets('a screen reader hears it disabled and busy', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(
          child: CruxButton(
            label: 'Activate',
            variant: CruxButtonVariant.primary,
            busy: true,
            busyLabel: 'Activating',
            onPressed: () {},
          ),
        ),
      );
      final node = tester.getSemantics(_button);
      expect(
        node,
        matchesSemantics(
          label: 'Activate',
          value: 'Activating',
          isButton: true,
          hasEnabledState: true,
        ),
      );
      expect(node.childrenCount, 0);
      await tester.pumpWidget(
        _host(
          child: CruxButton(
            label: 'Activate',
            variant: CruxButtonVariant.primary,
            busyLabel: 'Activating',
            onPressed: () {},
          ),
        ),
      );
      // The focus action follows the re-enabled focus node a frame later.
      await tester.pump();
      // Done: enabled again, and the value is gone.
      expect(
        tester.getSemantics(_button),
        matchesSemantics(
          label: 'Activate',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          isFocusable: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );
      handle.dispose();
    });

    test('a busy button without a busyLabel is refused', () {
      expect(
        () => CruxButton(label: 'Activate', busy: true, onPressed: () {}),
        throwsAssertionError,
      );
    });
  });

  group('minTargetHeight', () {
    testWidgets('pads the target, never the 28 px face', (tester) async {
      var presses = 0;
      await tester.pumpWidget(
        _host(
          child: CruxButton(
            label: 'Update now',
            minTargetHeight: 44,
            onPressed: () => presses++,
          ),
        ),
      );
      expect(tester.getSize(_button).height, 44);
      expect(
        tester
            .getSize(
              find.descendant(of: _button, matching: find.byType(Container)),
            )
            .height,
        28,
      );
      // The margin above the face is part of the target.
      await tester.tapAt(tester.getTopLeft(_button) + const Offset(20, 3));
      expect(presses, 1);
    });

    testWidgets('a target below the face changes nothing', (tester) async {
      await tester.pumpWidget(
        _host(
          child: CruxButton(
            label: 'Save',
            minTargetHeight: 20,
            onPressed: () {},
          ),
        ),
      );
      expect(tester.getSize(_button).height, 28);
    });

    testWidgets('off a desktop theme it can raise the 48 px target', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: CruxButton(
              label: 'Save',
              minTargetHeight: 56,
              onPressed: () {},
            ),
          ),
        ),
      );
      expect(tester.getSize(_button).height, 56);
      expect(
        tester
            .getSize(
              find.descendant(of: _button, matching: find.byType(Container)),
            )
            .height,
        40,
      );
    });
  });

  group('CruxDialogAction', () {
    testWidgets('each role is its CruxButton variant at the dialog width', (
      tester,
    ) async {
      const roles = <CruxDialogActionRole, CruxButtonVariant>{
        CruxDialogActionRole.secondary: CruxButtonVariant.normal,
        CruxDialogActionRole.primary: CruxButtonVariant.primary,
        CruxDialogActionRole.destructive: CruxButtonVariant.destructive,
        CruxDialogActionRole.tertiary: CruxButtonVariant.tertiary,
      };
      for (final MapEntry(key: role, value: variant) in roles.entries) {
        await tester.pumpWidget(
          _host(
            child: CruxDialogAction(label: 'OK', role: role, onPressed: () {}),
          ),
        );
        final button = tester.widget<CruxButton>(_button);
        expect(button.variant, variant, reason: role.name);
        expect(tester.getSize(_button).width, 72, reason: role.name);
      }
    });

    testWidgets('autofocus and the focus node reach the button', (
      tester,
    ) async {
      final node = FocusNode();
      addTearDown(node.dispose);
      await tester.pumpWidget(
        _host(
          child: CruxDialogAction(
            label: 'Cancel',
            autofocus: true,
            focusNode: node,
            onPressed: () {},
          ),
        ),
      );
      await tester.pump();
      expect(node.hasPrimaryFocus, isTrue);
    });
  });
}
