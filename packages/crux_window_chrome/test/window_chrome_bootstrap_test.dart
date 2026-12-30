// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_window_chrome/crux_window_chrome.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  /// Runs [initDesktopWindowChrome] with recording seams and returns what
  /// happened: whether it ran, whether the store was read, and what reached
  /// `initWindowChrome` (null entry when it was never called).
  Future<({bool ran, int peeks, List<WindowBounds?> inits})> run({
    WindowBounds? saved,
    bool reset = false,
    Error? peekError,
  }) async {
    var peeks = 0;
    final inits = <WindowBounds?>[];
    final ran = await initDesktopWindowChrome(
      restoreFrom: reset
          ? null
          : () async {
              peeks++;
              final error = peekError;
              if (error != null) throw error;
              return saved;
            },
      initChrome: ({restore}) async => inits.add(restore),
    );
    return (ran: ran, peeks: peeks, inits: inits);
  }

  const saved = WindowBounds(left: 100, top: 80, width: 1500, height: 900);

  group('initDesktopWindowChrome platform gating', () {
    for (final platform in [TargetPlatform.windows, TargetPlatform.linux]) {
      test('restores the saved geometry on ${platform.name}', () async {
        debugDefaultTargetPlatformOverride = platform;
        final r = await run(saved: saved);
        expect(r.ran, isTrue);
        expect(r.peeks, 1);
        expect(r.inits, [saved]);
      });
    }

    for (final platform in [
      TargetPlatform.macOS,
      TargetPlatform.iOS,
      TargetPlatform.android,
      TargetPlatform.fuchsia,
    ]) {
      test('never reads or applies bounds on ${platform.name}', () async {
        debugDefaultTargetPlatformOverride = platform;
        final r = await run(saved: saved);
        expect(r.ran, isFalse);
        expect(r.peeks, 0, reason: 'the store is not even read');
        expect(r.inits, isEmpty, reason: 'the window is not touched');
      });
    }
  });

  group('initDesktopWindowChrome restore source', () {
    setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.linux);

    test('a launch with nothing saved opens at the default', () async {
      final r = await run();
      expect(r.inits, [null]);
    });

    test('a --reset launch skips the read and opens at the default', () async {
      final r = await run(saved: saved, reset: true);
      expect(r.peeks, 0);
      expect(r.inits, [null]);
    });

    test('a store that throws opens at the default', () async {
      final r = await run(peekError: StateError('unreadable'));
      expect(r.ran, isTrue);
      expect(r.inits, [null]);
    });
  });
}
