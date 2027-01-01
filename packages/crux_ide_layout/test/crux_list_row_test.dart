// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

// Expected colours come from the Crux Desktop list-row spec, written out
// here from the ColorScheme roles: a transparent face with an `onSurface`
// title and an `onSurfaceVariant` subtitle, leading glyph and trailing
// text or glyph at rest;
// `onSurface` at 6 % on hover and 12 % on press; selected, the selected
// segment's fill (`secondaryContainer` dark, `secondaryFixedDim` light) with
// its label colour for every line; disabled, the text at 38 %.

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
      child: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextButton(onPressed: () {}, child: const Text('Before')),
            child,
            TextButton(onPressed: () {}, child: const Text('After')),
          ],
        ),
      ),
    ),
  ),
);

Finder get _row => find.byType(CruxListRow);

Container _box(WidgetTester tester) => tester.widget<Container>(
  find
      .descendant(
        of: find.descendant(of: _row, matching: find.byType(CruxFocusRing)),
        matching: find.byType(Container),
      )
      .first,
);

Color _face(WidgetTester tester) {
  final box = _box(tester);
  // `Container.color` is drawn as a ColoredBox under the padding.
  final colored = tester.widget<ColoredBox>(
    find.descendant(of: find.byWidget(box), matching: find.byType(ColoredBox)),
  );
  return colored.color;
}

Color _textColor(WidgetTester tester, String text) =>
    DefaultTextStyle.of(tester.element(find.text(text))).style.color!;

CruxFocusRing _ring(WidgetTester tester) => tester.widget<CruxFocusRing>(
  find.descendant(of: _row, matching: find.byType(CruxFocusRing)),
);

ColorScheme _scheme(WidgetTester tester) =>
    Theme.of(tester.element(_row)).colorScheme;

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
      await mouse.moveTo(tester.getCenter(_row));
      await tester.pump();
      return mouse.removePointer;
    case _State.pressed:
      final touch = await tester.startGesture(tester.getCenter(_row));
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

