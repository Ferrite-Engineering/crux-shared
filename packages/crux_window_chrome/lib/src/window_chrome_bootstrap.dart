// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_window_chrome/src/window_bounds.dart';
import 'package:crux_window_chrome/src/window_chrome.dart';
import 'package:crux_window_chrome/src/window_chrome_platform.dart';
import 'package:meta/meta.dart';

/// The `bootstrap()` step every desktop product runs before its first frame:
/// on Windows and Linux, makes the window frameless and restores the geometry
/// the window had when the app last closed.
///
/// Does nothing, and returns false, where [useCustomWindowChrome] is false:
/// macOS (each runner's frame autosave keeps the window's place there), web
/// and mobile. Otherwise reads the saved geometry with [restoreFrom] and
/// hands it to `initWindowChrome`, which fits it to the connected displays
/// (`WindowBounds.fittedToDisplays`: a window whose display is gone is
/// centred on the primary display, and the size is never below 800 x 500),
/// then returns true.
///
/// A null [restoreFrom] (a `--reset` launch), or one that returns null or
/// throws, opens the window at the default size, centred.
///
/// [initChrome] is a seam for tests; production passes none.
Future<bool> initDesktopWindowChrome({
  Future<WindowBounds?> Function()? restoreFrom,
  @visibleForTesting Future<void> Function({WindowBounds? restore})? initChrome,
}) async {
  if (!useCustomWindowChrome) return false;
  WindowBounds? restore;
  if (restoreFrom != null) {
    try {
      restore = await restoreFrom();
    } on Object {
      restore = null;
    }
  }
  await (initChrome ?? initWindowChrome)(restore: restore);
  return true;
}
