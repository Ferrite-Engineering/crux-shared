// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

/// Flutter's in-SDK Material library, re-exported without its deprecation.
///
/// Import this wherever a file would import `package:flutter/material.dart`:
///
/// ```dart
/// import 'package:crux_material/crux_material.dart';
/// ```
///
/// ### Why
///
/// Flutter 3.50 marks the `package:flutter/material.dart` library itself
/// `@Deprecated` in favour of `package:material_ui`. Every import of it is a
/// `deprecated_member_use` info, which the suite's
/// `--fatal-infos --fatal-warnings` analyze turns into a red build in about
/// two thousand files.
///
/// `package:material_ui` is not a drop-in: it is a fork that has already
/// diverged, with its own `ThemeData`, `Theme`, `MaterialApp` and route types.
/// A `ThemeData` built from one library cannot be handed to a widget from the
/// other, so moving file by file does not compile, and moving at all changes
/// pixels the goldens and the screen-reader re-check were taken against.
///
/// This library keeps the in-SDK widgets, so a 3.50 build is pixel-identical
/// to a 3.47 one, and it keeps the deprecation in exactly one place. When the
/// suite moves to `material_ui` it changes the export below (and fixes what
/// the fork renamed) in one commit, instead of in every file of nine repos.
///
/// Only the library-level deprecation is absorbed here. A symbol that is
/// deprecated in its own right (an old constructor, a removed theme field)
/// still reports at its use site, as it should.
library;

// The one sanctioned import of the deprecated library; see the library doc.
// ignore: deprecated_member_use
export 'package:flutter/material.dart';
