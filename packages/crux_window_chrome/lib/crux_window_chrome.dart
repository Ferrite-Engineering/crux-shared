// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

/// Cross-suite VS Code-style frameless window chrome for the EDACrux suite.
///
/// The desktop products (WaveCrux, NetCrux, LintCrux, SimCrux) draw their own
/// title bar on **Windows and Linux** instead of the OS-drawn one: an app logo
/// at the far left, a left-aligned in-window menu bar with native Alt
/// access-key mnemonics, and custom min/maximize/close caption buttons. macOS
/// keeps its native title bar + top-of-screen system menu; web and mobile have
/// no window frame.
///
/// The mechanism is entirely runtime `window_manager` 0.7 on its native API
/// (`window.titleBarStyle = TitleBarStyle.hidden` removes the OS
/// decorations) plus Flutter-drawn widgets — the native runners install
/// **no** GTK header bar and no window_manager setup. This package owns the
/// reusable half:
///
/// - `useCustomWindowChrome` / `windowChromeLeftResizeEdge` — the platform
///   predicate every host branches on, and the left resize-edge inset.
/// - `initWindowChrome` / `buildWindowFrame` / `buildWindowGeometryPersister` /
///   `readCurrentWindowBounds` — the `bootstrap()` and root-builder wiring,
///   web-guarded by a conditional-import facade.
/// - `buildWindowTitleBar` — the VS Code title bar; the host passes its own
///   `logo` widget and the in-window `menuBar`.
/// - `MnemonicMenuBar` / `MnemonicMenuEntry` — the left-aligned Material menu
///   bar with Alt-access-key underline + latch behaviour.
/// - `routeTerminationSignalsThroughExitRequest` — SIGTERM and SIGHUP become
///   the same exit request a window close is (Linux and macOS);
///   `initWindowChrome` installs it on Linux.
/// - `WindowBounds` / `DisplayWorkArea` — the persisted window geometry
///   model, and the display work areas a restored window is fitted to.
/// - `initDesktopWindowChrome` / `peekPersistedWindowBounds` /
///   `extrasWithWindowBounds` / `windowBoundsFromExtras`: Windows and Linux
///   window-geometry persistence. Each product keeps the geometry in its own
///   workspace document's `extras`, peeks it before the first frame, and
///   records it (debounced, and once more on close) through
///   `buildWindowGeometryPersister`, whose decisions are
///   `WindowGeometryRecorder`'s. A product's own Quit awaits
///   `saveWindowGeometryBeforeQuit` before `cruxExit`. macOS uses each
///   runner's frame autosave.
/// - `requestUserAttention` / `WindowAttentionRequester` — the portable
///   request-attention primitive (dock bounce / taskbar flash / Wayland
///   urgency) the CXP inbound hook calls; never steals focus, gracefully
///   no-ops where unavailable, and swappable behind a user setting.
/// - `windowForegroundHandoff` / `WindowForegroundHandoff`: the directed
///   cross-probe's foreground hand-off. The sending app yields the
///   foreground to the target's process; the target takes it with the token
///   the sender passed. Degrades to no hand-off where the host has not wired
///   the native side. On macOS the native side is this package's own plugin
///   (`CruxWindowChromePlugin`), which Flutter's generated registrant
///   registers; the Windows and Linux runners answer the channel themselves.
/// - `bringWindowForward`: raises the window on Windows and Linux when a
///   later launch handed this running instance files or a link; a no-op
///   elsewhere.
///
/// Each host keeps its own `DesktopMenuBar` (it is coupled to that product's
/// action catalog): on macOS it renders a native `PlatformMenuBar`; on
/// Windows/Linux it feeds a `MnemonicMenuBar` into `buildWindowTitleBar`.
library;

export 'src/bring_window_forward.dart';
export 'src/widgets/mnemonic_menu_bar.dart'
    show MnemonicMenuBar, MnemonicMenuEntry;
export 'src/window_attention.dart' hide windowAttentionChannel;
export 'src/window_bounds.dart';
export 'src/window_bounds_store.dart';
export 'src/window_chrome.dart' hide buildWindowTitleBar;
export 'src/window_chrome_bootstrap.dart';
export 'src/window_chrome_platform.dart';
export 'src/window_foreground.dart' hide windowForegroundChannel;
export 'src/window_geometry_recorder.dart';
