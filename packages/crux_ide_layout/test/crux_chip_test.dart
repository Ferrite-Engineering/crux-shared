// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

// Expected colours come from the Crux Desktop chip spec, written out here
// from the ColorScheme roles: the neutral face (`surfaceContainerHighest`
// dark, `surfaceContainerLowest` light) with an `outlineVariant` border at
// rest (`outline` in high contrast), `onSurface` at 6 % and an `outline`
// border (`onSurface` in high contrast) on hover, 12 % on press; selected,
// the selected segment's fill (`secondaryContainer` dark, `secondaryFixedDim`
// light) with its label colour and the strong border; disabled, the label at
// 38 % and the face and border at half alpha.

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

Finder get _chip => find.byType(CruxChip);

// The face: the container that holds the label, under the ring.
Container _box(WidgetTester tester) => tester.widget<Container>(
  find
      .descendant(
        of: find.descendant(of: _chip, matching: find.byType(CruxFocusRing)),
        matching: find.byType(Container),
      )
      .first,
);

Color _face(WidgetTester tester) =>
    (_box(tester).decoration! as BoxDecoration).color!;

Color _border(WidgetTester tester) =>
    ((_box(tester).foregroundDecoration! as BoxDecoration).border! as Border)
        .top
        .color;

Color _label(WidgetTester tester, String label) {
  final rich = tester.widget<RichText>(
    find.descendant(of: _chip, matching: find.byType(RichText)).first,
  );
  expect(rich.text.toPlainText(), contains(label));
  return rich.text.style!.color!;
}

CruxFocusRing _ring(WidgetTester tester) => tester.widget<CruxFocusRing>(
  find.descendant(of: _chip, matching: find.byType(CruxFocusRing)).first,
);

ColorScheme _scheme(WidgetTester tester) =>
    Theme.of(tester.element(_chip)).colorScheme;

void _traditionalHighlights() {
  FocusManager.instance.highlightStrategy =
      FocusHighlightStrategy.alwaysTraditional;
  addTearDown(
    () => FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.automatic,
  );
}

