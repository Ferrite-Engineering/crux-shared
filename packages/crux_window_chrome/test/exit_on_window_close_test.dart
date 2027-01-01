// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:crux_window_chrome/src/exit_on_window_close.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nativeapi/nativeapi.dart' as native;

import 'support/fake_window.dart';

/// The expected behaviour is the one `routeWindowCloseThroughExitRequest`
/// documents and 1.1's Linux smoke test confirmed: a window close is held
/// and becomes one cancelable exit request to the app; nativeapi's contract
/// is that a listener that cancels a close request keeps the window.
void main() {
  group('routeWindowCloseThroughExitRequest', () {
    test('installs one listener on the window', () {
      final window = FakeWindow();
      final handler = routeWindowCloseThroughExitRequest(
        window: window,
        requestExit: () async => AppExitResponse.exit,
      );
      expect(handler, isNotNull);
      expect(window.listenerCount, 1);
    });

    test('a window that refuses the listener answers null', () {
      final window = FakeWindow()..refuseWith = StateError('refused');
      expect(
        routeWindowCloseThroughExitRequest(
          window: window,
          requestExit: () async => AppExitResponse.exit,
        ),
        isNull,
      );
    });

    test('a close request is cancelled and asks the app to exit', () async {
      final window = FakeWindow();
      var asked = 0;
      routeWindowCloseThroughExitRequest(
        window: window,
        requestExit: () async {
          asked++;
          return AppExitResponse.exit;
        },
      );
      final request = FakeCloseRequest();
      window.emit(closeRequested(request));
      await pumpEventQueue();
      expect(request.cancels, 1, reason: 'the window is held open');
      expect(asked, 1);
      expect(window.calls, isNot(contains('close')));
    });

    test('a failed request stops intercepting and closes the window', () async {
      final window = FakeWindow();
      routeWindowCloseThroughExitRequest(
        window: window,
        requestExit: () async => throw StateError('no engine'),
      );
      window.emit(closeRequested(FakeCloseRequest()));
      await pumpEventQueue();
      expect(window.listenerCount, 0, reason: 'the listener removed itself');
      expect(window.calls.last, 'close');
    });

    test('other window events are ignored', () async {
      final window = FakeWindow();
      var asked = 0;
      routeWindowCloseThroughExitRequest(
        window: window,
        requestExit: () async {
          asked++;
          return AppExitResponse.exit;
        },
      );
      window
        ..emit(const native.WindowFocusedEvent(windowId: 1))
        ..emit(const native.WindowMaximizedEvent(windowId: 1));
      await pumpEventQueue();
      expect(asked, 0);
    });
  });

  group('ExitRequestOnWindowClose', () {
    test('a window close asks the app to exit', () async {
      var asked = 0;
      var forced = 0;
      var cancelled = 0;
      ExitRequestOnWindowClose(
        requestExit: () async {
          asked++;
          return AppExitResponse.exit;
        },
        forceClose: () => forced++,
      ).onCloseRequested(cancel: () => ++cancelled > 0);
      await pumpEventQueue();
      expect(cancelled, 1);
      expect(asked, 1);
      expect(forced, 0);
    });

    test('a cancelled exit leaves the window alone', () async {
      var forced = 0;
      ExitRequestOnWindowClose(
        requestExit: () async => AppExitResponse.cancel,
        forceClose: () => forced++,
      ).onCloseRequested(cancel: () => true);
      await pumpEventQueue();
      expect(forced, 0);
    });

    test('a second close while the first is answered is held and asks '
        'once', () async {
      var asked = 0;
      var cancelled = 0;
      bool cancel() => ++cancelled > 0;
      final answer = Completer<AppExitResponse>();
      final listener =
          ExitRequestOnWindowClose(
              requestExit: () {
                asked++;
                return answer.future;
              },
              forceClose: () {},
            )
            ..onCloseRequested(cancel: cancel)
            ..onCloseRequested(cancel: cancel);
      expect(asked, 1);
      expect(cancelled, 2, reason: 'the second close is held too');
      answer.complete(AppExitResponse.cancel);
      await pumpEventQueue();
      listener.onCloseRequested(cancel: cancel);
      expect(asked, 2);
    });

    test('a close the system requires goes ahead unasked', () async {
      var asked = 0;
      ExitRequestOnWindowClose(
        requestExit: () async {
          asked++;
          return AppExitResponse.exit;
        },
        forceClose: () {},
      ).onCloseRequested(cancel: () => false);
      await pumpEventQueue();
      expect(asked, 0);
    });

    test('a failed request still closes the window', () async {
      var forced = 0;
      ExitRequestOnWindowClose(
        requestExit: () async => throw StateError('no engine'),
        forceClose: () => forced++,
      ).onCloseRequested(cancel: () => true);
      await pumpEventQueue();
      expect(forced, 1);
    });

    test('a close request event reaches onCloseRequested with its cancel', () {
      final request = FakeCloseRequest();
      ExitRequestOnWindowClose(
        requestExit: () => Completer<AppExitResponse>().future,
        forceClose: () {},
      ).onWindowEvent(closeRequested(request));
      expect(request.cancels, 1);
    });
  });
}
