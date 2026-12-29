// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_a11y/crux_a11y_testing.dart';
import 'package:crux_material/crux_material.dart';
import 'package:flutter_test/flutter_test.dart';

class _SliderBox extends StatefulWidget {
  const _SliderBox();
  @override
  State<_SliderBox> createState() => _SliderBoxState();
}

class _SliderBoxState extends State<_SliderBox> {
  double v = 0.3;
  @override
  Widget build(BuildContext context) =>
      Slider(value: v, onChanged: (x) => setState(() => v = x));
}

class _DialogHost extends StatelessWidget {
  const _DialogHost({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: ElevatedButton(
        key: const Key('open'),
        onPressed: () => showDialog<void>(
          context: context,
          builder: (_) => AlertDialog(content: child),
        ),
        child: const Text('open'),
      ),
    ),
  );
}

void main() {
  SemanticsOrphanTestBinding.ensureInitialized();

  testWidgets('records updates and reports none for a plain screen', (
    tester,
  ) async {
    SemanticsOrphanGuard.instance.reset();
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: Center(child: Text('hello'))),
      ),
    );
    await tester.pumpAndSettle();
    handle.dispose();
    expect(SemanticsOrphanGuard.instance.updates, greaterThan(0));
    expect(SemanticsOrphanGuard.instance.orphans, isEmpty);
    SemanticsOrphanGuard.instance.check();
  });

  // The framework stopped serializing the Slider-in-dialog orphan in Flutter
  // 3.50.2 (flutter/flutter#190357), so the guard's detection is proved on
  // hand-built updates in the shape that orphan had: a node with
  // traversalParent -1 that no childrenInTraversalOrder lists. A node listed
  // only by such a node is out of the tree too.
  group('detects the orphans the bridge rejects', () {
    RecordedSemanticsNode node(
      int id, {
      List<int> children = const <int>[],
      int traversalParent = -1,
    }) => RecordedSemanticsNode(
      id: id,
      label: 'n$id',
      identifier: '',
      traversalParent: traversalParent,
      children: children,
    );

    setUp(() {
      SemanticsOrphanGuard.instance
        ..reset()
        ..recordUpdate(<RecordedSemanticsNode>[
          node(0, children: <int>[1]),
          node(1, traversalParent: 0),
        ]);
    });

    test('a well-formed update reports nothing', () {
      SemanticsOrphanGuard.instance.recordUpdate(<RecordedSemanticsNode>[
        node(1, children: <int>[2], traversalParent: 0),
        node(2, traversalParent: 1),
      ]);
      expect(SemanticsOrphanGuard.instance.updates, 2);
      expect(SemanticsOrphanGuard.instance.orphans, isEmpty);
      SemanticsOrphanGuard.instance.check();
    });

    test('a node no childrenInTraversalOrder lists', () {
      SemanticsOrphanGuard.instance.recordUpdate(<RecordedSemanticsNode>[
        node(7),
      ]);
      final orphans = SemanticsOrphanGuard.instance.orphans;
      expect(orphans, hasLength(1));
      expect(orphans.first.node.id, 7);
      expect(orphans.first.node.traversalParent, -1);
      expect(orphans.first.node.children, isEmpty);
      expect(orphans.first.updateIndex, 2);
      expect(orphans.first.reason, contains('not claimed'));
      expect(
        () => SemanticsOrphanGuard.instance.check(context: 'dialog'),
        throwsA(isA<TestFailure>()),
      );
      expect(
        SemanticsOrphanGuard.instance.describe(7),
        contains('traversalParent=-1'),
      );
    });

    test('a node listed only by a node outside the tree', () {
      SemanticsOrphanGuard.instance.recordUpdate(<RecordedSemanticsNode>[
        node(8, children: <int>[9]),
        node(9, traversalParent: 8),
      ]);
      final orphans = SemanticsOrphanGuard.instance.orphans;
      expect(orphans.map((o) => o.node.id), <int>[8, 9]);
      expect(orphans[0].reason, contains('not claimed'));
      expect(orphans[1].reason, contains('claimed only by a node'));
    });

    test('a child its parent drops leaves the tree', () {
      SemanticsOrphanGuard.instance.recordUpdate(<RecordedSemanticsNode>[
        node(0),
        node(1, traversalParent: 0),
      ]);
      final orphans = SemanticsOrphanGuard.instance.orphans;
      expect(orphans.map((o) => o.node.id), <int>[1]);
    });
  });

  testWidgets('a settled dialog opened before semantics turn on is clean', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: _DialogHost(child: _SliderBox())),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open')));
    await tester.pumpAndSettle();
    SemanticsOrphanGuard.instance.reset();
    final handle = tester.ensureSemantics();
    await tester.pumpAndSettle();
    handle.dispose();
    SemanticsOrphanGuard.instance.check(context: 'snapshot');
  });
}
