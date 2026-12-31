// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_window_chrome/crux_window_chrome.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// `window_manager`'s own channel, which `bringWindowForward` drives on
/// Windows and Linux. The expected calls follow `window_manager` 0.5's
/// `WindowManager` (`isMinimized`, `restore`, `show`, `focus`), not this
/// package's code.
const MethodChannel _windowManagerChannel = MethodChannel('window_manager');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  /// Answers the window_manager channel like a window that starts
  /// [minimized] and is restored by `restore`, and records every method.
  List<String> mockWindow({required bool minimized}) {
    final calls = <String>[];
    var isMinimized = minimized;
    messenger.setMockMethodCallHandler(_windowManagerChannel, (call) async {
      calls.add(call.method);
      switch (call.method) {
        case 'isMinimized':
          return isMinimized;
        case 'restore':
          isMinimized = false;
          return null;
        default:
          return null;
      }
    });
    return calls;
  }

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(_windowManagerChannel, null);
  });

  for (final platform in const [TargetPlatform.windows, TargetPlatform.linux]) {
    group('on ${platform.name}', () {
      setUp(() => debugDefaultTargetPlatformOverride = platform);

      test('a minimised window is restored, then shown and focused', () async {
        final calls = mockWindow(minimized: true);
        await bringWindowForward();
        expect(calls.first, 'isMinimized');
        expect(calls, contains('restore'));
        expect(
          calls.indexOf('restore'),
          lessThan(calls.indexOf('show')),
          reason: 'restored before it is shown',
        );
        expect(calls.last, 'focus', reason: 'focused last');
      });

      test('a window that is not minimised is shown and focused, never '
          'restored', () async {
        final calls = mockWindow(minimized: false);
        await bringWindowForward();
        expect(calls, isNot(contains('restore')));
        expect(calls, containsAllInOrder(<String>['show', 'focus']));
        expect(calls.last, 'focus');
      });

      test('a window system that refuses completes quietly', () async {
        messenger.setMockMethodCallHandler(_windowManagerChannel, (call) async {
          throw PlatformException(code: 'refused');
        });
        await expectLater(bringWindowForward(), completes);
      });

      test('with no native handler it completes quietly', () async {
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
    test('on ${platform.name} it never reaches window_manager', () async {
      debugDefaultTargetPlatformOverride = platform;
      final calls = mockWindow(minimized: true);
      await bringWindowForward();
      expect(calls, isEmpty);
    });
  }
}
