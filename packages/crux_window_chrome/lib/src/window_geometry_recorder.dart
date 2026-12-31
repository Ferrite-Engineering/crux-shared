// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:crux_window_chrome/src/window_bounds.dart';

/// How long the window must stay still after a resize, move, maximize or
/// unmaximize before its geometry is recorded. One drag is one save.
const Duration kWindowGeometryDebounce = Duration(milliseconds: 600);

/// The decision half of `buildWindowGeometryPersister`: when to read the
/// window's geometry and when to hand it to the host to store. Pure Dart, so
/// the debounce, the de-duplication and the close-time write are unit-tested
/// without a window.
///
/// * [schedule] is called on every geometry event. It restarts a [debounce]
///   timer; only when the window has been still that long is the geometry
///   read and written, so a drag produces one write.
/// * [flush] records now: it cancels a pending timer and writes the current
///   geometry at once, even when it equals the last geometry written. The
///   persister calls it when the app closes or quits, so a resize made less
///   than [debounce] before closing is not lost, and a host whose stored
///   copy was replaced since the last write (a workspace reset or open, or a
///   write the host held back) gets the geometry again.
/// * A read that returns null or throws writes nothing. A debounced write of
///   geometry equal to the last geometry written is skipped. A write that
///   throws is forgotten, so the same geometry is written again next time.
class WindowGeometryRecorder {
  /// Creates a recorder that reads geometry with [read] and stores it with
  /// [write].
  WindowGeometryRecorder({
    required this.read,
    required this.write,
    this.debounce = kWindowGeometryDebounce,
  });

  /// Reads the window's current geometry, or null when it cannot be read.
  final Future<WindowBounds?> Function() read;

  /// Stores [WindowBounds] in the host product's own location.
  final Future<void> Function(WindowBounds bounds) write;

  /// The quiet period [schedule] waits for.
  final Duration debounce;

  Timer? _timer;
  WindowBounds? _lastWritten;
  bool _disposed = false;

  /// Whether a debounced write is waiting to run.
  bool get hasPendingWrite => _timer?.isActive ?? false;

  /// Records the geometry once the window has been still for [debounce].
  void schedule() {
    if (_disposed) return;
    _timer?.cancel();
    _timer = Timer(debounce, () {
      _timer = null;
      unawaited(_record());
    });
  }

  /// Records the current geometry now, cancelling any pending debounced
  /// write, and writes it even when it equals the last geometry written.
  /// Completes once the host's [write] has completed (or at once when the
  /// geometry cannot be read).
  Future<void> flush() async {
    _timer?.cancel();
    _timer = null;
    await _record(force: true);
  }

  /// Cancels a pending write. Later [schedule] calls do nothing; [flush]
  /// still records, so a close after teardown is not lost.
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _record({bool force = false}) async {
    final WindowBounds? bounds;
    try {
      bounds = await read();
    } on Object {
      return;
    }
    if (bounds == null || (!force && bounds == _lastWritten)) return;
    _lastWritten = bounds;
    try {
      await write(bounds);
    } on Object {
      // Best-effort: a failed write must never surface. Forget it so the
      // same geometry is tried again on the next event or at close.
      if (_lastWritten == bounds) _lastWritten = null;
    }
  }
}
