// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_yosys/crux_yosys.dart';
import 'package:test/test.dart';

void main() {
  group('YosysDiagnostic', () {
    test('equality and hashCode are value-based', () {
      const a = YosysDiagnostic(
        severity: YosysDiagnosticSeverity.error,
        message: 'syntax error',
        filePath: 'foo.v',
        line: 3,
        column: 5,
      );
      const b = YosysDiagnostic(
        severity: YosysDiagnosticSeverity.error,
        message: 'syntax error',
        filePath: 'foo.v',
        line: 3,
        column: 5,
      );
      const c = YosysDiagnostic(
        severity: YosysDiagnosticSeverity.warning,
        message: 'syntax error',
        filePath: 'foo.v',
        line: 3,
        column: 5,
      );
      expect(a, equals(b));
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(equals(c)));
    });

    test('toString formats file:line:column ERROR: message', () {
      const d = YosysDiagnostic(
        severity: YosysDiagnosticSeverity.error,
        message: 'syntax error',
        filePath: 'foo.v',
        line: 3,
        column: 5,
      );
      expect(d.toString(), 'foo.v:3:5: ERROR: syntax error');
    });

    test('toString omits absent location pieces', () {
      const noCol = YosysDiagnostic(
        severity: YosysDiagnosticSeverity.warning,
        message: 'unused port',
        filePath: 'foo.v',
        line: 3,
      );
      expect(noCol.toString(), 'foo.v:3: WARNING: unused port');
      const noFile = YosysDiagnostic(
        severity: YosysDiagnosticSeverity.info,
        message: 'using top',
      );
      expect(noFile.toString(), 'INFO: using top');
    });

    test('copyWith replaces only specified fields', () {
      const original = YosysDiagnostic(
        severity: YosysDiagnosticSeverity.warning,
        message: 'msg',
        filePath: 'a.v',
        line: 1,
      );
      final updated = original.copyWith(
        severity: YosysDiagnosticSeverity.error,
      );
      expect(updated.severity, YosysDiagnosticSeverity.error);
      expect(updated.message, original.message);
      expect(updated.filePath, original.filePath);
    });

    const loop = YosysDiagnostic(
      severity: YosysDiagnosticSeverity.warning,
      message: 'found logic loop in module top:',
      filePath: 'top.v',
      line: 10,
      column: 15,
      relatedLocations: [
        YosysSourceLocation(filePath: 'top.v', line: 9, column: 15),
      ],
    );

    test('related locations take part in equality and hashCode', () {
      // Not const on purpose: a const instance would be canonicalised to
      // `loop` itself, and equality would be identity.
      // ignore: prefer_const_constructors
      final same = YosysDiagnostic(
        severity: YosysDiagnosticSeverity.warning,
        message: 'found logic loop in module top:',
        filePath: 'top.v',
        line: 10,
        column: 15,
        // A fresh list, for the same reason as above.
        // ignore: prefer_const_literals_to_create_immutables
        relatedLocations: [
          const YosysSourceLocation(filePath: 'top.v', line: 9, column: 15),
        ],
      );
      expect(same, equals(loop));
      expect(same.hashCode, loop.hashCode);
      expect(loop.copyWith(relatedLocations: const []), isNot(equals(loop)));
      expect(
        loop.copyWith(
          relatedLocations: const [
            YosysSourceLocation(filePath: 'top.v', line: 9),
          ],
        ),
        isNot(equals(loop)),
      );
    });

    test('related locations are unmodifiable', () {
      final source = [
        const YosysSourceLocation(filePath: 'a.v', line: 1),
      ];
      final copied = loop.copyWith(relatedLocations: source);
      source.add(const YosysSourceLocation(filePath: 'b.v', line: 2));
      expect(copied.relatedLocations, hasLength(1));
      expect(
        () => loop.relatedLocations.add(
          const YosysSourceLocation(filePath: 'c.v', line: 3),
        ),
        throwsUnsupportedError,
      );
    });

    test('copyWith keeps related locations when not given', () {
      final updated = loop.copyWith(message: 'other');
      expect(updated.relatedLocations, loop.relatedLocations);
    });

    test('toString lists related locations after the message', () {
      expect(
        loop.toString(),
        'top.v:10:15: WARNING: found logic loop in module top: '
        '(also top.v:9:15)',
      );
    });

    test('YosysSourceLocation has value equality and a file:line form', () {
      const a = YosysSourceLocation(filePath: 'a.v', line: 3, column: 4);
      const b = YosysSourceLocation(filePath: 'a.v', line: 3, column: 4);
      expect(a, equals(b));
      expect(a.hashCode, b.hashCode);
      expect(
        a,
        isNot(equals(const YosysSourceLocation(filePath: 'a.v', line: 3))),
      );
      expect(a.toString(), 'a.v:3:4');
      expect(
        const YosysSourceLocation(filePath: 'a.v', line: 3).toString(),
        'a.v:3',
      );
    });
  });
}
