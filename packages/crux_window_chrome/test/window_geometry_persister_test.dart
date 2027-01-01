// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:crux_material/crux_material.dart';
import 'package:crux_window_chrome/crux_window_chrome.dart';
import 'package:crux_window_chrome/src/chrome_window.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nativeapi/nativeapi.dart' as native;

import 'support/fake_window.dart';

/// A window whose geometry the test sets, read the way the persister reads
/// the real one.
class _FakeWindow {
  WindowBounds? bounds = const WindowBounds(width: 1280, height: 720);
  int reads = 0;
  Error? throwOnRead;

  Future<WindowBounds?> read() async {
    reads++;
    final error = throwOnRead;
    if (error != null) throw error;
    return bounds;
  }
}

/// The native window the persister listens to.
late FakeWindow _native;

/// The window events nativeapi sends, by the names the tests use.
final Map<String, native.WindowEvent> _events = {
  'resized': const native.WindowResizedEvent(
    windowId: 1,
    newSize: native.Size(width: 1500, height: 950),
  ),
  'moved': const native.WindowMovedEvent(
    windowId: 1,
    newPosition: native.Point(x: 10, y: 20),
  ),
  'maximized': const native.WindowMaximizedEvent(windowId: 1),
  'restored': const native.WindowRestoredEvent(windowId: 1),
  'focused': const native.WindowFocusedEvent(windowId: 1),
  'blurred': const native.WindowBlurredEvent(windowId: 1),
  'minimized': const native.WindowMinimizedEvent(windowId: 1),
};

/// Sends a window event the way nativeapi's native side does.
Future<void> _windowEvent(WidgetTester tester, String eventName) async {
  _native.emit(_events[eventName]!);
}

