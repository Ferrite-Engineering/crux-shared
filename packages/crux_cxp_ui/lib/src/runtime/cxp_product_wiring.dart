// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_cxp_ui/src/runtime/cxp_providers.dart';
import 'package:crux_cxp_ui/src/runtime/cxp_runtime.dart';
import 'package:crux_cxp_ui/src/send/cross_probe_dispatcher.dart';
import 'package:crux_window_chrome/crux_window_chrome.dart'
    show windowForegroundHandoff;

/// The directed cross-probe's foreground hand-off over `crux_window_chrome`'s
/// `windowForegroundHandoff`, which each product's runner answers on the
/// `crux_window_chrome/foreground` channel.
///
/// The global is read at each call, not captured, so a test that swaps
/// `windowForegroundHandoff` reaches it.
const CruxCxpForegroundHandoff kCruxCxpWindowForegroundHandoff =
    CruxCxpForegroundHandoff(
      yieldTo: _yieldForegroundTo,
      take: _takeForeground,
    );

Future<String?> _yieldForegroundTo(int processId) =>
    windowForegroundHandoff.yieldForegroundTo(processId);

Future<bool> _takeForeground(String activationToken) =>
    windowForegroundHandoff.takeForeground(activationToken);

/// What every product gives [cruxCxpForegroundHandoffProvider]:
/// [kCruxCxpWindowForegroundHandoff] on a desktop ([cruxCxpDesktopHost]),
/// null in a browser and on a phone, where nothing is handed over and the
/// bring-forward switch stays hidden.
///
/// ```dart
/// cruxCxpForegroundHandoffProvider.overrideWith(
///   (ref) => cruxCxpDesktopForegroundHandoff(),
/// ),
/// ```
CruxCxpForegroundHandoff? cruxCxpDesktopForegroundHandoff() =>
    cruxCxpDesktopHost() ? kCruxCxpWindowForegroundHandoff : null;

/// The telemetry event of an outbound cross-probe: one funnel step per send
/// that left this process.
const String kCruxCxpCrossProbeEvent = 'cxp.crossprobe';

/// The properties of the [kCruxCxpCrossProbeEvent] a send of [kind] records,
/// or null when the send never reached a peer and is not a funnel step: the
/// gate refused, nothing was selected, the server is off, no peer runs.
///
/// `honored` is true only when the peer showed it.
Map<String, Object?>? cruxCxpCrossProbeTelemetry(CrossProbeOutcomeKind kind) {
  switch (kind) {
    case CrossProbeOutcomeKind.denied:
    case CrossProbeOutcomeKind.nothingSelected:
    case CrossProbeOutcomeKind.serverOff:
    case CrossProbeOutcomeKind.noPeers:
      return null;
    case CrossProbeOutcomeKind.sent:
    case CrossProbeOutcomeKind.refused:
    case CrossProbeOutcomeKind.noResponse:
    case CrossProbeOutcomeKind.peerGone:
    case CrossProbeOutcomeKind.notShowable:
      return <String, Object?>{
        'direction': 'outbound',
        'honored': kind == CrossProbeOutcomeKind.sent,
      };
  }
}

/// The send observer every product gives [crossProbeSendObserverProvider]:
/// the one place the outbound [kCruxCxpCrossProbeEvent] is recorded, for every
/// send from every surface, through [record] (the product's telemetry
/// service). A send that never left records nothing.
///
/// ```dart
/// crossProbeSendObserverProvider.overrideWith(
///   (ref) => cruxCxpCrossProbeSendObserver(
///     (name, properties) => ref
///         .read(telemetryServiceProvider)
///         .record(TelemetryEvent(name, properties: properties)),
///   ),
/// ),
/// ```
void Function(CrossProbeSendRecord sent) cruxCxpCrossProbeSendObserver(
  void Function(String name, Map<String, Object?> properties) record,
) => (sent) {
  final properties = cruxCxpCrossProbeTelemetry(sent.outcome.kind);
  if (properties == null) return;
  record(kCruxCxpCrossProbeEvent, properties);
};
