// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:ui' show AppExitResponse, AppExitType;

import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

/// Makes closing the window an exit *request* to the app, as the Flutter
/// engine itself does, instead of letting the window go down underneath
/// Dart.
///
/// On Linux the engine turns the window's `delete-event` into
/// `System.requestAppExit`, which reaches every `AppLifecycleListener`: the
/// unclean-shutdown detector removes its session marker there, and a product
/// can veto the exit. window_manager 0.5 disconnected that handler and let
/// GTK destroy the window with no Dart running, so every window close on
/// Linux left the marker behind and was counted as a crash at the next
/// launch. The native window library window_manager now runs on leaves the
/// engine's handler connected, but this keeps the close on one path the app
/// controls, whatever the embedder connects.
///
/// A close-request listener on [window] cancels each close (the title-bar
/// close, the desktop's close, Alt+F4) and asks the engine to exit through
/// [ServicesBinding.exitApplication] with [AppExitType.cancelable]. The
/// engine quits only if nobody cancels. A close the system requires (a
/// session ending) cannot be cancelled and goes ahead.
///
/// Called from `initWindowChrome` on Linux only. On Windows the engine's
/// lifecycle manager sees `WM_CLOSE` first; on macOS the native frame's close
/// reaches `applicationShouldTerminate`. Both already ask the app.
///
/// [requestExit] is a seam for tests; production passes none. Returns the
/// installed listener, or null when the window refused it (the engine's own
/// handling then applies).
ExitRequestOnWindowClose? routeWindowCloseThroughExitRequest({
  required Window window,
  Future<AppExitResponse> Function()? requestExit,
}) {
  ListenerId? listener;
  final handler = ExitRequestOnWindowClose(
    requestExit:
        requestExit ??
        () => ServicesBinding.instance.exitApplication(AppExitType.cancelable),
    forceClose: () {
      // Stop intercepting, then close: the window goes to the host's own
      // close handling, which no longer waits on this listener.
      final id = listener;
      if (id != null) window.removeListener(id);
      window.close();
    },
  );
  try {
    listener = window.addListener(handler.onWindowEvent);
  } on Object {
    return null;
  }
  return handler;
}

/// The close-request listener [routeWindowCloseThroughExitRequest] installs:
/// every close becomes one cancelable exit request. A second close while a
/// request is still being answered is held too but not asked again, so a
/// double click on the close button is one question to the app, not two. If
/// the request itself fails, the window is closed anyway through
/// [forceClose]: a close button that does nothing is worse than a marker
/// left behind.
class ExitRequestOnWindowClose {
  /// A listener that calls [requestExit] on each window close.
  ExitRequestOnWindowClose({
    required this.requestExit,
    required this.forceClose,
  });

  /// Asks the engine to exit; it quits once every listener agrees.
  final Future<AppExitResponse> Function() requestExit;

  /// Closes the window without asking, used only when [requestExit] fails.
  final void Function() forceClose;

  bool _pending = false;

  /// The window listener: a close request is handed to [onCloseRequested],
  /// every other event is ignored.
  void onWindowEvent(WindowEvent event) {
    if (event is WindowCloseRequestedEvent) {
      onCloseRequested(cancel: event.request.cancel);
    }
  }

  /// One close request. [cancel] vetoes it and answers false when the
  /// request cannot be cancelled (a close the system requires), which is
  /// then left to go ahead unasked.
  void onCloseRequested({required bool Function() cancel}) {
    if (!cancel()) return;
    if (_pending) return;
    _pending = true;
    unawaited(_ask());
  }

  Future<void> _ask() async {
    try {
      await requestExit();
    } on Object {
      try {
        forceClose();
      } on Object {
        // The window is already gone.
      }
    } finally {
      _pending = false;
    }
  }
}
