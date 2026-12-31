// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_window_chrome/src/window_chrome_platform.dart';
import 'package:window_manager/window_manager.dart';

/// Raises the window on Windows and Linux (`useCustomWindowChrome`), where
/// `initWindowChrome` has started `window_manager`; a no-op anywhere else.
/// Never throws.
Future<void> bringWindowForward() async {
  if (!useCustomWindowChrome) return;
  try {
    // `show` restores a minimised window itself in window_manager 0.5; the
    // explicit restore keeps that true whatever `show` does in a later one.
    if (await windowManager.isMinimized()) await windowManager.restore();
    await windowManager.show();
    await windowManager.focus();
  } on Object {
    // Raising the window is a courtesy; what was handed over opens either way.
  }
}
