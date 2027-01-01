# crux_window_chrome

Cross-suite **VS Code-style frameless window chrome** for the EDACrux suite —
the custom title bar, left-aligned mnemonic menu bar, and window caption buttons
that WaveCrux pioneered, promoted here so NetCrux, LintCrux and SimCrux render
the identical look and feel.

## What it does

On **Windows and Linux** the desktop products hide the OS title bar and draw
their own in Flutter: app logo at the far left, a left-aligned menu bar with
native **Alt access-key** mnemonics, then min/maximize/close caption buttons.
**macOS** is deliberately excluded — it keeps its native title bar and the
top-of-screen system menu — and web/mobile have no window frame.

There is **no native runner trick**: the Linux/Windows runners install *no* GTK
header bar (only `gtk_window_set_title`) and no window setup code, and
`window_manager`'s native API (`window.titleBarStyle = TitleBarStyle.hidden`)
removes the OS decorations at runtime. A `VirtualWindowFrame` re-adds the drop
shadow and drag-to-resize edges a frameless window loses.

### The native window library

`window_manager` 0.7 runs on nativeapi: one C++ core library, `cnativeapi`,
compiled from source by a Dart build hook for every target an app builds,
driven through FFI. This package reaches it only through
`lib/src/chrome_window.dart`: `chromeWindow()` finds the application window
(nativeapi's `WindowManager.getCurrent()`, which also finds a runner window
that is still hidden, as it is when `initWindowChrome` runs) and keeps the
first one found; `readDisplayWorkAreas()` reads the displays'
work areas from `DisplayManager`. Windows and displays are in one logical
desktop space on every platform, so the restore fits with every scale at 1.
Every call is guarded: where there is no library or no window, the chrome does
nothing and never throws.

Tests set `debugChromeWindowOverride` (and `debugDisplayWorkAreasOverride`) to
a fake `Window` built on a borrowed handle (`test/support/fake_window.dart`),
so they never reach native code. The workspace root's pubspec skips the
library on every platform (`hooks.user_defines.cnativeapi.skip_platforms`).

## Public surface

| Symbol | Role |
|---|---|
| `useCustomWindowChrome` | The one predicate (`!kIsWeb && (windows \|\| linux)`) the host branches on in `bootstrap()`, the root `MaterialApp.builder`, and its `DesktopMenuBar`. |
| `windowChromeLeftResizeEdge` | Left resize-edge inset (8 dp on Linux) so a target flush to the window's left edge isn't swallowed by the resize strip. |
| `initWindowChrome({restore})` | Frameless setup + geometry restore before first show, fitted to the work area of the display it lands on. On Linux it also routes the window close and SIGTERM/SIGHUP through the app's exit request. Call in `bootstrap()` after `ensureInitialized()`, guarded by `useCustomWindowChrome`. |
| `routeTerminationSignalsThroughExitRequest()` | SIGTERM and SIGHUP become the exit request a window close sends; the process then ends, within ten seconds at most. Linux and macOS; `initWindowChrome` installs it on Linux, a macOS host calls it from its own startup. |
| `buildWindowFrame(child)` | Wraps the app in `VirtualWindowFrame`. |
| `initDesktopWindowChrome({restoreFrom})` | The `bootstrap()` step: does nothing on macOS, web and mobile (returns false); on Windows and Linux reads the saved geometry with `restoreFrom` and calls `initWindowChrome(restore: ...)`. A null `restoreFrom` (a `--reset` launch) or one that fails opens at the default, centred. |
| `buildWindowGeometryPersister({child, onChanged, onClose})` | Debounced, de-duplicated in-session geometry persist, plus one immediate write when the app is asked to exit (a window close on Windows and Linux), followed by `onClose`, where the host makes the save durable. Bounded by `closeTimeout`; never cancels the exit. |
| `saveWindowGeometryBeforeQuit()` | The persister's close-time write, for a product's own Quit: await it just before `cruxExit`, which sends no exit request. Bounded by each persister's `closeTimeout`, never throws, and completes at once where no persister is mounted. |
| `WindowGeometryRecorder` | The persister's decisions (debounce, de-duplication, the forced close-time write), pure Dart, for tests that drive a product's store the way the persister does. |
| `readCurrentWindowBounds()` | One-shot geometry read (e.g. a quit-time flush). Null while the window is minimized (Windows parks it off screen), so nothing is saved. |
| `peekPersistedWindowBounds({directoryFactory, fileName})` | Side-effect-free read of the saved geometry from the host's own workspace document (`extras.windowBounds`) before the first frame. Null on any failure. |
| `extrasWithWindowBounds` / `windowBoundsFromExtras` / `kWindowBoundsExtrasKey` | Write and read the geometry in a workspace `extras` map, so every product stores it the same way in its own document. |
| `buildWindowTitleBar({menuBar, logo})` | The VS Code title bar. The host passes its own icon widget as `logo`. |
| `MnemonicMenuBar` / `MnemonicMenuEntry` | The left-aligned menu bar with Alt underline + latch. |
| `WindowBounds` / `DisplayWorkArea` | Persisted window-geometry model and the display work areas `WindowBounds.fittedToDisplays` fits it to (pure Dart). |
| `requestUserAttention({kind})` | Portable request-attention primitive: dock bounce / taskbar flash / Wayland urgency, **never** a focus-steal. Call from the CXP inbound hook on an actionable message. Gracefully no-ops where unavailable. |
| `WindowAttentionRequester` / `NoopWindowAttentionRequester` | The swappable attention backend behind the settable `windowAttentionRequester` global — assign `NoopWindowAttentionRequester` to gate the feature behind a user setting. |
| `windowForegroundHandoff` / `WindowForegroundHandoff` / `NoopWindowForegroundHandoff` | The directed cross-probe's foreground hand-off: the sending app yields the foreground to the target's process, and the target takes it with the token the sender passed. On macOS this package's plugin answers it; on Windows and Linux the host's runner does. Makes no hand-off where nothing answers. |
| `bringWindowForward()` | Raises the window (restored if minimised, shown, focused) on Windows and Linux, where `useCustomWindowChrome` holds and the chrome drives the window; a no-op on macOS, web and mobile. For a running instance that a later launch handed files or a link. Never throws. |

