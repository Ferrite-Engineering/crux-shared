// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';
import 'dart:io';

import 'package:crux_window_chrome/crux_window_chrome.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('windowBoundsFromExtras / extrasWithWindowBounds', () {
    test('reads bounds stored under the extras key', () {
      const bounds = WindowBounds(left: 10, top: 20, width: 1400, height: 900);
      final extras = extrasWithWindowBounds(const {}, bounds);
      expect(windowBoundsFromExtras(extras), bounds);
    });

    test('returns null when the key is absent', () {
      expect(windowBoundsFromExtras(const {'other': 1}), isNull);
    });

    test('returns null when the value is not a map', () {
      expect(
        windowBoundsFromExtras(const {kWindowBoundsExtrasKey: 'nope'}),
        isNull,
      );
    });

    test('preserves sibling extras entries when writing', () {
      const bounds = WindowBounds(width: 800, height: 600);
      final extras = extrasWithWindowBounds(
        const {'panelVisible': true},
        bounds,
      );
      expect(extras['panelVisible'], isTrue);
      expect(extras[kWindowBoundsExtrasKey], bounds.toJson());
    });

    test('a second write replaces the first', () {
      final first = extrasWithWindowBounds(
        const {},
        const WindowBounds(width: 900, height: 600),
      );
      final second = extrasWithWindowBounds(
        first,
        const WindowBounds(left: 5, top: 6, width: 1000, height: 700),
      );
      expect(
        windowBoundsFromExtras(second),
        const WindowBounds(left: 5, top: 6, width: 1000, height: 700),
      );
    });
  });

  group('peekPersistedWindowBounds', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('crux_window_bounds_');
    });

    tearDown(() async {
      if (tempDir.existsSync()) await tempDir.delete(recursive: true);
    });

    Future<Directory> factory() async => tempDir;

    Future<WindowBounds?> peek({String fileName = kWorkspaceFileName}) =>
        peekPersistedWindowBounds(
          directoryFactory: factory,
          fileName: fileName,
        );

    void writeWorkspace(Object? json, {String fileName = kWorkspaceFileName}) {
      File('${tempDir.path}/$fileName').writeAsStringSync(jsonEncode(json));
    }

    test('returns null when no workspace file exists', () async {
      expect(await peek(), isNull);
    });

    test('round-trips: what a save writes is what the next launch reads, '
        'through JSON on disk', () async {
      // The write half, as a product's notifier stores it: the workspace's
      // extras map with the bounds added, serialized with the document.
      const saved = WindowBounds(
        left: -1280,
        top: 40.5,
        width: 1600,
        height: 1000,
        maximized: true,
      );
      writeWorkspace({
        'version': 1,
        'tabs': <Object?>[],
        'extras': extrasWithWindowBounds(const {'other': 'kept'}, saved),
      });
      expect(await peek(), saved);
    });

    test('reads the file name the host passes', () async {
      const bounds = WindowBounds(width: 1200, height: 800);
      writeWorkspace({
        'extras': {kWindowBoundsExtrasKey: bounds.toJson()},
      }, fileName: 'other.json');
      expect(await peek(), isNull);
      expect(await peek(fileName: 'other.json'), bounds);
    });

    test('returns null when extras has no bounds', () async {
      writeWorkspace({'version': 1, 'extras': <String, Object?>{}});
      expect(await peek(), isNull);
    });

    test('returns null when there is no extras object', () async {
      writeWorkspace({'version': 1, 'tabs': <Object?>[]});
      expect(await peek(), isNull);
    });

    test('returns null when the root is not an object', () async {
      writeWorkspace(<Object?>[1, 2]);
      expect(await peek(), isNull);
    });

    test('returns null for a degenerate stored size', () async {
      writeWorkspace({
        'extras': {
          kWindowBoundsExtrasKey: {'width': 0, 'height': 600},
        },
      });
      expect(await peek(), isNull);
    });

    test('returns null on malformed JSON without throwing', () async {
      File(
        '${tempDir.path}/$kWorkspaceFileName',
      ).writeAsStringSync('{ not valid json');
      expect(await peek(), isNull);
    });

    test('returns null when the directory cannot be resolved', () async {
      expect(
        await peekPersistedWindowBounds(
          directoryFactory: () async => throw const FileSystemException('no'),
        ),
        isNull,
      );
    });

    test('does not change or delete the workspace file', () async {
      writeWorkspace({'version': 1, 'extras': <String, Object?>{}});
      final file = File('${tempDir.path}/$kWorkspaceFileName');
      final before = file.readAsStringSync();
      await peek();
      expect(file.existsSync(), isTrue);
      expect(file.readAsStringSync(), before);
    });

    test('two products with their own directories never read each '
        "other's bounds", () async {
      final other = await Directory.systemTemp.createTemp('crux_other_');
      addTearDown(() => other.delete(recursive: true));
      writeWorkspace({
        'extras': extrasWithWindowBounds(
          const {},
          const WindowBounds(width: 1500, height: 900),
        ),
      });
      expect(
        await peekPersistedWindowBounds(directoryFactory: () async => other),
        isNull,
      );
    });
  });
}
