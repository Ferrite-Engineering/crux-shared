// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:crux_material/crux_material.dart';
import 'package:crux_window_chrome/src/exit_on_termination_signal.dart';
import 'package:crux_window_chrome/src/exit_on_window_close.dart';
import 'package:crux_window_chrome/src/widgets/window_title_bar.dart';
import 'package:crux_window_chrome/src/window_bounds.dart';
import 'package:crux_window_chrome/src/window_geometry_recorder.dart';
import 'package:screen_retriever/screen_retriever.dart';
import 'package:window_manager/window_manager.dart';

export 'package:crux_window_chrome/src/exit_on_termination_signal.dart'
    show routeTerminationSignalsThroughExitRequest;

/// Real (`dart:io`) implementation of the window-chrome facade. Selected by
/// the conditional export in `window_chrome.dart` on every platform that has
/// `dart:io` (desktop + mobile); never compiled for web.
///
/// All entry points are still only *invoked* on Windows/Linux — callers guard
/// with `useCustomWindowChrome`, and `buildWindowTitleBar` is only reached from
/// each host's `DesktopMenuBar` Windows/Linux branch.

/// Switches the window to frameless (`TitleBarStyle.hidden`) and shows it once
/// Flutter is ready. The matching [buildWindowFrame] restores the shadow and
/// drag-to-resize edges a frameless window loses.
///
/// When [restore] is supplied (the persisted geometry from the last session),
/// the window is sized and positioned to match *before* it is first shown, so
/// there is no visible jump. The bounds are first fitted to the connected
/// displays ([WindowBounds.fittedToDisplays]): the window lands entirely on
/// the work area of the display it was saved on, shrunk to fit, or centred on
/// the primary display when that display is gone. If the displays cannot be
/// read, [WindowBounds.sanitizedForRestore] is the fallback. A null [restore]
/// (first launch, or restore disabled) opens at the default 1280×720,
/// centered.
///
/// On Linux, a window close and a SIGTERM or SIGHUP both become the app's
/// exit request ([routeWindowCloseThroughExitRequest],
/// [routeTerminationSignalsThroughExitRequest]).
Future<void> initWindowChrome({WindowBounds? restore}) async {
  await windowManager.ensureInitialized();
  if (Platform.isLinux) {
    await routeWindowCloseThroughExitRequest();
    routeTerminationSignalsThroughExitRequest();
  }
  final bounds = restore == null ? null : await _fitToDisplays(restore);
  final windowOptions = WindowOptions(
    titleBarStyle: TitleBarStyle.hidden,
    // Keep the same minimum the native runners requested (800x500) so the
    // chrome never collapses.
    minimumSize: const Size(800, 500),
    // Size before show to avoid a default-then-resize flash. Position can't be
    // set via WindowOptions, so it is applied via setBounds in the callback.
    size: bounds == null ? null : Size(bounds.width, bounds.height),
    center: bounds == null || !bounds.hasPosition,
  );
  unawaited(
    windowManager.waitUntilReadyToShow(windowOptions, () async {
      if (bounds != null) {
        // Placed first even when maximized, so the window maximizes on the
        // display it was saved on and un-maximizes on screen.
        if (bounds.hasPosition) {
          await windowManager.setBounds(
            Rect.fromLTWH(
              bounds.left!,
              bounds.top!,
              bounds.width,
              bounds.height,
            ),
          );
        }
        if (bounds.maximized) await windowManager.maximize();
      }
      await windowManager.show();
      await windowManager.focus();
    }),
  );
}

/// [restore] fitted to the connected displays' work areas, in the
/// coordinates `window_manager` takes.
///
/// Windows reports each display's work area in that display's own scale and
/// takes window coordinates in the scale of the display the window is on, so
/// both are compared in physical pixels. GTK on Linux reports and takes
/// everything in one logical desktop space, so every scale there is 1.
Future<WindowBounds?> _fitToDisplays(WindowBounds restore) async {
  final List<DisplayWorkArea> areas;
  try {
    final perDisplayScale = Platform.isWindows;
    final primary = await screenRetriever.getPrimaryDisplay();
    final displays = await screenRetriever.getAllDisplays();
    areas = [
      for (final display in displays)
        if (display.visiblePosition case final origin?)
          if (display.visibleSize case final size?)
            DisplayWorkArea(
              left: origin.dx,
              top: origin.dy,
              width: size.width,
              height: size.height,
              scaleFactor: perDisplayScale
                  ? (display.scaleFactor?.toDouble() ?? 1)
                  : 1,
              primary: display.id == primary.id,
            ),
    ];
  } on Object {
    return restore.sanitizedForRestore();
  }
  return restore.fittedToDisplays(
    areas,
    windowScale: Platform.isWindows ? windowManager.getDevicePixelRatio() : 1,
  );
}

