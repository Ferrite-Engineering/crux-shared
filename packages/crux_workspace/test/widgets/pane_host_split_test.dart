// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

// PaneHost's default split layout: the shared resizable row, its ratio
// stored in the workspace, the override seam, and what a keyboard and a
// screen reader get from a split host (the divider is pointer-only).

import 'dart:io';

import 'package:crux_a11y/crux_a11y_testing.dart';
import 'package:crux_material/crux_material.dart';
import 'package:crux_workspace/crux_workspace.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _StringCodec extends WorkspaceCodec<String> {
  const _StringCodec();

  @override
  int get schemaVersion => 1;

  @override
  Map<String, Object?> payloadToJson(String p) => {'v': p};

  @override
  String payloadFromJson(Map<String, Object?> j) => j['v'] as String? ?? '';

  @override
  String displayNameFor(String p) => p;
}

const Key _splitter = ValueKey('paneSplitter');
final _desktop = TargetPlatformVariant.only(TargetPlatform.windows);

void main() {
  late Directory tempDir;
  late WorkspaceService<String> service;
  late AsyncNotifierProvider<WorkspaceNotifier<String>, Workspace<String>>
  provider;
  late ProviderContainer root;
  late TabContainerManager tabsManager;
  late PaneContainerManager panesManager;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('crux_pane_host_split_');
    service = WorkspaceService<String>(
      codec: const _StringCodec(),
      directoryFactory: () async => tempDir,
      logger: (_) {},
    );
    provider =
        AsyncNotifierProvider<WorkspaceNotifier<String>, Workspace<String>>(
          () => WorkspaceNotifier<String>(
            service: service,
            autoSaveDebounce: Duration.zero,
          ),
        );
    root = ProviderContainer();
    tabsManager = TabContainerManager(rootContainer: root);
    panesManager = PaneContainerManager(rootContainer: root);
  });

  tearDown(() async {
    tabsManager.dispose();
    panesManager.dispose();
    root.dispose();
    if (tempDir.existsSync()) await tempDir.delete(recursive: true);
  });

  Workspace<String> ws() => root.read(provider).requireValue;

  Future<void> hydrateSplit() async {
    await root.read(provider.future);
    final n = root.read(provider.notifier);
    await n.openTab(displayName: 'Left', payload: 'l');
    await n.openTab(displayName: 'Right', payload: 'r');
    await n.splitPaneRight();
    expect(ws().panes, hasLength(2));
  }

  Future<void> pumpHost(
    WidgetTester tester, {
    PaneSplitLayoutBuilder? splitLayoutBuilder,
  }) async {
    // 1012 wide: the panes share 1000 dp beside the 12 dp divider.
    tester.view
      ..physicalSize = const Size(1012, 600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: root,
        child: MaterialApp(
          home: Scaffold(
            body: PaneHost<String>(
              provider: provider,
              tabs: tabsManager,
              panes: panesManager,
              emptyCanvasContent: const Text('empty'),
              tabContentBuilder: (ctx, tab) => Center(
                child: TextButton(
                  onPressed: () {},
                  child: Text('Open in ${tab.displayName}'),
                ),
              ),
              splitLayoutBuilder: splitLayoutBuilder,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  double splitterX(WidgetTester tester) =>
      tester.getCenter(find.byKey(_splitter)).dx;

  testWidgets('the default split layout is the resizable row, evenly split', (
    tester,
  ) async {
    await hydrateSplit();
    await pumpHost(tester);
    expect(find.byType(CruxResizablePaneRow), findsOneWidget);
    expect(find.byType(VerticalDivider), findsNothing);
    expect(splitterX(tester), 506);
  });

  testWidgets('a stored ratio lays the panes out on the first frame', (
    tester,
  ) async {
    await hydrateSplit();
    await root.read(provider.notifier).setSplitFraction(0.3);
    await pumpHost(tester);
    // 1000 x 0.3, then half the divider.
    expect(splitterX(tester), 306);
  });

  testWidgets('a drag stores the ratio in the workspace when it ends', (
    tester,
  ) async {
    await hydrateSplit();
    await pumpHost(tester);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(_splitter)),
      kind: PointerDeviceKind.mouse,
    );
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(-20, 0));
      await tester.pump();
    }
    // Nothing is stored until the drag ends.
    expect(ws().splitFraction, isNull);
    await gesture.up();
    await tester.pumpAndSettle();

    final stored = ws().splitFraction;
    expect(stored, isNotNull);
    expect(stored, lessThan(0.5));
    expect(splitterX(tester), closeTo(1000 * stored! + 6, 1e-6));
    // The save and reload of the stored ratio are covered without a widget
    // tree in workspace_split_fraction_test.dart.
    await tester.pump(kDoubleTapTimeout);
  });

  testWidgets('a double-click clears the stored ratio', (tester) async {
    await hydrateSplit();
    await root.read(provider.notifier).setSplitFraction(0.3);
    await pumpHost(tester);
    await tester.tap(find.byKey(_splitter), kind: PointerDeviceKind.mouse);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byKey(_splitter), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(ws().splitFraction, isNull);
    expect(splitterX(tester), 506);
  });

  testWidgets('splitLayoutBuilder still replaces the default', (tester) async {
    await hydrateSplit();
    await pumpHost(
      tester,
      splitLayoutBuilder: (context, panes) => Row(
        key: const ValueKey('customSplit'),
        children: [for (final p in panes) Expanded(child: p)],
      ),
    );
    expect(find.byKey(const ValueKey('customSplit')), findsOneWidget);
    expect(find.byType(CruxResizablePaneRow), findsNothing);
  });

  testWidgets('one pane has no divider', (tester) async {
    await root.read(provider.future);
    await root
        .read(provider.notifier)
        .openTab(displayName: 'Only', payload: 'o');
    await pumpHost(tester);
    expect(find.byKey(_splitter), findsNothing);
  });

  testWidgets('one Tab cycle walks both panes and never stops on the '
      'divider', (tester) async {
    final handle = tester.ensureSemantics();
    await hydrateSplit();
    await pumpHost(tester);
    final walk = await walkFocus(tester);
    expectCleanFocusWalk(walk, context: 'split panes');
    expectFocusWalkGolden(walk, 'test/goldens/pane_host_split.txt');
    expect(
      walk.stops.map((s) => s.name),
      containsAll(<String>['Open in Left', 'Open in Right']),
    );
    handle.dispose();
  }, variant: _desktop);
}
