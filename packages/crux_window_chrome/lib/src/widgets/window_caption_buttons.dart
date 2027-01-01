// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_material/crux_material.dart';
import 'package:crux_window_chrome/src/chrome_window.dart';
import 'package:window_manager/window_manager.dart';

/// The minimize / maximize-restore / close buttons drawn at the right edge of
/// the window title bar when the app provides its own frameless chrome on
/// Windows/Linux.
///
/// Uses `window_manager`'s themed [WindowCaptionButton]s (which already match
/// the Windows caption-button hover/press feedback and pick light/dark glyphs
/// from [Brightness]) and follows the window's maximized and restored events
/// so the middle button swaps between the maximize and restore glyphs as the
/// user maximizes / restores by any means (button, double-click, OS shortcut).
///
/// Every window call is guarded so the widget builds with no window to drive
/// (widget tests, unsupported hosts): the glyph then stays at maximize and
/// the button actions do nothing.
class WindowCaptionButtons extends StatefulWidget {
  /// Creates the min/maximize/close caption buttons.
  const WindowCaptionButtons({super.key});

  /// Width of one caption button: `window_manager`'s own 46 px minimum, the
  /// Windows caption-button width. Each button is held to exactly this, so
  /// [width] is true by construction rather than an estimate.
  static const double buttonWidth = 46;

  /// Total width of the three caption buttons. The title bar sizes the menu
  /// bar's allowance from it, so it must never under-state the real width.
  static const double width = buttonWidth * 3;

  @override
  State<WindowCaptionButtons> createState() => _WindowCaptionButtonsState();
}

class _WindowCaptionButtonsState extends State<WindowCaptionButtons> {
  bool _isMaximized = false;
  Window? _window;
  ListenerId? _listener;

  @override
  void initState() {
    super.initState();
    final window = _window = chromeWindow();
    if (window == null) return;
    try {
      _listener = window.addListener(_onWindowEvent);
      _isMaximized = window.isMaximized;
    } on Object {
      // A window system that refuses: keep the maximize glyph.
    }
  }

  @override
  void dispose() {
    final listener = _listener;
    if (listener != null) {
      try {
        _window?.removeListener(listener);
      } on Object {
        // The window is already gone.
      }
    }
    super.dispose();
  }

  void _onWindowEvent(WindowEvent event) {
    switch (event) {
      case WindowMaximizedEvent() || WindowRestoredEvent():
        _syncMaximized();
      default:
        break;
    }
  }

  void _syncMaximized() {
    try {
      final maximized = _window?.isMaximized ?? false;
      if (mounted && maximized != _isMaximized) {
        setState(() => _isMaximized = maximized);
      }
    } on Object {
      // Keep the current glyph.
    }
  }

  /// Runs [action] on the window, if there is one; never throws into the
  /// gesture.
  void _act(void Function(Window window) action) {
    final window = _window;
    if (window == null) return;
    try {
      action(window);
    } on Object {
      // A window system that refuses the action leaves the window as it is.
    }
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _fixedWidth(
          WindowCaptionButton.minimize(
            brightness: brightness,
            onPressed: () => _act((w) => w.minimize()),
          ),
        ),
        _fixedWidth(
          _isMaximized
              ? WindowCaptionButton.unmaximize(
                  brightness: brightness,
                  onPressed: () => _act((w) => w.unmaximize()),
                )
              : WindowCaptionButton.maximize(
                  brightness: brightness,
                  onPressed: () => _act((w) => w.maximize()),
                ),
        ),
        _fixedWidth(
          WindowCaptionButton.close(
            brightness: brightness,
            // A close request: on Linux the chrome's close listener turns it
            // into the app's exit request, as the desktop's own close is.
            onPressed: () => _act((w) => w.close()),
          ),
        ),
      ],
    );
  }

  static Widget _fixedWidth(Widget button) => SizedBox(
    width: WindowCaptionButtons.buttonWidth,
    child: button,
  );
}