/// Reads the current OS window geometry (position, size, maximized) for
/// persistence. Returns null on any failure — a failed read just means this
/// change is not saved.
///
/// When maximized, [WindowBounds.maximized] is true and the returned rect is
/// the maximized (full-work-area) rect; the restorer re-maximizes and ignores
/// the rect, so an un-maximize after restore uses the OS default restore size.
Future<WindowBounds?> readCurrentWindowBounds() async {
  try {
    final maximized = await windowManager.isMaximized();
    final rect = await windowManager.getBounds();
    return WindowBounds(
      left: rect.left,
      top: rect.top,
      width: rect.width,
      height: rect.height,
      maximized: maximized,
    );
  } on Object {
    return null;
  }
}

/// Wraps [child] with a window-event listener that persists the window geometry
/// whenever the user resizes, moves, maximizes, or unmaximizes the window —
/// debounced so a single drag produces one save, and de-duplicated so identical
/// geometry is not re-written ([WindowGeometryRecorder]).
///
/// This is what makes geometry survive **reliably**: it is recorded *during the
/// session* via [onChanged] (which schedules the host's debounced persist),
/// instead of depending on a quit-time flush that a hard window-close or a
/// killed `flutter run` debug session may never complete.
///
/// **On close.** Closing the window is an exit request to the app on Windows
/// (the engine's own `WM_CLOSE` handling) and on Linux
/// (`initWindowChrome` routes the close through
/// `ServicesBinding.exitApplication`). When that request arrives, the
/// persister records the current geometry at once through [onChanged], then
/// awaits [onClose], where the host makes its pending save durable (a
/// workspace's `flushPendingSave`). Both are bounded by [closeTimeout], so a
/// slow disk never holds the window open. The persister never cancels the
/// exit.
///
/// **On Quit.** A product's own Quit (a menu item or Ctrl+Q that ends the
/// process with `cruxExit`) sends no exit request, so it awaits
/// [saveWindowGeometryBeforeQuit] first, which runs the same close-time
/// write.
///
/// Mount it only where `useCustomWindowChrome` is true (Windows and Linux);
/// macOS keeps the native frame's own autosave. [readBounds] and [debounce]
/// are seams for tests; production passes neither.
Widget buildWindowGeometryPersister({
  required Widget child,
  required Future<void> Function(WindowBounds bounds) onChanged,
  Future<void> Function()? onClose,
  Duration closeTimeout = const Duration(seconds: 2),
  @visibleForTesting Future<WindowBounds?> Function()? readBounds,
  @visibleForTesting Duration debounce = kWindowGeometryDebounce,
}) => _WindowGeometryPersister(
  onChanged: onChanged,
  onClose: onClose,
  closeTimeout: closeTimeout,
  readBounds: readBounds ?? readCurrentWindowBounds,
  debounce: debounce,
  child: child,
);

/// The mounted persisters, for [saveWindowGeometryBeforeQuit].
final Set<_WindowGeometryPersisterState> _mountedPersisters =
    <_WindowGeometryPersisterState>{};

/// Runs the close-time write of every mounted `buildWindowGeometryPersister`
/// (the current geometry through its `onChanged`, then its `onClose`), each
/// bounded by its `closeTimeout`, and completes when all have finished or
/// timed out. Never throws.
///
/// A product calls it from its own Quit, just before `cruxExit`: ending the
/// process that way sends no exit request, so without it a resize made less
/// than the debounce (plus the host's save debounce) before Quit is lost.
/// Completes at once where no persister is mounted (macOS, web, mobile).
Future<void> saveWindowGeometryBeforeQuit() async {
  if (_mountedPersisters.isEmpty) return;
  await Future.wait<void>([
    for (final persister in _mountedPersisters.toList())
      persister._saveForExit(),
  ]);
}

class _WindowGeometryPersister extends StatefulWidget {
  const _WindowGeometryPersister({
    required this.child,
    required this.onChanged,
    required this.onClose,
    required this.closeTimeout,
    required this.readBounds,
    required this.debounce,
  });

  final Widget child;
  final Future<void> Function(WindowBounds bounds) onChanged;
  final Future<void> Function()? onClose;
  final Duration closeTimeout;
  final Future<WindowBounds?> Function() readBounds;
  final Duration debounce;

