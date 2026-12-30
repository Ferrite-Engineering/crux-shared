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
    return (container, container.read(provider.notifier));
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
}
