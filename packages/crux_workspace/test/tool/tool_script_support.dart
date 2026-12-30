// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

// Shared by the tests of the shell scripts in the workspace's `tool/`, which
// every product's build and release scripts call. Each test runs the real
// script under bash with fakes of the tools it calls (`dart`, `cargo`,
// `flutter`) first on PATH, so no toolchain is needed and nothing outside a
// temporary directory is written.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// Why every tool-script test is skipped on Windows: the scripts run under
/// Git Bash there, which these tests do not set up. Linux CI runs them.
final Object toolScriptSkip = Platform.isWindows
    ? 'the tool scripts are bash; run on Linux and macOS'
    : false;

/// The crux-shared workspace root, found by walking up from the test's
/// working directory (the `crux_workspace` package).
String workspaceRoot() {
  var dir = Directory.current;
  for (var i = 0; i < 8; i++) {
    final pubspec = File(p.join(dir.path, 'pubspec.yaml'));
    if (pubspec.existsSync() &&
        pubspec.readAsStringSync().contains('name: crux_shared_workspace')) {
      return dir.path;
    }
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  fail('could not locate the crux-shared workspace root');
}

/// The absolute path of `tool/<name>` in the workspace.
String toolScript(String name) => p.join(workspaceRoot(), 'tool', name);

/// Writes [body] to [path] as an executable bash script.
void writeExecutable(String path, String body) {
  File(path)
    ..createSync(recursive: true)
    ..writeAsStringSync('#!/usr/bin/env bash\n$body');
  final r = Process.runSync('chmod', ['+x', path]);
  expect(r.exitCode, 0, reason: '${r.stderr}');
}

/// A PATH holding [fakeBin] first, then only the system directories, so a
/// real `dart`, `cargo` or `flutter` elsewhere on the machine is never found.
String fakePath(String fakeBin) => '$fakeBin:/usr/bin:/bin';

/// The shared-library file name the current host gives [name].
String hostLibraryFile(String name) => Platform.isMacOS
    ? 'lib$name.dylib'
    : Platform.isWindows
    ? '$name.dll'
    : 'lib$name.so';

/// Every file under [root], as sorted paths relative to it.
List<String> filesUnder(String root) {
  final dir = Directory(root);
  if (!dir.existsSync()) return const <String>[];
  return dir
      .listSync(recursive: true)
      .whereType<File>()
      .map((f) => p.relative(f.path, from: root).replaceAll(r'\', '/'))
      .toList()
    ..sort();
}
