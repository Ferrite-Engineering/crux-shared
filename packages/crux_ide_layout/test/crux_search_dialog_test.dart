// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_ide_layout/crux_ide_layout.dart';
import 'package:crux_material/crux_material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _pumpDialog(
  WidgetTester tester, {
  required List<String> Function(String query) search,
  required ValueChanged<String> onActivate,
  Widget Function(BuildContext, VoidCallback refresh)? headerBuilder,
  ThemeData? theme,
  bool twoLine = false,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: theme,
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => CruxSearchDialog<String>(
                  title: 'Search',
                  hintText: 'Type to search',
                  emptyLabel: 'No matches',
                  search: search,
                  headerBuilder: headerBuilder,
                  fieldKey: const ValueKey('searchField'),
                  rowBuilder:
                      (
                        context,
                        result, {
                        required highlighted,
                        required onActivate,
                      }) => CruxSearchResultTile(
                        title: result,
                        subtitle: twoLine ? 'in $result' : null,
                        trailingChipLabel: twoLine ? 'Net' : null,
                        highlighted: highlighted,
                        onTap: onActivate,
                      ),
                  onActivateResult: onActivate,
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(find.byKey(const ValueKey('searchField')), text);
  // Let the keystroke debounce elapse.
  await tester.pump(kCruxSearchDebounceInterval * 2);
}

void main() {
  testWidgets('debounced search renders result rows', (tester) async {
    final queries = <String>[];
    await _pumpDialog(
      tester,
      search: (q) {
        queries.add(q);
        return ['alpha', 'beta'];
      },
      onActivate: (_) {},
    );
    await tester.enterText(find.byKey(const ValueKey('searchField')), 'a');
    // Before the debounce elapses no search has run.
    expect(queries, isEmpty);
    await tester.pump(kCruxSearchDebounceInterval * 2);
    expect(queries, ['a']);
    expect(find.text('alpha'), findsOneWidget);
    expect(find.text('beta'), findsOneWidget);
  });

  testWidgets('non-empty query with no results shows the empty label', (
    tester,
  ) async {
    await _pumpDialog(tester, search: (_) => [], onActivate: (_) {});
    expect(find.text('No matches'), findsNothing);
    await _type(tester, 'zzz');
    expect(find.text('No matches'), findsOneWidget);
  });

  testWidgets('arrow keys move the highlight and Enter activates the row', (
    tester,
  ) async {
    String? activated;
    await _pumpDialog(
      tester,
      search: (_) => ['alpha', 'beta', 'gamma'],
      onActivate: (r) => activated = r,
    );
    await _type(tester, 'a');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(activated, 'beta');
    // Activation pops the dialog.
    expect(find.byType(CruxSearchDialog<String>), findsNothing);
  });

  testWidgets('Enter with a pending debounce runs the search, not a stale '
      'activation', (tester) async {
    String? activated;
    await _pumpDialog(
      tester,
      search: (q) => q == 'fresh' ? ['fresh-hit'] : ['stale-hit'],
      onActivate: (r) => activated = r,
    );
    await _type(tester, 'stale');
    expect(find.text('stale-hit'), findsOneWidget);
    // Type again but do NOT wait out the debounce; Enter must search.
    await tester.enterText(find.byKey(const ValueKey('searchField')), 'fresh');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(activated, isNull);
    expect(find.text('fresh-hit'), findsOneWidget);
  });

  testWidgets('header refresh re-runs the search immediately', (tester) async {
    var mode = 'one';
    await _pumpDialog(
      tester,
      search: (q) => ['$q-$mode'],
      onActivate: (_) {},
      headerBuilder: (context, refresh) => TextButton(
        onPressed: () {
          mode = 'two';
          refresh();
        },
        child: const Text('toggle'),
      ),
    );
    await _type(tester, 'q');
    expect(find.text('q-one'), findsOneWidget);
    await tester.tap(find.text('toggle'));
    await tester.pump();
    expect(find.text('q-two'), findsOneWidget);
  });

  testWidgets('a header control keeps its own node, not the title', (
    tester,
  ) async {
    // A help link: a focusable glyph named only by its tooltip, with no
    // sibling in the header to keep it apart. The query field is a merged
    // node of its own, so without explicit child nodes the link merged into
    // the dialog's node and took the title as its name.
    final handle = tester.ensureSemantics();
    await _pumpDialog(
      tester,
      search: (_) => [],
      onActivate: (_) {},
      headerBuilder: (context, refresh) => Tooltip(
        message: 'Learn more',
        child: InkWell(
          key: const ValueKey('helpLink'),
          onTap: () {},
          child: const Icon(Icons.help_outline),
        ),
      ),
    );
    final link = tester.getSemantics(find.byKey(const ValueKey('helpLink')));
    expect(link.label, isNot(contains('Search')));
    expect(link.tooltip, 'Learn more');
    final field = tester.getSemantics(
      find.descendant(
        of: find.byKey(const ValueKey('searchField')),
        matching: find.byType(EditableText),
      ),
    );
    expect(field.label, isNot(contains('Search')));
    expect(field.tooltip, isEmpty);
    handle.dispose();
  });

  group('row height', () {
    final desktop = ThemeData(
      extensions: const <ThemeExtension<dynamic>>[CruxDesktopTokens()],
    );
    final results = List<String>.generate(30, (i) => 'result $i');
    Finder rowOf(String result) => find.ancestor(
      of: find.text(result),
      matching: find.byType(CruxListRow),
    );

    testWidgets('40 px on a desktop theme at the normal text size', (
      tester,
    ) async {
      await _pumpDialog(
        tester,
        search: (_) => results,
        onActivate: (_) {},
        theme: desktop,
        twoLine: true,
      );
      await _type(tester, 'r');
      expect(tester.takeException(), isNull);
      expect(tester.getSize(rowOf('result 0')).height, 40);
    });

    testWidgets('rows grow with the text scale; nothing is clipped and the '
        'highlight stays in view', (tester) async {
      // At 1.5x a two-line row needs more than 40 px: a fixed 40 px extent
      // clipped the subtitle (Windows text size 115 % and up did).
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _pumpDialog(
        tester,
        search: (_) => results,
        onActivate: (_) {},
        theme: desktop,
        twoLine: true,
      );
      await _type(tester, 'r');
      expect(tester.takeException(), isNull);
      final first = tester.getRect(rowOf('result 0'));
      expect(first.height, greaterThan(40));
      expect(
        tester.getRect(find.text('in result 0')).bottom,
        lessThanOrEqualTo(first.bottom),
      );

      // Walk the highlight well past the first screenful.
      for (var i = 0; i < 20; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
      }
      final list = tester.getRect(find.byType(ListView));
      final highlighted = tester.getRect(rowOf('result 20'));
      expect(
        tester.widget<CruxListRow>(rowOf('result 20')).selected,
        isTrue,
      );
      expect(highlighted.top, greaterThanOrEqualTo(list.top - 0.01));
      expect(highlighted.bottom, lessThanOrEqualTo(list.bottom + 0.01));

      // And back up past the top of the viewport.
      for (var i = 0; i < 18; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await tester.pump();
      }
      final back = tester.getRect(rowOf('result 2'));
      expect(back.top, greaterThanOrEqualTo(list.top - 0.01));
      expect(back.bottom, lessThanOrEqualTo(list.bottom + 0.01));
    });

    testWidgets('off a desktop theme: a one-line row keeps the 48 px touch '
        'height', (tester) async {
      await _pumpDialog(
        tester,
        search: (_) => ['alpha', 'beta'],
        onActivate: (_) {},
      );
      await _type(tester, 'a');
      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(rowOf('alpha')).height,
        greaterThanOrEqualTo(kCruxListRowTouchHeight),
      );
    });

    testWidgets('off a desktop theme: a two-line row keeps the 64 px touch '
        'height', (tester) async {
      await _pumpDialog(
        tester,
        search: (_) => ['alpha', 'beta'],
        onActivate: (_) {},
        twoLine: true,
      );
      await _type(tester, 'a');
      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(rowOf('alpha')).height,
        greaterThanOrEqualTo(kCruxListRowTouchTwoLineHeight),
      );
    });
  });

  testWidgets('tapping a row activates it and pops', (tester) async {
    String? activated;
    await _pumpDialog(
      tester,
      search: (_) => ['alpha', 'beta'],
      onActivate: (r) => activated = r,
    );
    await _type(tester, 'a');
    await tester.tap(find.text('beta'));
    await tester.pumpAndSettle();
    expect(activated, 'beta');
    expect(find.byType(CruxSearchDialog<String>), findsNothing);
  });
}