void _highContrast(WidgetTester tester) {
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(highContrast: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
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
      await mouse.moveTo(tester.getCenter(_chip));
      await tester.pump();
      return mouse.removePointer;
    case _State.pressed:
      final touch = await tester.startGesture(tester.getCenter(_chip));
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

Color _half(Color c) => c.withValues(alpha: c.a * 0.5);

({Color face, Color border, Color label}) _expected(
  ColorScheme s,
  _State state, {
  required bool selected,
  required bool highContrast,
}) {
  final dark = s.brightness == Brightness.dark;
  final neutral = dark ? s.surfaceContainerHighest : s.surfaceContainerLowest;
  final selectedFace = dark ? s.secondaryContainer : s.secondaryFixedDim;
  final onSelected = dark ? s.onSecondaryContainer : s.onSecondaryFixed;
  final base = selected ? selectedFace : neutral;
  final rest = highContrast ? s.outline : s.outlineVariant;
  final strong = highContrast ? s.onSurface : s.outline;
  final label = selected ? onSelected : s.onSurface;
  return switch (state) {
    _State.rest || _State.focused => (
      face: base,
      border: selected ? strong : rest,
      label: label,
    ),
    _State.hover => (
      face: _over(0.06, s.onSurface, base),
      border: strong,
      label: label,
    ),
    _State.pressed => (
      face: _over(0.12, s.onSurface, base),
      border: strong,
      label: label,
    ),
    _State.disabled => (
      face: _half(base),
      border: _half(selected ? strong : rest),
      label: s.onSurface.withValues(alpha: 0.38),
    ),
  };
}

void main() {
  group('looks: every state, brightness and contrast, selected or not', () {
    for (final brightness in Brightness.values) {
      for (final highContrast in <bool>[false, true]) {
        for (final selected in <bool>[false, true]) {
          for (final state in _State.values) {
            final name =
                '${brightness.name}${highContrast ? ', high contrast' : ''}, '
                '${selected ? 'selected' : 'unselected'}, ${state.name}';
            testWidgets(name, (tester) async {
              if (highContrast) _highContrast(tester);
              await tester.pumpWidget(
                _host(
                  brightness: brightness,
                  child: CruxChip.selectable(
                    label: 'Errors',
                    selected: selected,
                    onSelected: state == _State.disabled ? null : (_) {},
                  ),
                ),
              );
              final end = await _drive(tester, state);
              final want = _expected(
                _scheme(tester),
                state,
                selected: selected,
                highContrast: highContrast,
              );
              expect(_face(tester), want.face, reason: 'face');
              expect(_border(tester), want.border, reason: 'border');
              expect(_label(tester, 'Errors'), want.label, reason: 'label');
              expect(_ring(tester).focused, state == _State.focused);
              expect(
                find.byIcon(Icons.check),
                selected ? findsOneWidget : findsNothing,
              );
              await end();
            });
          }
        }
      }
    }

    for (final brightness in Brightness.values) {
      for (final state in _State.values) {
        testWidgets('action chip, ${brightness.name}, ${state.name}', (
          tester,
        ) async {
          await tester.pumpWidget(
            _host(
              brightness: brightness,
              child: CruxChip.action(
                label: 'Join',
                onPressed: state == _State.disabled ? null : () {},
              ),
            ),
          );
          final end = await _drive(tester, state);
          final want = _expected(
            _scheme(tester),
            state,
            selected: false,
            highContrast: false,
          );
          expect(_face(tester), want.face, reason: 'face');
          expect(_border(tester), want.border, reason: 'border');
          expect(_label(tester, 'Join'), want.label, reason: 'label');
          expect(_ring(tester).focused, state == _State.focused);
          await end();
        });
      }
    }

    for (final brightness in Brightness.values) {
      for (final highContrast in <bool>[false, true]) {
        testWidgets('a tag never changes on hover, '
            '${brightness.name}${highContrast ? ', high contrast' : ''}', (
          tester,
        ) async {
          if (highContrast) _highContrast(tester);
          await tester.pumpWidget(
            _host(
              brightness: brightness,
              child: const CruxChip(label: 'Waived'),
            ),
          );
          final want = _expected(
            _scheme(tester),
            _State.rest,
            selected: false,
            highContrast: highContrast,
          );
          final end = await _drive(tester, _State.hover);
          expect(_face(tester), want.face);
          expect(_border(tester), want.border);
          expect(_label(tester, 'Waived'), want.label);
          await end();
        });
      }
    }

    testWidgets('the avatar takes onSurfaceVariant, the check the selected '
        'label colour', (tester) async {
      await tester.pumpWidget(
        _host(
          child: const CruxChip(
            label: 'Warning',
            avatar: Icon(Icons.warning_amber),
          ),
        ),
      );
      final s = _scheme(tester);
      expect(
        IconTheme.of(tester.element(find.byIcon(Icons.warning_amber))).color,
        s.onSurfaceVariant,
      );
      await tester.pumpWidget(
        _host(
          child: CruxChip.selectable(
            label: 'Warning',
            avatar: const Icon(Icons.warning_amber),
            selected: true,
            onSelected: (_) {},
          ),
        ),
      );
      // Selected, the check takes the avatar's place.
      expect(find.byIcon(Icons.warning_amber), findsNothing);
      expect(
        IconTheme.of(tester.element(find.byIcon(Icons.check))).color,
        s.onSecondaryContainer,
      );
    });

    testWidgets('status tints replace the face and the foreground', (
      tester,
    ) async {
      const face = Color(0xFF2E7D32);
      const fore = Color(0xFFFFFFFF);
      await tester.pumpWidget(
        _host(
          child: CruxChip.action(
            label: 'Presenter',
            avatar: const Icon(Icons.person),
            faceColor: face,
            foregroundColor: fore,
            onPressed: () {},
          ),
        ),
      );
      expect(_face(tester), face);
      expect(_label(tester, 'Presenter'), fore);
      expect(
        IconTheme.of(tester.element(find.byIcon(Icons.person))).color,
        fore,
      );
      final end = await _drive(tester, _State.hover);
      expect(_face(tester), _over(0.06, _scheme(tester).onSurface, face));
      await end();
    });
  });

  group('size', () {
    testWidgets('a 22 px face; an interactive chip in a 24 px target', (
      tester,
    ) async {
      await tester.pumpWidget(_host(child: const CruxChip(label: 'Tag')));
      expect(tester.getSize(_chip).height, kCruxChipHeight);
      expect(tester.getSize(find.byType(Container).first).height, 22);

      await tester.pumpWidget(
        _host(
          child: CruxChip.selectable(
            label: 'Tag',
            selected: false,
            onSelected: (_) {},
          ),
        ),
      );
      expect(tester.getSize(_chip).height, kCruxChipTargetHeight);
      expect(
        tester
            .getSize(
              find
                  .descendant(of: _chip, matching: find.byType(Container))
                  .first,
            )
            .height,
        22,
      );
    });

    testWidgets('off a desktop theme: a 32 px face, an interactive chip and '
        'the delete button in 48 px and 32 px targets', (tester) async {
      // No CruxDesktopTokens: the phone and tablet layout, where Material's
      // chips were 32 px faces in a 48 px tap target.
      Widget phone(Widget chip) => MaterialApp(
        home: Scaffold(body: Center(child: chip)),
      );
      Finder face() =>
          find.descendant(of: _chip, matching: find.byType(Container)).first;

      await tester.pumpWidget(phone(const CruxChip(label: 'Tag')));
      expect(tester.getSize(_chip).height, kCruxChipTouchHeight);
      expect(kCruxChipTouchHeight, 32);
      expect(tester.getSize(face()).height, kCruxChipTouchHeight);

      var presses = 0;
      await tester.pumpWidget(
        phone(CruxChip.action(label: 'Join', onPressed: () => presses++)),
      );
      expect(tester.getSize(_chip).height, kMinInteractiveDimension);
      expect(tester.getSize(face()).height, kCruxChipTouchHeight);
      // The margin above the face is part of the target.
      await tester.tapAt(tester.getTopLeft(_chip) + const Offset(10, 2));
      expect(presses, 1);

      var deletes = 0;
      await tester.pumpWidget(
        phone(CruxChip(label: 'clk_a', onDeleted: () => deletes++)),
      );
      final delete = find.byType(CruxPressable);
      expect(tester.getSize(delete), const Size.square(kCruxChipTouchHeight));
      // A corner of the 32 px target, outside the 16 px glyph, deletes.
      await tester.tapAt(tester.getTopRight(delete) + const Offset(-2, 2));
      expect(deletes, 1);
    });

    testWidgets('a long label ellipsizes in a narrow slot', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: _theme(Brightness.dark),
          home: Center(
            child: SizedBox(
              width: 80,
              child: Align(
                alignment: Alignment.centerLeft,
                child: CruxChip.selectable(
                  label: 'A very long engine name that cannot fit',
                  selected: true,
                  onSelected: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(tester.getSize(_chip).width, lessThanOrEqualTo(80));
    });

    testWidgets('a deletable tag sizes to its label in a Row and shrinks its '
        'label in a narrow slot', (tester) async {
      await tester.pumpWidget(
        _host(
          child: CruxChip(label: 'clk_a', onDeleted: () {}),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.byIcon(Icons.close), findsOneWidget);
      await tester.pumpWidget(
        MaterialApp(
          theme: _theme(Brightness.dark),
          home: Center(
            child: SizedBox(
              width: 60,
              child: Align(
                alignment: Alignment.centerLeft,
                child: CruxChip(
                  label: 'a_crossing_signal_with_a_long_name',
                  onDeleted: () {},
                ),
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(tester.getSize(_chip).width, lessThanOrEqualTo(60));
    });
  });

  group('keyboard and pointer', () {
    testWidgets('a click, Space and Enter toggle a selectable chip', (
      tester,
    ) async {
      final calls = <bool>[];
      await tester.pumpWidget(
        _host(
          child: CruxChip.selectable(
            label: 'Errors',
            selected: false,
            onSelected: calls.add,
          ),
        ),
      );
      await tester.tap(_chip);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      // The chip stays unselected (the host never rebuilds it), so every
      // activation asks for selected.
      expect(calls, <bool>[true, true, true]);
    });

    testWidgets('a selected chip asks to be deselected', (tester) async {
      final calls = <bool>[];
      await tester.pumpWidget(
        _host(
          child: CruxChip.selectable(
            label: 'Errors',
            selected: true,
            onSelected: calls.add,
          ),
        ),
      );
      await tester.tap(_chip);
      expect(calls, <bool>[false]);
    });

    testWidgets('an action chip runs on a click, Space and Enter', (
      tester,
    ) async {
      var presses = 0;
      await tester.pumpWidget(
        _host(
          child: CruxChip.action(label: 'Join', onPressed: () => presses++),
        ),
      );
      await tester.tap(_chip);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(presses, 3);
    });

    testWidgets('a tag is no Tab stop; its delete button is, and Space '
        'deletes', (tester) async {
      var deletes = 0;
      await tester.pumpWidget(
        _host(
          child: CruxChip(
            label: 'clk_a',
            onDeleted: () => deletes++,
          ),
        ),
      );
      final walk = await walkFocus(tester);
      final lines = walk.stops.map((s) => s.line).toList();
      expect(lines, isNot(contains(contains('clk_a'))));
      expect(lines, contains(contains('Delete')));
      await tester.tap(find.byIcon(Icons.close));
      expect(deletes, 1);
    });

    testWidgets('the delete button keyboard path', (tester) async {
      var deletes = 0;
      await tester.pumpWidget(
        _host(
          child: CruxChip(
            label: 'clk_a',
            onDeleted: () => deletes++,
          ),
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(deletes, 1);
    });

    testWidgets('the ring shows on keyboard focus only and never moves '
        'layout', (tester) async {
      await tester.pumpWidget(
        _host(
          child: CruxChip.selectable(
            label: 'Errors',
            selected: false,
            onSelected: (_) {},
          ),
        ),
      );
      await tester.tap(_chip);
      await tester.pump();
      expect(_ring(tester).focused, isFalse);
      final before = tester.getRect(_chip);
      final after = tester.getRect(find.text('After'));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(_ring(tester).focused, isTrue);
      expect(_ring(tester).inset, isFalse);
      expect(tester.getRect(_chip), before);
      expect(tester.getRect(find.text('After')), after);
    });

    testWidgets(
      'the click cursor on Windows and Linux',
      (tester) async {
        await tester.pumpWidget(
          _host(
            child: CruxChip.action(label: 'Join', onPressed: () {}),
          ),
        );
        final mouse = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
        );
        await mouse.addPointer(location: tester.getCenter(_chip));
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
            child: CruxChip.action(label: 'Join', onPressed: () {}),
          ),
        );
        final mouse = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
        );
        await mouse.addPointer(location: tester.getCenter(_chip));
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

  group('screen reader', () {
    testWidgets('a selectable chip is one button with its selected state', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      for (final on in <bool>[false, true]) {
        await tester.pumpWidget(
          _host(
            child: CruxChip.selectable(
              label: 'Errors',
              avatar: const Icon(Icons.error_outline, semanticLabel: 'Error'),
              selected: on,
              onSelected: (_) {},
            ),
          ),
        );
        final node = tester.getSemantics(find.byType(CruxPressable));
        expect(
          node,
          matchesSemantics(
            label: 'Errors',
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
        expect(node.childrenCount, 0);
      }
      handle.dispose();
    });

    testWidgets('an action chip is one button with no selected state', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(
          child: CruxChip.action(label: 'Join', onPressed: () {}),
        ),
      );
      expect(
        tester.getSemantics(find.byType(CruxPressable)),
        matchesSemantics(
          label: 'Join',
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

    testWidgets('a tag is a text node; its delete button a named button', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(
          child: CruxChip(
            label: 'clk_a',
            avatar: const Icon(Icons.schedule, semanticLabel: 'Clock'),
            onDeleted: () {},
            deleteTooltip: 'Remove clk_a',
          ),
        ),
      );
      expect(find.bySemanticsLabel('clk_a'), findsOneWidget);
      expect(find.bySemanticsLabel('Clock'), findsNothing);
      expect(
        tester.getSemantics(find.bySemanticsLabel('clk_a')),
        matchesSemantics(label: 'clk_a'),
      );
      expect(
        tester.getSemantics(find.byType(CruxPressable)),
        matchesSemantics(
          label: 'Remove clk_a',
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

    testWidgets('focus walk: chips in a filter bar', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          theme: _theme(Brightness.dark),
          home: Scaffold(
            body: Center(
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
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
                  const CruxChip.selectable(
                    label: 'Info',
                    selected: false,
                    onSelected: null,
                  ),
                  CruxChip.action(label: 'Reset filters', onPressed: () {}),
                  CruxChip(label: 'clk_a', onDeleted: () {}),
                ],
              ),
            ),
          ),
        ),
      );
      final walk = await walkFocus(tester);
      expectCleanFocusWalk(walk);
      expectFocusWalkGolden(walk, 'test/goldens/crux_chip.txt');
      handle.dispose();
    });
  });
}
