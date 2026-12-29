// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

/// Single-instance delivery for the EDACrux desktop apps on Windows and
/// Linux.
///
/// macOS delivers a URL or a document to the running application. Windows
/// and Linux start a new process with it as an argument instead, so every
/// link or double-clicked file opened a new window. `SingleInstance.claim`
/// makes the new process hand its link or files to the running instance, or
/// ask it to come forward, and exit: over a Unix domain socket in a directory
/// private to the user on Linux, and over a token-guarded `127.0.0.1` socket
/// on Windows. The design is in this package's README.
///
/// Pure Dart (`dart:io`, plus `chmod` through `dart:ffi`), no Flutter.
library;

export 'src/delivery.dart';
export 'src/file_policy.dart'
    show SingleInstanceFilePolicy, SingleInstanceFileRejection;
export 'src/link_policy.dart';
export 'src/rendezvous.dart' show SingleInstanceTransport;
export 'src/single_instance.dart';
