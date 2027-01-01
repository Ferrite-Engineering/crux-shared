// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

// `packages/crux_policy/tool/build_cli.sh`, the one build of the
// `crux-policy` CLI that CI and the release both run, against a fake `dart`
// on PATH. The script must ship ONE file that is crux-policy on its own, and
// its smoke test must prove that by what the binary prints, not by its exit
// code alone.
//
// What a broken binary looks like comes from a real CI run on Linux with
// Dart 3.14: `dart build cli` left a launcher in bundle/bin that loads the
// program from ../lib/libdartaot<name>.so, and the copy shipped outside
// bundle/ answered `--version` with the VM's own "Dart SDK version: ..." and
// exit 0. The expected output is the CLI contract the package README and the
// release workflow publish: `crux-policy <pubspec version>` for --version, the
// usage for --help, and exit 64 for an unknown command.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'tool_script_support.dart';

/// A fake `dart`. `dart compile exe [flags] -o <file> <entry>` writes `<file>`;
/// `dart build cli -t <entry> -o <out>` writes `<out>/bundle/bin/<entry name>`
/// (the old build, kept so the test tells the two apart). The executable
/// behaves as FAKE_MODE says:
///   good      crux-policy, version FAKE_VERSION
///   launcher  the Dart runtime with no program: prints the VM version
///   sidecar   crux-policy only while a `sidecar` file sits beside it
const _fakeDart = r'''
set -euo pipefail
write_exe() {
  local file="$1"
  mkdir -p "$(dirname "$file")"
  cat > "$file" << EXE
#!/usr/bin/env bash
mode="$FAKE_MODE"
EXE
  cat >> "$file" << 'EXE'
echo "run $*" >> "$FAKE_LOG"
if [[ "$mode" == sidecar && ! -f "$(dirname "$0")/sidecar" ]]; then
  mode=launcher
fi
if [[ "$mode" == launcher ]]; then
  case "${1:-}" in
    --version) echo 'Dart SDK version: 3.14.4 (stable) on "linux_x64"'; exit 0 ;;
    --help) echo 'Usage: dartaotruntime [<vm-flags>] <snapshot> [<args>]'; exit 0 ;;
    *) exit 255 ;;
  esac
fi
case "${1:-}" in
  --version) echo "crux-policy $FAKE_VERSION" ;;
  --help) echo "crux-policy $FAKE_VERSION: usage"; echo '  crux-policy init [--out FILE]' ;;
  frobnicate) exit 64 ;;
esac
exit 0
EXE
  chmod +x "$file"
  if [[ "$FAKE_MODE" == sidecar ]]; then echo lib > "$(dirname "$file")/sidecar"; fi
}
case "$1 $2" in
  "compile exe")
    shift 2
    echo "compile exe $*" >> "$FAKE_LOG"
    out=""
    while [[ $# -gt 1 ]]; do
      case "$1" in
        -o) out="$2"; shift 2 ;;
        --target-os|--target-arch) shift 2 ;;
        *) echo "fake dart: unexpected $1" >&2; exit 2 ;;
      esac
    done
    [[ -n "$out" ]] || { echo "fake dart: no -o" >&2; exit 2; }
    write_exe "$out"
    ;;
  "build cli")
    shift 2
    echo "build cli $*" >> "$FAKE_LOG"
    while [[ $# -gt 0 ]]; do
      case "$1" in
        -t) entry="$2"; shift 2 ;;
        -o) out="$2"; shift 2 ;;
        *) shift ;;
      esac
    done
    write_exe "$out/bundle/bin/$(basename "$entry" .dart)"
    ;;
  *) echo "fake dart: unexpected $*" >&2; exit 2 ;;
esac
''';

void main() {
  late Directory tmp;
  late String fakeBin;
  late String log;
  late String out;

  final script = p.join(
    workspaceRoot(),
    'packages',
    'crux_policy',
    'tool',
    'build_cli.sh',
  );

  // The version the binary must name: the package's own pubspec, the same
  // field the release workflow reads.
  final version = RegExp(r'^version:\s*([^+\s]+)', multiLine: true)
      .firstMatch(
        File(
          p.join(workspaceRoot(), 'packages', 'crux_policy', 'pubspec.yaml'),
        ).readAsStringSync(),
      )!
      .group(1)!;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('crux_policy_build_cli_');
    fakeBin = p.join(tmp.path, 'fakebin');
    log = p.join(tmp.path, 'log');
    out = p.join(tmp.path, 'out');
    writeExecutable(p.join(fakeBin, 'dart'), _fakeDart);
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  ProcessResult run(
    List<String> flags, {
    String mode = 'good',
    String? fakeVersion,
  }) => Process.runSync(
    'bash',
    [script, out, ...flags],
    environment: {
      'PATH': fakePath(fakeBin),
      'FAKE_LOG': log,
      'FAKE_MODE': mode,
      'FAKE_VERSION': fakeVersion ?? version,
    },
  );

  List<String> logLines() =>
      File(log).existsSync() ? File(log).readAsLinesSync() : const <String>[];

  group('packages/crux_policy/tool/build_cli.sh', skip: toolScriptSkip, () {
    test('compiles one self-contained executable named crux-policy and '
        'smoke-runs it', () {
      final r = run(const []);
      expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
      expect(filesUnder(out), ['crux-policy']);
      expect(logLines(), [
        'compile exe -o $out/crux-policy bin/crux_policy.dart',
        'run --version',
        'run --help',
        'run frobnicate',
      ]);
    });

    test('fails when the binary answers --version as the bare Dart runtime '
        '(exit 0, but not crux-policy)', () {
      final r = run(const [], mode: 'launcher');
      expect(r.exitCode, isNot(0), reason: '${r.stdout}${r.stderr}');
      expect(r.stderr, contains("expected 'crux-policy $version'"));
    });

    test('fails when the binary names another version', () {
      final r = run(const [], fakeVersion: '9.9.9');
      expect(r.exitCode, isNot(0), reason: '${r.stdout}${r.stderr}');
      expect(r.stderr, contains("printed 'crux-policy 9.9.9'"));
    });

    test('fails when the binary only works beside a file it was built '
        'with', () {
      final r = run(const [], mode: 'sidecar');
      expect(r.exitCode, isNot(0), reason: '${r.stdout}${r.stderr}');
      expect(r.stderr, contains('does not run on its own'));
    });

    test('a cross build passes the target through and leaves the run to the '
        'caller', () {
      final r = run(const ['--target-os', 'linux', '--target-arch', 'arm64']);
      expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
      expect(filesUnder(out), ['crux-policy']);
      const flags = '--target-os linux --target-arch arm64';
      expect(logLines(), [
        'compile exe $flags -o $out/crux-policy bin/crux_policy.dart',
      ]);
    });
  });
}
