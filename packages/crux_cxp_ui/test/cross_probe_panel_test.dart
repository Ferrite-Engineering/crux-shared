// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

import 'package:crux_cxp/crux_cxp.dart';
import 'package:crux_cxp_ui/crux_cxp_ui.dart';
import 'package:crux_cxp_ui/src/demo_cross_probe_panel_controller.dart';
import 'package:crux_material/crux_material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';

// WCAG 2.1 relative luminance: each sRGB channel C (0..1) linearised as
// C / 12.92 when C <= 0.03928, else ((C + 0.055) / 1.055)^2.4, weighted
// 0.2126 R + 0.7152 G + 0.0722 B; contrast ratio (L1 + 0.05) / (L2 + 0.05),
// L1 the lighter. 7:1 is success criterion 1.4.6.
double _channel(double c) =>
    c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

double _luminance(Color c) =>
    0.2126 * _channel(c.r) + 0.7152 * _channel(c.g) + 0.0722 * _channel(c.b);

double _contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// The four products' seed colours.
const _productSeeds = <String, Color>{
  'WaveCrux': Color(0xFF4CAF50),
  'NetCrux': Color(0xFFD4A017),
  'LintCrux': Color(0xFF4DA3FF),
  'SimCrux': Color(0xFF5C6BC0),
};

/// Pumps the panel in a themed [MaterialApp], sized like a docked side-panel.
Future<void> pumpPanel(
  WidgetTester tester,
  DemoCrossProbePanelController controller, {
  ThemeData? theme,
  CrossProbeSendBadgeBuilder? sendBadgeBuilder,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: theme,
      home: Scaffold(
        body: SizedBox(
          width: 360,
          height: 700,
          child: CrossProbePanel(
            controller: controller,
            sendBadgeBuilder: sendBadgeBuilder,
          ),
        ),
      ),
    ),
  );
}

PeerIdentity peer(String product, String id) => PeerIdentity(
  peerId: id,
  productName: product,
  productVersion: '1.0.0',
);

/// A cross-probe event with a fixed timestamp, for concise test setup.
CrossProbeEvent ev(CrossProbeEventKind kind, String peerLabel) =>
    CrossProbeEvent(
      kind: kind,
      peerLabel: peerLabel,
      timestamp: DateTime(2026, 7, 25, 9),
    );

