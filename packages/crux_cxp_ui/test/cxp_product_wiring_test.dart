// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_cxp/crux_cxp.dart';
import 'package:crux_cxp_ui/crux_cxp_ui.dart';
import 'package:crux_window_chrome/crux_window_chrome.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

/// Records the hand-off calls and answers fixed values.
class _FakeHandoff implements WindowForegroundHandoff {
  final List<Object> calls = <Object>[];

  @override
  Future<String?> yieldForegroundTo(int processId) async {
    calls.add(processId);
    return 'token-$processId';
  }

  @override
  Future<bool> takeForeground(String activationToken) async {
    calls.add(activationToken);
    return true;
  }
}

const PeerIdentity _peer = PeerIdentity(
  peerId: 'wavecrux-100-1',
  productName: 'wavecrux',
  productVersion: '2.0.0',
);

CrossProbeSendRecord _record(CrossProbeOutcomeKind kind) => (
  peer: _peer,
  element: null,
  outcome: CrossProbeOutcome(kind, target: 'WaveCrux'),
);

void main() {
  group('foreground hand-off', () {
    tearDown(() {
      windowForegroundHandoff = const MethodChannelWindowForegroundHandoff();
      debugDefaultTargetPlatformOverride = null;
    });

    test(
      'reads windowForegroundHandoff at each call, so a swap reaches it',
      () async {
        final fake = _FakeHandoff();
        windowForegroundHandoff = fake;
        expect(await kCruxCxpWindowForegroundHandoff.yieldTo(42), 'token-42');
        expect(await kCruxCxpWindowForegroundHandoff.take('t'), isTrue);
        expect(fake.calls, <Object>[42, 't']);

        windowForegroundHandoff = const NoopWindowForegroundHandoff();
        expect(await kCruxCxpWindowForegroundHandoff.yieldTo(42), isNull);
        expect(await kCruxCxpWindowForegroundHandoff.take('t'), isFalse);
        expect(fake.calls, hasLength(2), reason: 'the old backend is not kept');
      },
    );

    test('wired on the three desktops, null on a phone', () {
      for (final desktop in [
        TargetPlatform.macOS,
        TargetPlatform.windows,
        TargetPlatform.linux,
      ]) {
        debugDefaultTargetPlatformOverride = desktop;
        expect(
          cruxCxpDesktopForegroundHandoff(),
          same(kCruxCxpWindowForegroundHandoff),
          reason: '$desktop',
        );
      }
      for (final phone in [TargetPlatform.iOS, TargetPlatform.android]) {
        debugDefaultTargetPlatformOverride = phone;
        expect(cruxCxpDesktopForegroundHandoff(), isNull, reason: '$phone');
      }
    });
  });

  group('send observer', () {
    // The funnel the four products recorded by hand before this was shared
    // (each product's CXP overrides, 2.0): a send that never left records
    // nothing; one that left records outbound, honored only when shown.
    const expected = <CrossProbeOutcomeKind, Map<String, Object?>?>{
      CrossProbeOutcomeKind.sent: {'direction': 'outbound', 'honored': true},
      CrossProbeOutcomeKind.refused: {
        'direction': 'outbound',
        'honored': false,
      },
      CrossProbeOutcomeKind.noResponse: {
        'direction': 'outbound',
        'honored': false,
      },
      CrossProbeOutcomeKind.peerGone: {
        'direction': 'outbound',
        'honored': false,
      },
      CrossProbeOutcomeKind.notShowable: {
        'direction': 'outbound',
        'honored': false,
      },
      CrossProbeOutcomeKind.serverOff: null,
      CrossProbeOutcomeKind.nothingSelected: null,
      CrossProbeOutcomeKind.noPeers: null,
      CrossProbeOutcomeKind.denied: null,
    };

    test('the table covers every outcome', () {
      expect(expected.keys.toSet(), CrossProbeOutcomeKind.values.toSet());
    });

    for (final MapEntry(key: kind, value: properties) in expected.entries) {
      test('${kind.name}: ${properties == null ? 'nothing' : 'recorded'}', () {
        expect(cruxCxpCrossProbeTelemetry(kind), properties);
        final names = <String>[];
        final sent = <Map<String, Object?>>[];
        cruxCxpCrossProbeSendObserver((name, props) {
          names.add(name);
          sent.add(props);
        })(_record(kind));
        if (properties == null) {
          expect(names, isEmpty);
        } else {
          expect(names, <String>['cxp.crossprobe']);
          expect(sent.single, properties);
        }
      });
    }
  });
}
