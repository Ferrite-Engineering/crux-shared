// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'dart:io' show stderr;

import 'package:crux_window_chrome/src/window_bounds.dart';
import 'package:flutter/foundation.dart';
import 'package:nativeapi/nativeapi.dart' as native;

/// The one place the window chrome finds the application window and the
/// connected displays. Every `dart:io` entry point of the package goes
/// through it, so a widget test sets an override instead of reaching the
/// native library (which a test process does not load).
///
/// Only imported from the `dart:io` implementations, so neither nativeapi
/// nor `dart:ffi` reaches a web build.

/// Replaces how [chromeWindow] finds the window. For tests only; null
/// restores the native lookup.
@visibleForTesting
native.Window? Function()? debugChromeWindowOverride;

/// Replaces how [readDisplayWorkAreas] reads the displays. For tests only;
/// null restores the native lookup.
@visibleForTesting
List<DisplayWorkArea> Function()? debugDisplayWorkAreasOverride;

/// Replaces where [reportWindowChromeFault] writes. For tests only; null
/// restores stderr.
@visibleForTesting
void Function(String message)? debugWindowChromeFaultSink;

native.Window? _resolved;
Object? _lookupError;

/// Why the last native window lookup failed (an unresolved native symbol when
/// the native window library did not load), or null when it did not fail.
Object? get chromeWindowLookupError => _lookupError;

/// Writes a fault of the window chrome a user would otherwise never see, such
/// as the chrome not being applied, to stderr: `developer.log` is invisible
/// in a shipped build, and a window that keeps its system frame under the
/// drawn title bar is otherwise silent. Never throws.
void reportWindowChromeFault(String message) {
  final sink = debugWindowChromeFaultSink;
  if (sink != null) {
    sink(message);
    return;
  }
  try {
    stderr.writeln(message);
  } on Object {
    // No stderr to write to.
  }
}

/// The application window the chrome drives, or null where there is none:
/// a test process without an override, a platform without the native
/// library, or a window system that answers nothing.
///
/// nativeapi's `WindowManager.getCurrent()` answers the active window, else
/// the process's own top-level window even while it is still hidden (a
/// Flutter runner shows its window only after the first frame, later than
/// `initWindowChrome` runs). The first window found is kept: later the
/// active window can be another of the process's own (a native dialog on
/// Windows), and the chrome must keep driving the main one. Each product
/// has one window. Never throws.
native.Window? chromeWindow() {
  final override = debugChromeWindowOverride;
  if (override != null) return override();
  final resolved = _resolved;
  if (resolved != null) return resolved;
  try {
    return _resolved = native.WindowManager.instance.getCurrent();
  } on Object catch (error) {
    // An unresolved native symbol (no library) throws ArgumentError; any
    // other failure means the same here: no window to drive.
    _lookupError = error;
    return null;
  }
}

/// The connected displays' work areas, in the logical desktop coordinates
/// the window's own bounds use, with the primary display marked.
///
/// nativeapi reports every display and window in one logical space on all
/// three desktop platforms (on Windows it lays the monitors out in logical
/// pixels itself), so every [DisplayWorkArea.scaleFactor] is 1. Throws when
/// the displays cannot be read; the caller falls back.
List<DisplayWorkArea> readDisplayWorkAreas() {
  final override = debugDisplayWorkAreasOverride;
  if (override != null) return override();
  return displayWorkAreasFrom([
    for (final display in native.DisplayManager.instance.getAll())
      (
        left: display.workArea.x,
        top: display.workArea.y,
        width: display.workArea.width,
        height: display.workArea.height,
        primary: display.isPrimary,
      ),
  ]);
}

/// [restore] fitted to the connected displays' work areas
/// ([readDisplayWorkAreas]), or [WindowBounds.sanitizedForRestore] when the
/// displays cannot be read.
///
/// The window and the displays are in one logical desktop space on every
/// platform, so every scale is 1.
WindowBounds? fitToDisplays(WindowBounds restore) {
  final List<DisplayWorkArea> areas;
  try {
    areas = readDisplayWorkAreas();
  } on Object {
    return restore.sanitizedForRestore();
  }
  return restore.fittedToDisplays(areas);
}

/// Frameless chrome, the minimum size, and [bounds] (already fitted to the
/// displays) on [window], then shows and focuses it: `initWindowChrome`'s
/// window work, split out so the order is testable.
///
/// Sized before it is shown, so there is no default-then-resize flash, and
/// placed before it is maximized, so it maximizes on the display it was
/// saved on and un-maximizes on screen. A null [bounds], or bounds with no
/// position, centres the window on its display.
void applyWindowChrome(native.Window window, WindowBounds? bounds) {
  window
    ..titleBarStyle = native.TitleBarStyle.hidden
    // Keep the same minimum the native runners requested (800x500) so the
    // chrome never collapses.
    ..minimumSize = const native.Size(width: 800, height: 500);
  if (bounds != null) {
    window.setSize(
      native.Size(width: bounds.width, height: bounds.height),
      false,
    );
    if (bounds.hasPosition) {
      window.bounds = native.Rectangle(
        x: bounds.left!,
        y: bounds.top!,
        width: bounds.width,
        height: bounds.height,
      );
    }
  }
  if (bounds == null || !bounds.hasPosition) window.center();
  if (bounds != null && bounds.maximized) window.maximize();
  window
    ..show()
    ..focus();
}

/// Whether [event] changes the geometry the persister saves: a move, a
/// resize, a maximize, or a restore (un-maximize and un-minimize both report
/// as a restore). Focus, blur, minimize and the rest change nothing saved.
///
/// nativeapi reports one event per change, so there is no separate
/// in-progress and completed pair as in window_manager 0.5; the debounce
/// collapses a drag's burst into one save either way.
bool changesSavedGeometry(native.WindowEvent event) => switch (event) {
  native.WindowMovedEvent() ||
  native.WindowResizedEvent() ||
  native.WindowMaximizedEvent() ||
  native.WindowRestoredEvent() => true,
  _ => false,
};

/// [displays] as the [DisplayWorkArea]s `WindowBounds.fittedToDisplays`
/// takes: one logical space, so scale 1 each. A display with an empty work
/// area (a monitor being disconnected) is left out.
List<DisplayWorkArea> displayWorkAreasFrom(
  Iterable<
    ({double left, double top, double width, double height, bool primary})
  >
  displays,
) => [
  for (final display in displays)
    if (display.width > 0 && display.height > 0)
      DisplayWorkArea(
        left: display.left,
        top: display.top,
        width: display.width,
        height: display.height,
        primary: display.primary,
      ),
];
