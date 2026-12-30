// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

// The shared split row: drag, minimum widths, double-click reset, RTL, the
// bar's colours (tokens, fallbacks, high contrast), the locked layout, and
// a divider that is pointer-only.
//
// Expected widths are derived by hand from the row's geometry: a row W wide
// has a 12 dp divider, so the panes share U = W - 12; the first pane is
// U * fraction, clamped so neither pane is under 240 dp.

import 'package:crux_material/crux_material.dart';
import 'package:crux_theme/crux_theme.dart' show CruxChromeColors;
import 'package:crux_workspace/crux_workspace.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

const Key _first = ValueKey('first');
const Key _second = ValueKey('second');
const Key _splitter = ValueKey('paneSplitter');
const Key _bar = ValueKey('paneSplitterBar');

// 1012 wide: the panes share U = 1000, so a fraction times 1000 is a width.
const double _rowWidth = 1012;

Future<void> _pump(
  WidgetTester tester, {
  double? fraction,
  ValueChanged<double?>? onFractionChanged,
  PaneSplitLockedLayout? lockedLayout,
  TextDirection direction = TextDirection.ltr,
  bool highContrast = false,
  CruxChromeColors? chrome,
  double width = _rowWidth,
}) async {
  tester.view
    ..physicalSize = Size(width, 600)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(
        extensions: [?chrome],
      ),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(highContrast: highContrast),
        child: child!,
      ),
      home: Directionality(
        textDirection: direction,
        child: Scaffold(
          body: CruxResizablePaneRow(
            fraction: fraction,
            onFractionChanged: onFractionChanged,
            lockedLayout: lockedLayout,
            children: const [
              ColoredBox(key: _first, color: Color(0xFF223344)),
              ColoredBox(key: _second, color: Color(0xFF443322)),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

double _width(WidgetTester tester, Key key) =>
    tester.getSize(find.byKey(key)).width;

Color? _barColor(WidgetTester tester) =>
    tester.widget<Container>(find.byKey(_bar)).color;

Future<void> _drag(WidgetTester tester, double dx) async {
  final gesture = await tester.startGesture(
    tester.getCenter(find.byKey(_splitter)),
    kind: PointerDeviceKind.mouse,
  );
  // Past the drag slop first, then the distance under test, in steps.
  for (var i = 0; i < 10; i++) {
    await gesture.moveBy(Offset(dx / 10, 0));
    await tester.pump();
  }
  await gesture.up();
  await tester.pump();
  // Let the double-tap recogniser's timeout run out, as it would before a
  // second press could count as a double-click.
  await tester.pump(kDoubleTapTimeout);
}

void main() {
  testWidgets('even split by default, divider between the panes', (
    tester,
  ) async {
    await _pump(tester);
    expect(_width(tester, _first), 500);
    expect(_width(tester, _second), 500);
    expect(tester.getSize(find.byKey(_splitter)).width, 12);
    expect(tester.getSize(find.byKey(_bar)).width, 6);
    expect(
      tester.getTopLeft(find.byKey(_splitter)).dx,
      tester.getTopRight(find.byKey(_first)).dx,
    );
  });

  testWidgets("a stored fraction sets the first pane's share", (
    tester,
  ) async {
    await _pump(tester, fraction: 0.3);
    expect(_width(tester, _first), 300);
    expect(_width(tester, _second), 700);
  });

  testWidgets('a drag moves width between the panes and reports once, at '
      'the end', (tester) async {
    final reported = <double?>[];
    await _pump(tester, onFractionChanged: reported.add);
    // The first move absorbs the touch slop under the default start
    // behaviour, so measure the drag from what the panes did.
    await _drag(tester, 200);
    final first = _width(tester, _first);
    expect(first, greaterThan(500));
    expect(first, lessThanOrEqualTo(700));
    expect(first + _width(tester, _second), 1000);
    expect(reported, hasLength(1));
    expect(reported.single, closeTo(first / 1000, 1e-9));
  });

  testWidgets('a drag left narrows the first pane', (tester) async {
    await _pump(tester);
    await _drag(tester, -200);
    expect(_width(tester, _first), lessThan(500));
  });

  testWidgets('moves that arrive within one frame all count', (tester) async {
    // A high-poll mouse can deliver several move events before the next
    // frame rebuilds the row; each must add to the last, not restart from
    // the width of the last build.
    await _pump(tester);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(_splitter)),
      kind: PointerDeviceKind.mouse,
    );
    // Past the drag slop, then measure from where the panes are.
    await gesture.moveBy(const Offset(20, 0));
    await tester.pump();
    final before = _width(tester, _first);

    await gesture.moveBy(const Offset(50, 0));
    await gesture.moveBy(const Offset(50, 0));
    await tester.pump();
    expect(_width(tester, _first), before + 100);

    await gesture.up();
    await tester.pump(kDoubleTapTimeout);
  });

  testWidgets('neither pane goes below 240 dp', (tester) async {
    final reported = <double?>[];
    await _pump(tester, onFractionChanged: reported.add);
    await _drag(tester, -900);
    expect(_width(tester, _first), 240);
    expect(_width(tester, _second), 760);
    expect(reported.single, closeTo(0.24, 1e-9));

    await _drag(tester, 1500);
    expect(_width(tester, _second), 240);
    expect(_width(tester, _first), 760);
    expect(reported.last, closeTo(0.76, 1e-9));
  });

  testWidgets('a stored fraction under the minimum is clamped on screen', (
    tester,
  ) async {
    await _pump(tester, fraction: 0.05);
    expect(_width(tester, _first), 240);
  });

  testWidgets('a row too narrow for two minimums splits evenly and does '
      'not move', (tester) async {
    final reported = <double?>[];
    // U = 400, under 2 x 240.
    await _pump(tester, width: 412, onFractionChanged: reported.add);
    expect(_width(tester, _first), 200);
    await _drag(tester, 150);
    expect(_width(tester, _first), 200);
    expect(reported, isEmpty);
  });

  testWidgets('a double-click restores the even split and reports null', (
    tester,
  ) async {
    final reported = <double?>[];
    await _pump(tester, fraction: 0.3, onFractionChanged: reported.add);
    expect(_width(tester, _first), 300);
    await tester.tap(find.byKey(_splitter), kind: PointerDeviceKind.mouse);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byKey(_splitter), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(_width(tester, _first), 500);
    expect(reported, <double?>[null]);
  });

  testWidgets('a new fraction from outside replaces the local one', (
    tester,
  ) async {
    await _pump(tester, fraction: 0.3);
    await _pump(tester, fraction: 0.6);
    expect(_width(tester, _first), 600);
    await _pump(tester);
    expect(_width(tester, _first), 500);
  });

  group('right to left', () {
    testWidgets('the first pane is on the right', (tester) async {
      await _pump(tester, fraction: 0.3, direction: TextDirection.rtl);
      expect(_width(tester, _first), 300);
      expect(
        tester.getTopLeft(find.byKey(_first)).dx,
        greaterThan(tester.getTopLeft(find.byKey(_second)).dx),
      );
      expect(tester.getTopRight(find.byKey(_first)).dx, _rowWidth);
    });

    testWidgets('a drag to the left widens the first pane, so the divider '
        'follows the pointer', (tester) async {
      final reported = <double?>[];
      await _pump(
        tester,
        direction: TextDirection.rtl,
        onFractionChanged: reported.add,
      );
      final before = tester.getCenter(find.byKey(_splitter)).dx;
      await _drag(tester, -200);
      final after = tester.getCenter(find.byKey(_splitter)).dx;
      expect(after, lessThan(before));
      expect(_width(tester, _first), greaterThan(500));
      expect(reported.single, greaterThan(0.5));
    });
  });

  group('colours', () {
    testWidgets('outlineVariant at rest and primary on hover, without '
        'chrome tokens', (tester) async {
      await _pump(tester);
      final scheme = Theme.of(tester.element(find.byKey(_bar))).colorScheme;
      expect(_barColor(tester), scheme.outlineVariant);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(find.byKey(_splitter)));
      await tester.pump();
      expect(_barColor(tester), scheme.primary);

      await mouse.moveTo(tester.getCenter(find.byKey(_first)));
      await tester.pump();
      expect(_barColor(tester), scheme.outlineVariant);
    });

    testWidgets('the splitter chrome tokens when the theme sets them', (
      tester,
    ) async {
      const rest = Color(0xFF00AA00);
      const hover = Color(0xFFAA00AA);
      await _pump(
        tester,
        chrome: const CruxChromeColors(splitter: rest, splitterHover: hover),
      );
      expect(_barColor(tester), rest);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(find.byKey(_splitter)));
      await tester.pump();
      expect(_barColor(tester), hover);
    });

    testWidgets('high contrast: outline at rest and primary while dragged, '
        'over any chrome token', (tester) async {
      await _pump(
        tester,
        highContrast: true,
        chrome: const CruxChromeColors(
          splitter: Color(0xFF101010),
          splitterHover: Color(0xFF202020),
        ),
      );
      final scheme = Theme.of(tester.element(find.byKey(_bar))).colorScheme;
      expect(_barColor(tester), scheme.outline);

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(_splitter)),
      );
      await gesture.moveBy(const Offset(40, 0));
      await tester.pump();
      expect(_barColor(tester), scheme.primary);
      await gesture.up();
      await tester.pump(kDoubleTapTimeout);
      expect(_barColor(tester), scheme.outline);
    });
  });

  group('locked layout', () {
    CruxLockedPaneSplit lock(double width) =>
        CruxLockedPaneSplit(startWidth: 450, gap: 112, endWidth: width - 562);

    testWidgets('fixes the widths, hides the bar, and ignores drag and '
        'double-click', (tester) async {
      final reported = <double?>[];
      await _pump(
        tester,
        fraction: 0.3,
        lockedLayout: lock,
        onFractionChanged: reported.add,
      );
      expect(_width(tester, _first), 450);
      expect(_width(tester, _second), 450);
      expect(tester.getSize(find.byKey(_splitter)).width, 112);
      expect(tester.getSize(find.byKey(_bar)).width, 0);

      await _drag(tester, 200);
      expect(_width(tester, _first), 450);
      await tester.tap(find.byKey(_splitter));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.byKey(_splitter));
      await tester.pumpAndSettle();
      expect(reported, isEmpty);
    });

    testWidgets('the panes are not remounted when the lock comes and goes', (
      tester,
    ) async {
      await _pump(tester, fraction: 0.3);
      final element = tester.element(find.byKey(_first));
      await _pump(tester, fraction: 0.3, lockedLayout: lock);
      expect(tester.element(find.byKey(_first)), same(element));
      await _pump(tester, fraction: 0.3);
      expect(tester.element(find.byKey(_first)), same(element));
      expect(_width(tester, _first), 300);
    });

    testWidgets('a null from the callback leaves the divider in charge', (
      tester,
    ) async {
      await _pump(tester, fraction: 0.3, lockedLayout: (_) => null);
      expect(_width(tester, _first), 300);
      expect(tester.getSize(find.byKey(_bar)).width, 6);
    });
  });

  testWidgets('pointer-only: the divider adds no semantics node and no '
      'scroll actions', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester);
    final scrolls = find.semantics.byPredicate((node) {
      final data = node.getSemanticsData();
      return data.hasAction(SemanticsAction.scrollLeft) ||
          data.hasAction(SemanticsAction.scrollRight);
    });
    expect(scrolls, findsNothing);
    final splitterNode = tester.getSemantics(find.byKey(_splitter));
    // The nearest node is an ancestor's, not one of the divider's own.
    expect(splitterNode.rect.width, greaterThan(12));
    handle.dispose();
  });

  testWidgets('one child or three are an even row', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: CruxResizablePaneRow(
          children: [
            ColoredBox(key: _first, color: Color(0xFF000000)),
            ColoredBox(key: _second, color: Color(0xFF000000)),
            ColoredBox(key: ValueKey('third'), color: Color(0xFF000000)),
          ],
        ),
      ),
    );
    expect(find.byKey(_splitter), findsNothing);
    expect(_width(tester, _first), _width(tester, _second));
  });
}
