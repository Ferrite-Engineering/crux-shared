// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_window_chrome/crux_window_chrome.dart';
import 'package:crux_window_chrome/src/chrome_window.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_window.dart';

/// `bringWindowForward` drives the chrome's window on Windows and Linux. The
/// expected calls follow nativeapi's `Window` contract (`isMinimized`,
/// `restore`, `show`, `focus`), not this package's code.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeWindow window;

  setUp(() {
    window = FakeWindow();
    debugChromeWindowOverride = () => window;
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    debugChromeWindowOverride = null;
  });

  for (final platform in const [TargetPlatform.windows, TargetPlatform.linux]) {
    group('on ${platform.name}', () {
      setUp(() => debugDefaultTargetPlatformOverride = platform);

      test('a minimised window is restored, then shown and focused', () async {
        window.minimized = true;
        await bringWindowForward();
        expect(window.calls, ['isMinimized', 'restore', 'show', 'focus']);
      });

      test('a window that is not minimised is shown and focused, never '
          'restored', () async {
        await bringWindowForward();
        expect(window.calls, ['isMinimized', 'show', 'focus']);
      });

      test('a window system that refuses completes quietly', () async {
        window.refuseWith = StateError('refused');
        await expectLater(bringWindowForward(), completes);
      });

      test('with no window to drive it completes quietly', () async {
        debugChromeWindowOverride = () => null;
        await expectLater(bringWindowForward(), completes);
      });
    });
  }

  for (final platform in const [
    TargetPlatform.macOS,
    TargetPlatform.android,
    TargetPlatform.iOS,
    TargetPlatform.fuchsia,
  ]) {
    test('on ${platform.name} it never reaches the window', () async {
      debugDefaultTargetPlatformOverride = platform;
      window.minimized = true;
      await bringWindowForward();
      expect(window.calls, isEmpty);
    });
  }
}
