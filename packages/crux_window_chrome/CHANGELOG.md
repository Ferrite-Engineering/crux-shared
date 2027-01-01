# Changelog

## Unreleased

- **A minimized window is never saved.** `readCurrentWindowBounds()` returns
  null while the window is minimized. Windows parks a minimized window off
  screen at (-32000, -32000), about 160 x 28, and reports it as not
  maximized, so closing the app while minimized (or a debounced save that
  fired after a minimize) stored that rectangle, and the next launch opened
  at 800 x 500, centred and not maximized. The last good geometry now stays
  stored, including its maximized flag.
- **window_manager 0.7, on its native API.** window_manager 0.6 rebuilt the
  plugin on nativeapi (one C++ core, `cnativeapi`, compiled by a build hook
  and driven through FFI) and moved the 0.5 API to a deprecated
  `legacy.dart`. The chrome now calls the native `Window` API directly, and
  reads the displays from nativeapi's `DisplayManager`: `screen_retriever` is
  no longer a dependency, `nativeapi ^0.6.4` is. The public API is unchanged.
  - Windows and displays are in one logical desktop space on every platform,
    so the restore fits with every scale at 1 (0.5 compared in physical
    pixels on Windows). A geometry saved by 0.5 on a secondary display at a
    different scale can come back shifted, still wholly on a display.
  - The window is found once (nativeapi's `getCurrent()`, which finds the
    runner's still-hidden window) and kept, so a native dialog that becomes
    the active window never becomes the chrome's target.
  - The Linux close routing is a close-request listener: each close is
    cancelled and becomes one cancelable exit request, as before.
  - Tests drive a fake `Window` through `debugChromeWindowOverride`; the
    workspace skips the native library on every platform.
  - A host app skips the library where the chrome never calls it
    (`hooks.user_defines.cnativeapi.skip_platforms: [android, ios, macos]`);
    Linux builds, tests and CLI builds need the GTK, X11 and Xi development
    packages.
  - When `initWindowChrome` finds no window (the native window library did
    not load) or the window system refuses the chrome, it says so on stderr
    (`reportWindowChromeFault`) instead of leaving the system frame under the
    drawn title bar without a word.

- **The macOS request-attention handler is this package's plugin too.**
  `CruxWindowChromePlugin` answers `crux_window_chrome/attention`
  (`requestUserAttention({kind})`, `informational` or `critical`) beside the
  foreground channel, so a runner's own `WindowAttentionPlugin.swift` and its
  hand registration can go. Channel name, method name, argument and answer are
  unchanged. Windows and Linux runners still answer the channel themselves.

- **The macOS foreground hand-off is this package's plugin.** The
  `crux_window_chrome/foreground` channel is now answered on macOS by
  `CruxWindowChromePlugin`, a Swift package under `macos/crux_window_chrome/`
  that Flutter's generated registrant registers (`flutter.plugin` in the
  pubspec, macOS only). Each product's runner carried its own copy of the
  same Swift file and registered it by hand; those copies can go. Channel
  name, method names, arguments and answers are unchanged. The window it
  raises is the engine's own (`registrar.view.window`), read at call time.
  Windows and Linux runners still answer the channel themselves.

- **`bringWindowForward()`.** The one copy of what each product kept as its
  own: on Windows and Linux (`useCustomWindowChrome`) it restores a minimised
  window, shows it and focuses it through `window_manager`; elsewhere it does
  nothing; it never throws. Behind a conditional export, so neither
  `window_manager` nor `dart:io` reaches a web build.

