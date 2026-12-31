// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

// A click on pane content next to a divider reaches the content.
//
// `panes` hit-tests a resizer before the panes on both sides of it, so any
// hit area wider than the visible bar takes clicks meant for the content
// beside every divider: a right-click just inside a dock never opened the
// row's menu. These tests click a couple of pixels either side of each of
// the three dividers (left | center, center | right, center / bottom) and
// check the pane under the pointer got the click, then check the bar itself
// still drags.

import 'package:crux_ide_layout/crux_ide_layout.dart';
import 'package:crux_material/crux_material.dart';
import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter_test/flutter_test.dart';

class _Layout implements IdePanelLayout {
  @override
  bool leftVisible = true;
  @override
  bool rightVisible = true;
  @override
  bool bottomVisible = true;
  @override
  PaneSize? leftSize = PaneSize.pixel(200);
  @override
  PaneSize? rightSize = PaneSize.pixel(200);
  @override
  PaneSize? bottomSize = PaneSize.pixel(150);
}

class _Sink implements IdePanelLayoutSink {
  @override
  void setLeftVisible({required bool visible}) {}
  @override
  void setRightVisible({required bool visible}) {}
  @override
  void setBottomVisible({required bool visible}) {}
  @override
  void setLeftSize(double pixels) {}
  @override
  void setRightSize(double pixels) {}
  @override
  void setBottomSize(double pixels) {}
}

/// Every click a pane received, as `<pane> <primary|secondary>`.
final List<String> _clicks = [];

/// A pane that fills its region and records the clicks it gets.
Widget _pane(String name) => GestureDetector(
  key: Key(name),
  behavior: HitTestBehavior.opaque,
  onTap: () => _clicks.add('$name primary'),
  onSecondaryTap: () => _clicks.add('$name secondary'),
  child: const SizedBox.expand(),
);

Future<void> _pump(WidgetTester tester) async {
  tester.view
    ..physicalSize = const Size(1000, 700)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  _clicks.clear();
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: CruxIdeLayout(
          layout: _Layout(),
          sink: _Sink(),
          leftBuilder: (context, _) => _pane('left'),
          centerBuilder: (context, _) => _pane('center'),
          rightBuilder: (context, _) => _pane('right'),
          bottomBuilder: (context, _) => _pane('bottom'),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Clicks [at] with [secondary] or the primary button and returns the
/// clicks the panes recorded for it.
Future<List<String>> _clickAt(
  WidgetTester tester,
  Offset at, {
  required bool secondary,
}) async {
  _clicks.clear();
  await tester.tapAt(at, buttons: secondary ? kSecondaryButton : 1);
  // Past the double-tap window a resizer would otherwise hold the tap in.
  await tester.pump(const Duration(milliseconds: 400));
  return List.of(_clicks);
}

/// How far from a divider each click lands: inside the content, and inside
/// the 12 px hit area the theme passed before the hit area followed the bar.
const _inset = 2.0;

void main() {
  for (final secondary in const [true, false]) {
    final button = secondary ? 'secondary' : 'primary';

    testWidgets('a $button click beside the left divider reaches the pane '
        'it lands on', (tester) async {
      await _pump(tester);
      final left = tester.getRect(find.byKey(const Key('left')));
      final center = tester.getRect(find.byKey(const Key('center')));
      // The divider sits between the two panes.
      expect(center.left, greaterThan(left.right));
      expect(
        await _clickAt(
          tester,
          Offset(left.right - _inset, left.center.dy),
          secondary: secondary,
        ),
        ['left $button'],
      );
      expect(
        await _clickAt(
          tester,
          Offset(center.left + _inset, center.center.dy),
          secondary: secondary,
        ),
        ['center $button'],
      );
    });

    testWidgets('a $button click beside the right divider reaches the pane '
        'it lands on', (tester) async {
      await _pump(tester);
      final center = tester.getRect(find.byKey(const Key('center')));
      final right = tester.getRect(find.byKey(const Key('right')));
      expect(right.left, greaterThan(center.right));
      expect(
        await _clickAt(
          tester,
          Offset(center.right - _inset, center.center.dy),
          secondary: secondary,
        ),
        ['center $button'],
      );
      expect(
        await _clickAt(
          tester,
          Offset(right.left + _inset, right.center.dy),
          secondary: secondary,
        ),
        ['right $button'],
      );
    });

    testWidgets('a $button click beside the bottom divider reaches the pane '
        'it lands on', (tester) async {
      await _pump(tester);
      final center = tester.getRect(find.byKey(const Key('center')));
      final bottom = tester.getRect(find.byKey(const Key('bottom')));
      expect(bottom.top, greaterThan(center.bottom));
      expect(
        await _clickAt(
          tester,
          Offset(center.center.dx, center.bottom - _inset),
          secondary: secondary,
        ),
        ['center $button'],
      );
      expect(
        await _clickAt(
          tester,
          Offset(bottom.center.dx, bottom.top + _inset),
          secondary: secondary,
        ),
        ['bottom $button'],
      );
    });
  }

  testWidgets('the visible bar still drags', (tester) async {
    await _pump(tester);
    final left = tester.getRect(find.byKey(const Key('left')));
    final center = tester.getRect(find.byKey(const Key('center')));
    final bar = Offset((left.right + center.left) / 2, left.center.dy);
    await tester.dragFrom(bar, const Offset(40, 0));
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byKey(const Key('left'))).width,
      moreOrLessEquals(left.width + 40, epsilon: 1),
    );
  });

  testWidgets('the bottom bar still drags', (tester) async {
    await _pump(tester);
    final center = tester.getRect(find.byKey(const Key('center')));
    final bottom = tester.getRect(find.byKey(const Key('bottom')));
    final bar = Offset(center.center.dx, (center.bottom + bottom.top) / 2);
    await tester.dragFrom(bar, const Offset(0, -30));
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byKey(const Key('bottom'))).height,
      moreOrLessEquals(bottom.height + 30, epsilon: 1),
    );
  });
}
