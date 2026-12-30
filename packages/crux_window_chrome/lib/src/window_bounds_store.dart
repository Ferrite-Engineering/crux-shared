// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';
import 'dart:io';

import 'package:crux_window_chrome/src/window_bounds.dart';

/// Key under which a product's auto-managed workspace document stores the
/// top-level application [WindowBounds], inside the workspace `extras` map.
///
/// Window geometry is window-level (a window spans many tabs), so it lives on
/// the workspace root rather than in any per-tab session. Each product writes
/// it into its own workspace document, under its own application-support
/// directory, so no product ever reads another's bounds.
const String kWindowBoundsExtrasKey = 'windowBounds';

/// Default file name of the auto-managed workspace document, the same default
/// `WorkspaceService` uses, so [peekPersistedWindowBounds] reads the file the
/// workspace provider hydrates from.
const String kWorkspaceFileName = 'workspace.json';

/// Extracts [WindowBounds] from a workspace `extras` map, or null when absent
/// or malformed.
WindowBounds? windowBoundsFromExtras(Map<String, Object?> extras) {
  final raw = extras[kWindowBoundsExtrasKey];
  return raw is Map<String, Object?> ? WindowBounds.fromJson(raw) : null;
}

/// Returns a copy of [extras] with [bounds] stored under
/// [kWindowBoundsExtrasKey], leaving every other entry untouched.
Map<String, Object?> extrasWithWindowBounds(
  Map<String, Object?> extras,
  WindowBounds bounds,
) => {...extras, kWindowBoundsExtrasKey: bounds.toJson()};

/// Side-effect-free read of the persisted window geometry from
/// `{directoryFactory()}/{fileName}`, made **before** the workspace provider
/// hydrates, so the restorer can size and place the window before its first
/// show (no visible jump).
///
/// Deliberately does not go through `WorkspaceService.load()`: that path
/// quarantines a corrupt document and records a recovery notice the
/// provider's own load is responsible for surfacing. This peek only parses
/// JSON and reads one key, never changes anything on disk, and returns null
/// on every failure (missing file, invalid JSON, no bounds, a directory that
/// cannot be resolved).
///
/// The host passes the directory its own `WorkspaceService` writes to
/// (production: `getApplicationSupportDirectory`), which is what keeps each
/// product's geometry its own.
Future<WindowBounds?> peekPersistedWindowBounds({
  required Future<Directory> Function() directoryFactory,
  String fileName = kWorkspaceFileName,
}) async {
  try {
    final dir = await directoryFactory();
    // The same join `WorkspaceService` uses; Windows accepts the slash.
    final file = File('${dir.path}/$fileName');
    if (!file.existsSync()) return null;
    final decoded = jsonDecode(await file.readAsString());
    if (decoded is! Map<String, Object?>) return null;
    final extras = decoded['extras'];
    if (extras is! Map<String, Object?>) return null;
    return windowBoundsFromExtras(extras);
  } on Object {
    return null;
  }
}
