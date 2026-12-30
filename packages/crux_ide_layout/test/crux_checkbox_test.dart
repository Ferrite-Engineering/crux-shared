// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

// Expected colours come from the Crux Desktop spec's shared rules, written
// out here from the ColorScheme roles: an unchecked box or circle is the
// neutral face (`surfaceContainerHighest` dark, `surfaceContainerLowest`
// light) under `onSurface` at 6 % on hover and 12 % on press, its 1 px border
// `outlineVariant` lifting to `outline` (one step up each in high contrast);
// a checked, mixed or selected one is the accent face (`primary`) with an
// `onPrimary` glyph, darkening under black (light) or `onPrimary` (dark) at
// 8 % and 14 %, as the primary button does; disabled is half alpha. The
// toggle order is Material's `Checkbox`'s.

import 'dart:ui' show CheckedState, Tristate;

import 'package:crux_a11y/crux_a11y.dart';
import 'package:crux_a11y/crux_a11y_testing.dart';
import 'package:crux_ide_layout/crux_ide_layout.dart';
import 'package:crux_ide_layout/src/crux_checkbox.dart';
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

enum _State { rest, hover, pressed, focused, disabled }

enum _Kind { unchecked, checked, mixed, radioOff, radioOn }

Color _over(Color overlay, double alpha, Color base) =>
    Color.alphaBlend(overlay.withValues(alpha: alpha), base);

Color _half(Color c) => c.withValues(alpha: c.a * 0.5);

/// The spec's face, border (null when none) and glyph for a box that is
/// [on] (checked, mixed or selected) or not, in [state].
({Color face, Color? border, Color? glyph}) _expected(
  ColorScheme s,
  _State state, {
  required bool on,
  required bool highContrast,
}) {
  final dark = s.brightness == Brightness.dark;
  if (on) {
    final darkener = dark ? s.onPrimary : Colors.black;
    return switch (state) {
      _State.rest || _State.focused => (
        face: s.primary,
        border: null,
        glyph: s.onPrimary,
      ),
      _State.hover => (
        face: _over(darkener, 0.08, s.primary),
        border: null,
        glyph: s.onPrimary,
      ),
      _State.pressed => (
        face: _over(darkener, 0.14, s.primary),
        border: null,
        glyph: s.onPrimary,
      ),
      _State.disabled => (
        face: _half(s.primary),
        border: null,
        glyph: _half(s.onPrimary),
      ),
    };
  }
  final face = dark ? s.surfaceContainerHighest : s.surfaceContainerLowest;
  final rest = highContrast ? s.outline : s.outlineVariant;
  final lifted = highContrast ? s.onSurface : s.outline;
  return switch (state) {
    _State.rest || _State.focused => (face: face, border: rest, glyph: null),
    _State.hover => (
      face: _over(s.onSurface, 0.06, face),
      border: lifted,
      glyph: null,
    ),
    _State.pressed => (
      face: _over(s.onSurface, 0.12, face),
      border: lifted,
      glyph: null,
    ),
    _State.disabled => (face: _half(face), border: _half(rest), glyph: null),
  };
}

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

Future<void> _tabIn(WidgetTester tester) async {
  await tester.sendKeyEvent(LogicalKeyboardKey.tab);
  await tester.sendKeyEvent(LogicalKeyboardKey.tab);
  await tester.pump();
}

Widget _control(_Kind kind, {required bool enabled}) => switch (kind) {
  _Kind.unchecked => CruxCheckbox(
    value: false,
    onChanged: enabled ? (_) {} : null,
  ),
  _Kind.checked => CruxCheckbox(
    value: true,
    onChanged: enabled ? (_) {} : null,
  ),
  _Kind.mixed => CruxCheckbox(
    value: null,
    tristate: true,
    onChanged: enabled ? (_) {} : null,
  ),
  _Kind.radioOff => RadioGroup<int>(
    groupValue: 2,
    onChanged: (_) {},
    child: CruxRadio<int>(value: 1, enabled: enabled),
  ),
  _Kind.radioOn => RadioGroup<int>(
    groupValue: 1,
    onChanged: (_) {},
    child: CruxRadio<int>(value: 1, enabled: enabled),
  ),
};

