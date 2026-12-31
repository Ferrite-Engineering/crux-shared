// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

// `tool/check-cli-archive.sh`, the one CLI archive check every product's
// release workflow runs, on archives built here in the shapes the releases
// ship: flat zips and tarballs with bin/ and lib/, an archive holding the bare
// executable, and the nested shapes a `ditto --keepParent` or a staging folder
// produce. The archives are written with Python's zipfile and tarfile, so the
// test needs no `zip` or `tar`.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'tool_script_support.dart';

String? _python() {
  for (final candidate in ['python3', 'python']) {
    try {
      final r = Process.runSync(candidate, ['-c', 'import sys']);
      if (r.exitCode == 0) return candidate;
    } on ProcessException {
      continue;
    }
  }
  return null;
}

void main() {
  final python = _python();
  late Directory tmp;

  setUp(() => tmp = Directory.systemTemp.createTempSync('cli_archive_'));
  tearDown(() => tmp.deleteSync(recursive: true));

  // Writes [files] (relative path to content) under a fresh folder in [tmp]
  // and returns that folder.
  Directory stage(String name, Map<String, String> files) {
    final dir = Directory(p.join(tmp.path, name))..createSync();
    files.forEach((path, content) {
      File(p.join(dir.path, path))
        ..createSync(recursive: true)
        ..writeAsStringSync(content);
    });
    return dir;
  }

  String zip(String archive, Directory cwd, List<String> members) {
    final out = p.join(tmp.path, archive);
    final r = Process.runSync(python!, [
      '-m',
      'zipfile',
      '-c',
      out,
      ...members,
    ], workingDirectory: cwd.path);
    expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
    return out;
  }

  // Member `.` gives the `./bin/...` names of a release's `tar -C <dir> .`.
  const tarScript =
      'import sys, tarfile\n'
      'with tarfile.open(sys.argv[1], "w:gz") as t:\n'
      '    for m in sys.argv[2:]:\n'
      '        t.add(m)\n';
  String tarGz(String archive, Directory cwd, List<String> members) {
    final out = p.join(tmp.path, archive);
    final r = Process.runSync(python!, [
      '-c',
      tarScript,
      out,
      ...members,
    ], workingDirectory: cwd.path);
    expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
    return out;
  }

  // Under the Windows runner's console encoding, cp1252: a character outside
  // it in the output raises UnicodeEncodeError there.
  ProcessResult check(List<String> args) => Process.runSync(
    'bash',
    [toolScript('check-cli-archive.sh'), ...args],
    environment: {'PYTHONIOENCODING': 'cp1252'},
  );

  final skip = python == null
      ? 'no Python interpreter on PATH'
      : toolScriptSkip;

  group('an archive of bin/ and lib/ with a native library', () {
    const wellen = ['--native-name', 'wellen_ffi'];

    test('passes the flat zip and tarball, with the LICENSE', () {
      final oc = stage('oc', {
        'bin/tool_x': 'x',
        'lib/libwellen_ffi.dylib': 'x',
        'LICENSE': 'x',
      });
      final r = check([
        '--exe',
        'bin/tool_x',
        '--prefix',
        'tool_x-cli-',
        '--license',
        ...wellen,
        '--count',
        '2',
        zip('tool_x-cli-9.9.9-macos-arm64.zip', oc, ['bin', 'lib', 'LICENSE']),
        tarGz('tool_x-cli-9.9.9-linux-x64.tar.gz', oc, ['.']),
      ]);
      expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
      expect('${r.stdout}', contains('   bin/tool_x'));
      expect('${r.stdout}', contains('2 CLI archive(s) open flat'));
    });

    test('passes the Windows names', () {
      final win = stage('win', {
        'bin/tool_x.exe': 'x',
        'lib/wellen_ffi.dll': 'x',
      });
      final r = check([
        '--exe',
        'bin/tool_x',
        ...wellen,
        zip('tool_x-pro-cli-9.9.9-windows-x64.zip', win, ['bin', 'lib']),
      ]);
      expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
    });

    test('fails without the native library', () {
      final oc = stage('oc', {'bin/tool_x': 'x', 'lib/other.so': 'x'});
      final r = check([
        '--exe',
        'bin/tool_x',
        ...wellen,
        tarGz('tool_x-cli-9.9.9-linux-x64.tar.gz', oc, ['.']),
      ]);
      expect(r.exitCode, 1);
      expect('${r.stdout}', contains('no wellen_ffi library in lib/'));
    });

    test('fails without the LICENSE when one is required', () {
      final oc = stage('oc', {'bin/tool_x': 'x', 'lib/libwellen_ffi.so': 'x'});
      final r = check([
        '--exe',
        'bin/tool_x',
        '--license',
        ...wellen,
        tarGz('tool_x-cli-9.9.9-linux-x64.tar.gz', oc, ['.']),
      ]);
      expect(r.exitCode, 1);
      expect('${r.stdout}', contains('no LICENSE'));
    });

    test('fails without the executable', () {
      final oc = stage('oc', {'lib/libwellen_ffi.so': 'x'});
      final r = check([
        '--exe',
        'bin/tool_x',
        ...wellen,
        tarGz('tool_x-cli-9.9.9-linux-x64.tar.gz', oc, ['.']),
      ]);
      expect(r.exitCode, 1);
      expect('${r.stdout}', contains('no bin/tool_x at the archive root'));
    });

    test('fails an archive name the release does not make', () {
      final oc = stage('oc', {'bin/tool_x': 'x', 'lib/libwellen_ffi.so': 'x'});
      final r = check([
        '--exe',
        'bin/tool_x',
        '--prefix',
        'tool_x-cli-',
        ...wellen,
        tarGz('tool_x-pro-cli-9.9.9-linux-x64.tar.gz', oc, ['.']),
      ]);
      expect(r.exitCode, 1);
      expect('${r.stdout}', contains('not a CLI archive name'));
    });

    test('fails anything else at the root', () {
      final oc = stage('oc', {
        'bin/tool_x': 'x',
        'lib/libwellen_ffi.so': 'x',
        'README.txt': 'x',
      });
      final r = check([
        '--exe',
        'bin/tool_x',
        ...wellen,
        tarGz('tool_x-cli-9.9.9-linux-x64.tar.gz', oc, ['.']),
      ]);
      expect(r.exitCode, 1);
      expect('${r.stdout}', contains('the archive root holds README.txt'));
    });

    test('fails a zip nested under its staging folder', () {
      stage('pro', {'bin/tool_x': 'x', 'lib/libwellen_ffi.dylib': 'x'});
      final r = check([
        '--exe',
        'bin/tool_x',
        ...wellen,
        zip('tool_x-pro-cli-9.9.9-macos-arm64.zip', tmp, ['pro']),
      ]);
      expect(r.exitCode, 1);
      expect('${r.stdout}', contains('one top-level folder, pro/'));
      expect('${r.stdout}', contains('no bin/tool_x at the archive root'));
    });
  }, skip: skip);

  group('an archive holding the bare executable', () {
    test('passes it flat, on every platform', () {
      final oc = stage('oc', {'tool_y': 'x', 'LICENSE': 'x'});
      final win = stage('win', {'tool_y.exe': 'x', 'LICENSE': 'x'});
      final r = check([
        '--exe',
        'tool_y',
        '--license',
        zip('tool_y-cli-9.9.9-macos-arm64.zip', oc, ['tool_y', 'LICENSE']),
        zip('tool_y-cli-9.9.9-windows-x64.zip', win, ['tool_y.exe', 'LICENSE']),
        tarGz('tool_y-cli-9.9.9-linux-x64.tar.gz', oc, ['.']),
      ]);
      expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
    });

    test('fails a tarball nested under its staging folder', () {
      stage('cli-stage', {'tool_y': 'x', 'LICENSE': 'x'});
      final r = check([
        '--exe',
        'tool_y',
        tarGz('tool_y-cli-9.9.9-linux-x64.tar.gz', tmp, ['cli-stage']),
      ]);
      expect(r.exitCode, 1);
      expect('${r.stdout}', contains('one top-level folder, cli-stage/'));
      expect('${r.stdout}', contains('no tool_y at the archive root'));
    });
  }, skip: skip);

  group('--lib-refs reads the libraries out of the executable', () {
    // A stand-in executable: the bytes `dart build cli` embeds for each hook
    // asset are `../lib/<file>` strings, which is all the check reads.
    const exe = 'ELF\u0000../lib/libsqlite3.so\u0000../lib/libother.so\u0000';
    const sqlite = ['--lib-refs', '--lib-ref-required', 'sqlite3'];

    test('passes a directory holding every library named', () {
      final dir = stage('bundle', {
        'bin/tool_z': exe,
        'lib/libsqlite3.so': 'x',
        'lib/libother.so': 'x',
      });
      final r = check(['--exe', 'bin/tool_z', ...sqlite, dir.path]);
      expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
      expect('${r.stdout}', contains('ok: bin/tool_z loads lib/libsqlite3.so'));
    });

    test('reads the executable inside an archive too', () {
      final dir = stage('bundle', {
        'bin/tool_z': exe,
        'lib/libsqlite3.so': 'x',
      });
      final r = check([
        '--exe',
        'bin/tool_z',
        ...sqlite,
        tarGz('tool_z-cli-9.9.9-linux-x64.tar.gz', dir, ['.']),
      ]);
      expect(r.exitCode, 1);
      expect(
        '${r.stdout}',
        contains('loads ../lib/libother.so, which is not in lib/'),
      );
    });

    test('fails when the required library is not among them', () {
      final dir = stage('bundle', {
        'bin/tool_z': 'ELF\u0000../lib/libother.so\u0000',
        'lib/libother.so': 'x',
      });
      final r = check(['--exe', 'bin/tool_z', ...sqlite, dir.path]);
      expect(r.exitCode, 1);
      expect('${r.stdout}', contains('names no sqlite3 library under ../lib/'));
    });

    test('fails when the executable names no library at all', () {
      final dir = stage('bundle', {'bin/tool_z': 'ELF', 'lib/x.so': 'x'});
      final r = check(['--exe', 'bin/tool_z', '--lib-refs', dir.path]);
      expect(r.exitCode, 1);
      expect('${r.stdout}', contains('names no ../lib/ native library'));
    });

    // `dart build cli` on Linux: the executable is a launcher that names only
    // the format string "../lib/libdartaot%s.so"; the compiled program, and so
    // the hook-asset names, are in that library.
    group('a Linux launcher that loads lib/libdartaot<exe>.so', () {
      const launcher = 'ELF\u0000../lib/libdartaot%s.so\u0000';
      const program = 'ELF\u0000../lib/libsqlite3.so\u0000';

      test(
        'passes when the library names what it needs and they are there',
        () {
          final dir = stage('bundle', {
            'bin/tool_z': launcher,
            'lib/libdartaottool_z.so': program,
            'lib/libsqlite3.so': 'x',
          });
          final r = check(['--exe', 'bin/tool_z', ...sqlite, dir.path]);
          expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
          expect(
            '${r.stdout}',
            contains('ok: bin/tool_z loads lib/libdartaottool_z.so'),
          );
          expect(
            '${r.stdout}',
            contains('ok: bin/tool_z loads lib/libsqlite3.so'),
          );
        },
      );

      test('fails when the library the launcher loads is not in lib/', () {
        final dir = stage('bundle', {
          'bin/tool_z': launcher,
          'lib/libsqlite3.so': 'x',
        });
        final r = check(['--exe', 'bin/tool_z', ...sqlite, dir.path]);
        expect(r.exitCode, 1);
        expect(
          '${r.stdout}',
          contains('loads ../lib/libdartaottool_z.so, which is not in lib/'),
        );
      });

      test('fails when a library the program names is not in lib/', () {
        final dir = stage('bundle', {
          'bin/tool_z': launcher,
          'lib/libdartaottool_z.so': program,
        });
        final r = check(['--exe', 'bin/tool_z', ...sqlite, dir.path]);
        expect(r.exitCode, 1);
        expect(
          '${r.stdout}',
          contains('loads ../lib/libsqlite3.so, which is not in lib/'),
        );
      });

      test('fails when the program names no sqlite3 library', () {
        final dir = stage('bundle', {
          'bin/tool_z': launcher,
          'lib/libdartaottool_z.so': 'ELF\u0000../lib/libother.so\u0000',
          'lib/libother.so': 'x',
        });
        final r = check(['--exe', 'bin/tool_z', ...sqlite, dir.path]);
        expect(r.exitCode, 1);
        expect(
          '${r.stdout}',
          contains('names no sqlite3 library under ../lib/'),
        );
      });
    });
  }, skip: skip);

  group('the arguments', () {
    test('--count fails an empty glob', () {
      final r = check(['--exe', 'bin/tool_x', '--count', '1']);
      expect(r.exitCode, 1);
      expect('${r.stdout}', contains('expected 1 CLI archive(s), found 0'));
    });

    // Each release step passes one archive kind with --count 1: a glob that
    // matches two archives must fail even when both are valid, so the count is
    // exact, never "at least".
    test('--count fails a doubled glob of two valid archives', () {
      final oc = stage('oc', {'bin/tool_x': 'x', 'LICENSE': 'x'});
      final r = check([
        '--exe',
        'bin/tool_x',
        '--count',
        '1',
        zip('tool_x-cli-9.9.9-macos-arm64.zip', oc, ['bin', 'LICENSE']),
        tarGz('tool_x-cli-9.9.9-linux-x64.tar.gz', oc, ['.']),
      ]);
      expect(r.exitCode, 1);
      expect('${r.stdout}', contains('expected 1 CLI archive(s), found 2'));
    });

    test('a usage error exits 64', () {
      expect(check(['bundle']).exitCode, 64, reason: 'no --exe');
      expect(check(['--exe', 'bin/x']).exitCode, 64, reason: 'no archive');
      expect(check(['--exe', 'bin/x.exe', 'a.zip']).exitCode, 64);
    });

    test('an unreadable archive is a failure, not a crash', () {
      final bogus = File(p.join(tmp.path, 'tool_x-cli-1-linux-x64.tar.gz'))
        ..writeAsStringSync('not gzip');
      final r = check(['--exe', 'bin/tool_x', bogus.path]);
      expect(r.exitCode, 1);
      expect('${r.stdout}', contains('::error::tool_x-cli-1-linux-x64.tar.gz'));
    });

    test('--help prints the usage and exits 0', () {
      final r = check(['--help']);
      expect(r.exitCode, 0);
      expect('${r.stdout}', contains('tool/check-cli-archive.sh --exe'));
    });
  }, skip: skip);
}
