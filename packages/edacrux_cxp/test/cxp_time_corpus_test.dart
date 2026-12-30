// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:edacrux_cxp/edacrux_cxp.dart';
import 'package:test/test.dart';

/// CXP §9.3.3 (the `time` field) over the shared time-grammar corpus,
/// `test/fixtures/cxp-time/corpus.json`.
///
/// The same corpus is read by WaveCrux's link parser (through its
/// `crux-shared` submodule) and by the VS Code WaveCrux extension's link
/// parser, so the three implementations of one grammar are held to one set of
/// cases. Its expected values are derived by hand from the specification,
/// never from any implementation; a case [CxpTime] fails is a bug here.
void main() {
  final corpus =
      jsonDecode(
            File('test/fixtures/cxp-time/corpus.json').readAsStringSync(),
          )
          as Map<String, Object?>;
  final unitExponents = (corpus['unitExponents']! as Map<String, Object?>)
      .cast<String, int>();
  final accepted = (corpus['accepted']! as List<Object?>)
      .cast<Map<String, Object?>>();
  final rejected = (corpus['rejected']! as List<Object?>)
      .cast<Map<String, Object?>>();
  final rejectedJson = (corpus['rejectedJson']! as List<Object?>)
      .cast<Map<String, Object?>>();
  final sameInstant = (corpus['sameInstant']! as List<Object?>)
      .map((g) => (g! as List<Object?>).cast<String>())
      .toList();

  test('the corpus is the shape this test reads', () {
    expect(corpus['maxLength'], kCxpTimeMaxLength);
    expect(
      unitExponents.keys,
      unorderedEquals(['s', 'ms', 'us', 'ns', 'ps', 'fs']),
    );
    expect(accepted.length, greaterThanOrEqualTo(30));
    expect(rejected.length, greaterThanOrEqualTo(90));
    expect(rejectedJson, isNotEmpty);
    // `value` is written canonically, so a reader can check it by eye.
    final canonical = RegExp(r'^(0|[1-9][0-9]*)(\.[0-9]*[1-9])?$');
    for (final c in accepted) {
      expect(c['value'], matches(canonical), reason: '${c['input']}');
      final unit = c['unit']! as String;
      expect(
        unit == 'ticks' || unitExponents.containsKey(unit),
        isTrue,
        reason: '${c['input']}',
      );
      if (unit == 'ticks') {
        expect(c['value'], isNot(contains('.')), reason: '${c['input']}');
      }
    }
    for (final c in rejected) {
      expect(c['reason'], isA<String>(), reason: '${c['input']}');
    }
  });

  group('accepted', () {
    for (final c in accepted) {
      final input = c['input']! as String;
      final value = c['value']! as String;
      final unit = c['unit']! as String;
      test('${jsonEncode(input)} is $value $unit', () {
        final time = CxpTime.tryParse(input);
        expect(time, isNotNull);
        expect(CxpTime.parse(input), time);
        expect(CxpTime.fromJson(input), time);
        if (unit == 'ticks') {
          expect(time!.isTicks, isTrue);
          expect(time.mantissa, BigInt.parse(value));
        } else {
          expect(time!.isTicks, isFalse);
          expect(
            _normalise(time.mantissa, time.exponent),
            _decimal(value, unitExponents[unit]!),
          );
        }
      });
    }
  });

  group('rejected', () {
    for (final c in rejected) {
      final input = c['input']! as String;
      test('${jsonEncode(input)} (${c['reason']})', () {
        expect(CxpTime.tryParse(input), isNull);
        expect(() => CxpTime.parse(input), throwsFormatException);
        expect(() => CxpTime.fromJson(input), throwsFormatException);
      });
    }
  });

  group('rejected as a JSON value of the field', () {
    for (final c in rejectedJson) {
      final json = c['json'];
      test('${jsonEncode(json)} (${c['reason']})', () {
        expect(() => CxpTime.fromJson(json), throwsFormatException);
      });
    }
    test('JSON null is an absent field', () {
      expect(CxpTime.fromJson(null), isNull);
    });
  });

  group('the same instant', () {
    for (final group in sameInstant) {
      test(group.map(jsonEncode).join(' = '), () {
        final first = CxpTime.parse(group.first);
        for (final input in group.skip(1)) {
          expect(CxpTime.parse(input), first, reason: input);
        }
      });
    }
  });
}

/// [mantissa] × 10^[exponent], with trailing zeros moved into the exponent and
/// zero written (0, 0), so two spellings of one instant compare equal.
(BigInt, int) _normalise(BigInt mantissa, int exponent) {
  if (mantissa == BigInt.zero) return (BigInt.zero, 0);
  final ten = BigInt.from(10);
  var m = mantissa;
  var e = exponent;
  while (m % ten == BigInt.zero) {
    m ~/= ten;
    e++;
  }
  return (m, e);
}

/// The decimal [value] in a unit of 10^[unitExponent] seconds, as a
/// normalised mantissa and exponent in seconds.
(BigInt, int) _decimal(String value, int unitExponent) {
  final point = value.indexOf('.');
  final fraction = point == -1 ? '' : value.substring(point + 1);
  final digits = point == -1 ? value : value.replaceFirst('.', '');
  return _normalise(BigInt.parse(digits), unitExponent - fraction.length);
}
