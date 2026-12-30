// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_about_dialog/crux_about_dialog.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // crux-shared#102: the banner showed an empty box wherever the logo path
  // did not resolve in the running app's bundle. The logo now ships in this
  // package; this proves the exported key reaches it.
  test('kCruxFerriteSquareLogoAsset loads from the asset bundle', () async {
    final data = await rootBundle.load(kCruxFerriteSquareLogoAsset);
    // A PNG, not an empty or placeholder file: the eight-byte PNG signature
    // (ISO/IEC 15948, section 5.2).
    expect(
      data.buffer.asUint8List(data.offsetInBytes, 8),
      const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A],
    );
  });

  test('the key is package-qualified, so an overlay app resolves it', () {
    expect(
      kCruxFerriteSquareLogoAsset,
      startsWith('packages/crux_about_dialog/'),
    );
  });
}
