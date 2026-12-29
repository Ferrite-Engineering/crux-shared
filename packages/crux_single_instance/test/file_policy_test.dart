// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:crux_single_instance/crux_single_instance.dart';
import 'package:crux_single_instance/src/file_policy.dart'
    show isForbiddenSingleInstancePathRune, isSingleInstanceAbsolutePath;
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// One oracle case: the paths, built in the fixture directory, and the
/// answer worked out by hand from the policy's documented rules.
typedef _Case = ({
  String name,
  List<String> Function(String dir) paths,
  SingleInstanceFileRejection? expected,
});

void main() {
  late Directory tmp;
  late String dir;

  final policy = SingleInstanceFilePolicy(
    extensions: const ['vcd', 'fst', 'vcd.gz'],
    maxFiles: 3,
    maxPathBytes: 200,
  );

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('csf');
    dir = tmp.resolveSymbolicLinksSync();
    for (final name in ['a.vcd', 'b.FST', 'c.vcd.gz', 'notes.txt', '.vcd']) {
      File(p.join(dir, name)).writeAsStringSync('x');
    }
    Directory(p.join(dir, 'dir.vcd')).createSync();
  });

  tearDown(() {
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  // Every rule has at least one case only it refuses, so switching any rule
  // off changes an answer (the mutation test below holds the table to that).
  final cases = <_Case>[
    (
      name: 'one declared file',
      paths: (d) => [p.join(d, 'a.vcd')],
      expected: null,
    ),
    (
      name: 'declared extensions, any case, with a dot inside',
      paths: (d) => [
        p.join(d, 'a.vcd'),
        p.join(d, 'b.FST'),
        p.join(d, 'c.vcd.gz'),
      ],
      expected: null,
    ),
    (
      name: 'no paths',
      paths: (d) => [],
      expected: SingleInstanceFileRejection.noFiles,
    ),
    (
      name: 'one more than maxFiles',
      paths: (d) => List.filled(4, p.join(d, 'a.vcd')),
      expected: SingleInstanceFileRejection.tooMany,
    ),
    (
      name: 'an empty path',
      paths: (d) => [''],
      expected: SingleInstanceFileRejection.badLength,
    ),
    (
      name: 'a path over maxPathBytes',
      paths: (d) => [p.join(d, '${'x' * 250}.vcd')],
      expected: SingleInstanceFileRejection.badLength,
    ),
    (
      name: 'a path with a line feed',
      paths: (d) => [p.join(d, 'a\nb.vcd')],
      expected: SingleInstanceFileRejection.forbiddenCharacter,
    ),
    (
      name: 'a relative path',
      paths: (d) => ['a.vcd'],
      expected: SingleInstanceFileRejection.notAbsolute,
    ),
    (
      name: 'an undeclared extension',
      paths: (d) => [p.join(d, 'notes.txt')],
      expected: SingleInstanceFileRejection.extensionNotDeclared,
    ),
    (
      name: 'a name that is only the extension',
      paths: (d) => [p.join(d, '.vcd')],
      expected: SingleInstanceFileRejection.extensionNotDeclared,
    ),
    (
      name: 'a missing file',
      paths: (d) => [p.join(d, 'missing.vcd')],
      expected: SingleInstanceFileRejection.notFound,
    ),
    (
      name: 'a directory',
      paths: (d) => [p.join(d, 'dir.vcd')],
      expected: SingleInstanceFileRejection.notAFile,
    ),
    (
      name: 'one good path and one missing',
      paths: (d) => [p.join(d, 'a.vcd'), p.join(d, 'missing.vcd')],
      expected: SingleInstanceFileRejection.notFound,
    ),
  ];

  /// The cases [decide] answers differently from the table.
  List<String> problems(
    SingleInstanceFileRejection? Function(List<String>) decide,
  ) => [
    for (final c in cases)
      if (decide(c.paths(dir)) != c.expected) c.name,
  ];

  test('every oracle case gets the hand-derived answer', () {
    expect(problems(policy.check), isEmpty);
    for (final c in cases) {
      expect(policy.accepts(c.paths(dir)), c.expected == null, reason: c.name);
    }
  });

  test('mutation: switching off any one rule fails the oracle', () {
    for (final rule in SingleInstanceFileRejection.values) {
      expect(
        problems((paths) => policy.checkWithout(paths, rule)),
        isNotEmpty,
        reason: 'the table cannot tell when ${rule.name} is not checked',
      );
    }
  });

  group('links', () {
    test('a link to a declared file is followed', () {
      Link(p.join(dir, 'link.vcd')).createSync(p.join(dir, 'a.vcd'));
      expect(policy.check([p.join(dir, 'link.vcd')]), isNull);
    });

    test('a link to a directory is not a file', () {
      Link(p.join(dir, 'dirlink.vcd')).createSync(p.join(dir, 'dir.vcd'));
      expect(
        policy.check([p.join(dir, 'dirlink.vcd')]),
        SingleInstanceFileRejection.notAFile,
      );
    });

    test('a dangling link is not found', () {
      Link(p.join(dir, 'dangling.vcd')).createSync(p.join(dir, 'gone.vcd'));
      expect(
        policy.check([p.join(dir, 'dangling.vcd')]),
        SingleInstanceFileRejection.notFound,
      );
    });
  }, skip: Platform.isWindows ? 'links need privileges on Windows' : false);

  test('forbidden characters', () {
    // Written as code points so none of them is invisible or reorders this
    // file's text.
    const forbidden = <int>[
      0x00, 0x09, 0x0A, 0x0D, 0x1B, 0x7F, 0x85, 0x9B, // controls
      0x061C, 0x200E, 0x200F, 0x202A, 0x202E, 0x2066, 0x2069, // direction
      0x2028, 0x2029, // separators
    ];
    const allowed = <int>[0x20, 0x41, 0xA0, 0xE9, 0x4E2D, 0x1F600];
    for (final rune in forbidden) {
      expect(isForbiddenSingleInstancePathRune(rune), isTrue, reason: '$rune');
    }
    for (final rune in allowed) {
      expect(isForbiddenSingleInstancePathRune(rune), isFalse, reason: '$rune');
    }
  });

  group('absolute paths', () {
    final posix = <String, bool>{
      '/a/b.vcd': true,
      'a/b.vcd': false,
      '': false,
      r'C:\a\b.vcd': false,
    };
    final windows = <String, bool>{
      r'C:\a\b.vcd': true,
      'C:/a/b.vcd': true,
      r'\\server\share\b.vcd': true,
      r'\a\b.vcd': false,
      '/a/b.vcd': false,
      'C:a.vcd': false,
      'a.vcd': false,
      r'\\.\pipe\x.vcd': false,
      '//./pipe/x.vcd': false,
    };
    for (final MapEntry(key: path, value: absolute) in posix.entries) {
      test('POSIX "$path"', () {
        expect(isSingleInstanceAbsolutePath(path, windows: false), absolute);
      });
    }
    for (final MapEntry(key: path, value: absolute) in windows.entries) {
      test('Windows "$path"', () {
        expect(isSingleInstanceAbsolutePath(path, windows: true), absolute);
      });
    }
  });

  group('construction', () {
    test('needs an extension', () {
      expect(
        () => SingleInstanceFilePolicy(extensions: const []),
        throwsArgumentError,
      );
    });

    for (final bad in ['.vcd', 'VCD', 'v cd', 'vcd.', 'a..b', '']) {
      test('refuses the extension "$bad"', () {
        expect(
          () => SingleInstanceFilePolicy(extensions: [bad]),
          throwsArgumentError,
        );
      });
    }

    test('needs positive bounds', () {
      expect(
        () => SingleInstanceFilePolicy(extensions: const ['vcd'], maxFiles: 0),
        throwsArgumentError,
      );
      expect(
        () => SingleInstanceFilePolicy(
          extensions: const ['vcd'],
          maxPathBytes: 0,
        ),
        throwsArgumentError,
      );
    });

    test('keeps an unmodifiable copy of the extensions', () {
      final extensions = ['vcd'];
      final copy = SingleInstanceFilePolicy(extensions: extensions);
      extensions.add('fst');
      expect(copy.extensions, {'vcd'});
      expect(() => copy.extensions.add('x'), throwsUnsupportedError);
    });
  });
}
