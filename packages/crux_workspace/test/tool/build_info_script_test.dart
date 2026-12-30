// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

// `tool/build-info.sh`, sourced by every product's release build scripts to
// make the About dialog's four `--dart-define`s, run with a fake `flutter` on
// PATH. The expected values are the environment the test sets and the fake's
// `flutter --version --machine` output, never the script's own reasoning.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'tool_script_support.dart';

/// What `flutter --version --machine` prints, cut to the fields that matter.
const _fakeFlutter = r'''
if [[ "$*" == "--version --machine" ]]; then
  printf '{\n  "frameworkVersion": "3.99.1",\n  "channel": "stable"\n}\n'
  exit 0
fi
exit 2
''';

void main() {
  late Directory tmp;
  late String fakeBin;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('build_info_script_');
    fakeBin = p.join(tmp.path, 'fakebin');
    Directory(fakeBin).createSync();
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  // Sources the script from a directory that is not a git checkout and prints
  // each define on its own line, then the exported values (read back by a
  // child shell, so only what was exported shows).
  const sourceAndPrint =
      r'set -euo pipefail; source "$1"; '
      r'printf "define %s\n" "${BUILD_INFO_DEFINES[@]}"; '
      r'printf "count %s\n" "${#BUILD_INFO_DEFINES[@]}"; '
      r'bash -c "echo exported \$BUILD_COMMIT/\$BUILD_FLUTTER_VERSION"';
  ProcessResult source(Map<String, String> env) => Process.runSync(
    'bash',
    ['-c', sourceAndPrint, 'build-info', toolScript('build-info.sh')],
    workingDirectory: tmp.path,
    environment: {'PATH': fakePath(fakeBin), 'HOME': tmp.path, ...env},
  );

  List<String> defines(ProcessResult r) => '${r.stdout}'
      .split('\n')
      .where((l) => l.startsWith('define '))
      .map((l) => l.substring('define '.length))
      .toList();

  group('tool/build-info.sh', () {
    test('takes every value from the environment when the caller set it', () {
      writeExecutable(p.join(fakeBin, 'flutter'), _fakeFlutter);
      final r = source({
        'BUILD_COMMIT': '0123456789abcdef0123456789abcdef01234567',
        'BUILD_ARCHITECTURE': 'arm64',
        'BUILD_FLUTTER_VERSION': '3.50.4',
        'BUILD_YEAR': '2031',
      });
      expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
      expect(defines(r), [
        '--dart-define=BUILD_COMMIT=0123456',
        '--dart-define=BUILD_ARCHITECTURE=arm64',
        '--dart-define=BUILD_FLUTTER_VERSION=3.50.4',
        '--dart-define=BUILD_YEAR=2031',
      ]);
      expect('${r.stdout}', contains('exported 0123456/3.50.4'));
      expect(
        '${r.stdout}',
        contains(
          '=== Build info: commit=0123456 arch=arm64 flutter=3.50.4 '
          'year=2031 ===',
        ),
      );
    });

    test('asks flutter for its version when the caller did not say', () {
      writeExecutable(p.join(fakeBin, 'flutter'), _fakeFlutter);
      final r = source({'BUILD_COMMIT': 'abcdef1', 'BUILD_YEAR': '2031'});
      expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
      expect(
        defines(r),
        contains('--dart-define=BUILD_FLUTTER_VERSION=3.99.1'),
      );
    });

    test('still makes four defines with no git checkout and no flutter', () {
      final r = source({});
      expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
      expect('${r.stdout}', contains('count 4'));
      final values = defines(r);
      expect(values[0], '--dart-define=BUILD_COMMIT=');
      expect(values[2], '--dart-define=BUILD_FLUTTER_VERSION=');
      expect(
        values[3],
        matches(RegExp(r'^--dart-define=BUILD_YEAR=\d{4}$')),
        reason: 'the year falls back to the UTC clock',
      );
      expect('${r.stdout}', contains('commit=none'));
    });
  }, skip: toolScriptSkip);
}
