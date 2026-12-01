// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:crux_guards/crux_guards.dart';
import 'package:test/test.dart';

// The planted copies below are assembled at run time from pieces, the way the
// guard assembles its patterns, so this file can sit in a tree the guard scans
// with no allow-list. The constants themselves come from the algorithms'
// specifications, not from the guard: RFC 8439 §2.3 (ChaCha20's four
// constant words, the "expand" text read little-endian), FIPS 197 §5.1.1 and
// §5.3.2 (the AES S-box and inverse S-box), RFC 8439 §2.5 (Poly1305's clamp
// of r).
String _join(List<String> pieces) => pieces.join();

final String _chachaWord = _join(['0x6170', '7865']);
final String _chachaText = _join(['expa', 'nd 32-by', 'te k']);
final String _salsaText = _join(['expa', 'nd 16-by', 'te k']);
final String _sBoxHex = _join([
  '0x63, 0x7c, 0x77, 0x7b, ',
  '0xf2, 0x6b, 0x6f, 0xc5',
]);
final String _sBoxDecimal = _join([
  '99, 124, 119, 123, ',
  '242, 107, 111, 197',
]);
final String _sBoxString = _join(['637c777b', 'f26b6fc5']);
final String _inverseHex = _join([
  '0x52, 0x09, 0x6a, 0xd5, ',
  '0x30, 0x36, 0xa5, 0x38',
]);
final String _tTable = _join(['0xc663', '63a5']);
final String _clamp = _join(['0ffffffc0ffffffc', '0ffffffc0fffffff']);

/// [hex] in upper-case digits, broken over two lines as C tables are.
String _upperSplit(String hex) =>
    hex.toUpperCase().replaceAll('0X', '0x').replaceAll(', 0xF2', ',\n  0xF2');

CruxGuardResult _scan(String path, String source) => cruxAuditCipherSignatures(
  sources: [CruxGuardSource(path: path, source: source)],
);

void main() {
  group('a planted cipher is found', () {
    final planted = <String, (String, String)>{
      'ChaCha20 in Dart (the shape of a hand-written RFC 8439 block)': (
        'lib/src/chacha.dart',
        'const List<int> _sigma = [\n'
            '  $_chachaWord, 0x3320646e, 0x79622d32, 0x6b206574,\n'
            '];\n',
      ),
      'ChaCha20 constant word in C, upper case with a suffix': (
        'native/chacha.c',
        'static const uint32_t s0 = ${_chachaWord.toUpperCase()}U;\n',
      ),
      'ChaCha20 constant as text': (
        'lib/src/chacha.dart',
        "final sigma = utf8.encode('$_chachaText');\n",
      ),
      'Salsa20 16-byte constant as text': (
        'lib/src/salsa.js',
        'const tau = "$_salsaText";\n',
      ),
      'AES S-box, hex, split over lines, upper case': (
        'native/aes.c',
        'static const uint8_t sbox[256] = {\n'
            '  ${_upperSplit(_sBoxHex)},\n'
            '};\n',
      ),
      'AES S-box, decimal': (
        'lib/src/aes.dart',
        'const sbox = <int>[$_sBoxDecimal, 48];\n',
      ),
      'AES S-box, one hex string': (
        'src/aes.rs',
        'const SBOX: &str = "$_sBoxString";\n',
      ),
      'AES inverse S-box': (
        'Sources/Aes.swift',
        'let inv: [UInt8] = [$_inverseHex]\n',
      ),
      'AES T-table': (
        'native/aes_tables.h',
        'static const u32 Te0[256] = { $_tTable, };\n',
      ),
      'Poly1305 clamp': (
        'lib/src/poly1305.dart',
        "final clamp = BigInt.parse('$_clamp', radix: 16);\n",
      ),
    };

    for (final MapEntry(key: name, value: (path, source)) in planted.entries) {
      test(name, () {
        final result = _scan(path, source);
        expect(result.isClean, isFalse, reason: 'missed: $source');
        expect(result.findings.first.path, path);
        expect(result.findings.first.line, greaterThan(0));
        expect(result.matchesSeen, result.findings.length);
      });
    }

    test('the finding names the line', () {
      final result = _scan(
        'a.dart',
        'line one\nline two\nfinal s = $_chachaWord;\n',
      );
      expect(result.findings.single.line, 3);
      expect(result.findings.single.toString(), startsWith('a.dart:3: '));
    });
  });

  group('what is not a cipher passes', () {
    final clean = <String, String>{
      // FIPS 180-4 §4.2.2, SHA-256's first round constants: a hash.
      'SHA-256 round constants':
          'const k = [0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5];\n',
      'a hash through package:crypto':
          "import 'package:crypto/crypto.dart';\n"
          'final digest = sha256.convert(bytes);\n',
      'Ed25519 verification arithmetic':
          'final p = BigInt.two.pow(255) - BigInt.from(19);\n',
      'a longer hex word that only starts the same':
          'const mask = ${_chachaWord}ff;\n',
      'the same bytes, not in order': 'const t = [0x7c, 0x63, 0x77, 0x7b];\n',
      'a decimal list that only contains the numbers':
          'const t = [199, 124, 119, 123, 242, 107, 111, 197];\n',
    };
    for (final MapEntry(key: name, value: source) in clean.entries) {
      test(name, () {
        final result = _scan('lib/a.dart', source);
        expect(result.isClean, isTrue, reason: result.describe());
        expect(result.filesScanned, 1);
      });
    }
  });

  test('the guard and this test do not trip it', () {
    // Every pattern and every planted copy is assembled at run time, so none
    // appears whole in the text that spells it. A literal one in either file
    // would fail the first tree scan that includes this package.
    final result = cruxAuditCipherSignatures(
      sources: [
        for (final path in [
          'lib/src/cipher_signature_guard.dart',
          'test/cipher_signature_guard_test.dart',
        ])
          CruxGuardSource(path: path, source: File(path).readAsStringSync()),
      ],
    );
    expect(result.isClean, isTrue, reason: result.describe());
    expect(result.filesScanned, 2);
  });
}
