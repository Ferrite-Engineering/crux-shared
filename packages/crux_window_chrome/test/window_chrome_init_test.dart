// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'dart:io' show Platform;

import 'package:crux_window_chrome/crux_window_chrome.dart';
import 'package:crux_window_chrome/src/chrome_window.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nativeapi/nativeapi.dart' as native;

import 'support/fake_window.dart';

/// `initWindowChrome` and `readCurrentWindowBounds` on a fake runner window.
///
/// The expected sequences come from the restore contract in
/// `initWindowChrome`'s documentation and the design: sized before shown,
/// placed before maximized, centred without a position, shown then focused.
/// On Linux the close listener is installed first (`initWindowChrome` routes
/// the window close through the exit request before the chrome is applied),
/// so each Linux sequence starts with `addListener`. The fitted rectangles
/// are derived by hand from the display geometry in each test.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeWindow window;
  late List<String> faults;

  /// One 1920x1080 display with a 40 px taskbar at the bottom, at the origin.
  const primary = DisplayWorkArea(
    left: 0,
    top: 0,
    width: 1920,
    height: 1040,
    primary: true,
  );

  /// A 2560x1400 work area to the right of [primary].
  const second = DisplayWorkArea(
    left: 1920,
    top: 0,
    width: 2560,
    height: 1400,
  );

  setUp(() {
    window = FakeWindow();
    debugChromeWindowOverride = () => window;
    debugDisplayWorkAreasOverride = () => const [primary, second];
    faults = [];
    debugWindowChromeFaultSink = faults.add;
  });

  tearDown(() {
    debugChromeWindowOverride = null;
    debugDisplayWorkAreasOverride = null;
    debugWindowChromeFaultSink = null;
  });

  group('initWindowChrome', () {
    test(
      'first launch: frameless, minimum size, centred, shown, focused',
      () async {
        await initWindowChrome();
        expect(window.calls, [
          if (Platform.isLinux) 'addListener',
          'titleBarStyle=hidden',
          'minimumSize=800x500',
          'center',
          'show',
          'focus',
        ]);
      },
    );

    test(
      'saved bounds on a connected display: sized, placed, then shown',
      () async {
        await initWindowChrome(
          restore: const WindowBounds(
            left: 2000,
            top: 100,
            width: 1400,
            height: 900,
          ),
        );
        expect(window.calls, [
          if (Platform.isLinux) 'addListener',
          'titleBarStyle=hidden',
          'minimumSize=800x500',
          'setSize=1400x900',
          'bounds=2000,100,1400x900',
          'show',
          'focus',
        ]);
      },
    );

    test('saved maximized: placed on its display, then maximized before it is '
        'shown', () async {
      await initWindowChrome(
        restore: const WindowBounds(
          left: 2000,
          top: 100,
          width: 1400,
          height: 900,
          maximized: true,
        ),
      );
      expect(window.calls, [
        if (Platform.isLinux) 'addListener',
        'titleBarStyle=hidden',
        'minimumSize=800x500',
        'setSize=1400x900',
        'bounds=2000,100,1400x900',
        'maximize',
        'show',
        'focus',
      ]);
    });

    test('saved on a display that is gone: centred on the primary', () async {
      // Saved at x 5000, past both work areas: no overlap, so the primary
      // display takes it, centred: ((1920 - 1400) / 2, (1040 - 900) / 2).
      await initWindowChrome(
        restore: const WindowBounds(
          left: 5000,
          top: 100,
          width: 1400,
          height: 900,
        ),
      );
      expect(window.calls, contains('bounds=260,70,1400x900'));
      expect(window.calls, isNot(contains('center')));
    });

    test('larger than its display: shrunk to the work area', () async {
      // 2400 x 1300 saved on the primary (1920 x 1040 work area).
      await initWindowChrome(
        restore: const WindowBounds(left: 0, top: 0, width: 2400, height: 1300),
      );
      expect(window.calls, contains('setSize=1920x1040'));
      expect(window.calls, contains('bounds=0,0,1920x1040'));
    });

    test('saved size with no position: sized, then placed centred on the '
        'primary', () async {
      // ((1920 - 1000) / 2, (1040 - 700) / 2) on the primary work area.
      await initWindowChrome(
        restore: const WindowBounds(width: 1000, height: 700),
      );
      expect(window.calls, [
        if (Platform.isLinux) 'addListener',
        'titleBarStyle=hidden',
        'minimumSize=800x500',
        'setSize=1000x700',
        'bounds=460,170,1000x700',
        'show',
        'focus',
      ]);
    });

    test('no position and no displays: sized, then centred by the window '
        'system', () async {
      debugDisplayWorkAreasOverride = () => throw StateError('no displays');
      await initWindowChrome(
        restore: const WindowBounds(width: 1000, height: 700),
      );
      expect(window.calls, [
        if (Platform.isLinux) 'addListener',
        'titleBarStyle=hidden',
        'minimumSize=800x500',
        'setSize=1000x700',
        'center',
        'show',
        'focus',
      ]);
    });

    test(
      'displays that cannot be read fall back to the sanitized bounds',
      () async {
        debugDisplayWorkAreasOverride = () => throw StateError('no displays');
        await initWindowChrome(
          restore: const WindowBounds(
            left: 2000,
            top: 100,
            width: 1400,
            height: 900,
          ),
        );
        expect(window.calls, contains('bounds=2000,100,1400x900'));
      },
    );

    test('with no window found it completes, touches nothing and says so on '
        'stderr', () async {
      debugChromeWindowOverride = () => null;
      await expectLater(
        initWindowChrome(
          restore: const WindowBounds(width: 1000, height: 700),
        ),
        completes,
      );
      expect(faults, hasLength(1));
      expect(faults.single, contains('no application window'));
      expect(faults.single, contains('keeps its system frame'));
    });

    test('a window system that refuses never throws into bootstrap and says '
        'so on stderr', () async {
      window.refuseWith = StateError('refused');
      await expectLater(initWindowChrome(), completes);
      expect(faults, hasLength(1));
      expect(faults.single, contains('refused the window chrome'));
      expect(faults.single, contains('refused'));
    });

    test('a chrome applied reports no fault', () async {
      await initWindowChrome();
      expect(faults, isEmpty);
    });

    // The test binding answers a cancelable exit request with "cancel" and
    // throws on a required one (flutter_test's `exitApplication`). A thrown
    // request makes the listener remove itself and close the window, so a
    // listener still installed and no `close` show the request was the
    // cancelable one and the app kept the window.
    test(
      'on Linux a window close is held and becomes a cancelable exit request',
      () async {
        await initWindowChrome();
        expect(window.listenerCount, 1);

        final request = FakeCloseRequest();
        window.emit(closeRequested(request));
        await pumpEventQueue();
        expect(request.cancels, 1, reason: 'the window is held open');
        expect(window.listenerCount, 1, reason: 'the request did not fail');
        expect(window.calls, isNot(contains('close')));
      },
      skip: !Platform.isLinux,
    );

    test('the close listener is installed on Linux only', () async {
      await initWindowChrome();
      expect(window.listenerCount, Platform.isLinux ? 1 : 0);
    });
  });

  group('readCurrentWindowBounds', () {
    test('reads the bounds and the maximized state', () async {
      window
        ..currentBounds = const native.Rectangle(
          x: 12,
          y: 34,
          width: 1500,
          height: 950,
        )
        ..maximized = true;
      expect(
        await readCurrentWindowBounds(),
        const WindowBounds(
          left: 12,
          top: 34,
          width: 1500,
          height: 950,
          maximized: true,
        ),
      );
    });

    test('null with no window', () async {
      debugChromeWindowOverride = () => null;
      expect(await readCurrentWindowBounds(), isNull);
    });

    test('null when the window system refuses', () async {
      window.refuseWith = StateError('refused');
      expect(await readCurrentWindowBounds(), isNull);
    });
  });

  group('displayWorkAreasFrom', () {
    test('maps each work area with scale 1 and the primary flag', () {
      final areas = displayWorkAreasFrom([
        (left: 0, top: 25, width: 1440, height: 875, primary: true),
        (left: -1920, top: 0, width: 1920, height: 1040, primary: false),
      ]);
      expect(areas, hasLength(2));
      expect(areas[0].left, 0);
      expect(areas[0].top, 25);
      expect(areas[0].width, 1440);
      expect(areas[0].height, 875);
      expect(areas[0].primary, isTrue);
      expect(areas[0].scaleFactor, 1);
      expect(areas[1].left, -1920);
      expect(areas[1].primary, isFalse);
      expect(areas[1].scaleFactor, 1);
    });

    test('leaves out a display with an empty work area', () {
      final areas = displayWorkAreasFrom([
        (left: 0, top: 0, width: 0, height: 0, primary: false),
        (left: 0, top: 0, width: 1920, height: 1040, primary: true),
      ]);
      expect(areas, hasLength(1));
      expect(areas.single.primary, isTrue);
    });
  });
}
