// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

// A column set known only at run time: a table whose columns come from the
// data (one per field a decoder reports) has no enum to name them, so the
// columns are strings. Everything an enum table gets, a string table gets:
// layout, resizing, the codec, the key convention and the header.

import 'dart:convert';

import 'package:crux_material/crux_material.dart';
import 'package:crux_table/crux_table.dart';
import 'package:crux_table/src/table_metrics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum _Col { a, b }

CruxTableColumns<String> _fields(List<String> names) =>
    CruxTableColumns<String>(
      columns: names,
      defaultWeights: {for (final n in names) n: 1},
    );

/// A resize controller with no Riverpod, holding the layout itself.
class _Controller implements CruxColumnResizeController<String> {
  _Controller(this.layout);

  CruxColumnLayout<String> layout;
  int commits = 0;

  @override
  void resize(String column, double dx, double tableWidth) =>
      layout = layout.resize(column, dx, tableWidth);

  @override
  void commit() => commits++;

  @override
  void reset() => layout = layout.columns.defaults;
}

void main() {
  test('a column is named by its enum name, or else its string', () {
    expect(cruxTableColumnName(_Col.b), 'b');
    expect(cruxTableColumnName('field:addr'), 'field:addr');
    expect(
      cruxTableHeaderKey('tx', 'field:addr'),
      const ValueKey<String>('txHeader-field:addr'),
    );
    expect(
      cruxTableResizeKey('tx', 'rowNumber'),
      const ValueKey<String>('txResize-rowNumber'),
    );
    expect(
      cruxTableHeaderKey('tx', _Col.a),
      const ValueKey<String>('txHeader-a'),
      reason: 'enum tables keep their keys',
    );
  });

  test('a string column set lays out and resizes like an enum one', () {
    final columns = _fields(['addr', 'data', 'resp']);
    final layout = columns.defaults;
    expect(layout.totalWeight, 3);
    expect(columns.isLast('resp'), isTrue);
    expect(columns.isResizable('nope'), isFalse);

    final dragged = layout.resize('addr', 30, 300);
    expect(dragged.weights['addr'], closeTo(1.3, 1e-9));
    expect(dragged.weights['data'], closeTo(0.7, 1e-9));
    expect(dragged.weights['resp'], 1);
    expect(dragged.totalWeight, closeTo(3, 1e-9));
    expect(
      _fields(['addr', 'data', 'resp']),
      columns,
      reason: 'two column sets built at run time from the same names match',
    );
  });

  test('the codec stores a string column set under its names', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    final columns = _fields(['field:addr', 'label']);
    final codec = CruxColumnLayoutCodec<String>(
      prefsKey: 'test.tx.uart',
      columns: columns,
    );
    final layout = CruxColumnLayout<String>(columns, const {
      'field:addr': 0.5,
      'label': 1.5,
    });
    await codec.save(prefs, layout);
    expect(jsonDecode(prefs.getString('test.tx.uart')!), {
      'field:addr': 0.5,
      'label': 1.5,
    });
    expect(await codec.load(prefs), layout);

    // A wider column set reads the stored names and defaults the new one.
    final wider = CruxColumnLayoutCodec<String>(
      prefsKey: 'test.tx.uart',
      columns: _fields(['field:addr', 'label', 'field:data']),
    );
    expect((await wider.load(prefs)).weights, {
      'field:addr': 0.5,
      'label': 1.5,
      'field:data': 1.0,
    });
  });

  testWidgets('the header draws a string column set, keyed and resizable', (
    tester,
  ) async {
    final controller = _Controller(_fields(['addr', 'data']).defaults);
    tester.view
      ..physicalSize = const Size(400, 200)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => Listener(
              onPointerMove: (_) => setState(() {}),
              child: CruxTableHeader<String>(
                tableId: 'tx',
                layout: controller.layout,
                controller: controller,
                cellBuilder: (context, column) => CruxSortableHeaderCell(
                  key: cruxTableHeaderKey('tx', column),
                  label: column,
                  onTap: () {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.byKey(cruxTableHeaderKey('tx', 'addr')), findsOneWidget);
    expect(find.byKey(cruxTableResizeKey('tx', 'addr')), findsOneWidget);
    expect(find.byKey(cruxTableResizeKey('tx', 'data')), findsNothing);

    await tester.drag(
      find.byKey(cruxTableResizeKey('tx', 'addr')),
      const Offset(40, 0),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(controller.layout.weights['addr'], closeTo(1.2, 1e-9));
    expect(controller.commits, 1);
  });

  testWidgets('a header cell speaks its semanticsValue as its value', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 200,
            height: kCruxTableRowHeight,
            child: CruxSortableHeaderCell(
              label: 'Start',
              sorted: true,
              ascending: false,
              semanticsValue: 'sorted descending',
              onTap: () {},
            ),
          ),
        ),
      ),
    );
    final node = tester.getSemantics(find.byType(CruxSortableHeaderCell));
    expect(node.label, 'Start');
    expect(node.value, 'sorted descending');

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 200,
            height: kCruxTableRowHeight,
            child: CruxSortableHeaderCell(label: 'End', onTap: () {}),
          ),
        ),
      ),
    );
    expect(
      tester.getSemantics(find.byType(CruxSortableHeaderCell)).value,
      isEmpty,
      reason: 'no value unless the host gives one',
    );
    handle.dispose();
  });
}
