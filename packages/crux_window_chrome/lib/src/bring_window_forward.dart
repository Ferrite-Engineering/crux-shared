// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

/// Brings the application window in front of the others, un-minimising it
/// first.
///
/// A product calls it when a later launch handed this running instance
/// something to open (files, or a link in the product's own scheme) on
/// Windows or Linux, so the user sees it open rather than a window stay
/// behind another. On macOS, the web and mobile it does nothing.
///
/// The `window_manager` plugin the custom window chrome already runs on does
/// the work, only where `useCustomWindowChrome` is true (where
/// `initWindowChrome` started it). It sits behind this conditional export so
/// neither `window_manager` nor `dart:io` reaches a web build. Never throws:
/// a window system that refuses to raise the window (a Wayland compositor's
/// focus-stealing prevention) leaves what was handed over opened in the
/// window as it was.
library;

export 'bring_window_forward_stub.dart'
    if (dart.library.io) 'bring_window_forward_io.dart';
