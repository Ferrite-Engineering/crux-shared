// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_material/crux_material.dart';
import 'package:flutter/gestures.dart';

/// A transparent wrapper that fires [onContextMenu] on both right-click
/// (desktop) and long-press (touch platforms), unifying the two interaction
/// patterns. The suite-wide "long-press = right-click" affordance.
///
/// - **Desktop OS in a pointer-first layout:** [onContextMenu] fires on
///   secondary-button tap-up (right-click / two-finger tap on macOS).
///   Long-press is **not** enabled to avoid an unexpected 500 ms delay on
///   pointer devices.
/// - **All other contexts** (touch-first layouts, or any iOS / Android host
///   even when the window is desktop-sized — e.g. a large tablet in
///   landscape): [onContextMenu] fires on long-press start of a finger or a
///   pen. A held mouse or trackpad button is not a long press; right-click
///   works if an external mouse is connected.
///
/// The callback receives the global [Offset] so callers can position a
/// popup menu or custom overlay at the correct screen location.
///
/// The host platform is read from the inherited theme
/// (`Theme.of(context).platform`) so `MaterialApp` / `ThemeData` overrides
/// flow through to this check (used by widget tests). The host supplies
/// [isTouchLayout] from its own responsive-layout classification (e.g.
/// phone / phone-landscape / tablet device classes map to `true`); it
/// matters on web, where a touch device can report a desktop
/// `TargetPlatform` and only the layout classification knows the user is
/// on touch. It defaults to `false` (pointer-first).
class PlatformContextMenu extends StatelessWidget {
  /// Creates the wrapper. See the class docs for how [isTouchLayout]
  /// interacts with the host platform.
  const PlatformContextMenu({
    required this.child,
    required this.onContextMenu,
    this.isTouchLayout = false,
    super.key,
  });

  /// The widget whose area triggers the context menu.
  final Widget child;

  /// Called with the global screen position where the context menu should
  /// appear. On right-click this is the pointer-up location; on long-press
  /// this is the press start location.
  final void Function(Offset globalPosition) onContextMenu;

  /// Whether the host's responsive layout is currently touch-first.
  /// Enables the long-press trigger even on a desktop `TargetPlatform`.
  final bool isTouchLayout;

  @override
  Widget build(BuildContext context) {
    final platform = Theme.of(context).platform;
    final enableLongPress = shouldEnableLongPressContextMenu(
      isTouchLayout: isTouchLayout,
      platform: platform,
    );

    // Long-press is a touch gesture. A mouse or trackpad press that is held
    // is a slow click, which over a remote display is common (the button-up
    // arrives late), so it never opens the menu; right-click is its route.
    // The device filter is on the long-press recognizer alone, so it does not
    // reach the secondary-button tap.
    //
    // Both recognizers live on one detector, so the wrapper is one semantics
    // annotation. A second detector nested inside would be a separate
    // annotation that the child's semantics merge into: on a touch layout a
    // row and the controls beside it (a lock, a button without its own tap
    // action) would become one node with one label, and a screen reader would
    // no longer reach the control by itself.
    return RawGestureDetector(
      behavior: HitTestBehavior.translucent,
      gestures: <Type, GestureRecognizerFactory>{
        TapGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
              () => TapGestureRecognizer(debugOwner: this),
              (recognizer) =>
                  recognizer.onSecondaryTapUp = (d) =>
                      onContextMenu(d.globalPosition),
            ),
        if (enableLongPress)
          LongPressGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
                () => LongPressGestureRecognizer(
                  debugOwner: this,
                  supportedDevices: _longPressDevices,
                ),
                (recognizer) =>
                    recognizer.onLongPressStart = (d) =>
                        onContextMenu(d.globalPosition),
              ),
      },
      child: child,
    );
  }
}

/// The pointers whose long press opens a [PlatformContextMenu]: a finger or
/// a pen. A mouse or trackpad opens it with a right-click.
const Set<PointerDeviceKind> _longPressDevices = {
  PointerDeviceKind.touch,
  PointerDeviceKind.stylus,
  PointerDeviceKind.invertedStylus,
};

/// Returns true when long-press should fire a context menu for a layout
/// classified as [isTouchLayout] running on the given [platform].
///
/// Enabled for:
/// - touch-first layouts (the host's phone / phone-landscape / tablet
///   classes), or
/// - any non-desktop host platform (iOS, Android) regardless of layout
///   class. This is what catches a large tablet in landscape, which the
///   host may classify as a desktop-sized layout but which has no
///   right-click without an external mouse.
bool shouldEnableLongPressContextMenu({
  required bool isTouchLayout,
  required TargetPlatform platform,
}) {
  if (isTouchLayout) return true;
  return platform != TargetPlatform.linux &&
      platform != TargetPlatform.macOS &&
      platform != TargetPlatform.windows;
}
