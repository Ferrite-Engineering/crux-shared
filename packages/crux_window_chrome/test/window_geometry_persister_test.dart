// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:crux_material/crux_material.dart';
import 'package:crux_window_chrome/crux_window_chrome.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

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

/// Sends a `window_manager` event the way its native side does.
Future<void> _windowEvent(WidgetTester tester, String eventName) async {
  const codec = StandardMethodCodec();
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    'window_manager',
    codec.encodeMethodCall(MethodCall('onEvent', {'eventName': eventName})),
    (_) {},
  );
}

void main() {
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

      for (final event in ['resize', 'resized', 'move', 'moved', 'maximize']) {
        await _windowEvent(tester, event);
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(writes, isEmpty);
      await tester.pump(kWindowGeometryDebounce);
      expect(writes, [window.bounds]);

      window.bounds = const WindowBounds(width: 1400, height: 900);
      await _windowEvent(tester, 'unmaximize');
      await tester.pump(kWindowGeometryDebounce);
      expect(writes, hasLength(2));
      expect(writes.last, const WindowBounds(width: 1400, height: 900));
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
      await _windowEvent(tester, 'resize');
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
      await _windowEvent(tester, 'resize');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(kWindowGeometryDebounce * 2);
      expect(writes, isEmpty);
      expect(await tester.binding.handleRequestAppExit(), AppExitResponse.exit);
      expect(writes, isEmpty);
      await saveWindowGeometryBeforeQuit();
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
      await _windowEvent(tester, 'resize');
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
