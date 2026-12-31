// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

@TestOn('vm')
library;

import 'dart:io';

import 'package:crux_guards/crux_guards.dart';
import 'package:test/test.dart';

// crux-shared's own Crux Desktop guard: the scan every product runs over its
// `lib/`, run here over every package's `lib/`. The owned controls'
// implementation files are the only legitimate users of the stock widget
// they wrap, and `crux_shared_desktop_allow_list.txt` names them, with
// every other site kept on purpose and why. A new stock site in a shared
// widget is a finding.

/// Every hand-written Dart file under each package's `lib/`, named
/// relative to `packages/`. crux_guards itself is left out: its
/// documentation shows the phone-only marker as an example, which the scan
/// would read as a marker covering nothing.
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

  test('the scan reaches the shared widget packages', () {
    for (final name in ['crux_ide_layout', 'crux_a11y', 'crux_license']) {
      expect(
        Directory('${packages.path}/$name/lib').existsSync(),
        isTrue,
        reason: 'run from packages/crux_guards, beside $name',
      );
    }
  });

  test('no stock Material pattern in crux-shared outside its owned '
      'implementations and the listed sites', () {
    final sources = _sharedSources(packages);
    final allowances = cruxParseDesktopAllowList(
      File('test/crux_shared_desktop_allow_list.txt').readAsStringSync(),
    );

    final result = cruxAuditCruxDesktop(
      sources: sources,
      allowances: allowances,
    );

    expect(result.filesScanned, greaterThan(500));
    expect(result.isClean, isTrue, reason: result.describe());
  });

  test('the owned controls are the only users of the stock leaf they '
      'wrap', () {
    final allowances = cruxParseDesktopAllowList(
      File('test/crux_shared_desktop_allow_list.txt').readAsStringSync(),
    );
    String? holder(CruxDesktopPattern pattern) => [
      for (final a in allowances)
        if (a.pattern == pattern && a.reason.contains('implementation')) a.file,
    ].singleOrNull;

    expect(
      holder(CruxDesktopPattern.textField),
      'crux_ide_layout/lib/src/crux_text_field.dart',
    );
    expect(
      holder(CruxDesktopPattern.slider),
      'crux_a11y/lib/src/crux_slider.dart',
    );
    for (final pattern in [
      CruxDesktopPattern.textButton,
      CruxDesktopPattern.filledButton,
      CruxDesktopPattern.outlinedButton,
      CruxDesktopPattern.elevatedButton,
      CruxDesktopPattern.iconButton,
      CruxDesktopPattern.textFormField,
      CruxDesktopPattern.checkbox,
      CruxDesktopPattern.radio,
      CruxDesktopPattern.chip,
      CruxDesktopPattern.inputChip,
      CruxDesktopPattern.actionChip,
      CruxDesktopPattern.filterChip,
      CruxDesktopPattern.choiceChip,
      CruxDesktopPattern.rawChip,
      CruxDesktopPattern.listTile,
    ]) {
      expect(
        holder(pattern),
        isNull,
        reason:
            'the owned replacement for ${pattern.id} is drawn by the suite '
            'and wraps no stock ${pattern.id}',
      );
    }

    // The owned controls drawn by the suite admit no stock pattern at all,
    // under any reason; CruxTextField and CruxSlider's files admit only the
    // one stock widget each wraps. The scan above fails on any site the
    // allow-list does not name, so this pins which files may hold one.
    const drawnBySuite = {
      'crux_ide_layout/lib/src/crux_button.dart',
      'crux_ide_layout/lib/src/crux_icon_button.dart',
      // CruxCheckbox and CruxRadio.
      'crux_ide_layout/lib/src/crux_checkbox.dart',
      'crux_ide_layout/lib/src/crux_chip.dart',
      'crux_ide_layout/lib/src/crux_list_row.dart',
    };
    for (final path in drawnBySuite) {
      expect(
        File('${packages.path}/$path').existsSync(),
        isTrue,
        reason: '$path moved; update this test',
      );
    }
    for (final a in allowances) {
      expect(
        drawnBySuite,
        isNot(contains(a.file)),
        reason:
            '${a.file} is an owned control drawn by the suite and holds '
            'no stock ${a.pattern.id}',
      );
    }
    // CruxTextFormField lives beside CruxTextField and builds it, so its
    // file holds the one stock TextField and nothing else.
    final wrappers = {
      'crux_ide_layout/lib/src/crux_text_field.dart':
          CruxDesktopPattern.textField,
      'crux_a11y/lib/src/crux_slider.dart': CruxDesktopPattern.slider,
    };
    for (final MapEntry(key: path, value: pattern) in wrappers.entries) {
      expect(
        [
          for (final a in allowances)
            if (a.file == path) (a.pattern, a.count),
        ],
        [(pattern, 1)],
        reason: '$path wraps one stock ${pattern.id} and nothing else',
      );
    }
  });
}
