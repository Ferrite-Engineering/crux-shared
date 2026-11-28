// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// The key handler that lifts the hold, or null when none is installed, and
/// the focus manager it is installed on.
KeyEventResult Function(KeyEvent)? _ringHandler;
FocusManager? _ringManager;

bool get _isDesktopPlatform => switch (defaultTargetPlatform) {
  TargetPlatform.macOS ||
  TargetPlatform.windows ||
  TargetPlatform.linux => true,
  TargetPlatform.android ||
  TargetPlatform.iOS ||
  TargetPlatform.fuchsia => false,
};

/// Keeps the keyboard focus ring off whichever control holds focus, until the
/// user navigates with the keyboard.
///
/// On desktop Flutter starts in "traditional" highlight mode, so a control
/// that takes focus at launch, or that the app focuses for the screen reader's
/// sake, is drawn with a ring before any key was pressed, which reads as an
/// error or a stuck selection. The focus stays (a screen reader needs it);
/// only the ring waits. The first Tab or arrow key hands the decision back to
/// Flutter's automatic strategy, which has by then seen a key event and shows
/// the ring; a pointer click afterwards hides it again, as it does anywhere.
/// Other keys, a shortcut chord included, leave the ring off.
///
/// Does nothing off desktop, when the hold is already installed, or when the
/// strategy has been pinned to `alwaysTraditional`. Safe to call repeatedly.
void holdFocusRingUntilKeyboardNavigation() {
  if (!_isDesktopPlatform) return;
  final manager = FocusManager.instance;
  if (manager.highlightStrategy == FocusHighlightStrategy.alwaysTraditional) {
    return;
  }
  manager.highlightStrategy = FocusHighlightStrategy.alwaysTouch;
  if (_ringHandler != null && identical(_ringManager, manager)) return;
  KeyEventResult handler(KeyEvent event) {
    if (event is! KeyDownEvent || !_isNavigationKey(event.logicalKey)) {
      return KeyEventResult.ignored;
    }
    manager.removeEarlyKeyEventHandler(handler);
    _ringHandler = null;
    _ringManager = null;
    manager.highlightStrategy = FocusHighlightStrategy.automatic;
    return KeyEventResult.ignored;
  }

  _ringHandler = handler;
  _ringManager = manager;
  manager.addEarlyKeyEventHandler(handler);
}

bool _isNavigationKey(LogicalKeyboardKey key) =>
    key == LogicalKeyboardKey.tab ||
    key == LogicalKeyboardKey.arrowUp ||
    key == LogicalKeyboardKey.arrowDown ||
    key == LogicalKeyboardKey.arrowLeft ||
    key == LogicalKeyboardKey.arrowRight;