All of `init*` / `build*` / `read*` are web-safe: they route through a
conditional-import facade whose web stub is a no-op passthrough, so neither
`window_manager`, nativeapi nor `dart:io` reaches a web compilation.

### Closing the window on Linux

`initWindowChrome` adds a close-request listener to the window on Linux: each
close (the title-bar close, the desktop's close, Alt+F4) is cancelled and
becomes one cancelable exit request through `ServicesBinding.exitApplication`,
so every `AppLifecycleListener` (the unclean-shutdown detector, a product's
veto) runs before the process ends. A second close while one is answered is
held but not asked again; if the request fails, the listener removes itself and
closes the window. A close the system requires cannot be held and goes ahead.

### Request-attention

`requestUserAttention()` nudges the OS attention affordance without stealing
focus — a cross-probe must never pull a window in front of the one the user is
typing in. It forwards over a minimal `crux_window_chrome/attention`
method channel (method `requestUserAttention`, argument `{'kind': ...}`); the
native side is:

- **macOS** — this package's own plugin, `CruxWindowChromePlugin` (Flutter's
  generated registrant registers it, the same plugin that answers the
  foreground channel; no runner carries a copy):
  `NSApp.requestUserAttention(.informationalRequest)` (or `.criticalRequest`
  for `WindowAttentionKind.critical`).
- **Windows** runner (the host wires it) — `FlashWindowEx`.
- **Linux** runner (the host wires it) — the window's urgency / `xdg`
  attention hint.

Until a host wires it (or on web / an unsupported platform), the call swallows
`MissingPluginException` and no-ops, so it is always safe to invoke — including
from an app's widget tests.

### Foreground hand-off

A cross-probe the user sends to one named app should land them in that app.
Since macOS 14 an app comes forward only when the active app yields to it, and
Windows lets a process set the foreground window only when the foreground
process allowed it, so the sending app (the active one, acting on the user's
click) hands the foreground over and the target takes it. A broadcast never
does: the CXP runtime only hands over on a directed request.

`windowForegroundHandoff` forwards over the `crux_window_chrome/foreground`
method channel. On macOS the answer is this package's own plugin,
`CruxWindowChromePlugin`, a Swift package under
`macos/crux_window_chrome/`: Flutter's Swift Package Manager integration
links it and the generated registrant registers it in every app that depends
on this package, so no runner carries a copy or registers it by hand. On
Windows and Linux the host's runner answers the channel. Two methods:

- `yieldForeground`, argument `{'pid': int}`, answers a `String` token (empty
  when none is needed) or null when no hand-off was made.
  - **macOS**: `NSApp.yieldActivation(to: NSRunningApplication(processIdentifier: pid))`
    on macOS 14 and later; answer `""`.
  - **Windows**: `AllowSetForegroundWindow(pid)`; answer `""`.
  - **Linux**: on Wayland, an `xdg-activation` token (GTK's
    `gdk_app_launch_context_get_startup_notify_id`); on X11, GTK's
    `_TIME<timestamp>` startup id, which carries the sender's last user time
    (an empty token is allowed and presents the window without one); null
    where the desktop supports neither.
- `takeForeground`, argument `{'token': String}`, answers a `bool`.
  - **macOS**: deminiaturize if needed, `NSApp.activate()` and
    `makeKeyAndOrderFront` on the engine's window; a Dock bounce when macOS
    declines the activation.
  - **Windows**: restore if minimised, then `SetForegroundWindow`.
  - **Linux**: set the startup id to the token when it is not empty, then
    `gtk_window_present`.

