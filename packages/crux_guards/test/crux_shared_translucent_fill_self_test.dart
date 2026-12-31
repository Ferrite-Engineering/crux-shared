// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

@TestOn('vm')
library;

import 'dart:io';

import 'package:crux_guards/crux_guards.dart';
import 'package:test/test.dart';

// crux-shared's own translucent-container guard: the scan every product
// runs over its `lib/`, run here over every package's `lib/`. A shared
// widget that tints with an accent container at part alpha must draw the
// cue another way under high contrast and carry the marker that says so.

/// Every hand-written Dart file under each package's `lib/`, named
/// relative to `packages/`. crux_guards itself is left out: its
/// documentation shows the marker as an example, which the scan would read
/// as a marker covering nothing.
List<CruxGuardSource> _sharedSources(Directory packages) => [
  for (final package in packages.listSync().whereType<Directory>())
    if (!package.path.endsWith('crux_guards') &&
        Directory('${package.path}/lib').existsSync())
      for (final f in Directory(
        '${package.path}/lib',
      ).listSync(recursive: true).whereType<File>())
        if (f.path.endsWith('.dart') &&
            !f.path.endsWith('.g.dart') &&
            !f.path.endsWith('.freezed.dart'))
          CruxGuardSource(
            path: f.path
                .replaceAll(r'\', '/')
                .substring(packages.path.replaceAll(r'\', '/').length + 1),
            source: f.readAsStringSync(),
          ),
];

void main() {
  // The test runs from packages/crux_guards.
  final packages = Directory('..');

  test('no translucent accent-container fill in crux-shared outside a '
      'high-contrast branch', () {
    final result = cruxAuditTranslucentContainerFills(
      sources: _sharedSources(packages),
    );

    expect(result.filesScanned, greaterThan(500));
    expect(result.isClean, isTrue, reason: result.describe());
    // The command palette's selected-row tint is the one site, marked: its
    // high-contrast branch outlines the row instead. Exact, so the scan is
    // never vacuous and a new marked site is a reviewed change here.
    expect(result.matchesSeen, 1);
  });
}
