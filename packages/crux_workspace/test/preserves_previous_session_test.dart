// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:crux_workspace/crux_workspace.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Codec extends WorkspaceCodec<String> {
  const _Codec();

  @override
  int get schemaVersion => 1;

  @override
  Map<String, Object?> payloadToJson(String payload) => {'p': payload};

  @override
  String payloadFromJson(Map<String, Object?> json) => json['p']! as String;

  @override
  String displayNameFor(String payload) => payload;
}

class _Gated extends WorkspaceNotifier<String> {
  _Gated({required super.service, required this.restore})
    : super(autoSaveDebounce: Duration.zero);

  final bool restore;

  @override
  Future<bool> shouldRestoreOnLaunch() async => restore;
}

/// Carries `geometry` across a launch that does not restore, and writes it
/// as an ambient change, the way a product records its window geometry.
class _Ambient extends _Gated {
  _Ambient({required super.service, required super.restore});

  @override
  Set<String> get extrasKeptWhenNotRestoring => const {'geometry'};

  Future<void> setGeometry(String value) => mutateAmbient(
    (ws) => ws.copyWith(extras: {...ws.extras, 'geometry': value}),
  );

  Future<void> setOther(String value) =>
      mutate((ws) => ws.copyWith(extras: {...ws.extras, 'other': value}));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('crux_ws_preserve_');
  });

  tearDown(() async {
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  Future<(ProviderContainer, WorkspaceNotifier<String>)> launch({
    required bool restore,
  }) async {
    final service = WorkspaceService<String>(
      codec: const _Codec(),
      directoryFactory: () async => dir,
      logger: (_) {},
    );
    final provider =
        AsyncNotifierProvider<WorkspaceNotifier<String>, Workspace<String>>(
          () => _Gated(service: service, restore: restore),
        );
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await container.read(provider.future);
    final notifier = container.read(provider.notifier);
    // Teardowns run last-registered first: the save is awaited, then the
    // container disposed, then `tearDown` deletes the directory.
    addTearDown(notifier.flushPendingSave);
    return (container, notifier);
  }

  test('a launch that restored never preserves a previous session', () async {
    final (_, notifier) = await launch(restore: true);
    expect(notifier.preservesPreviousSession, isFalse);
  });

  test('a launch that skipped the restore preserves the previous session '
      'until the first change, then stops', () async {
    final (_, notifier) = await launch(restore: false);
    expect(notifier.preservesPreviousSession, isTrue);

    await notifier.openTab(displayName: 'a', payload: 'a');
    expect(notifier.preservesPreviousSession, isFalse);
  });

  test('while it is preserved, the previous document stays on disk', () async {
    // The previous session, written by an earlier launch.
    final (_, first) = await launch(restore: true);
    await first.openTab(displayName: 'kept', payload: 'kept');
    await first.flushPendingSave();
    final file = File('${dir.path}/workspace.json');
    final before = file.readAsStringSync();

    final (_, second) = await launch(restore: false);
    expect(second.preservesPreviousSession, isTrue);
    await second.flushPendingSave();
    expect(file.readAsStringSync(), before);
  });

  group('ambient extras', () {
    WorkspaceService<String> service() => WorkspaceService<String>(
      codec: const _Codec(),
      directoryFactory: () async => dir,
      logger: (_) {},
    );

    Future<_Ambient> launchAmbient({required bool restore}) async {
      final provider = AsyncNotifierProvider<_Ambient, Workspace<String>>(
        () => _Ambient(service: service(), restore: restore),
      );
      final container = ProviderContainer();
      addTearDown(container.dispose);
      await container.read(provider.future);
      final notifier = container.read(provider.notifier);
      addTearDown(notifier.flushPendingSave);
      return notifier;
    }

    File file() => File('${dir.path}/workspace.json');

    /// The previous session: one tab, a geometry and another extras entry.
    Future<String> previousSession() async {
      final first = await launchAmbient(restore: true);
      await first.openTab(displayName: 'kept', payload: 'kept');
      await first.setGeometry('g1');
      await first.setOther('o1');
      await first.flushPendingSave();
      return file().readAsStringSync();
    }

    test('a launch that skipped the restore starts with the kept keys only, '
        'in memory, and writes nothing', () async {
      final before = await previousSession();

      final second = await launchAmbient(restore: false);
      final ws = await second.future;
      expect(ws.tabs, isEmpty);
      expect(ws.extras, {'geometry': 'g1'});
      await second.flushPendingSave();
      expect(file().readAsStringSync(), before);
      expect(second.preservesPreviousSession, isTrue);
    });

    test('while preserved, an ambient change stays in memory; the first real '
        'change saves it', () async {
      final before = await previousSession();

      final second = await launchAmbient(restore: false);
      await second.setGeometry('g2');
      expect((await second.future).extras['geometry'], 'g2');
      await second.flushPendingSave();
      expect(file().readAsStringSync(), before, reason: 'session kept');
      expect(second.preservesPreviousSession, isTrue);

      await second.openTab(displayName: 'new', payload: 'new');
      await second.flushPendingSave();
      final saved = await service().peekExtras();
      expect(saved, {'geometry': 'g2'});
    });

    test('with no ambient change, the first real change keeps the carried '
        'value', () async {
      await previousSession();

      final second = await launchAmbient(restore: false);
      await second.openTab(displayName: 'new', payload: 'new');
      await second.flushPendingSave();
      expect(await service().peekExtras(), {'geometry': 'g1'});
    });

    test('outside a preserved session an ambient change saves', () async {
      final first = await launchAmbient(restore: true);
      await first.setGeometry('g3');
      await first.flushPendingSave();
      expect(await service().peekExtras(), {'geometry': 'g3'});
    });

    test('peekExtras is null for a missing or invalid document and never '
        'quarantines it', () async {
      final svc = service();
      expect(await svc.peekExtras(), isNull);
      file().writeAsStringSync('{not json');
      expect(await svc.peekExtras(), isNull);
      expect(file().existsSync(), isTrue);
      expect(svc.takeRecovery(), isNull);
      file().writeAsStringSync('{"extras": 3}');
      expect(await svc.peekExtras(), isNull);
    });

    test(
      'a kept key missing from the previous document is not invented',
      () async {
        final first = await launchAmbient(restore: true);
        await first.openTab(displayName: 'kept', payload: 'kept');
        await first.flushPendingSave();

        final second = await launchAmbient(restore: false);
        expect((await second.future).extras, isEmpty);
      },
    );
  });
}
