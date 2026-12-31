// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

// Ported from the labelled radio LintCrux wrote for its RadioListTile sites,
// with the disabled, arrow-key, re-choose and touch-layout cases the other
// product copies carried. Expected colours come from the ColorScheme roles
// the owned controls draw with: `onSurface` for the title,
// `onSurfaceVariant` for the subtitle, `onSurface` at 38 % disabled.

import 'dart:ui' show CheckedState, Tristate;

import 'package:crux_ide_layout/crux_ide_layout.dart';
import 'package:crux_material/crux_material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';

enum _Pick { first, second, third }

ThemeData _desktop() => ThemeData(
  colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF5C6BC0)),
  extensions: const <ThemeExtension<dynamic>>[CruxDesktopTokens()],
);

Widget _host({
  required _Pick? value,
  required ValueChanged<_Pick?> onChanged,
  String? subtitle,
  bool thirdEnabled = true,
  ThemeData? theme,
}) => MaterialApp(
  theme: theme ?? _desktop(),
  home: Scaffold(
    body: SizedBox(
      width: 320,
      child: RadioGroup<_Pick>(
        groupValue: value,
        onChanged: onChanged,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const CruxLabelledRadio<_Pick>(value: _Pick.first, title: 'First'),
            CruxLabelledRadio<_Pick>(
              value: _Pick.second,
              title: 'Second',
              subtitle: subtitle,
            ),
            CruxLabelledRadio<_Pick>(
              value: _Pick.third,
              title: 'Third',
              enabled: thirdEnabled,
            ),
          ],
        ),
      ),
    ),
  ),
);

Finder _radio(int index) => find.byType(CruxRadio<_Pick>).at(index);

/// Whether the primary focus sits inside the radio at [index].
bool _focusIn(int index) {
  final focus = FocusManager.instance.primaryFocus?.context;
  if (focus == null) return false;
  return find
      .descendant(of: _radio(index), matching: find.byType(Focus))
      .evaluate()
      .any((e) => e == focus || e.widget == focus.widget);
}

Color _textColor(WidgetTester tester, String text) => tester
    .widget<RichText>(
      find.descendant(of: find.text(text), matching: find.byType(RichText)),
    )
    .text
    .style!
    .color!;

void main() {
  group('pointer', () {
    testWidgets('a click on the text chooses the value, as the tile did', (
      tester,
    ) async {
      _Pick? chosen;
      await tester.pumpWidget(
        _host(value: _Pick.first, onChanged: (v) => chosen = v),
      );
      await tester.tap(find.text('Second'));
      await tester.pump();
      expect(chosen, _Pick.second);
    });

    testWidgets('a click on the radio itself chooses it too', (tester) async {
      _Pick? chosen;
      await tester.pumpWidget(
        _host(value: _Pick.first, onChanged: (v) => chosen = v),
      );
      await tester.tap(_radio(1));
      await tester.pump();
      expect(chosen, _Pick.second);
    });

    testWidgets('a click on the text of the chosen value does nothing', (
      tester,
    ) async {
      final calls = <_Pick?>[];
      await tester.pumpWidget(_host(value: _Pick.first, onChanged: calls.add));
      await tester.tap(find.text('First'));
      await tester.pump();
      expect(calls, isEmpty);
    });

    testWidgets('a disabled choice ignores clicks on its text and radio', (
      tester,
    ) async {
      final calls = <_Pick?>[];
      await tester.pumpWidget(
        _host(value: _Pick.first, onChanged: calls.add, thirdEnabled: false),
      );
      await tester.tap(find.text('Third'));
      await tester.tap(_radio(2));
      await tester.pump();
      expect(calls, isEmpty);
    });
  });

  group('look', () {
    testWidgets('title onSurface, subtitle onSurfaceVariant, disabled 38 %', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          value: _Pick.first,
          onChanged: (_) {},
          subtitle: 'Careful',
          thirdEnabled: false,
        ),
      );
      final s = Theme.of(tester.element(find.text('First'))).colorScheme;
      expect(_textColor(tester, 'First'), s.onSurface);
      expect(_textColor(tester, 'Careful'), s.onSurfaceVariant);
      expect(_textColor(tester, 'Third'), s.onSurface.withValues(alpha: 0.38));
    });

    testWidgets('off a desktop theme the radio sits in its 48 px target and '
        'the text lines up with its middle', (tester) async {
      await tester.pumpWidget(
        _host(value: _Pick.first, onChanged: (_) {}, theme: ThemeData()),
      );
      expect(
        tester.getSize(_radio(0)),
        const Size.square(kMinInteractiveDimension),
      );
      final radio = tester.getCenter(_radio(0)).dy;
      final title = tester.getCenter(find.text('First')).dy;
      expect((radio - title).abs(), lessThan(4));
    });
  });

  group('keyboard', () {
    testWidgets('Tab lands on the radio, never on the text', (tester) async {
      await tester.pumpWidget(_host(value: _Pick.first, onChanged: (_) {}));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(_focusIn(0), isTrue, reason: 'the first Tab lands on the radio');
      // A radio group is one Tab stop, so a second Tab finds no other stop
      // in the group: the text is not one, and focus wraps to the radio.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(_focusIn(0), isTrue, reason: 'the text is not a Tab stop');
      expect(_focusIn(1), isFalse, reason: 'the group is one Tab stop');
    });

    testWidgets('the arrow keys move the choice, skipping a disabled one', (
      tester,
    ) async {
      var value = _Pick.first;
      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) => _host(
            value: value,
            onChanged: (v) => setState(() => value = v!),
            thirdEnabled: false,
          ),
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(value, _Pick.second);
      expect(_focusIn(1), isTrue);
      // Third is disabled: the next arrow wraps to First.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(value, _Pick.first);
      expect(_focusIn(0), isTrue);
    });
  });

  group('screen reader', () {
    testWidgets('one radio per choice, named by its title and subtitle, and '
        'the chosen one is checked', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(value: _Pick.first, onChanged: (_) {}, subtitle: 'Careful'),
      );
      expect(find.byType(CruxRadio<_Pick>), findsNWidgets(3));
      final first = tester.getSemantics(_radio(0));
      final second = tester.getSemantics(_radio(1));
      expect(first.flagsCollection.isChecked, CheckedState.isTrue);
      expect(first.flagsCollection.isInMutuallyExclusiveGroup, isTrue);
      expect(first.label, 'First');
      expect(second.flagsCollection.isChecked, CheckedState.isFalse);
      expect(second.label, 'Second. Careful');
      // The visible text adds no second node of its own.
      expect(find.bySemanticsLabel('Second'), findsNothing);
      expect(find.bySemanticsLabel('Careful'), findsNothing);
      handle.dispose();
    });

    testWidgets('a disabled choice is a disabled radio', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(value: _Pick.first, onChanged: (_) {}, thirdEnabled: false),
      );
      final third = tester.getSemantics(_radio(2));
      expect(third.label, 'Third');
      expect(third.flagsCollection.isEnabled, Tristate.isFalse);
      handle.dispose();
    });
  });
}
