// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_a11y/crux_a11y_testing.dart';
import 'package:crux_ide_layout/crux_ide_layout.dart'
    show CruxDesktopTokens, CruxListRow, kCruxListRowTouchTwoLineHeight;
import 'package:crux_material/crux_material.dart';
import 'package:crux_workspace/crux_workspace.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _MemoryStore implements CruxRecentStore {
  _MemoryStore(this.entries);

  List<String> entries;

  @override
  Future<List<String>> load() async => entries;

  @override
  Future<void> save(List<String> next) async => entries = next;
}

void main() {
  late _MemoryStore store;
  late CruxRecentList list;
  late List<String> opened;

  setUp(() {
    store = _MemoryStore(<String>['/work/top.vcd', '/work/gone.vcd']);
    list = CruxRecentList(name: 'sectionRecent', store: (_) => store);
    opened = <String>[];
  });

  Widget host({
    required bool Function(String) exists,
    bool desktop = true,
  }) => ProviderScope(
    overrides: [list.existsProvider.overrideWithValue(exists)],
    child: MaterialApp(
      theme: ThemeData(
        extensions: <ThemeExtension<dynamic>>[
          if (desktop) const CruxDesktopTokens(),
        ],
      ),
      home: Scaffold(
        body: Builder(
          builder: (context) => CruxRecentListSection(
            list: list,
            strings: CruxRecentListStrings.of(context, CruxRecentKind.files),
            onOpen: (path) async {
              opened.add(path);
              return !path.contains('gone');
            },
          ),
        ),
      ),
    ),
  );

  testWidgets('rows show the name and path; a missing file is marked and '
      'stays removable', (tester) async {
    await tester.pumpWidget(host(exists: (p) => !p.contains('gone')));
    await tester.pumpAndSettle();
    expect(find.text('Recent files'), findsOneWidget);
    expect(find.text('top.vcd'), findsOneWidget);
    expect(find.text('/work/top.vcd'), findsOneWidget);
    expect(find.text('gone.vcd'), findsOneWidget);
    expect(find.text('File not found'), findsOneWidget);
    expect(find.byTooltip('Remove from Recent Files'), findsNWidgets(2));
    expect(find.text('Clear Recent Files'), findsOneWidget);

    await tester.tap(find.byTooltip('Remove from Recent Files').last);
    await tester.pumpAndSettle();
    expect(find.text('gone.vcd'), findsNothing);
    expect(store.entries, ['/work/top.vcd']);
  });

  testWidgets('opening a missing file drops it and says so', (tester) async {
    await tester.pumpWidget(host(exists: (p) => !p.contains('gone')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('gone.vcd'));
    await tester.pumpAndSettle();
    expect(opened, ['/work/gone.vcd']);
    expect(find.text('gone.vcd'), findsNothing);
    expect(
      find.text(
        'gone.vcd could not be opened and was removed from Recent '
        'Files.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('Clear Recent empties the list and confirms', (tester) async {
    await tester.pumpWidget(host(exists: (_) => true));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear Recent Files'));
    await tester.pumpAndSettle();
    expect(find.text('No recent files'), findsOneWidget);
    expect(find.text('Clear Recent Files'), findsNothing);
    expect(find.text('Recent files cleared.'), findsOneWidget);
    expect(store.entries, isEmpty);
    // The confirmation leaves on its own.
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('Recent files cleared.'), findsNothing);
  });

  testWidgets('each row is a CruxListRow: 40 px on desktop, 64 px off it, '
      'its key kept', (tester) async {
    await tester.pumpWidget(host(exists: (p) => !p.contains('gone')));
    await tester.pumpAndSettle();
    final top = find.byKey(
      const ValueKey('cruxRecent:sectionRecent:/work/top.vcd'),
    );
    expect(top, findsOneWidget);
    final row = find.descendant(of: top, matching: find.byType(CruxListRow));
    expect(row, findsOneWidget);
    expect(tester.getSize(row).height, 40);
    expect(find.byKey(const ValueKey('cruxRecentRemove')), findsNWidgets(2));

    // The phone and tablet layout: a theme without CruxDesktopTokens.
    await tester.pumpWidget(
      host(exists: (p) => !p.contains('gone'), desktop: false),
    );
    await tester.pumpAndSettle();
    expect(tester.getSize(row).height, kCruxListRowTouchTwoLineHeight);
    await tester.tap(find.text('top.vcd'));
    await tester.pumpAndSettle();
    expect(opened, ['/work/top.vcd']);
  });

  testWidgets('a missing row is greyed: its name in the secondary colour, '
      'the path in a tooltip', (tester) async {
    await tester.pumpWidget(host(exists: (p) => !p.contains('gone')));
    await tester.pumpAndSettle();
    final scheme = Theme.of(tester.element(find.text('gone.vcd'))).colorScheme;
    Color? colorOf(String text) => tester
        .widget<RichText>(
          find.descendant(of: find.text(text), matching: find.byType(RichText)),
        )
        .text
        .style
        ?.color;
    expect(colorOf('gone.vcd'), scheme.onSurfaceVariant);
    expect(colorOf('top.vcd'), scheme.onSurface);
    expect(find.byTooltip('/work/gone.vcd'), findsOneWidget);
  });

  testWidgets('the keyboard reaches every row, its remove button and Clear', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(host(exists: (p) => !p.contains('gone')));
    await tester.pumpAndSettle();
    final walk = await walkFocus(tester);
    expectCleanFocusWalk(walk);
    expectFocusWalkGolden(walk, 'test/goldens/crux_recent_list_section.txt');
    handle.dispose();
  });
}
