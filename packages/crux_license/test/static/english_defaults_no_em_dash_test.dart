// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The English defaults this package shows a user carry no em dash.
///
/// Every product that has no ARB value of its own for a license panel line
/// (or the EDU notice, or the upgrade dialog) shows these strings as they
/// are, so the suite's copy rule (no em dash in anything a user reads) has
/// to hold here, not only in the products' ARB files. Comments may use one;
/// code may not.
void main() {
  const emDash = '—';

  final files = <String>[
    'lib/src/edu_notice.dart',
    ...Directory('lib/src/widgets')
        .listSync()
        .whereType<File>()
        .map((f) => f.path.replaceAll(r'\', '/'))
        .where((p) => p.endsWith('_strings.dart')),
  ]..sort();

  test('the scan finds the string files it is meant to read', () {
    expect(
      files,
      containsAll(<String>[
        'lib/src/edu_notice.dart',
        'lib/src/widgets/license_panel_strings.dart',
        'lib/src/widgets/license_badge_strings.dart',
        'lib/src/widgets/upgrade_dialog_strings.dart',
      ]),
    );
  });

  for (final path in files) {
    test('$path: no em dash outside comments', () {
      final offenders = <String>[];
      final lines = File(path).readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        final code = line.trimLeft().startsWith('//')
            ? ''
            : line.split('//').first;
        if (code.contains(emDash)) offenders.add('$path:${i + 1}: $line');
      }
      expect(offenders, isEmpty, reason: offenders.join('\n'));
    });
  }
}
