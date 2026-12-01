// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_guards/src/guard_types.dart';
import 'package:meta/meta.dart';

/// One fingerprint of a hand-written cipher: a constant every implementation
/// of the algorithm has to spell out.
@immutable
final class CruxCipherSignature {
  /// Creates a signature.
  const CruxCipherSignature(this.name, this.pattern);

  /// What the constant is, for the finding.
  final String name;

  /// The constant, in the forms source code writes it.
  final RegExp pattern;
}

// Every pattern is assembled at run time from pieces, so this file, which
// spells the patterns, contains none of the constants it looks for, and the
// guard scans every tree it is given with no allow-list, this package
// included.
const String _listSeparator = r'\s*,\s*';

// After a 32-bit word: not another hex digit (a C `U` or `UL` suffix, a
// comma, a bracket all end it).
const String _notHex = '(?![0-9a-f])';

RegExp _pieces(List<String> pieces) =>
    RegExp(pieces.join(), caseSensitive: false);

RegExp _hexBytes(List<String> bytes) => RegExp(
  bytes.map((b) => '0x$b').join(_listSeparator),
  caseSensitive: false,
);

RegExp _decimalBytes(List<String> bytes) => RegExp(
  [
    r'\b',
    bytes.map((b) => '${int.parse(b, radix: 16)}').join(_listSeparator),
    r'\b',
  ].join(),
);

// The first eight bytes of each table, written once as hex text: as integers
// in any base they would be the very list the guard looks for.
const List<String> _sBox = ['63', '7c', '77', '7b', 'f2', '6b', '6f', 'c5'];
const List<String> _inverseSBox = [
  '52',
  '09',
  '6a',
  'd5',
  '30',
  '36',
  'a5',
  '38',
];

/// The constants [cruxAuditCipherSignatures] looks for.
///
/// - **ChaCha20 and Salsa20**: the first word of their four-word "expand"
///   constant as a 32-bit hex literal, and the constant as text (the 32-byte
///   and 16-byte key forms).
/// - **AES**: the first eight bytes of the S-box and of the inverse S-box, as
///   hex or decimal lists or as one hex string, and the first entry of the
///   T-table a table-driven AES carries.
/// - **Poly1305**: the clamp mask of `r`, as one 128-bit hex string.
///
/// Hashes (SHA-2, HMAC, HKDF's hash) and signature verification have none of
/// these, which is why they are not encryption and stay allowed.
final List<CruxCipherSignature> kCruxCipherSignatures = <CruxCipherSignature>[
  CruxCipherSignature(
    'ChaCha20/Salsa20 constant word',
    _pieces(const ['0x6170', '7865', _notHex]),
  ),
  CruxCipherSignature(
    'ChaCha20/Salsa20 constant text',
    _pieces(const ['expa', 'nd', r'\s', '(?:16|32)-by', 'te', r'\s', 'k']),
  ),
  CruxCipherSignature('AES S-box', _hexBytes(_sBox)),
  CruxCipherSignature('AES S-box', _decimalBytes(_sBox)),
  CruxCipherSignature('AES S-box', _pieces(_sBox)),
  CruxCipherSignature('AES inverse S-box', _hexBytes(_inverseSBox)),
  CruxCipherSignature('AES inverse S-box', _decimalBytes(_inverseSBox)),
  CruxCipherSignature('AES inverse S-box', _pieces(_inverseSBox)),
  CruxCipherSignature(
    'AES T-table',
    _pieces(const ['0xc663', '63a5', _notHex]),
  ),
  CruxCipherSignature(
    'Poly1305 clamp mask',
    _pieces(const ['0ffffffc', '0ffffffc', '0ffffffc', '0fffffff']),
  ),
];

/// No source implements a cipher by hand.
///
/// The package-name guards (`no_bundled_encryption_test.dart` in crux-shared
/// and each open core) read `pubspec.lock`, so they see a cipher only when it
/// arrives as a package with a known name. A cipher written out in the tree,
/// or vendored under another name, passes them. This looks at the text
/// instead, for constants no implementation of ChaCha20, Salsa20, AES or
/// Poly1305 can avoid ([kCruxCipherSignatures]), in any language: Dart, C,
/// C++, Rust, Swift, JavaScript.
///
/// Unlike the syntax-tree guards, comments and strings match too: the
/// ChaCha20 constant is a string, and a constant pasted into a comment is
/// worth a look. There are no exemptions. If a cipher genuinely belongs in
/// the tree, the export-control position is what changes first.
CruxGuardResult cruxAuditCipherSignatures({
  required Iterable<CruxGuardSource> sources,
}) {
  final findings = <CruxGuardFinding>[];
  var files = 0;
  var seen = 0;
  for (final file in sources) {
    files++;
    for (final signature in kCruxCipherSignatures) {
      for (final match in signature.pattern.allMatches(file.source)) {
        seen++;
        findings.add(
          CruxGuardFinding(
            path: file.path,
            line: lineOf(file.source, match.start),
            detail:
                'carries the ${signature.name}, which only an implementation '
                'of that cipher needs. A cipher in this tree changes the '
                "suite's export-control position (the App Store encryption "
                'declaration, and a notification owed when encryption source '
                'is published). Remove it, or settle the export-control '
                'record first.',
          ),
        );
      }
    }
  }
  return CruxGuardResult(
    findings: findings,
    filesScanned: files,
    matchesSeen: seen,
  );
}
