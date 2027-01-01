// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_window_chrome/src/chrome_window.dart';
import 'package:crux_window_chrome/src/window_chrome_platform.dart';

/// Raises the window on Windows and Linux (`useCustomWindowChrome`), where
/// the chrome drives the window; a no-op anywhere else. Never throws.
Future<void> bringWindowForward() async {
  if (!useCustomWindowChrome) return;
  final window = chromeWindow();
  if (window == null) return;
  try {
    // `show` does not un-minimise the window everywhere; restoring first
    // keeps the raise true on every platform.
    if (window.isMinimized) window.restore();
    window
      ..show()
      ..focus();
  } on Object {
    // Raising the window is a courtesy; what was handed over opens either way.
  }
}