void main() {
  group('CrossProbePanel', () {
    testWidgets('renders connected peers', (tester) async {
      final controller = DemoCrossProbePanelController()
        ..addPeer(peer('NetCrux', 'netcrux-1'))
        ..addPeer(peer('SimCrux', 'simcrux-2'));
      addTearDown(controller.dispose);

      await pumpPanel(tester, controller);

      expect(find.text('NetCrux 1.0.0'), findsOneWidget);
      expect(find.text('SimCrux 1.0.0'), findsOneWidget);
      expect(find.text('No peers connected.'), findsNothing);
    });

    testWidgets('shows the no-peers placeholder when empty', (tester) async {
      final controller = DemoCrossProbePanelController();
      addTearDown(controller.dispose);

      await pumpPanel(tester, controller);

      expect(find.text('No peers connected.'), findsOneWidget);
    });

    testWidgets('renders every event kind, incl. selection-received and '
        'open-artifact', (tester) async {
      final controller = DemoCrossProbePanelController()
        ..addEvent(CrossProbeEvent.peerConnected(peerLabel: 'NetCrux'))
        ..addEvent(ev(CrossProbeEventKind.selectionSent, 'NetCrux'))
        ..addEvent(ev(CrossProbeEventKind.selectionReceived, 'SimCrux'))
        ..addEvent(ev(CrossProbeEventKind.highlightReceived, 'SimCrux'))
        ..addEvent(ev(CrossProbeEventKind.openArtifact, 'NetCrux'))
        ..addEvent(CrossProbeEvent.peerDisconnected(peerLabel: 'SimCrux'));
      addTearDown(controller.dispose);

      await pumpPanel(tester, controller);

      expect(find.text('Peer connected'), findsOneWidget);
      expect(find.text('Selection sent'), findsOneWidget);
      expect(find.text('Selection received'), findsOneWidget);
      expect(find.text('Highlight received'), findsOneWidget);
      expect(find.text('Open artifact'), findsOneWidget);
      expect(find.text('Peer disconnected'), findsOneWidget);
    });

    testWidgets('close chevron invokes onClose', (tester) async {
      final controller = DemoCrossProbePanelController();
      addTearDown(controller.dispose);

      await pumpPanel(tester, controller);
      await tester.tap(find.byKey(const Key('cross_probe_close')));

      expect(controller.onCloseCount, 1);
    });

    testWidgets('per-peer send invokes onSendTo with that peer', (
      tester,
    ) async {
      final target = peer('SimCrux', 'simcrux-2');
      final controller = DemoCrossProbePanelController()
        ..addPeer(peer('NetCrux', 'netcrux-1'))
        ..addPeer(target);
      addTearDown(controller.dispose);

      await pumpPanel(tester, controller);
      await tester.tap(
        find.byKey(const Key('cross_probe_send_simcrux-2')),
      );

      expect(controller.onSendToCount, 1);
      expect(controller.lastSentTo, target);
    });

    testWidgets('no send badge without a builder', (tester) async {
      final controller = DemoCrossProbePanelController()
        ..addPeer(peer('NetCrux', 'netcrux-1'));
      addTearDown(controller.dispose);

      await pumpPanel(tester, controller);

      expect(find.byKey(const Key('cross_probe_send_netcrux-1')), findsOne);
      expect(
        find.byKey(const Key('cross_probe_send_badge_netcrux-1')),
        findsNothing,
      );
    });

    testWidgets('the send badge renders beside the button and labels it, '
        'without gating it', (tester) async {
      final target = peer('SimCrux', 'simcrux-2');
      final controller = DemoCrossProbePanelController()
        ..addPeer(peer('NetCrux', 'netcrux-1'))
        ..addPeer(target);
      addTearDown(controller.dispose);

      await pumpPanel(
        tester,
        controller,
        // Per-peer: a builder returning null leaves that row bare.
        sendBadgeBuilder: (context, p) =>
            p.peerId == 'simcrux-2' ? const Text('PRO') : null,
      );

      final badge = find.byKey(const Key('cross_probe_send_badge_simcrux-2'));
      final send = find.byKey(const Key('cross_probe_send_simcrux-2'));
      expect(badge, findsOneWidget);
      expect(find.descendant(of: badge, matching: find.text('PRO')), findsOne);
      // Badge before the click: it sits to the button's leading side.
      expect(
        tester.getCenter(badge).dx,
        lessThan(tester.getCenter(send).dx),
      );
      expect(
        find.byKey(const Key('cross_probe_send_badge_netcrux-1')),
        findsNothing,
      );

      await tester.tap(send);
      expect(controller.onSendToCount, 1);
      expect(controller.lastSentTo, target);
    });

    testWidgets('a rejected send raises a toast (R8: never a silent no-op)', (
      tester,
    ) async {
      final controller = DemoCrossProbePanelController();
      addTearDown(controller.dispose);

      await pumpPanel(tester, controller);
      // The peer acked honored:false — the panel must surface the reason.
      controller.pushSendFailure(
        const CrossProbeSendFailure(
          peerLabel: 'NetCrux',
          reason: 'element not found in current design',
        ),
      );
      await tester.pump(); // post-frame callback schedules the snackbar
      await tester.pump(); // snackbar animates in

      expect(
        find.byKey(const Key('cross_probe_send_failure')),
        findsOneWidget,
      );
      expect(
        find.text('NetCrux: element not found in current design'),
        findsOneWidget,
      );
    });

    testWidgets('the send-failure toast honors a localized strings builder', (
      tester,
    ) async {
      final controller = DemoCrossProbePanelController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 360,
              height: 700,
              child: CrossProbePanel(
                controller: controller,
                strings: CrossProbePanelStrings(
                  sendRejected: (peer, reason) => 'REJECTED[$peer/$reason]',
                ),
              ),
            ),
          ),
        ),
      );
      controller.pushSendFailure(
        const CrossProbeSendFailure(peerLabel: 'SimCrux', reason: 'no config'),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('REJECTED[SimCrux/no config]'), findsOneWidget);
    });

    testWidgets('unreachable peers show a warning section', (tester) async {
      final controller = DemoCrossProbePanelController()
        ..addUnreachable(
          const CxpDialFailure(
            peerId: 'lintcrux-9',
            host: '127.0.0.1',
            port: 51999,
            error: 'refused',
            consecutiveFailures: 2,
            nextRetryAfterTicks: 1,
          ),
        );
      addTearDown(controller.dispose);

      await pumpPanel(tester, controller);

      expect(find.byKey(const Key('cross_probe_unreachable')), findsOneWidget);
      expect(find.text('Unreachable peers'), findsOneWidget);
      expect(find.text('lintcrux-9'), findsOneWidget);
      expect(find.text('127.0.0.1:51999'), findsOneWidget);
    });

    testWidgets('no unreachable section when there are none', (tester) async {
      final controller = DemoCrossProbePanelController();
      addTearDown(controller.dispose);

      await pumpPanel(tester, controller);

      expect(find.byKey(const Key('cross_probe_unreachable')), findsNothing);
    });

    testWidgets('Clear events invokes onClearEvents', (tester) async {
      final controller = DemoCrossProbePanelController()
        ..addEvent(CrossProbeEvent.peerConnected(peerLabel: 'NetCrux'));
      addTearDown(controller.dispose);

      await pumpPanel(tester, controller);
      expect(find.byKey(const Key('cross_probe_clear_events')), findsOneWidget);

      await tester.tap(find.byKey(const Key('cross_probe_clear_events')));
      await tester.pump();

      expect(controller.onClearEventsCount, 1);
      // The demo controller empties its buffer, so the button disappears.
      expect(find.byKey(const Key('cross_probe_clear_events')), findsNothing);
      expect(find.text('No recent events yet.'), findsOneWidget);
    });

    testWidgets('offline banner shows only when server is not running', (
      tester,
    ) async {
      final controller = DemoCrossProbePanelController();
      addTearDown(controller.dispose);

      await pumpPanel(tester, controller);
      expect(
        find.byKey(const Key('cross_probe_offline_banner')),
        findsNothing,
      );

      controller.running = false;
      await tester.pump();
      expect(
        find.byKey(const Key('cross_probe_offline_banner')),
        findsOneWidget,
      );
    });

    // The offline banner is the opaque error container under its matched
    // text. A high-contrast scheme (the maximum-contrast seed scheme the
    // products use) turns the container the other way, so text in any other
    // colour would fall to about 2:1 there; this pins the matched pair, at
    // least 7:1 and at least what the standard scheme gives.
    for (final MapEntry(key: product, value: seed) in _productSeeds.entries) {
      for (final brightness in Brightness.values) {
        testWidgets('under high contrast the offline banner reads '
            '($product, ${brightness.name})', (tester) async {
          final controller = DemoCrossProbePanelController()..running = false;
          addTearDown(controller.dispose);
          Future<double> measure({required double contrastLevel}) async {
            final scheme = ColorScheme.fromSeed(
              seedColor: seed,
              brightness: brightness,
              contrastLevel: contrastLevel,
            );
            await pumpPanel(
              tester,
              controller,
              theme: ThemeData(colorScheme: scheme),
            );
            // A theme change animates; measure the settled scheme.
            await tester.pumpAndSettle();
            final banner = find.byKey(const Key('cross_probe_offline_banner'));
            final fill = tester.widget<Container>(banner).color!;
            expect(fill, scheme.errorContainer);
            final text = tester
                .renderObject<RenderParagraph>(
                  find.descendant(of: banner, matching: find.byType(RichText)),
                )
                .text
                .style!
                .color!;
            return _contrast(text, fill);
          }

          final standard = await measure(contrastLevel: 0);
          final high = await measure(contrastLevel: 1);
          expect(high, greaterThanOrEqualTo(7));
          expect(high, greaterThanOrEqualTo(standard));
        });
      }
    }

    testWidgets('reacts to peers pushed after first build', (tester) async {
      final controller = DemoCrossProbePanelController();
      addTearDown(controller.dispose);

      await pumpPanel(tester, controller);
      expect(find.text('NetCrux 1.0.0'), findsNothing);

      controller.addPeer(peer('NetCrux', 'netcrux-1'));
      await tester.pump();
      expect(find.text('NetCrux 1.0.0'), findsOneWidget);
    });

    testWidgets('renders in both light and dark themes', (tester) async {
      for (final theme in [ThemeData.light(), ThemeData.dark()]) {
        final controller = DemoCrossProbePanelController.populated();
        await pumpPanel(tester, controller, theme: theme);
        expect(find.text('Cross-Probe'), findsOneWidget);
        expect(find.text('Selection received'), findsOneWidget);
        expect(tester.takeException(), isNull);
        controller.dispose();
      }
    });
  });
}
