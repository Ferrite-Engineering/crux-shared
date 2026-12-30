// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_app_info/crux_app_info.dart';
// appleBuildName is the rule's own half, unexported: no product calls it.
import 'package:crux_app_info/src/running_version.dart' show appleBuildName;
import 'package:test/test.dart';

// Expected values follow flutter_tools' `validatedBuildNameForPlatform` for
// macOS and iOS: non-digit, non-dot characters removed, empty segments
// dropped, padded to three segments.
void main() {
  group('appleBuildName mirrors flutter build on macOS', () {
    test('a pre-release loses its letters', () {
      expect(appleBuildName('2.0.0-beta.1'), '2.0.0.1');
      expect(appleBuildName('2.0.0-rc.2'), '2.0.0.2');
    });
    test('a release is unchanged', () {
      expect(appleBuildName('1.2.0'), '1.2.0');
    });
    test('short versions are padded to three segments', () {
      expect(appleBuildName('2'), '2.0.0');
    });
  });

  group('resolveRunningVersion', () {
    test('restores the pre-release macOS rewrote', () {
      expect(resolveRunningVersion('2.0.0.1', '2.0.0-beta.1'), '2.0.0-beta.1');
    });
    test('keeps a platform version that already matches', () {
      expect(
        resolveRunningVersion('2.0.0-beta.1', '2.0.0-beta.1'),
        '2.0.0-beta.1',
      );
      expect(resolveRunningVersion('1.2.0', '1.2.0'), '1.2.0');
    });
    test('passes any other platform version through', () {
      expect(resolveRunningVersion('1.2.3', '2.0.0-beta.1'), '1.2.3');
      expect(resolveRunningVersion('2.0.0.2', '2.0.0-beta.1'), '2.0.0.2');
    });
  });
}
