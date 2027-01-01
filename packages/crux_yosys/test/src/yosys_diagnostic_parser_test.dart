// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:crux_yosys/crux_yosys.dart';
import 'package:test/test.dart';

void main() {
  group('YosysDiagnosticParser', () {
    const parser = YosysDiagnosticParser();

    test('parses location-prefixed ERROR with line', () {
      final result = parser.parse(
        'foo.v:3: ERROR: syntax error, unexpected token',
      );
      expect(result, hasLength(1));
      final d = result.single;
      expect(d.severity, YosysDiagnosticSeverity.error);
      expect(d.filePath, 'foo.v');
      expect(d.line, 3);
      expect(d.column, isNull);
      expect(d.message, startsWith('syntax error'));
    });

    test('parses line.column form', () {
      final result = parser.parse('foo.v:3.5: ERROR: bad thing');
      expect(result.single.line, 3);
      expect(result.single.column, 5);
    });

    test('parses line:col form (colon separator)', () {
      final result = parser.parse('a/b.v:12:7: ERROR: something');
      expect(result.single.filePath, 'a/b.v');
      expect(result.single.line, 12);
      expect(result.single.column, 7);
    });

    test('parses ranged forms (3.5-3.10 / 3:5-3:10)', () {
      final dot = parser.parse('foo.v:3.5-3.10: ERROR: ranged');
      final colon = parser.parse('foo.v:3:5-3:10: ERROR: ranged');
      expect(dot.single.line, 3);
      expect(dot.single.column, 5);
      expect(colon.single.line, 3);
      expect(colon.single.column, 5);
    });

    test('a Windows drive letter is part of the path, not the separator', () {
      final backslash = parser.parse(
        r'C:\Users\me\proj\top.v:3: Warning: could not read this file',
      );
      expect(backslash, hasLength(1));
      expect(backslash.single.severity, YosysDiagnosticSeverity.warning);
      expect(backslash.single.filePath, r'C:\Users\me\proj\top.v');
      expect(backslash.single.line, 3);
      expect(backslash.single.message, 'could not read this file');

      final slash = parser.parse('d:/a/proj/top.v:12:7: ERROR: bad thing');
      expect(slash.single.severity, YosysDiagnosticSeverity.error);
      expect(slash.single.filePath, 'd:/a/proj/top.v');
      expect(slash.single.line, 12);
      expect(slash.single.column, 7);

      final ranged = parser.parse(r'E:\x y\top.v:3.5-3.10: Info: ranged');
      expect(ranged.single.filePath, r'E:\x y\top.v');
      expect(ranged.single.severity, YosysDiagnosticSeverity.info);
    });

    test('a UNC path parses like any other', () {
      final result = parser.parse(r'\\host\share\top.v:9: ERROR: bad thing');
      expect(result.single.filePath, r'\\host\share\top.v');
      expect(result.single.line, 9);
    });

    test('parses bare ERROR / Warning / Info lines', () {
      const lines = '''
ERROR: top-level error
Warning: deprecated cell
Info: parsing module bar
''';
      final result = parser.parse(lines);
      expect(result, hasLength(3));
      expect(result[0].severity, YosysDiagnosticSeverity.error);
      expect(result[1].severity, YosysDiagnosticSeverity.warning);
      expect(result[2].severity, YosysDiagnosticSeverity.info);
      // Bare lines have no file location.
      expect(result.every((d) => d.filePath == null), isTrue);
    });

    test('treats untagged location-prefixed messages as errors', () {
      final result = parser.parse('foo.v:5: ImplicitDefault unknown');
      expect(result.single.severity, YosysDiagnosticSeverity.error);
    });

    test('drops blank lines and free-form log noise', () {
      const input = '''
Yosys 0.50

  -- Parsing Verilog file foo.v --
foo.v:3: ERROR: bad
random log line
''';
      final result = parser.parse(input);
      // Only the ERROR line survives; the Yosys banner / progress lines
      // and indented log noise are dropped.
      expect(result, hasLength(1));
      expect(result.single.filePath, 'foo.v');
    });

    test('handles CRLF line endings', () {
      final result = parser.parse('foo.v:1: ERROR: a\r\nfoo.v:2: ERROR: b\r\n');
      expect(result, hasLength(2));
      expect(result.first.line, 1);
      expect(result.last.line, 2);
    });

    test('preserves the raw line in rawLine', () {
      final result = parser.parse('foo.v:3: ERROR: oops');
      expect(result.single.rawLine, 'foo.v:3: ERROR: oops');
    });

    test('a single-line diagnostic has no related locations', () {
      final result = parser.parse('foo.v:3: ERROR: oops\nWarning: plain');
      expect(result[0].relatedLocations, isEmpty);
      expect(result[1].relatedLocations, isEmpty);
    });
  });

  // Real `check -assert` transcripts captured with Yosys from the RTL in
  // test/fixtures/check/ (see PROVENANCE.md there). Every expected file,
  // line and column below is read off that RTL, never off the parser.
  group('YosysDiagnosticParser on captured check transcripts', () {
    const parser = YosysDiagnosticParser();
    String fixture(String name) =>
        File('test/fixtures/check/$name').readAsStringSync();

    test('a logic loop takes its first source span; the rest are related', () {
      final result = parser.parse(fixture('comb_loop.stderr.txt'));
      // The loop warning, then the `check -assert` summary.
      expect(result, hasLength(2));
      final loop = result.first;
      expect(loop.severity, YosysDiagnosticSeverity.warning);
      expect(loop.message, 'found logic loop in module comb_loop:');
      // Yosys lists the `|` cell first: comb_loop.v line 10,
      // `assign n2 = b | n1;`, whose right-hand side starts at column 15.
      expect(loop.filePath, 'comb_loop.v');
      expect(loop.line, 10);
      expect(loop.column, 15);
      // Then the `&` cell: line 9, `assign n1 = a & n2;`, column 15.
      expect(loop.relatedLocations, const [
        YosysSourceLocation(filePath: 'comb_loop.v', line: 9, column: 15),
      ]);
      expect(loop.rawLine, 'Warning: found logic loop in module comb_loop:');
      // The summary line ends the continuation and keeps no location.
      final summary = result.last;
      expect(summary.severity, YosysDiagnosticSeverity.error);
      expect(summary.filePath, isNull);
      expect(summary.relatedLocations, isEmpty);
    });

    test('a latch takes the file and line of the process it names', () {
      final result = parser.parse(fixture('latch_incomplete.stderr.txt'));
      final latch = result.single;
      expect(latch.severity, YosysDiagnosticSeverity.warning);
      expect(latch.message, startsWith('Latch inferred for signal'));
      // latch_incomplete.v line 7 is the `always @*` that opens the process.
      // The trailing `$auto$proc_dlatch.cc:559` cell name is Yosys's own
      // source, not the user's, and must not win.
      expect(latch.filePath, 'latch_incomplete.v');
      expect(latch.line, 7);
      expect(latch.column, isNull);
      expect(latch.relatedLocations, isEmpty);
    });

    test('latches on a for-loop integer each take the process line', () {
      final result = parser.parse(fixture('latch_loop_int.stderr.txt'));
      // Three slices of `integer i`, all in the process that opens at
      // latch_loop_int.v line 8.
      expect(result, hasLength(3));
      for (final d in result) {
        expect(d.severity, YosysDiagnosticSeverity.warning);
        expect(d.message, contains(r'\latch_loop_int.\i ['));
        expect(d.filePath, 'latch_loop_int.v');
        expect(d.line, 8);
      }
    });

    test('a loop through a latch keeps the latch and wire spans', () {
      final result = parser.parse(fixture('latch_loop.stderr.txt'));
      // The latch warning, the loop warning, the `check -assert` summary.
      expect(result, hasLength(3));
      final latch = result[0];
      expect(latch.message, startsWith('Latch inferred for signal'));
      // latch_loop.v line 9 is the `always @*` that opens the process.
      expect(latch.filePath, 'latch_loop.v');
      expect(latch.line, 9);
      final loop = result[1];
      expect(loop.severity, YosysDiagnosticSeverity.warning);
      expect(loop.message, 'found logic loop in module latch_loop:');
      // The `^` cell: line 8, `assign n = a ^ q;`, right-hand side at
      // column 14.
      expect(loop.filePath, 'latch_loop.v');
      expect(loop.line, 8);
      expect(loop.column, 14);
      // The latch cell, auto-named `$auto$proc_dlatch.cc:559:...`, spans
      // the `always` block at line 9, column 3; the `q` wire is declared at
      // line 5, column 15 (`output reg  q`).
      expect(loop.relatedLocations, const [
        YosysSourceLocation(filePath: 'latch_loop.v', line: 9, column: 3),
        YosysSourceLocation(filePath: 'latch_loop.v', line: 5, column: 15),
      ]);
      // The auto-named cell is a continuation, never a diagnostic of its
      // own located in Yosys's `proc_dlatch.cc`.
      for (final d in result) {
        expect(d.filePath ?? '', isNot(startsWith('cell ')));
        expect(d.filePath ?? '', isNot(contains('proc_dlatch.cc')));
      }
      expect(result[2].severity, YosysDiagnosticSeverity.error);
      expect(result[2].filePath, isNull);
    });

    test('Windows drive paths in source spans and process names', () {
      final result = parser.parse(fixture('windows_drive.stderr.txt'));
      expect(result, hasLength(3));
      final latch = result[0];
      expect(latch.filePath, r'C:\work\rtl\latch_incomplete.v');
      expect(latch.line, 7);
      final loop = result[1];
      expect(loop.filePath, r'C:\work\rtl\comb_loop.v');
      expect(loop.line, 10);
      expect(loop.column, 15);
      expect(loop.relatedLocations, const [
        YosysSourceLocation(
          filePath: r'C:\work\rtl\comb_loop.v',
          line: 9,
          column: 15,
        ),
      ]);
      expect(result[2].filePath, isNull);
    });
  });

  // The same RTL under the runner's latch warning (`logger -warn "Latch
  // inferred"` before `proc`, YosysRunRequest.warnOnLatchInference). Every
  // version must give one diagnostic per latch, at the process that infers
  // it, and nothing for the logger's own header line.
  group('YosysDiagnosticParser on the latch-warning transcripts', () {
    const parser = YosysDiagnosticParser();
    String fixture(String name) =>
        File('test/fixtures/check/$name').readAsStringSync();

    test('Yosys 0.52: the logged latch becomes one warning', () {
      final result = parser.parse(
        fixture('latch_incomplete_logger_0_52.stderr.txt'),
      );
      final latch = result.single;
      expect(latch.severity, YosysDiagnosticSeverity.warning);
      expect(
        latch.message,
        r"Latch inferred for signal `\latch_incomplete.\q' from process "
        r"`\latch_incomplete.$proc$latch_incomplete.v:7$1': "
        r'$auto$proc_dlatch.cc:432:proc_dlatch$15',
      );
      // latch_incomplete.v line 7 opens the `always @*`, as without the
      // logger.
      expect(latch.filePath, 'latch_incomplete.v');
      expect(latch.line, 7);
      expect(latch.column, isNull);
      expect(latch.rawLine, startsWith('Latch inferred for signal'));
    });

    test('Yosys 0.52: a loop through a logged latch keeps its spans', () {
      final result = parser.parse(
        fixture('latch_loop_logger_0_52.stderr.txt'),
      );
      // The logged latch, the loop, the `check -assert` summary.
      expect(result, hasLength(3));
      final latch = result[0];
      expect(latch.severity, YosysDiagnosticSeverity.warning);
      expect(latch.message, startsWith('Latch inferred for signal'));
      // latch_loop.v line 9 opens the `always @*`.
      expect(latch.filePath, 'latch_loop.v');
      expect(latch.line, 9);
      expect(latch.relatedLocations, isEmpty);
      final loop = result[1];
      expect(loop.severity, YosysDiagnosticSeverity.warning);
      expect(loop.message, 'found logic loop in module latch_loop:');
      // The `^` cell: line 8, column 14; then the latch cell's `always`
      // block at line 9, column 3 and the `q` wire at line 5, column 15,
      // read off latch_loop.v as for the capture without the logger.
      expect(loop.filePath, 'latch_loop.v');
      expect(loop.line, 8);
      expect(loop.column, 14);
      expect(loop.relatedLocations, const [
        YosysSourceLocation(filePath: 'latch_loop.v', line: 9, column: 3),
        YosysSourceLocation(filePath: 'latch_loop.v', line: 5, column: 15),
      ]);
      final summary = result[2];
      expect(summary.severity, YosysDiagnosticSeverity.error);
      expect(summary.filePath, isNull);
      // Neither the logger's header nor 0.52's auto-named latch cell is a
      // diagnostic of its own.
      for (final d in result) {
        expect(d.message, isNot(contains('matching -W regex')));
        expect(d.filePath ?? '', isNot(contains('proc_dlatch.cc')));
      }
    });

    test('Yosys 0.70: the repeated latch warning is one diagnostic', () {
      final plain = parser.parse(fixture('latch_incomplete.stderr.txt'));
      final logged = parser.parse(
        fixture('latch_incomplete_logger.stderr.txt'),
      );
      // Exactly what the same run gives without the logger.
      expect(logged, plain);
      expect(logged.single.filePath, 'latch_incomplete.v');
      expect(logged.single.line, 7);
    });

    test('Yosys 0.70: a loop through a latch keeps its spans', () {
      final plain = parser.parse(fixture('latch_loop.stderr.txt'));
      final logged = parser.parse(fixture('latch_loop_logger.stderr.txt'));
      // The latch, the loop with its two related spans, the summary.
      expect(logged, hasLength(3));
      expect(logged, plain);
    });

    test('a logged line that opens with a location is still a warning', () {
      final result = parser.parse(
        'Warning: Found log message matching -W regex:\n'
        'top.v:4: Latch inferred somewhere\n',
      );
      expect(result.single.severity, YosysDiagnosticSeverity.warning);
      expect(result.single.filePath, 'top.v');
      expect(result.single.line, 4);
      expect(result.single.message, 'Latch inferred somewhere');
    });

    test('a header with no message after it is dropped', () {
      expect(
        parser.parse('Warning: Found log message matching -W regex:\n'),
        isEmpty,
      );
      expect(
        parser
            .parse(
              'Warning: Found log message matching -W regex:\n'
              '\n'
              'Warning: plain\n',
            )
            .single
            .message,
        'plain',
      );
    });

    test('two different logged latches are both kept', () {
      final result = parser.parse(
        'Warning: Found log message matching -W regex:\n'
        r"Latch inferred for signal `\top.\a' from process `\top.$proc$t.v:3$1'"
        '\n'
        'Warning: Found log message matching -W regex:\n'
        r"Latch inferred for signal `\top.\b' from process `\top.$proc$t.v:9$2'"
        '\n',
      );
      expect(result.map((d) => d.line), [3, 9]);
    });

    test('a warning Yosys repeats on its own is not merged', () {
      // Only the logger's copy is dropped against an original; two
      // identical warnings Yosys printed itself stay two, in a run with a
      // logger copy as in one without.
      expect(parser.parse('Warning: same\nWarning: same\n'), hasLength(2));
      final result = parser.parse(
        'Warning: same\n'
        'Warning: same\n'
        'Warning: Found log message matching -W regex:\n'
        'Warning: same\n',
      );
      expect(result.map((d) => d.message), ['same', 'same']);
    });

    test('a logger copy repeated by a second rule is one diagnostic', () {
      final result = parser.parse(
        'Warning: Found log message matching -W regex:\n'
        'Latch inferred here\n'
        'Warning: Found log message matching -W regex:\n'
        'Latch inferred here\n',
      );
      expect(result.single.message, 'Latch inferred here');
    });
  });

  group('YosysDiagnosticParser continuation lines', () {
    const parser = YosysDiagnosticParser();
    const loopHeader = 'Warning: found logic loop in module top:';
    const orCell = r'    cell $or$top.v:10$2 ($or) source: top.v:10.15-10.21';
    const andCell = r'    cell $and$top.v:9$1 ($and) source: top.v:9.15-9.21';

    test('never attach across a non-indented line', () {
      final result = parser.parse(
        [loopHeader, 'random log line', orCell, andCell].join('\n'),
      );
      expect(result, hasLength(1));
      expect(result.single.filePath, isNull);
      expect(result.single.relatedLocations, isEmpty);
    });

    test('never attach across a blank line', () {
      final result = parser.parse([loopHeader, '', orCell].join('\n'));
      expect(result.single.filePath, isNull);
      expect(result.single.relatedLocations, isEmpty);
    });

    test('attach to the diagnostic directly before them only', () {
      final result = parser.parse(
        [
          'Warning: unrelated first',
          loopHeader,
          orCell,
          'Warning: unrelated after',
          andCell,
        ].join('\n'),
      );
      expect(result, hasLength(3));
      expect(result[0].filePath, isNull);
      // The loop gets the `|` cell only: the non-indented warning after it
      // ends its continuation, so the `&` cell is not one of its spans.
      expect(result[1].filePath, 'top.v');
      expect(result[1].line, 10);
      expect(result[1].relatedLocations, isEmpty);
      // The `&` cell follows the second warning directly, so it is that
      // warning's continuation.
      expect(result[2].message, 'unrelated after');
      expect(result[2].line, 9);
      expect(result[2].relatedLocations, isEmpty);
    });

    test('an explicit location prefix is kept; spans become related', () {
      final result = parser.parse(
        ['top.v:4: Warning: found logic loop:', orCell, andCell].join('\n'),
      );
      final d = result.single;
      expect(d.filePath, 'top.v');
      expect(d.line, 4);
      expect(d.column, isNull);
      expect(d.relatedLocations, const [
        YosysSourceLocation(filePath: 'top.v', line: 10, column: 15),
        YosysSourceLocation(filePath: 'top.v', line: 9, column: 15),
      ]);
    });

    test('an indented line that is a diagnostic of its own stays one', () {
      final result = parser.parse(
        [loopHeader, '  foo.v:3: ERROR: bad'].join('\n'),
      );
      expect(result, hasLength(2));
      expect(result[0].filePath, isNull);
      expect(result[1].filePath, 'foo.v');
    });

    test('an auto-named cell with a source attribute is a continuation', () {
      // `$auto$<pass>.cc:<line>:<name>$<n>` reads like a `file:line:` prefix
      // once trimmed; under a pending diagnostic its `source:` decides.
      const latchCell =
          r'    cell $auto$proc_dlatch.cc:559:proc_dlatch$16 ($dlatch) '
          'source: top.v:12.3-14.6';
      final result = parser.parse([loopHeader, orCell, latchCell].join('\n'));
      final d = result.single;
      expect(d.filePath, 'top.v');
      expect(d.line, 10);
      expect(d.relatedLocations, const [
        YosysSourceLocation(filePath: 'top.v', line: 12, column: 3),
      ]);
    });

    test('a multi-span source attribute splits on |', () {
      final result = parser.parse(
        [
          loopHeader,
          r'    cell $and$a.v:3$1 ($and) source: a.v:3.1-3.5|b.v:7.2-7.9',
        ].join('\n'),
      );
      final d = result.single;
      expect(d.filePath, 'a.v');
      expect(d.line, 3);
      expect(d.column, 1);
      expect(d.relatedLocations, const [
        YosysSourceLocation(filePath: 'b.v', line: 7, column: 2),
      ]);
    });

    test('a process name never overrides an explicit location prefix', () {
      final result = parser.parse(
        r"top.v:4: Warning: from process `\top.$proc$other.v:9$1'",
      );
      expect(result.single.filePath, 'top.v');
      expect(result.single.line, 4);
    });

    test('a process name in a slash path parses file and line', () {
      final result = parser.parse(
        r"Warning: Latch inferred for signal `\top.\q' from process "
        r"`\top.$proc$/x/core.v:251$351': $auto$proc_dlatch.cc:559:p$3",
      );
      expect(result.single.filePath, '/x/core.v');
      expect(result.single.line, 251);
    });

    // Yosys 0.70+385's wording; 0.70+186 already writes names this way.
    test('a process name with the proc marker last parses file and line', () {
      final result = parser.parse(
        r"Warning: Latch inferred for signal `\latch.\q' from process "
        r"`\latch.$/x/latch.v:3$proc$1': "
        r'$auto$proc_dlatch.cc:649:proc_dlatch$15',
      );
      expect(result.single.filePath, '/x/latch.v');
      expect(result.single.line, 3);
    });

    test('a parameterised module name stays out of the file', () {
      final result = parser.parse(
        r"Warning: Latch inferred for signal `$paramod\latch\W=2.\q' from "
        r"process `$paramod\latch\W=2.$C:\rtl\latch.v:3$proc$4': "
        r'$auto$proc_dlatch.cc:649:proc_dlatch$15',
      );
      expect(result.single.filePath, r'C:\rtl\latch.v');
      expect(result.single.line, 3);
    });
  });
}
