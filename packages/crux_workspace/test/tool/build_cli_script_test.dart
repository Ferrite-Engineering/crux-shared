// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

// `tool/build-cli.sh`, the one CLI build every product's `tool/build_cli.sh`
// calls, run against a fake `dart` (and `cargo`) on PATH. The fake `dart build
// cli` writes the bundle shape the real one does (`bundle/bin/<entry name>`
// and a hook asset in `bundle/lib/`), with an executable that logs how it was
// run, so each test can say what the script built, copied and smoke-ran.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'tool_script_support.dart';

/// A fake `dart`: `dart build cli -t <entry> -o <out>` writes
/// `<out>/bundle/bin/<entry name>` and `<out>/bundle/lib/<hook asset>`.
/// `FAKE_DART_NO_BIN=1` makes it write no executable.
const _fakeDart = r'''
set -euo pipefail
[[ "$1 $2" == "build cli" ]] || { echo "fake dart: unexpected $*" >&2; exit 2; }
shift 2
while [[ $# -gt 0 ]]; do
  case "$1" in
    -t) entry="$2"; shift 2 ;;
    -o) out="$2"; shift 2 ;;
    *) echo "fake dart: unexpected $1" >&2; exit 2 ;;
  esac
done
echo "build cli $entry $out" >> "$FAKE_LOG"
name="$(basename "$entry" .dart)"
mkdir -p "$out/bundle/bin" "$out/bundle/lib"
echo hook > "$out/bundle/lib/$FAKE_HOOK_ASSET"
[[ "${FAKE_DART_NO_BIN:-}" == 1 ]] && exit 0
cat > "$out/bundle/bin/$name" << 'EXE'
#!/usr/bin/env bash
echo "run $*" >> "$FAKE_LOG"
case "${1:-}" in
  --version) echo "fake 9.9.9" ;;
  licensed) exit "${FAKE_LICENSED_EXIT:-0}" ;;
  broken) exit 3 ;;
esac
exit 0
EXE
chmod +x "$out/bundle/bin/$name"
''';

/// A fake `cargo build --release --manifest-path <crate>/Cargo.toml` that
/// writes the crate's library into `target/release/`.
String _fakeCargo(String libFile) =>
    '''
set -euo pipefail
crate="\$(dirname "\$4")"
echo "cargo \$*" >> "\$FAKE_LOG"
mkdir -p "\$crate/target/release"
echo built-by-cargo > "\$crate/target/release/$libFile"
''';