Unwired, it answers null and false, so the target asks for attention as before.
`test/macos_plugin_contract_test.dart` checks that the Swift plugin listens on
the channel and handles the methods the Dart side sends, and that the pubspec
names it as the macOS `pluginClass`.

### Bringing the window forward

`bringWindowForward()` is for a running instance that a later launch handed
files or a link (`crux_single_instance` on Windows and Linux): it restores a
minimised window, shows it and focuses it through the chrome's window. It does
nothing where `useCustomWindowChrome` is false (macOS, web, mobile), and a
window system that refuses to raise the window (a Wayland compositor's
focus-stealing prevention) leaves what was handed over opened in the window as
it was.

### Windows logoff, shutdown and restart

Windows has no SIGTERM: a logoff, shutdown or restart sends each top-level
window `WM_QUERYENDSESSION`, then `WM_ENDSESSION`, and may end the process as
soon as `WM_ENDSESSION` returns. Neither the engine nor `window_manager`
handles them, so each host's `windows/runner/flutter_window.cpp` does, with
no Dart code of its own:

- `WM_QUERYENDSESSION` goes to `DefWindowProc`, which answers `TRUE` at once.
- `WM_ENDSESSION` with `wParam` `TRUE` sends the framework, on
  `flutter/platform`, the cancelable exit request the engine sends when the
  last window closes (`{"method":"System.requestAppExit","args":{"type":"cancelable"}}`),
  then pumps messages until the reply arrives or three seconds pass (Windows
  offers to end an app that holds `WM_ENDSESSION` for five), and returns 0.

Every `AppLifecycleListener.onExitRequested` runs, so the session marker and
the cross-probe peer file are removed as on a window close.
`test/windows_session_end_request_test.dart` pins the message and the reply
the runners rely on. The runner change is identical in every host.

## How a host wires it

Each product keeps its own `DesktopMenuBar` (coupled to its action catalog):

- **macOS** → native `PlatformMenuBar` (unchanged).
- **Windows/Linux** → build the same category-grouped model into a
  `MnemonicMenuBar`, then return
  `Column(children: [buildWindowTitleBar(menuBar: menuBar, logo: appLogo), Expanded(child: child)])`.

And in `bootstrap()` / the root builder:

```dart
WidgetsFlutterBinding.ensureInitialized();
await initDesktopWindowChrome(
  restoreFrom: argv.contains('--reset')
      ? null
      : () => peekPersistedWindowBounds(
          directoryFactory: getApplicationSupportDirectory,
        ),
);
// …
if (useCustomWindowChrome) {
  app = buildWindowGeometryPersister(
    // The host's workspace notifier, through its own `mutate`:
    // ws.copyWith(extras: extrasWithWindowBounds(ws.extras, b)).
    onChanged: (b) => workspace.setWindowBounds(b),
    onClose: () => workspace.flushPendingSave(),
    child: buildWindowFrame(app),
  );
}
// …and in the product's Quit action:
unawaited(saveWindowGeometryBeforeQuit().whenComplete(cruxExit));
```

A product with a "restore tabs on launch" preference writes the geometry
with `crux_workspace`'s `mutateAmbient` and lists `kWindowBoundsExtrasKey`
in `extrasKeptWhenNotRestoring`, so a launch that keeps the previous session
on disk neither replaces it on a resize nor drops the geometry at the first
real change.

The geometry goes into the product's own workspace document, in its own
application-support directory, so no product reads another's bounds. The
restore fits it to the connected displays (`WindowBounds.fittedToDisplays`):
a window whose display is gone is centred on the primary display, and the
size is never below 800 x 500. macOS is untouched: each runner's frame
autosave keeps the window's place there.

Add `window_manager: ^0.7.2` to the host's `pubspec.yaml`, and make its Linux
runner install no GTK header bar (mirror WaveCrux's `my_application.cc`). In
the host's own pubspec, skip the native library where the chrome never calls
it:

```yaml
hooks:
  user_defines:
    cnativeapi:
      skip_platforms: [android, ios, macos]
```

Linux builds, `flutter test` and `dart build cli` on Linux then need the GTK,
X11 and Xi development packages (`libgtk-3-dev libx11-dev libxi-dev` on
Debian and Ubuntu), which the hook reads through `pkg-config`.

## Exported on purpose

`tool/unused-exports.py` reports a symbol as *internal* when no other package and no product references it. These stay in the export namespace, for the reason given:

- **Named by an exported signature** (a host can receive or must name the type): `WindowAttentionKind` (in `MethodChannelWindowAttentionRequester`), `WindowAttentionRequester` (in `MethodChannelWindowAttentionRequester`).