- **Window geometry persistence is shared, for every product.** Only one
  product remembered its window's size and place on Windows and Linux; its
  store now lives here. New: `initDesktopWindowChrome({restoreFrom})` (the
  `bootstrap()` step; a no-op returning false on macOS, web and mobile),
  `peekPersistedWindowBounds({directoryFactory, fileName})` (a
  side-effect-free read from the host's own workspace document),
  `extrasWithWindowBounds`, `windowBoundsFromExtras`,
  `kWindowBoundsExtrasKey` and `kWorkspaceFileName`.
  `buildWindowGeometryPersister` gains `onClose` and `closeTimeout`: when the
  app is asked to exit (a window close on Windows and Linux) it writes the
  current geometry at once through `onChanged`, then awaits `onClose`, within
  `closeTimeout`, and never cancels the exit. A product's own Quit, which
  ends the process with `cruxExit` and sends no exit request, awaits the new
  `saveWindowGeometryBeforeQuit()` for the same write. The debounce and
  de-duplication moved into `WindowGeometryRecorder`, exported so a product
  can drive its store through it in tests; its `flush` (the close and Quit
  write) always writes, even geometry equal to the last write, so a host
  whose stored copy was replaced or held back since gets it again.
  Existing callers compile unchanged.

- **Windows logoff runs the exit listeners (runner contract).** The README
  now describes how a host's Windows runner turns `WM_ENDSESSION` into the
  cancelable `System.requestAppExit` the engine sends on a last-window close,
  and waits up to three seconds for the answer, so the session marker and
  the cross-probe peer file are removed at logoff, shutdown and restart. A
  new test pins the message and reply the runners rely on. No Dart API
  change.

- **Foreground hand-off for a directed cross-probe.** `WindowForegroundHandoff`
  and its default, `windowForegroundHandoff`, forward over the
  `crux_window_chrome/foreground` channel: `yieldForeground({pid})` in the
  sending app answers an activation token (empty when the platform needs
  none) or null, and `takeForeground({token})` in the target answers whether
  the window came forward. Per platform: macOS yields activation to the
  process (`NSApp.yieldActivation(to:)`, macOS 14 and later) and the target
  activates; Windows calls `AllowSetForegroundWindow` for the target's
  process and the target calls `SetForegroundWindow`; Linux passes an
  `xdg-activation` token on Wayland and presents the window on X11. With no
  native handler it makes no hand-off and never raises.
  `NoopWindowForegroundHandoff` turns it off.

- **Export namespace narrowed by 2 symbols.** `buildWindowTitleBar`, `windowAttentionChannel` left the barrel. No product build and no other package referenced them, so none was deprecated first; the declarations are unchanged and stay under `lib/src/`.

- **Closing the window on Linux asks the app first.** `window_manager`
  replaces the engine's `delete-event` handler, which turns a window close into
  `System.requestAppExit`, with one that lets GTK destroy the window. No
  `AppLifecycleListener` ran, so the unclean-shutdown marker was left behind and
  every window close counted as a crash at the next launch. `initWindowChrome`
  now holds the window open on close and asks the engine to exit through
  `ServicesBinding.exitApplication(AppExitType.cancelable)`. If that request
  fails, the window is closed anyway.

- **A restored window is fitted to the display it lands on.** Saved geometry
  was checked against fixed limits only, so a window saved on another display,
  at another scale or beside another taskbar could open partly off screen (on
  Windows at 175%, 2894 px wide on a 2880 px work area). `initWindowChrome`
  now reads the displays' work areas and applies
  `WindowBounds.fittedToDisplays`: the window is shrunk to fit and moved fully
  onto the work area of the display it overlaps most, or centred on the
  primary display when that display is gone. A maximized window is placed
  first, so it maximizes on its own display. New: `DisplayWorkArea`.

- **SIGTERM and SIGHUP quit like a window close (Linux and macOS).**
  `routeTerminationSignalsThroughExitRequest` watches both signals and sends
  the same cancelable exit request a window close does, so every exit
  listener runs (the session marker and the cross-probe peer file are
  removed), then ends the process, within ten seconds at most. A second
  signal starts nothing new. `initWindowChrome` installs it on Linux.

## 0.2.0

- Add the portable **request-attention** primitive, for an actionable
  cross-probe arriving at a window that is not in front. `requestUserAttention({WindowAttentionKind kind})` nudges the OS's
  attention affordance — macOS dock bounce (`NSApp.requestUserAttention`),
  Windows taskbar flash (`FlashWindowEx`), Linux X11/Wayland urgency / `xdg`
  attention hint — **without ever raising, focusing, or foregrounding the
  window** (decision 1: no focus steal). Meant to be called from the shared CXP
  inbound hook when an actionable message is applied.
- Implemented as a swappable seam: `WindowAttentionRequester` with the default
  `MethodChannelWindowAttentionRequester` (forwards to the host's native handler
  over the `crux_window_chrome/attention` channel) and `NoopWindowAttentionRequester`.
  `window_manager` (already a dependency) exposes no attention API, so this uses
  a minimal method channel; the host wires the native side in its runner.
- Gracefully **no-ops** where attention is unavailable — web, an unsupported
  platform, or an app that has not wired the native side — by swallowing
  `MissingPluginException` / `PlatformException`, so an app's widget tests never
  explode when their CXP inbound hook fires. The settable `windowAttentionRequester`
  global lets a user setting gate the feature (assign `NoopWindowAttentionRequester`
  to turn it off).
- No change to the existing window-chrome surface.

## 0.1.0

- Initial release. The suite's VS Code-style frameless window chrome, promoted
  from the proven WaveCrux implementation as the shared source of truth so all
  four desktop products render identical chrome on Windows/Linux.
- `useCustomWindowChrome` — the single platform predicate (`!kIsWeb && (windows
  || linux)`) every host branches on — plus `windowChromeLeftResizeEdge`, the
  left resize-edge inset a `VirtualWindowFrame` overlays on Linux.
- Window-manager wiring, web-guarded behind a conditional-import facade so
  neither `window_manager` nor `dart:io` reaches a web build: `initWindowChrome`
  (frameless `TitleBarStyle.hidden` + geometry restore before first show),
  `buildWindowFrame` (`VirtualWindowFrame` shadow/resize edges),
  `buildWindowGeometryPersister` (debounced, de-duplicated in-session persist),
  and `readCurrentWindowBounds`.
- `buildWindowTitleBar` — the VS Code title bar (host-supplied `logo`, inline
  `menuBar`, min/maximize/close caption buttons).
- `MnemonicMenuBar` / `MnemonicMenuEntry` — the left-aligned Material menu bar
  with native Alt access-key underline + latch behaviour.
- `WindowBounds` — the persisted window-geometry model (pure Dart), with
  `sanitizedForRestore` off-screen/degenerate guards.
- The host keeps its own `DesktopMenuBar`: macOS renders a native
  `PlatformMenuBar`; Windows/Linux feed a `MnemonicMenuBar` into
  `buildWindowTitleBar`.