void main() {
  late Directory tmp;
  late String pkg;
  late String fakeBin;
  late String log;
  final hookAsset = hostLibraryFile('hook');
  final wellen = hostLibraryFile('wellen_ffi');

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('build_cli_script_');
    pkg = p.join(tmp.path, 'pkg');
    fakeBin = p.join(tmp.path, 'fakebin');
    log = p.join(tmp.path, 'log');
    File(p.join(pkg, 'bin', 'tool_x.dart')).createSync(recursive: true);
    writeExecutable(p.join(fakeBin, 'dart'), _fakeDart);
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  ProcessResult run(List<String> args, {Map<String, String> env = const {}}) =>
      Process.runSync(
        'bash',
        [toolScript('build-cli.sh'), ...args],
        environment: {
          'PATH': fakePath(fakeBin),
          'FAKE_LOG': log,
          'FAKE_HOOK_ASSET': hookAsset,
          ...env,
        },
      );

  List<String> logLines() =>
      File(log).existsSync() ? File(log).readAsLinesSync() : const <String>[];

  void putLibrary(String sub, String content) {
    File(p.join(pkg, 'native', 'x', 'target', sub, wellen))
      ..createSync(recursive: true)
      ..writeAsStringSync(content);
  }

  group('tool/build-cli.sh', () {
    test('builds the bundle and runs --version and --help', () {
      final r = run([pkg, 'bin/tool_x.dart']);
      expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
      expect(filesUnder(p.join(pkg, 'build', 'cli')), [
        'bundle/bin/tool_x',
        'bundle/lib/$hookAsset',
      ]);
      expect(logLines(), [
        'build cli bin/tool_x.dart build/cli',
        'run --version',
        'run --help',
      ]);
    });

    test('takes the output directory relative to the package', () {
      final r = run([pkg, 'bin/tool_x.dart', 'out/here']);
      expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
      expect(
        File(
          p.join(pkg, 'out', 'here', 'bundle', 'bin', 'tool_x'),
        ).existsSync(),
        isTrue,
      );
    });

    test(
      'copies the native library from the first --native-from that has it',
      () {
        putLibrary('release', 'host');
        putLibrary('universal-release', 'universal');
        final r = run([
          '--native-crate',
          'native/x',
          '--native-name',
          'wellen_ffi',
          '--native-from',
          'universal-release',
          '--native-from',
          'release',
          pkg,
          'bin/tool_x.dart',
        ]);
        expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
        final copied = File(p.join(pkg, 'build/cli/bundle/lib', wellen));
        expect(copied.readAsStringSync(), 'universal');
        expect(
          filesUnder(p.join(pkg, 'build', 'cli')),
          [
            'bundle/bin/tool_x',
            'bundle/lib/$hookAsset',
            'bundle/lib/$wellen',
          ]..sort(),
        );
      },
    );

    test('takes target/release when no --native-from is given', () {
      putLibrary('release', 'host');
      putLibrary('universal-release', 'universal');
      final r = run([
        '--native-crate',
        'native/x',
        '--native-name',
        'wellen_ffi',
        pkg,
        'bin/tool_x.dart',
      ]);
      expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
      expect(
        File(p.join(pkg, 'build/cli/bundle/lib', wellen)).readAsStringSync(),
        'host',
      );
    });

    test('builds a missing library with cargo', () {
      writeExecutable(p.join(fakeBin, 'cargo'), _fakeCargo(wellen));
      final r = run([
        '--native-crate',
        'native/x',
        '--native-name',
        'wellen_ffi',
        pkg,
        'bin/tool_x.dart',
      ]);
      expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
      expect(
        logLines().first,
        'cargo build --release --manifest-path native/x/Cargo.toml',
      );
      expect(
        File(p.join(pkg, 'build/cli/bundle/lib', wellen)).readAsStringSync(),
        'built-by-cargo\n',
      );
    });

    test('stops before compiling when the library is missing and there is no '
        'cargo', () {
      final r = run([
        '--native-crate',
        'native/x',
        '--native-name',
        'wellen_ffi',
        pkg,
        'bin/tool_x.dart',
      ]);
      expect(r.exitCode, 1);
      expect('${r.stderr}', contains('no cargo to build it'));
      expect(logLines(), isEmpty, reason: 'nothing was compiled');
    });

    test('runs each --smoke command and fails on a non-zero exit', () {
      final ok = run([
        '--smoke',
        'info a.vcd --json',
        pkg,
        'bin/tool_x.dart',
      ]);
      expect(ok.exitCode, 0, reason: '${ok.stdout}${ok.stderr}');
      expect(logLines(), contains('run info a.vcd --json'));

      final bad = run(['--smoke', 'broken', pkg, 'bin/tool_x.dart']);
      expect(bad.exitCode, isNot(0));
    });

    test('accepts 0 and 77 from a --smoke-licensed command, nothing else', () {
      for (final code in ['0', '77']) {
        final r = run(
          ['--smoke-licensed', 'licensed x', pkg, 'bin/tool_x.dart'],
          env: {'FAKE_LICENSED_EXIT': code},
        );
        expect(r.exitCode, 0, reason: 'exit $code: ${r.stdout}${r.stderr}');
      }
      final r = run(
        ['--smoke-licensed', 'licensed x', pkg, 'bin/tool_x.dart'],
        env: {'FAKE_LICENSED_EXIT': '2'},
      );
      expect(r.exitCode, 1);
      expect('${r.stderr}', contains('exited 2 (expected 0, or 77'));
    });

    test('fails when the compile leaves no executable', () {
      final r = run(
        [pkg, 'bin/tool_x.dart'],
        env: {'FAKE_DART_NO_BIN': '1'},
      );
      expect(r.exitCode, 1);
      expect('${r.stderr}', contains('expected executable at'));
    });

    test('refuses a missing entry point and bad usage', () {
      final missing = run([pkg, 'bin/nope.dart']);
      expect(missing.exitCode, 1);
      expect('${missing.stderr}', contains('no entry point bin/nope.dart'));

      expect(run([pkg]).exitCode, 64);
      expect(run(['--native-name', 'x', pkg, 'bin/tool_x.dart']).exitCode, 64);
      expect(run(['--bogus', pkg, 'bin/tool_x.dart']).exitCode, 64);
    });

    test('--help prints the usage and exits 0', () {
      final r = run(['--help']);
      expect(r.exitCode, 0);
      expect('${r.stdout}', contains('tool/build-cli.sh [options]'));
      expect('${r.stdout}', isNot(contains('SPDX')));
    });
  }, skip: toolScriptSkip);
}
