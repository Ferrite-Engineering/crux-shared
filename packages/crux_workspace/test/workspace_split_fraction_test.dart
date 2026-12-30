// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

// The split row's ratio in the workspace document: its round trip through
// the codec-fed toJson / fromJson and through WorkspaceService, the lenient
// read, the constructor's invariants, unsplitting, and the notifier setter.
//
// Expected documents are written out by hand from the README's schema plus
// the one new top-level key, never produced by the code under test.

import 'dart:convert';
import 'dart:io';

import 'package:crux_workspace/crux_workspace.dart';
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

const _codec = _StringCodec();

Map<String, Object?> _splitDoc({Object? splitFraction, bool include = true}) =>
    <String, Object?>{
      'version': 1,
      'tabs': [
        {'id': 't1', 'displayName': 'a', 'paneId': 'p1', 'v': 'a'},
        {'id': 't2', 'displayName': 'b', 'paneId': 'p2', 'v': 'b'},
      ],
      'panes': [
        {'id': 'p1', 'activeTabId': 't1'},
        {'id': 'p2', 'activeTabId': 't2'},
      ],
      'activePaneId': 'p1',
      'splitFraction': ?(include ? splitFraction : null),
      'extras': <String, Object?>{},
    };

Workspace<String> _split({double? splitFraction}) {
  final p1 = PaneId.fromString('p1');
  final p2 = PaneId.fromString('p2');
  return Workspace<String>(
    tabs: [
      WorkspaceTab(
        id: TabId.fromString('t1'),
        displayName: 'a',
        paneId: p1,
        payload: 'a',
      ),
      WorkspaceTab(
        id: TabId.fromString('t2'),
        displayName: 'b',
        paneId: p2,
        payload: 'b',
      ),
    ],
    panes: [
      WorkspacePane(id: p1, activeTabId: TabId.fromString('t1')),
      WorkspacePane(id: p2, activeTabId: TabId.fromString('t2')),
    ],
    activePaneId: p1,
    splitFraction: splitFraction,
  );
}

