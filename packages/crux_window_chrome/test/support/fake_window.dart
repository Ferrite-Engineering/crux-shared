// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:nativeapi/nativeapi.dart' as native;

/// A native window a test drives, standing in for the runner's window.
///
/// Built on a borrowed handle, so constructing it reaches no native code;
/// every member the window chrome calls is overridden to record the call
/// and answer from fields the test sets. A member the chrome does not call
/// is left to the real class and throws in a test process (no library),
/// which makes an unexpected call fail loudly.
///
/// The expected behaviour comes from nativeapi's `Window` contract (its
/// documented members and events), not from the chrome's code.
class FakeWindow extends native.Window {
  /// A window that is not maximized, not minimized, at [bounds].
  FakeWindow({
    this.currentBounds = const native.Rectangle(
      x: 0,
      y: 0,
      width: 1280,
      height: 720,
    ),
  }) : super.borrowed(0);

  /// Every call, in order: `show`, `focus`, `titleBarStyle=hidden`,
  /// `minimumSize=800x500`, `setSize=900x600`, `bounds=10,20,900x600`, ...
  final List<String> calls = <String>[];

  /// What [bounds] answers, and what the setter stores.
  native.Rectangle currentBounds;

  /// What [isMaximized] answers; [maximize] and [unmaximize] change it.
  bool maximized = false;

  /// What [isMinimized] answers; [restore] clears it.
  bool minimized = false;

  /// When set, every recorded call throws it (a window system that refuses).
  Error? refuseWith;

  final Map<native.ListenerId, FutureOr<void> Function(native.WindowEvent)>
  _listeners =
      <native.ListenerId, FutureOr<void> Function(native.WindowEvent)>{};
  int _nextListener = 1;

  /// How many listeners are registered now.
  int get listenerCount => _listeners.length;

  /// Delivers [event] to every registered listener, as the native side does.
  void emit(native.WindowEvent event) {
    for (final listener in _listeners.values.toList()) {
      unawaited(Future<void>.sync(() => listener(event)));
    }
  }

  void _record(String call) {
    final error = refuseWith;
    if (error != null) throw error;
    calls.add(call);
  }

  static String _n(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  @override
  native.WindowId get id => 1;

  @override
  native.ListenerId addListener(
    FutureOr<void> Function(native.WindowEvent) callback,
  ) {
    _record('addListener');
    final id = _nextListener++;
    _listeners[id] = callback;
    return id;
  }

  @override
  bool removeListener(native.ListenerId listenerId) {
    calls.add('removeListener');
    return _listeners.remove(listenerId) != null;
  }

  @override
  set titleBarStyle(native.TitleBarStyle value) =>
      _record('titleBarStyle=${value.name}');

  @override
  set minimumSize(native.Size value) =>
      _record('minimumSize=${_n(value.width)}x${_n(value.height)}');

  @override
  void setSize(native.Size size, bool animate) =>
      _record('setSize=${_n(size.width)}x${_n(size.height)}');

  @override
  native.Rectangle get bounds {
    _record('bounds');
    return currentBounds;
  }

  @override
  set bounds(native.Rectangle value) {
    _record(
      'bounds=${_n(value.x)},${_n(value.y)},'
      '${_n(value.width)}x${_n(value.height)}',
    );
    currentBounds = value;
  }

  @override
  void center() => _record('center');

  @override
  bool get isMaximized {
    _record('isMaximized');
    return maximized;
  }

  @override
  bool get isMinimized {
    _record('isMinimized');
    return minimized;
  }

  @override
  bool get isFocused => true;

  @override
  bool get isFullScreen => false;

  @override
  void maximize() {
    _record('maximize');
    maximized = true;
  }

  @override
  void unmaximize() {
    _record('unmaximize');
    maximized = false;
  }

  @override
  void minimize() => _record('minimize');

  @override
  void restore() {
    _record('restore');
    minimized = false;
  }

  @override
  void show() => _record('show');

  @override
  void focus() => _record('focus');

  @override
  bool close() {
    _record('close');
    return true;
  }

  @override
  void startDragging() => _record('startDragging');

  @override
  bool performTitleBarDoubleClick() {
    _record('performTitleBarDoubleClick');
    return true;
  }
}

/// A close request a test answers, standing in for nativeapi's shared
/// `EventRequest` (a borrowed handle; no native code).
class FakeCloseRequest extends native.EventRequest {
  /// A request that can be cancelled unless [cancelable] is false.
  FakeCloseRequest({this.cancelable = true}) : super.borrowed(0);

  /// Whether [cancel] succeeds, as for a close the user asked for; false
  /// stands for a close the system requires.
  final bool cancelable;

  /// How many times [cancel] was called.
  int cancels = 0;

  @override
  bool get isCancelable => cancelable;

  @override
  bool cancel() {
    cancels++;
    return cancelable;
  }
}

/// A close request event for [request] on the fake window.
native.WindowCloseRequestedEvent closeRequested(FakeCloseRequest request) =>
    native.WindowCloseRequestedEvent(windowId: 1, request: request);