({Color face, Color title, Color secondary}) _expected(
  ColorScheme s,
  _State state, {
  required bool selected,
}) {
  const clear = Color(0x00000000);
  final dark = s.brightness == Brightness.dark;
  final selectedFace = dark ? s.secondaryContainer : s.secondaryFixedDim;
  final onSelected = dark ? s.onSecondaryContainer : s.onSecondaryFixed;
  final base = selected ? selectedFace : clear;
  final title = selected ? onSelected : s.onSurface;
  final secondary = selected ? onSelected : s.onSurfaceVariant;
  return switch (state) {
    _State.rest || _State.focused => (
      face: base,
      title: title,
      secondary: secondary,
    ),
    _State.hover => (
      face: _over(0.06, s.onSurface, base),
      title: title,
      secondary: secondary,
    ),
    _State.pressed => (
      face: _over(0.12, s.onSurface, base),
      title: title,
      secondary: secondary,
    ),
    _State.disabled => (
      face: selected ? base.withValues(alpha: base.a * 0.5) : clear,
      title: s.onSurface.withValues(alpha: 0.38),
      secondary: s.onSurface.withValues(alpha: 0.38),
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
                  child: CruxListRow(
                    leading: const Icon(Icons.description_outlined),
                    title: const Text('counter.v'),
                    subtitle: const Text('rtl/counter.v'),
                    trailing: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text('42 lines'),
                        Icon(Icons.chevron_right),
                      ],
                    ),
                    selected: selected,
                    enabled: state != _State.disabled,
                    onTap: () {},
                  ),
                ),
              );
              final end = await _drive(tester, state);
              final want = _expected(
                _scheme(tester),
                state,
                selected: selected,
              );
              expect(_face(tester), want.face, reason: 'face');
              expect(
                _textColor(tester, 'counter.v'),
                want.title,
                reason: 'title',
              );
              expect(
                _textColor(tester, 'rtl/counter.v'),
                want.secondary,
                reason: 'subtitle',
              );
              expect(
                IconTheme.of(
                  tester.element(find.byIcon(Icons.description_outlined)),
                ).color,
                want.secondary,
                reason: 'leading',
              );
              expect(
                _textColor(tester, '42 lines'),
                want.secondary,
                reason: 'trailing text',
              );
              final trailingGlyph = IconTheme.of(
                tester.element(find.byIcon(Icons.chevron_right)),
              );
              expect(
                trailingGlyph.color,
                want.secondary,
                reason: 'trailing glyph',
              );
              expect(trailingGlyph.size, 16, reason: 'trailing glyph size');
              expect(_ring(tester).focused, state == _State.focused);
              await end();
            });
          }
        }
      }
    }

    testWidgets('a row without onTap takes no hover', (tester) async {
      await tester.pumpWidget(
        _host(child: const CruxListRow(title: Text('Clock domains'))),
      );
      final end = await _drive(tester, _State.hover);
      expect(_face(tester), const Color(0x00000000));
      await end();
    });
  });

  group('size', () {
    testWidgets('24 px for one line, 40 px with a subtitle', (tester) async {
      await tester.pumpWidget(
        _host(child: const CruxListRow(title: Text('One line'))),
      );
      expect(tester.getSize(_row).height, 24);
      await tester.pumpWidget(
        _host(
          child: const CruxListRow(
            title: Text('Two lines'),
            subtitle: Text('the second'),
          ),
        ),
      );
      expect(tester.getSize(_row).height, 40);
    });

    testWidgets('off a desktop theme: 48 px for one line, 64 px with a '
        'subtitle, and the whole height takes the tap', (tester) async {
      // No CruxDesktopTokens: the phone and tablet layout, where Material's
      // ListTile was 48 px for one line and 64 px for two.
      var taps = 0;
      Widget phone(Widget row) => MaterialApp(
        home: Scaffold(
          body: Center(child: SizedBox(width: 320, child: row)),
        ),
      );
      await tester.pumpWidget(
        phone(CruxListRow(title: const Text('One line'), onTap: () => taps++)),
      );
      expect(tester.getSize(_row).height, kCruxListRowTouchHeight);
      expect(kCruxListRowTouchHeight, kMinInteractiveDimension);
      // 2 px inside the top edge is still the row.
      await tester.tapAt(tester.getTopLeft(_row) + const Offset(40, 2));
      expect(taps, 1);
      await tester.pumpWidget(
        phone(
          const CruxListRow(
            title: Text('Two lines'),
            subtitle: Text('the second'),
          ),
        ),
      );
      expect(tester.getSize(_row).height, kCruxListRowTouchTwoLineHeight);
      expect(kCruxListRowTouchTwoLineHeight, 64);
    });

    testWidgets('long text ellipsizes on one line; the row never grows', (
      tester,
    ) async {
      final long = List<String>.filled(30, 'word').join(' ');
      await tester.pumpWidget(
        _host(
          child: CruxListRow(
            title: Text(long),
            subtitle: Text(long),
            trailing: const Icon(Icons.chevron_right),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(tester.getSize(_row).height, 40);
      final title = tester.widget<RichText>(
        find
            .descendant(
              of: find.text(long).first,
              matching: find.byType(RichText),
            )
            .first,
      );
      expect(title.maxLines, 1);
      expect(title.overflow, TextOverflow.ellipsis);
    });

    testWidgets('a two-line row grows with the text scale and never '
        'overflows', (tester) async {
      // At 1.5x the 13 px title and the 12 px subtitle need more than the
      // 40 px two-line height; the row takes the room instead of clipping.
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        _host(
          child: CruxListRow(
            title: const Text('Two lines'),
            subtitle: const Text('the second'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {},
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(tester.getSize(_row).height, greaterThan(40));
      final row = tester.getRect(_row);
      expect(
        tester.getRect(find.text('the second')).bottom,
        lessThanOrEqualTo(row.bottom),
      );
    });

    testWidgets('a bounded parent does not stretch the row', (tester) async {
      // Loose constraints up to the window's height: the row keeps 24 px.
      await tester.pumpWidget(
        MaterialApp(
          theme: _theme(Brightness.dark),
          home: const Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: 300, child: CruxListRow(title: Text('Row'))),
          ),
        ),
      );
      expect(tester.getSize(_row).height, 24);
    });

    testWidgets('the leading slot is at least 20 px, with a 16 px glyph', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          child: const CruxListRow(
            leading: Icon(Icons.folder_outlined),
            title: Text('rtl'),
          ),
        ),
      );
      expect(tester.getSize(find.byIcon(Icons.folder_outlined)).width, 16);
      final glyph = tester.getRect(find.byIcon(Icons.folder_outlined));
      final title = tester.getRect(find.text('rtl'));
      // 8 px padding, a 20 px slot, an 8 px gap.
      expect(title.left - tester.getRect(_row).left, 8 + 20 + 8);
      expect(glyph.left - tester.getRect(_row).left, greaterThanOrEqualTo(8));
    });
  });

  group('keyboard and pointer', () {
    testWidgets('a click, Space and Enter activate a tappable row', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        _host(
          child: CruxListRow(title: const Text('Open'), onTap: () => taps++),
        ),
      );
      await tester.tap(_row);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(taps, 3);
    });

    testWidgets('a disabled row ignores clicks and keys', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _host(
          child: CruxListRow(
            title: const Text('Open'),
            enabled: false,
            onTap: () => taps++,
          ),
        ),
      );
      await tester.tap(_row, warnIfMissed: false);
      final walk = await walkFocus(tester);
      expect(walk.stops.map((s) => s.line), isNot(contains(contains('Open'))));
      expect(taps, 0);
    });

    testWidgets('a trailing button takes its own click, not the row', (
      tester,
    ) async {
      var rowTaps = 0;
      var buttonTaps = 0;
      await tester.pumpWidget(
        _host(
          child: CruxListRow(
            title: const Text('counter.v'),
            onTap: () => rowTaps++,
            trailing: CruxIconButton(
              icon: const Icon(Icons.close),
              tooltip: 'Remove',
              onPressed: () => buttonTaps++,
            ),
          ),
        ),
      );
      // The button draws its own 18 px glyph; the row's 16 px trailing
      // style does not reach it.
      expect(IconTheme.of(tester.element(find.byIcon(Icons.close))).size, 18);
      await tester.tap(find.byType(CruxIconButton));
      await tester.pumpAndSettle();
      expect(buttonTaps, 1);
      expect(rowTaps, 0);
    });

    testWidgets('the ring is inset, shows on keyboard focus only and never '
        'moves layout', (tester) async {
      await tester.pumpWidget(
        _host(
          child: CruxListRow(title: const Text('Open'), onTap: () {}),
        ),
      );
      await tester.tap(_row);
      await tester.pump();
      expect(_ring(tester).focused, isFalse);
      final before = tester.getRect(_row);
      final after = tester.getRect(find.text('After'));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(_ring(tester).focused, isTrue);
      expect(_ring(tester).inset, isTrue);
      expect(tester.getRect(_row), before);
      expect(tester.getRect(find.text('After')), after);
    });

    testWidgets(
      'the click cursor on Windows and Linux',
      (tester) async {
        await tester.pumpWidget(
          _host(
            child: CruxListRow(title: const Text('Open'), onTap: () {}),
          ),
        );
        final mouse = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
        );
        await mouse.addPointer(location: tester.getCenter(_row));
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
            child: CruxListRow(title: const Text('Open'), onTap: () {}),
          ),
        );
        final mouse = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
        );
        await mouse.addPointer(location: tester.getCenter(_row));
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
    testWidgets('one button per row, title and subtitle read together', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(
          child: CruxListRow(
            title: const Text('counter.v'),
            subtitle: const Text('rtl/counter.v'),
            selected: true,
            onTap: () {},
          ),
        ),
      );
      expect(
        tester.getSemantics(_row),
        matchesSemantics(
          label: 'counter.v\nrtl/counter.v',
          isButton: true,
          hasSelectedState: true,
          isSelected: true,
          hasEnabledState: true,
          isEnabled: true,
          isFocusable: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );
      handle.dispose();
    });

    testWidgets('an inert row is text; its trailing switch keeps its node', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(
          child: CruxListRow(
            title: const Text('Cross-probe'),
            trailing: CruxSwitch(
              value: true,
              semanticLabel: 'Broadcast selection automatically',
              onChanged: (_) {},
            ),
          ),
        ),
      );
      final row = tester.getSemantics(_row);
      expect(row.label, 'Cross-probe');
      expect(row.flagsCollection.isButton, isFalse);
      expect(row.childrenCount, 1);
      expect(
        tester.getSemantics(find.byType(CruxSwitch)),
        matchesSemantics(
          label: 'Broadcast selection automatically',
          hasToggledState: true,
          isToggled: true,
          hasEnabledState: true,
          isEnabled: true,
          isFocusable: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );
      handle.dispose();
    });

    testWidgets('focus walk: a list of rows', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          theme: _theme(Brightness.dark),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 320,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    CruxListRow(
                      leading: const Icon(Icons.description_outlined),
                      title: const Text('counter.v'),
                      subtitle: const Text('rtl/counter.v'),
                      selected: true,
                      onTap: () {},
                    ),
                    CruxListRow(
                      title: const Text('alu.v'),
                      subtitle: const Text('rtl/alu.v'),
                      onTap: () {},
                    ),
                    CruxListRow(
                      title: const Text('top.v'),
                      enabled: false,
                      onTap: () {},
                    ),
                    const CruxListRow(title: Text('3 files')),
                    CruxListRow(
                      title: const Text('Cross-probe'),
                      trailing: CruxSwitch(
                        value: false,
                        semanticLabel: 'Broadcast selection automatically',
                        onChanged: (_) {},
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      final walk = await walkFocus(tester);
      expectCleanFocusWalk(walk);
      expectFocusWalkGolden(walk, 'test/goldens/crux_list_row.txt');
      handle.dispose();
    });
  });
}