  @override
  State<_WindowGeometryPersister> createState() =>
      _WindowGeometryPersisterState();
}

class _WindowGeometryPersisterState extends State<_WindowGeometryPersister>
    with WindowListener {
  late final WindowGeometryRecorder _recorder = WindowGeometryRecorder(
    // Through `widget`, so a rebuilt persister writes with the newest callback.
    read: () => widget.readBounds(),
    write: (bounds) => widget.onChanged(bounds),
    debounce: widget.debounce,
  );
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    _lifecycle = AppLifecycleListener(onExitRequested: _onExitRequested);
    _mountedPersisters.add(this);
  }

  @override
  void dispose() {
    _mountedPersisters.remove(this);
    _recorder.dispose();
    _lifecycle.dispose();
    windowManager.removeListener(this);
    super.dispose();
  }

  Future<AppExitResponse> _onExitRequested() async {
    await _saveForExit();
    return AppExitResponse.exit;
  }

  /// The close-time write: the current geometry, then the host's `onClose`,
  /// within `closeTimeout`. Never throws.
  Future<void> _saveForExit() async {
    final onClose = widget.onClose;
    try {
      await () async {
        await _recorder.flush();
        if (onClose != null) await onClose();
      }().timeout(widget.closeTimeout);
    } on Object {
      // Best-effort: a failed or slow save must never block the close.
    }
  }

  // Both the continuous (`onWindowResize`) and completed (`onWindowResized`)
  // variants are observed because platforms differ in which they emit; the
  // debounce collapses a burst into one save either way.
  @override
  void onWindowResize() => _recorder.schedule();
  @override
  void onWindowResized() => _recorder.schedule();
  @override
  void onWindowMove() => _recorder.schedule();
  @override
  void onWindowMoved() => _recorder.schedule();
  @override
  void onWindowMaximize() => _recorder.schedule();
  @override
  void onWindowUnmaximize() => _recorder.schedule();

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Wraps the whole app in a [VirtualWindowFrame] so the frameless window keeps
/// a drop shadow and drag-to-resize edges.
Widget buildWindowFrame(Widget child) => VirtualWindowFrame(child: child);

/// Builds the VS Code-style custom title bar hosting [menuBar] inline with the
/// app [logo] and the min/maximize/close caption buttons.
Widget buildWindowTitleBar({
  required Widget menuBar,
  required Widget logo,
}) => WindowTitleBar(menuBar: menuBar, logo: logo);

/// Composes the complete in-window chrome: the VS Code-style title bar
/// ([logo] + [menuBar] + caption buttons) above [child], as a left-packed
/// full-width strip.
///
/// This is the single composition every product renders on Windows/Linux, so
/// the chrome behaves identically regardless of *where* the host mounts it in
/// its tree. In particular it provides its own [Overlay]: the in-window
/// `MnemonicMenuBar` renders a Material `MenuBar`, whose dropdowns require an
/// `Overlay` ancestor, and the chrome is frequently mounted above the app's
/// `Navigator` (e.g. from `MaterialApp.builder`) where none exists. A
/// full-screen `Overlay` here means the menu dropdowns are never clipped;
/// nesting under an existing route's `Overlay` is harmless.
Widget buildWindowChrome({
  required Widget menuBar,
  required Widget logo,
  required Widget child,
}) {
  final chrome = Column(
    // Stretch so the title strip fills the window width and its buttons pack
    // from the left edge (native convention), rather than the Column's default
    // center shrink-wrap.
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      WindowTitleBar(menuBar: menuBar, logo: logo),
      Expanded(child: child),
    ],
  );
  return Builder(
    builder: (context) {
      // Adapt to the host: if the chrome is mounted inside a route (an Overlay
      // already exists above it, as when DesktopMenuBar wraps a screen), reuse
      // it — nesting a second Overlay changes build/flush timing and can
      // re-trigger a host's provider-rebuild cascade. Only when there is no
      // Overlay (mounted in MaterialApp.builder, above the Navigator) does the
      // chrome supply its own, so the Material MenuBar always has one.
      //
      // `Overlay.wrap`, not `Overlay(initialEntries: …)`: an Overlay reads
      // its initial entries once, so an entry built from `chrome` would keep
      // the first menu bar and child forever and every later rebuild would be
      // dropped, which froze each menu item's enabled state at launch.
      // `Overlay.wrap` rebuilds its entry whenever the chrome is rebuilt.
      if (Overlay.maybeOf(context) != null) return chrome;
      return Overlay.wrap(child: chrome);
    },
  );
}