void main() {
  group('document round trip', () {
    test('toJson writes the ratio as a top-level splitFraction', () {
      final json = _split(splitFraction: 0.3).toJson(_codec);
      expect(json['splitFraction'], 0.3);
      expect(
        jsonDecode(jsonEncode(json)),
        jsonDecode(jsonEncode(_splitDoc(splitFraction: 0.3))),
      );
    });

    test('an even split writes no splitFraction key', () {
      final json = _split().toJson(_codec);
      expect(json.containsKey('splitFraction'), isFalse);
    });

    test('fromJson reads it back', () {
      final ws = Workspace<String>.fromJson(
        _splitDoc(splitFraction: 0.62),
        _codec,
      );
      expect(ws.splitFraction, 0.62);
    });

    test('an integer-valued JSON number is accepted as a double', () {
      // JSON has one number type; 0.5 can never decode as an int, but a
      // hand-edited 1e-1 decodes as a double and must survive.
      final decoded = jsonDecode('{"x": 1e-1}') as Map<String, Object?>;
      final ws = Workspace<String>.fromJson(
        _splitDoc(splitFraction: decoded['x']),
        _codec,
      );
      expect(ws.splitFraction, closeTo(0.1, 1e-12));
    });

    test('a JSON text round trip is lossless', () {
      final original = _split(splitFraction: 0.4137);
      final text = jsonEncode(original.toJson(_codec));
      final back = Workspace<String>.fromJson(
        jsonDecode(text) as Map<String, Object?>,
        _codec,
      );
      expect(back, original);
      expect(back.splitFraction, 0.4137);
    });

    for (final bad in <Object?>[
      'half',
      true,
      0,
      1,
      0.0,
      1.0,
      -0.2,
      1.7,
      <String, Object?>{},
    ]) {
      test('a stored $bad reads as an even split, never an exception', () {
        final ws = Workspace<String>.fromJson(
          _splitDoc(splitFraction: bad),
          _codec,
        );
        expect(ws.splitFraction, isNull);
        expect(ws.panes, hasLength(2));
      });
    }

    test(
      'a document without the key (written before 2.1) is an even split',
      () {
        final ws = Workspace<String>.fromJson(
          _splitDoc(include: false),
          _codec,
        );
        expect(ws.splitFraction, isNull);
      },
    );

    test('a single-pane document drops a stored ratio', () {
      final doc = <String, Object?>{
        'version': 1,
        'tabs': [
          {'id': 't1', 'displayName': 'a', 'paneId': 'p1', 'v': 'a'},
        ],
        'panes': [
          {'id': 'p1', 'activeTabId': 't1'},
        ],
        'activePaneId': 'p1',
        'splitFraction': 0.3,
      };
      final ws = Workspace<String>.fromJson(doc, _codec);
      expect(ws.splitFraction, isNull);
      expect(ws.toJson(_codec).containsKey('splitFraction'), isFalse);
    });
  });

  group('invariants', () {
    for (final bad in <double>[
      0,
      1,
      -0.1,
      1.1,
      double.nan,
      double.infinity,
      double.negativeInfinity,
    ]) {
      test('the constructor refuses $bad', () {
        expect(
          () => _split(splitFraction: bad),
          throwsA(isA<WorkspaceInvariantException>()),
        );
      });
    }

    test('equality and hash include the ratio', () {
      expect(_split(splitFraction: 0.3), _split(splitFraction: 0.3));
      expect(_split(splitFraction: 0.3), isNot(_split(splitFraction: 0.4)));
      expect(_split(splitFraction: 0.3), isNot(_split()));
      expect(
        _split(splitFraction: 0.3).hashCode,
        _split(splitFraction: 0.3).hashCode,
      );
    });

    test('copyWith keeps the ratio while split and drops it when not', () {
      final ws = _split(splitFraction: 0.3);
      expect(ws.copyWith(activePaneId: ws.panes[1].id).splitFraction, 0.3);
      final merged = ws.copyWith(
        tabs: [for (final t in ws.tabs) t.copyWith(paneId: ws.panes[0].id)],
        panes: [ws.panes[0]],
      );
      expect(merged.splitFraction, isNull);
    });

    test('withSplitFraction sets and clears', () {
      final ws = _split();
      expect(ws.withSplitFraction(0.7).splitFraction, 0.7);
      expect(
        ws.withSplitFraction(0.7).withSplitFraction(null).splitFraction,
        isNull,
      );
    });
  });

  group('WorkspaceNotifier.setSplitFraction', () {
    late Directory tempDir;
    late WorkspaceService<String> service;
    late AsyncNotifierProvider<WorkspaceNotifier<String>, Workspace<String>>
    provider;
    late ProviderContainer root;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('crux_split_fraction_');
      service = WorkspaceService<String>(
        codec: _codec,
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
    });

    tearDown(() async {
      // Let the last debounced save land before the directory goes.
      // Every test in this group has loaded the provider.
      await root.read(provider.notifier).flushPendingSave();
      root.dispose();
      if (tempDir.existsSync()) await tempDir.delete(recursive: true);
    });

    Future<WorkspaceNotifier<String>> splitWorkspace() async {
      await root.read(provider.future);
      final n = root.read(provider.notifier);
      await n.openTab(displayName: 'a', payload: 'a');
      await n.openTab(displayName: 'b', payload: 'b');
      await n.splitPaneRight();
      expect(root.read(provider).requireValue.panes, hasLength(2));
      return n;
    }

    test('stores the ratio, which survives a save and a fresh load', () async {
      final n = await splitWorkspace();
      await n.setSplitFraction(0.35);
      expect(root.read(provider).requireValue.splitFraction, 0.35);
      await n.flushPendingSave();

      final onDisk =
          jsonDecode(
                File('${tempDir.path}/workspace.json').readAsStringSync(),
              )
              as Map<String, Object?>;
      expect(onDisk['splitFraction'], 0.35);

      final reloaded = await service.load();
      expect(reloaded.splitFraction, 0.35);
    });

    test('null restores the even split', () async {
      final n = await splitWorkspace();
      await n.setSplitFraction(0.35);
      await n.setSplitFraction(null);
      expect(root.read(provider).requireValue.splitFraction, isNull);
    });

    test(
      'closing a pane forgets the ratio; the next split starts even',
      () async {
        final n = await splitWorkspace();
        await n.setSplitFraction(0.35);
        final ws = root.read(provider).requireValue;
        await n.closePane(ws.panes[1].id);
        expect(root.read(provider).requireValue.splitFraction, isNull);
        await n.splitPaneRight();
        expect(root.read(provider).requireValue.panes, hasLength(2));
        expect(root.read(provider).requireValue.splitFraction, isNull);
      },
    );

    test('is a no-op on a workspace that is not split', () async {
      await root.read(provider.future);
      final n = root.read(provider.notifier);
      await n.openTab(displayName: 'a', payload: 'a');
      final before = root.read(provider).requireValue;
      await n.setSplitFraction(0.3);
      expect(root.read(provider).requireValue, same(before));
    });

    test('keeps the tab and pane scopes', () async {
      final n = await splitWorkspace();
      final before = root.read(provider).requireValue;
      final snapshots = <WorkspaceScopeSnapshot>[];
      n.addScopeReconciler(_Recorder(snapshots));
      await n.setSplitFraction(0.4);
      final after = root.read(provider).requireValue;
      expect(after.tabs, before.tabs);
      expect(after.panes, before.panes);
      // A reconcile against the same ids evicts nothing; a wholesale
      // replacement would first have emitted an empty snapshot.
      expect(snapshots.where((s) => s.tabIds.isEmpty), isEmpty);
    });

    for (final bad in <double>[0, 1, -1, 2, double.nan, double.infinity]) {
      test('refuses $bad with an ArgumentError', () async {
        final n = await splitWorkspace();
        await expectLater(n.setSplitFraction(bad), throwsArgumentError);
        expect(root.read(provider).requireValue.splitFraction, isNull);
      });
    }
  });
}

class _Recorder implements WorkspaceScopeReconciler {
  _Recorder(this.snapshots);

  final List<WorkspaceScopeSnapshot> snapshots;

  @override
  void reconcileScopes(WorkspaceScopeSnapshot live) => snapshots.add(live);
}