Finder get _paint => find.byWidgetPredicate(
  (w) =>
      w is CustomPaint &&
      (w.painter is CruxCheckboxPainter || w.painter is CruxRadioPainter),
);

({Color face, Color? border, Color? glyph, Object mark}) _drawn(
  WidgetTester tester,
) {
  final painter = tester.widget<CustomPaint>(_paint).painter;
  return switch (painter) {
    final CruxCheckboxPainter p => (
      face: p.face,
      border: p.border,
      glyph: p.mark == CruxCheckMark.none ? null : p.glyph,
      mark: p.mark,
    ),
    final CruxRadioPainter p => (
      face: p.face,
      border: p.border,
      glyph: p.dot,
      mark: p.dot != null,
    ),
    _ => throw StateError('no checkbox or radio painter'),
  };
}

CruxFocusRing _ring(WidgetTester tester) =>
    tester.widget<CruxFocusRing>(find.byType(CruxFocusRing));

void main() {
  group('looks: every kind, state, brightness and contrast', () {
    for (final brightness in Brightness.values) {
      for (final highContrast in <bool>[false, true]) {
        for (final kind in _Kind.values) {
          for (final state in _State.values) {
            final name =
                '${brightness.name}${highContrast ? ', high contrast' : ''}, '
                '${kind.name}, ${state.name}';
            testWidgets(name, (tester) async {
              if (highContrast) _highContrast(tester);
              await tester.pumpWidget(
                _host(
                  brightness: brightness,
                  child: _control(kind, enabled: state != _State.disabled),
                ),
              );
              Future<void> Function()? end;
              switch (state) {
                case _State.hover:
                  _traditionalHighlights();
                  final mouse = await tester.createGesture(
                    kind: PointerDeviceKind.mouse,
                  );
                  await mouse.addPointer(location: Offset.zero);
                  await mouse.moveTo(tester.getCenter(_paint));
                  await tester.pump();
                  end = mouse.removePointer;
                case _State.pressed:
                  final touch = await tester.startGesture(
                    tester.getCenter(_paint),
                  );
                  await tester.pump();
                  end = touch.up;
                case _State.focused:
                  await _tabIn(tester);
                case _State.rest:
                case _State.disabled:
                  break;
              }
              final on = switch (kind) {
                _Kind.unchecked || _Kind.radioOff => false,
                _ => true,
              };
              final s = Theme.of(tester.element(_paint)).colorScheme;
              final want = _expected(
                s,
                state,
                on: on,
                highContrast: highContrast,
              );
              final got = _drawn(tester);
              expect(got.face, want.face, reason: 'face');
              expect(got.border, want.border, reason: 'border');
              expect(got.glyph, want.glyph, reason: 'glyph');
              expect(
                _ring(tester).focused,
                state == _State.focused,
                reason: 'ring',
              );
              await end?.call();
            });
          }
        }
      }
    }
  });

  group('marks', () {
    testWidgets('checked draws a check, mixed a dash, unchecked nothing', (
      tester,
    ) async {
      for (final (value, mark) in <(bool?, CruxCheckMark)>[
        (true, CruxCheckMark.check),
        (null, CruxCheckMark.dash),
        (false, CruxCheckMark.none),
      ]) {
        await tester.pumpWidget(
          _host(
            child: CruxCheckbox(
              value: value,
              tristate: true,
              onChanged: (_) {},
            ),
          ),
        );
        expect(_drawn(tester).mark, mark, reason: '$value');
      }
    });

    testWidgets('a selected radio button draws its dot, an unselected one '
        'none', (tester) async {
      await tester.pumpWidget(
        _host(child: _control(_Kind.radioOn, enabled: true)),
      );
      expect(_drawn(tester).mark, isTrue);
      await tester.pumpWidget(
        _host(child: _control(_Kind.radioOff, enabled: true)),
      );
      expect(_drawn(tester).mark, isFalse);
    });
  });

  group('size', () {
    testWidgets('a 16 px box and a 16 px circle on desktop', (tester) async {
      await tester.pumpWidget(
        _host(child: CruxCheckbox(value: true, onChanged: (_) {})),
      );
      expect(tester.getSize(find.byType(CruxCheckbox)), const Size(16, 16));
      await tester.pumpWidget(
        _host(child: _control(_Kind.radioOn, enabled: true)),
      );
      expect(tester.getSize(find.byType(CruxRadio<int>)), const Size(16, 16));
    });

    testWidgets('off a desktop theme the box sits in a 48 px target', (
      tester,
    ) async {
      var value = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: StatefulBuilder(
              builder: (context, setState) => CruxCheckbox(
                value: value,
                onChanged: (v) => setState(() => value = v!),
              ),
            ),
          ),
        ),
      );
      final target = tester.getRect(find.byType(CruxCheckbox));
      expect(target.size, const Size.square(kMinInteractiveDimension));
      expect(tester.getSize(_paint), const Size(16, 16));
      await tester.tapAt(target.topLeft + const Offset(4, 4));
      await tester.pump();
      expect(value, isTrue);
    });
  });

  group('the focus ring', () {
    for (final highContrast in <bool>[false, true]) {
      testWidgets('is ${highContrast ? 2.5 : 1.5} px, 2 px outside the box, '
          'keyboard only${highContrast ? ' (high contrast)' : ''}', (
        tester,
      ) async {
        if (highContrast) _highContrast(tester);
        await tester.pumpWidget(
          _host(child: CruxCheckbox(value: false, onChanged: (_) {})),
        );
        final before = tester.getRect(find.byType(CruxCheckbox));
        final after = tester.getRect(find.text('After'));
        await tester.tap(find.byType(CruxCheckbox));
        await tester.pump();
        expect(_ring(tester).focused, isFalse, reason: 'a click draws none');
        await _tabIn(tester);
        expect(_ring(tester).focused, isTrue);
        expect(tester.getRect(find.byType(CruxCheckbox)), before);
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
        expect(painter.radius, 3);
        expect(
          painter.ringFor(before.size).outerRect.inflate(width / 2),
          (Offset.zero & before.size).inflate(2 + width),
        );
      });
    }

    testWidgets("a radio button's ring is round", (tester) async {
      await tester.pumpWidget(
        _host(child: _control(_Kind.radioOn, enabled: true)),
      );
      await _tabIn(tester);
      expect(_ring(tester).focused, isTrue);
      expect(_ring(tester).radius, 8);
    });
  });

  group('CruxCheckbox behaviour', () {
    test("the toggle order is Material's", () {
      expect(cruxCheckboxNext(false, tristate: false), isTrue);
      expect(cruxCheckboxNext(true, tristate: false), isFalse);
      expect(cruxCheckboxNext(false, tristate: true), isTrue);
      expect(cruxCheckboxNext(true, tristate: true), isNull);
      expect(cruxCheckboxNext(null, tristate: true), isFalse);
    });

    testWidgets('a click, Space and Enter toggle it; tristate walks '
        'unchecked, checked, mixed', (tester) async {
      bool? value = false;
      await tester.pumpWidget(
        _host(
          child: StatefulBuilder(
            builder: (context, setState) => CruxCheckbox(
              value: value,
              tristate: true,
              onChanged: (v) => setState(() => value = v),
            ),
          ),
        ),
      );
      await tester.tap(find.byType(CruxCheckbox));
      await tester.pump();
      expect(value, isTrue);
      await _tabIn(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(value, isNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(value, isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(value, isTrue);
    });

    testWidgets('a disabled box is no Tab stop and ignores clicks', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(
          child: const CruxCheckbox(
            value: false,
            onChanged: null,
            semanticLabel: 'Locked',
          ),
        ),
      );
      await tester.tap(find.byType(CruxCheckbox), warnIfMissed: false);
      final walk = await walkFocus(tester);
      expect(
        walk.stops.map((s) => s.line),
        isNot(contains(contains('Locked'))),
      );
      handle.dispose();
    });

    testWidgets('one checkbox node: checked, not a button', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(
          child: CruxCheckbox(
            value: true,
            semanticLabel: 'Wrap lines',
            onChanged: (_) {},
          ),
        ),
      );
      final node = tester.getSemantics(find.byType(CruxCheckbox));
      expect(
        node,
        matchesSemantics(
          label: 'Wrap lines',
          hasCheckedState: true,
          isChecked: true,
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

    testWidgets('a mixed box is mixed; a two-state box never is', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(
          child: CruxCheckbox(
            value: null,
            tristate: true,
            semanticLabel: 'All signals',
            onChanged: (_) {},
          ),
        ),
      );
      expect(
        tester.getSemantics(find.byType(CruxCheckbox)),
        matchesSemantics(
          label: 'All signals',
          hasCheckedState: true,
          isCheckStateMixed: true,
          hasEnabledState: true,
          isEnabled: true,
          isFocusable: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );
      await tester.pumpWidget(
        _host(
          child: CruxCheckbox(
            value: false,
            semanticLabel: 'All signals',
            onChanged: (_) {},
          ),
        ),
      );
      final data = tester
          .getSemantics(find.byType(CruxCheckbox))
          .getSemanticsData();
      expect(data.flagsCollection.isChecked, CheckedState.isFalse);
      handle.dispose();
    });

    testWidgets(
      'the click cursor on Windows and Linux',
      (tester) async {
        await tester.pumpWidget(
          _host(child: CruxCheckbox(value: false, onChanged: (_) {})),
        );
        final mouse = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
        );
        await mouse.addPointer(location: tester.getCenter(_paint));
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
  });

  group('CruxRadio behaviour', () {
    Widget group({
      required int? value,
      required ValueChanged<int?> onChanged,
      bool toggleable = false,
      bool middleEnabled = true,
    }) => RadioGroup<int>(
      groupValue: value,
      onChanged: onChanged,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          CruxRadio<int>(
            value: 1,
            semanticLabel: 'Hex',
            toggleable: toggleable,
          ),
          const SizedBox(width: 8),
          CruxRadio<int>(
            value: 2,
            semanticLabel: 'Decimal',
            enabled: middleEnabled,
          ),
          const SizedBox(width: 8),
          const CruxRadio<int>(value: 3, semanticLabel: 'Binary'),
        ],
      ),
    );

    testWidgets('Tab lands on the selected button; arrows move the '
        'selection, wrapping; Space selects', (tester) async {
      int? value = 2;
      await tester.pumpWidget(
        _host(
          child: StatefulBuilder(
            builder: (context, setState) => group(
              value: value,
              onChanged: (v) => setState(() => value = v),
            ),
          ),
        ),
      );
      await _tabIn(tester);
      final focused = FocusManager.instance.primaryFocus!;
      expect(
        focused.context!.findAncestorWidgetOfExactType<CruxRadio<int>>()!.value,
        2,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(value, 3);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(value, 1, reason: 'wraps');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(value, 3);
      // One Tab stop for the group: Tab leaves it.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus!.context!
            .findAncestorWidgetOfExactType<CruxRadio<int>>(),
        isNull,
      );
    });

    testWidgets('a click and Space select; the selected one stays, unless '
        'toggleable', (tester) async {
      int? value;
      var toggleable = false;
      late StateSetter rebuild;
      await tester.pumpWidget(
        _host(
          child: StatefulBuilder(
            builder: (context, setState) {
              rebuild = setState;
              return group(
                value: value,
                toggleable: toggleable,
                onChanged: (v) => setState(() => value = v),
              );
            },
          ),
        ),
      );
      await tester.tap(find.byType(CruxRadio<int>).at(2));
      await tester.pump();
      expect(value, 3);
      await tester.tap(find.byType(CruxRadio<int>).first);
      await tester.pump();
      expect(value, 1);
      await tester.tap(find.byType(CruxRadio<int>).first);
      await tester.pump();
      expect(value, 1, reason: 'not toggleable');
      rebuild(() => toggleable = true);
      await tester.pump();
      await _tabIn(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(value, isNull, reason: 'toggleable clears');
    });

    testWidgets('a disabled button is skipped by the arrows', (tester) async {
      int? value = 1;
      await tester.pumpWidget(
        _host(
          child: StatefulBuilder(
            builder: (context, setState) => group(
              value: value,
              middleEnabled: false,
              onChanged: (v) => setState(() => value = v),
            ),
          ),
        ),
      );
      await _tabIn(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(value, 3);
    });

    testWidgets('semantics: radio buttons in a mutually exclusive group, '
        'inside a radio group node', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_host(child: group(value: 2, onChanged: (_) {})));
      final hex = tester.getSemantics(find.byType(CruxRadio<int>).first);
      final decimal = tester.getSemantics(find.byType(CruxRadio<int>).at(1));
      expect(
        decimal,
        matchesSemantics(
          label: 'Decimal',
          hasCheckedState: true,
          isChecked: true,
          isInMutuallyExclusiveGroup: true,
          hasEnabledState: true,
          isEnabled: true,
          isFocusable: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );
      expect(
        hex,
        matchesSemantics(
          label: 'Hex',
          hasCheckedState: true,
          isInMutuallyExclusiveGroup: true,
          hasEnabledState: true,
          isEnabled: true,
          isFocusable: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );
      expect(hex.parent, same(decimal.parent));
      expect(hex.parent!.role, SemanticsRole.radioGroup);
      handle.dispose();
    });

    testWidgets(
      'on macOS the selected button is also selected, as Radio reports it',
      (tester) async {
        final handle = tester.ensureSemantics();
        await tester.pumpWidget(
          _host(child: group(value: 2, onChanged: (_) {})),
        );
        final data = tester
            .getSemantics(find.byType(CruxRadio<int>).at(1))
            .getSemanticsData();
        expect(data.flagsCollection.isSelected, Tristate.isTrue);
        handle.dispose();
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    testWidgets('without a RadioGroup an enabled button is an error', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: _theme(Brightness.dark),
          home: const Center(child: CruxRadio<int>(value: 1)),
        ),
      );
      expect(tester.takeException(), isAssertionError);
    });
  });

  testWidgets('focus walk: checkboxes and a radio group', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        theme: _theme(Brightness.dark),
        home: Scaffold(
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                CruxCheckbox(
                  value: true,
                  semanticLabel: 'Wrap lines',
                  onChanged: (_) {},
                ),
                CruxCheckbox(
                  value: false,
                  semanticLabel: 'Show grid',
                  onChanged: (_) {},
                ),
                CruxCheckbox(
                  value: null,
                  tristate: true,
                  semanticLabel: 'All signals',
                  onChanged: (_) {},
                ),
                const CruxCheckbox(
                  value: false,
                  semanticLabel: 'Locked',
                  onChanged: null,
                ),
                RadioGroup<String>(
                  groupValue: 'Decimal',
                  onChanged: (_) {},
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      CruxRadio<String>(value: 'Hex', semanticLabel: 'Hex'),
                      CruxRadio<String>(
                        value: 'Decimal',
                        semanticLabel: 'Decimal',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final walk = await walkFocus(tester);
    expectCleanFocusWalk(walk);
    expectFocusWalkGolden(walk, 'test/goldens/crux_checkbox.txt');
    handle.dispose();
  });
}