void main() {
  setUp(() {
    _native = FakeWindow();
    debugChromeWindowOverride = () => _native;
  });
  tearDown(() => debugChromeWindowOverride = null);

  group('changesSavedGeometry', () {
    // From nativeapi's event contract: a move, a resize, a maximize and a
    // restore (un-maximize or un-minimize) change the saved geometry;
    // focus, blur and minimize do not. A minimize is not a geometry event,
    // and a minimized window is never read (see the readCurrentWindowBounds
    // group): Windows parks it off screen.
    for (final name in ['resized', 'moved', 'maximized', 'restored']) {
      test('$name changes it', () {
        expect(changesSavedGeometry(_events[name]!), isTrue);
      });
    }
    for (final name in ['focused', 'blurred', 'minimized']) {
      test('$name does not', () {
        expect(changesSavedGeometry(_events[name]!), isFalse);
      });
    }
  });

  group('WindowGeometryRecorder', () {
    testWidgets('a burst of events inside the debounce writes once, after '
        'the window has been still for the debounce', (tester) async {
      final window = _FakeWindow();
      final writes = <WindowBounds>[];
      final recorder = WindowGeometryRecorder(
        read: window.read,
        write: (b) async => writes.add(b),
      );
      addTearDown(recorder.dispose);

      for (var i = 0; i < 10; i++) {
        window.bounds = WindowBounds(width: 1000.0 + i, height: 700);
        recorder.schedule();
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(writes, isEmpty, reason: 'still inside the debounce');
      expect(window.reads, 0);

      await tester.pump(kWindowGeometryDebounce);
      expect(writes, [const WindowBounds(width: 1009, height: 700)]);
      expect(recorder.hasPendingWrite, isFalse);
    });

    testWidgets('waits the full debounce, not less', (tester) async {
      final window = _FakeWindow();
      final writes = <WindowBounds>[];
      final recorder = WindowGeometryRecorder(
        read: window.read,
        write: (b) async => writes.add(b),
      );
      addTearDown(recorder.dispose);

      recorder.schedule();
      await tester.pump(
        kWindowGeometryDebounce - const Duration(milliseconds: 1),
      );
      expect(writes, isEmpty);
      await tester.pump(const Duration(milliseconds: 1));
      expect(writes, hasLength(1));
    });

    testWidgets('identical geometry is not written twice by the debounce', (
      tester,
    ) async {
      final window = _FakeWindow();
      final writes = <WindowBounds>[];
      final recorder = WindowGeometryRecorder(
        read: window.read,
        write: (b) async => writes.add(b),
      );
      addTearDown(recorder.dispose);

      recorder.schedule();
      await tester.pump(kWindowGeometryDebounce);
      recorder.schedule();
      await tester.pump(kWindowGeometryDebounce);
      expect(writes, hasLength(1));
    });

    testWidgets('flush writes identical geometry again, for a host whose '
        'stored copy was replaced since', (tester) async {
      final window = _FakeWindow();
      final writes = <WindowBounds>[];
      final recorder = WindowGeometryRecorder(
        read: window.read,
        write: (b) async => writes.add(b),
      );
      addTearDown(recorder.dispose);

      recorder.schedule();
      await tester.pump(kWindowGeometryDebounce);
      await recorder.flush();
      expect(writes, [window.bounds, window.bounds]);
    });

    testWidgets('flush writes at once and cancels the pending write', (
      tester,
    ) async {
      final window = _FakeWindow();
      final writes = <WindowBounds>[];
      final recorder = WindowGeometryRecorder(
        read: window.read,
        write: (b) async => writes.add(b),
      );
      addTearDown(recorder.dispose);

      window.bounds = const WindowBounds(
        left: 3,
        top: 4,
        width: 900,
        height: 600,
      );
      recorder.schedule();
      expect(recorder.hasPendingWrite, isTrue);
      await recorder.flush();
      expect(writes, [
        const WindowBounds(left: 3, top: 4, width: 900, height: 600),
      ]);
      expect(recorder.hasPendingWrite, isFalse);
      await tester.pump(kWindowGeometryDebounce * 2);
      expect(writes, hasLength(1), reason: 'the cancelled timer never fires');
    });

    testWidgets('a null or failed read writes nothing', (tester) async {
      final window = _FakeWindow()..bounds = null;
      final writes = <WindowBounds>[];
      final recorder = WindowGeometryRecorder(
        read: window.read,
        write: (b) async => writes.add(b),
      );
      addTearDown(recorder.dispose);

      await recorder.flush();
      window.throwOnRead = StateError('no window');
      await recorder.flush();
      expect(writes, isEmpty);
    });

    testWidgets('a failed write is retried with the same geometry', (
      tester,
    ) async {
      final window = _FakeWindow();
      var fail = true;
      final writes = <WindowBounds>[];
      final recorder = WindowGeometryRecorder(
        read: window.read,
        write: (b) async {
          if (fail) throw const FileSystemExceptionLike();
          writes.add(b);
        },
      );
      addTearDown(recorder.dispose);

      await recorder.flush();
      fail = false;
      await recorder.flush();
      expect(writes, [window.bounds]);
    });

    testWidgets('dispose cancels the pending write; flush still records', (
      tester,
    ) async {
      final window = _FakeWindow();
      final writes = <WindowBounds>[];
      final recorder =
          WindowGeometryRecorder(
              read: window.read,
              write: (b) async => writes.add(b),
            )
            ..schedule()
            ..dispose();
      await tester.pump(kWindowGeometryDebounce * 2);
      expect(writes, isEmpty);
      recorder.schedule();
      expect(recorder.hasPendingWrite, isFalse);
      await recorder.flush();
      expect(writes, hasLength(1));
    });
  });

  group('buildWindowGeometryPersister', () {
    testWidgets('window events are debounced into one write', (tester) async {
      final window = _FakeWindow();
      final writes = <WindowBounds>[];
      await tester.pumpWidget(
        buildWindowGeometryPersister(
          readBounds: window.read,
          onChanged: (b) async => writes.add(b),
          child: const SizedBox.shrink(),
        ),
      );

      for (final event in ['resized', 'moved', 'resized', 'maximized']) {
        await _windowEvent(tester, event);
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(writes, isEmpty);
      await tester.pump(kWindowGeometryDebounce);
      expect(writes, [window.bounds]);

      window.bounds = const WindowBounds(width: 1400, height: 900);
      await _windowEvent(tester, 'restored');
      await tester.pump(kWindowGeometryDebounce);
      expect(writes, hasLength(2));
      expect(writes.last, const WindowBounds(width: 1400, height: 900));
    });

    testWidgets('focus, blur and minimize write nothing', (tester) async {
      final window = _FakeWindow();
      final writes = <WindowBounds>[];
      await tester.pumpWidget(
        buildWindowGeometryPersister(
          readBounds: window.read,
          onChanged: (b) async => writes.add(b),
          child: const SizedBox.shrink(),
        ),
      );
      for (final event in ['focused', 'blurred', 'minimized']) {
        await _windowEvent(tester, event);
      }
      await tester.pump(kWindowGeometryDebounce * 2);
      expect(writes, isEmpty);
    });

    testWidgets('with no window to listen to it still saves on close', (
      tester,
    ) async {
      debugChromeWindowOverride = () => null;
      final window = _FakeWindow();
      final writes = <WindowBounds>[];
      await tester.pumpWidget(
        buildWindowGeometryPersister(
          readBounds: window.read,
          onChanged: (b) async => writes.add(b),
          child: const SizedBox.shrink(),
        ),
      );
      await saveWindowGeometryBeforeQuit();
      expect(writes, [window.bounds]);
    });

    testWidgets('an exit request (a window close on Windows and Linux) writes '
        'the current geometry, then runs onClose, and lets the app exit', (
      tester,
    ) async {
      final window = _FakeWindow();
      final log = <String>[];
      await tester.pumpWidget(
        buildWindowGeometryPersister(
          readBounds: window.read,
          onChanged: (b) async => log.add('write ${b.width}x${b.height}'),
          onClose: () async => log.add('close'),
          child: const SizedBox.shrink(),
        ),
      );

      // A resize less than the debounce before the close.
      window.bounds = const WindowBounds(width: 1500, height: 950);
      await _windowEvent(tester, 'resized');
      await tester.pump(const Duration(milliseconds: 10));

      final response = await tester.binding.handleRequestAppExit();
      expect(response, AppExitResponse.exit);
      expect(log, ['write 1500.0x950.0', 'close']);

      // The debounced write was cancelled by the close-time write.
      await tester.pump(kWindowGeometryDebounce * 2);
      expect(log, hasLength(2));
    });

    testWidgets('a close-time save that hangs never holds the window open', (
      tester,
    ) async {
      final window = _FakeWindow();
      final never = Completer<void>();
      await tester.pumpWidget(
        buildWindowGeometryPersister(
          readBounds: window.read,
          onChanged: (_) => never.future,
          closeTimeout: const Duration(milliseconds: 200),
          child: const SizedBox.shrink(),
        ),
      );

      late AppExitResponse response;
      unawaited(
        tester.binding.handleRequestAppExit().then((r) => response = r),
      );
      await tester.pump(const Duration(milliseconds: 250));
      expect(response, AppExitResponse.exit);
    });

    testWidgets('unmounting stops listening', (tester) async {
      final window = _FakeWindow();
      final writes = <WindowBounds>[];
      await tester.pumpWidget(
        buildWindowGeometryPersister(
          readBounds: window.read,
          onChanged: (b) async => writes.add(b),
          child: const SizedBox.shrink(),
        ),
      );
      await _windowEvent(tester, 'resized');
      expect(_native.listenerCount, 1);
      await tester.pumpWidget(const SizedBox.shrink());
      expect(_native.listenerCount, 0, reason: 'the listener is removed');
      await tester.pump(kWindowGeometryDebounce * 2);
      expect(writes, isEmpty);
      expect(await tester.binding.handleRequestAppExit(), AppExitResponse.exit);
      expect(writes, isEmpty);
      await saveWindowGeometryBeforeQuit();
      expect(writes, isEmpty);
    });
  });

  group('readCurrentWindowBounds', () {
    // Windows parks a minimized (iconic) window at (-32000, -32000), about
    // 160 x 28, and reports it as not maximized: GetWindowRect and
    // GetWindowPlacement's showCmd for an iconic window (Win32 documentation
    // of WINDOWPLACEMENT and of minimized windows). nativeapi's Windows
    // geometry tracker drops events for the same reason.
    const parked = native.Rectangle(
      x: -32000,
      y: -32000,
      width: 160,
      height: 28,
    );

    void parkMinimized() {
      _native
        ..minimized = true
        ..maximized = false
        ..currentBounds = parked;
    }

    test('reads the normal window', () async {
      _native
        ..currentBounds = const native.Rectangle(
          x: 10,
          y: 20,
          width: 900,
          height: 600,
        )
        ..maximized = true;
      expect(
        await readCurrentWindowBounds(),
        const WindowBounds(
          left: 10,
          top: 20,
          width: 900,
          height: 600,
          maximized: true,
        ),
      );
    });

    test(
      'a minimized window reads as null, never its parked rectangle',
      () async {
        parkMinimized();
        expect(await readCurrentWindowBounds(), isNull);
      },
    );

    testWidgets('an exit request while minimized writes nothing and still '
        'runs onClose', (tester) async {
      final log = <String>[];
      await tester.pumpWidget(
        buildWindowGeometryPersister(
          onChanged: (b) async => log.add('write $b'),
          onClose: () async => log.add('close'),
          child: const SizedBox.shrink(),
        ),
      );
      parkMinimized();

      final response = await tester.binding.handleRequestAppExit();
      expect(response, AppExitResponse.exit);
      expect(log, ['close']);
    });

    testWidgets('a Quit while minimized writes nothing and still runs '
        'onClose', (tester) async {
      final log = <String>[];
      await tester.pumpWidget(
        buildWindowGeometryPersister(
          onChanged: (b) async => log.add('write $b'),
          onClose: () async => log.add('close'),
          child: const SizedBox.shrink(),
        ),
      );
      parkMinimized();

      await saveWindowGeometryBeforeQuit();
      expect(log, ['close']);
    });

    testWidgets('a move, then a minimize inside the debounce, writes nothing '
        'when the debounce elapses', (tester) async {
      final writes = <WindowBounds>[];
      await tester.pumpWidget(
        buildWindowGeometryPersister(
          onChanged: (b) async => writes.add(b),
          child: const SizedBox.shrink(),
        ),
      );
      await _windowEvent(tester, 'moved');
      await tester.pump(const Duration(milliseconds: 100));
      parkMinimized();
      await _windowEvent(tester, 'minimized');
      await tester.pump(kWindowGeometryDebounce * 2);
      expect(writes, isEmpty);
    });
  });

  group('saveWindowGeometryBeforeQuit', () {
    testWidgets('a Quit (no exit request) writes the current geometry, then '
        'runs onClose', (tester) async {
      final window = _FakeWindow();
      final log = <String>[];
      await tester.pumpWidget(
        buildWindowGeometryPersister(
          readBounds: window.read,
          onChanged: (b) async => log.add('write ${b.width}x${b.height}'),
          onClose: () async => log.add('close'),
          child: const SizedBox.shrink(),
        ),
      );

      // A resize less than the debounce before Ctrl+Q.
      window.bounds = const WindowBounds(width: 1100, height: 700);
      await _windowEvent(tester, 'resized');
      await tester.pump(const Duration(milliseconds: 10));

      await saveWindowGeometryBeforeQuit();
      expect(log, ['write 1100.0x700.0', 'close']);
      await tester.pump(kWindowGeometryDebounce * 2);
      expect(log, hasLength(2), reason: 'the debounced write was cancelled');
    });

    testWidgets('completes at once with no persister mounted', (tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await saveWindowGeometryBeforeQuit();
    });

    testWidgets('a save that hangs is cut off at closeTimeout', (tester) async {
      final window = _FakeWindow();
      final never = Completer<void>();
      await tester.pumpWidget(
        buildWindowGeometryPersister(
          readBounds: window.read,
          onChanged: (_) async {},
          onClose: () => never.future,
          closeTimeout: const Duration(milliseconds: 200),
          child: const SizedBox.shrink(),
        ),
      );

      var done = false;
      unawaited(saveWindowGeometryBeforeQuit().then((_) => done = true));
      await tester.pump(const Duration(milliseconds: 100));
      expect(done, isFalse);
      await tester.pump(const Duration(milliseconds: 150));
      expect(done, isTrue);
    });

    testWidgets('a failing save never throws to the Quit', (tester) async {
      final window = _FakeWindow();
      await tester.pumpWidget(
        buildWindowGeometryPersister(
          readBounds: window.read,
          onChanged: (_) async => throw StateError('disk'),
          onClose: () async => throw StateError('disk'),
          child: const SizedBox.shrink(),
        ),
      );
      await saveWindowGeometryBeforeQuit();
    });
  });
}

/// A stand-in for a disk error, without touching the file system.
class FileSystemExceptionLike implements Exception {
  /// Creates the error.
  const FileSystemExceptionLike();
}
