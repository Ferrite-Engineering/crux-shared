// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_a11y/src/focus_ring_hold.dart';
import 'package:flutter/widgets.dart';

/// The app's routed content, as `MaterialApp.builder` receives it, kept in
/// its own semantics container so the strips drawn around it stay readable.
///
/// A product mounts its notices (the beta expiry strip, the update strip, the
/// licence expiry strip) and its window chrome in `MaterialApp.builder`,
/// around the `Navigator` rather than inside a route. Every route the
/// `Navigator` shows, a page included, puts a modal barrier under its content,
/// and a modal barrier blocks the semantics of everything painted before it in
/// the same semantics container. Without a boundary that container is the
/// window's, so a strip above the `Navigator` vanished from the semantics
/// tree: Tab still reached its buttons, but each one was a silent stop and a
/// screen reader could not find the strip by reading the screen either.
///
/// Wrap the builder's `child` in this widget, innermost, directly around the
/// `Navigator`:
///
/// ```dart
/// builder: (context, child) => UpdateBanner(
///   child: CruxRoutedContent(child: child),
/// ),
/// ```
///
/// The barrier then blocks only what lies under it inside the `Navigator`.
///
/// **Keyboard.** The router's `Navigator` (go_router's, and
/// `MaterialApp.router`'s generally) hands Tab to the enclosing scope at a
/// route's first and last control (`TraversalEdgeBehavior.parentScope`), so
/// Tab and Shift+Tab run from the page through every strip and back without a
/// strip ever taking focus on its own.
///
/// Since Flutter 3.50 (flutter/flutter#192601) `WidgetsApp` wraps the routed
/// content in a `FocusScope` ('Navigator Scope') for the router as well as for
/// `home:`, and that scope is closed-loop, so Tab wrapped inside the routes and
/// never reached a strip. This widget releases that one scope: when the
/// builder's `child` is the framework's `FocusScope`, its node is set to
/// `TraversalEdgeBehavior.parentScope` after each build, so at its edge Tab
/// moves on to the window's scope and the strips, as it did on 3.47. Only the
/// scope the builder hands over is touched; a route's own scope, a dialog's
/// included, keeps its edge behaviour. The same release applies to
/// `MaterialApp(home: ...)`, whose `Navigator` has had that scope all along.
///
/// **Dialogs.** A dialog keeps Tab inside itself
/// (`TraversalEdgeBehavior.closedLoop`, which `showDialog` and
/// `showCruxDialog` both set). Its barrier still hides the page under it from
/// a screen reader. The strips around the `Navigator` stay readable while it
/// is open, but focus does not reach them until it closes.
///
/// **Focus ring.** Mounting it also starts the launch hold of
/// [holdFocusRingUntilKeyboardNavigation] on desktop, so no control shows a
/// keyboard focus ring until the first Tab or arrow key, whichever screen the
/// app opens on (an empty start screen or a restored project).
class CruxRoutedContent extends StatefulWidget {
  /// Wraps [child], the routed content from `MaterialApp.builder`.
  const CruxRoutedContent({required this.child, super.key});

  /// The routed content: the builder's `child`. Null before the router has
  /// built, as the builder's `child` can be.
  final Widget? child;

  @override
  State<CruxRoutedContent> createState() => _CruxRoutedContentState();
}

class _CruxRoutedContentState extends State<CruxRoutedContent> {
  /// A plain, unfocusable node around the routed content, so the framework's
  /// 'Navigator Scope' is its direct child in the focus tree and can be found
  /// without relying on a debug label.
  final FocusNode _anchor = FocusNode(
    debugLabel: 'CruxRoutedContent',
    canRequestFocus: false,
    skipTraversal: true,
  );

  @override
  void initState() {
    super.initState();
    // After the frame: changing the highlight strategy notifies listeners
    // that rebuild, which is not allowed while this frame is building.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => holdFocusRingUntilKeyboardNavigation(),
    );
  }

  @override
  void dispose() {
    _anchor.dispose();
    super.dispose();
  }

  /// Opens the framework's closed-loop 'Navigator Scope' to its parent; see
  /// "Keyboard" on [CruxRoutedContent]. Runs after the frame because that
  /// scope's node is created while its element mounts, after this build.
  void _releaseRouterScope() {
    if (!mounted || widget.child is! FocusScope) return;
    for (final node in _anchor.children) {
      if (node is FocusScopeNode &&
          node.traversalEdgeBehavior == TraversalEdgeBehavior.closedLoop) {
        node.traversalEdgeBehavior = TraversalEdgeBehavior.parentScope;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final child = widget.child;
    WidgetsBinding.instance.addPostFrameCallback((_) => _releaseRouterScope());
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: Focus(
        focusNode: _anchor,
        includeSemantics: false,
        child: child ?? const SizedBox.shrink(),
      ),
    );
  }
}
