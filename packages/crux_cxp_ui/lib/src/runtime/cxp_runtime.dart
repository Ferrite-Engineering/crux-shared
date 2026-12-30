// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:convert' show jsonEncode;
import 'dart:io' show pid;

import 'package:crux_cxp/crux_cxp.dart';
import 'package:crux_cxp_ui/src/cross_probe_event.dart';
import 'package:crux_cxp_ui/src/runtime/cxp_product_binding.dart';
import 'package:meta/meta.dart';

/// How long a directed send waits for the peer's acknowledgement.
const Duration kCruxCxpAckTimeout = Duration(seconds: 5);

/// The longest `request_signal_values_ack` payload this runtime sends, in
/// UTF-16 code units of its JSON: the 1 MiB frame bound CXP §4.2
/// recommends, which the reference server and client apply, less 8 KiB for
/// the envelope around it (CXP §9.13.3).
const int kCruxCxpMaxSignalValuesPayload = 1024 * 1024 - 8 * 1024;

/// The outcome of a directed `request_highlight`.
typedef CruxCxpHighlightDelivery = ({bool delivered, RequestHighlightAck? ack});

/// The outcome of a directed `request_signal_values`
/// ([CruxCxpRuntime.requestSignalValues]):
///
/// * `delivered` is false when the request was not sent: the peer was not
///   reachable, the call was superseded, or the peer refused the kind
///   earlier on this connection (`error` then says how).
/// * `ack` is the acknowledgement whose `in_reply_to` names this request,
///   or null when none came back in time, or an `error_response` came
///   instead.
/// * `error` is the `error_response` code the peer answered this request
///   with (`unknown_kind` from a peer that predates the kind), or the code
///   it refused the kind with earlier on this connection.
/// * `superseded` is true when a newer call to the same peer replaced this
///   one before it was sent; nothing was sent for it.
typedef CruxCxpSignalValuesDelivery = ({
  bool delivered,
  RequestSignalValuesAck? ack,
  String? error,
  bool superseded,
});

const CruxCxpSignalValuesDelivery _signalValuesNotSent = (
  delivered: false,
  ack: null,
  error: null,
  superseded: false,
);

const CruxCxpSignalValuesDelivery _signalValuesSuperseded = (
  delivered: false,
  ack: null,
  error: null,
  superseded: true,
);

/// A `request_signal_values` call waiting for the one in flight to the same
/// peer to finish.
class _WaitingSignalValues {
  _WaitingSignalValues(this.request, this.timeout);

  final RequestSignalValues request;
  final Duration timeout;
  final Completer<CruxCxpSignalValuesDelivery> done =
      Completer<CruxCxpSignalValuesDelivery>();
}

/// One peer's `request_signal_values` calls: at most one in flight and at
/// most one waiting (CXP §9.13).
class _SignalValuesQueue {
  bool busy = false;
  _WaitingSignalValues? waiting;
}

/// Whether [message] is continuous traffic that stays out of the event log:
/// cursor moves (up to ten a second while the user drags) and the value
/// requests that follow them. A row each would bury every other event.
bool _isContinuous(CxpMessage message) =>
    message is NotifyCursor ||
    message is RequestSignalValues ||
    message is RequestSignalValuesAck;

/// The platform half of a directed cross-probe's foreground hand-off, as a
/// product wires it (from `crux_window_chrome`'s `windowForegroundHandoff`).
///
/// [yieldTo] runs in the sending app, the active one, at the user's click:
/// it lets the target's process come forward and answers the activation
/// token to send it (empty when the platform needs none), or null when no
/// hand-off could be made. [take] runs in the target when the request
/// arrives: it brings the window forward with that token and answers
/// whether it did.
@immutable
class CruxCxpForegroundHandoff {
  /// Creates a hand-off from its two platform calls.
  const CruxCxpForegroundHandoff({required this.yieldTo, required this.take});

  /// The sender's half: let process `processId` come forward.
  final Future<String?> Function(int processId) yieldTo;

  /// The target's half: bring this window forward with `activationToken`.
  final Future<bool> Function(String activationToken) take;
}

/// The activation token a received [message] hands over, or null when it
/// hands nothing over.
///
/// The receiver's half of the directed-versus-broadcast rule: only a
/// `request_highlight` (directed at one peer by definition, CXP §9.4) that
/// carries the `crux.bring_forward` key (CXP §9.3.1) as a string hands the
/// foreground over. A `notify_selection` (the broadcast kind) never does,
/// whatever its metadata says, and neither does any other kind.
String? cruxCxpBringForwardToken(CxpMessage message) {
  if (message is! RequestHighlight) return null;
  final value = message.metadata[cxpBringForwardMetadataKey];
  return value is String ? value : null;
}

/// [request] without the `crux.bring_forward` key; [request] itself when it
/// has none.
RequestHighlight cruxCxpWithoutBringForward(RequestHighlight request) {
  if (!request.metadata.containsKey(cxpBringForwardMetadataKey)) {
    return request;
  }
  return _withMetadata(request, <String, Object?>{
    for (final entry in request.metadata.entries)
      if (entry.key != cxpBringForwardMetadataKey) entry.key: entry.value,
  });
}

/// [request] carrying [activationToken] under the `crux.bring_forward` key.
RequestHighlight cruxCxpWithBringForward(
  RequestHighlight request,
  String activationToken,
) => _withMetadata(request, <String, Object?>{
  ...request.metadata,
  cxpBringForwardMetadataKey: activationToken,
});

RequestHighlight _withMetadata(
  RequestHighlight request,
  Map<String, Object?> metadata,
) => RequestHighlight(
  element: request.element,
  coordinate: request.coordinate,
  time: request.time,
  metadata: Map<String, Object?>.unmodifiable(metadata),
);

/// One product's running CXP presence: the server, its discovery manifest,
/// the discovery watcher and the connector that dials every peer.
///
/// The shared form of the four products' own server wrappers. It owns the
/// whole lifecycle, routes what peers send to the product's
/// [CruxCxpRequestHandler] and acknowledges it, and reports everything that
/// happens as [CrossProbeEvent]s and peer snapshots for the panel, the
/// toolbar badge and the cross-probe menus.
///
/// Start and stop are safe to interleave: a [stop] that lands while [start]
/// is still binding unwinds the start rather than leaving a listener and a
/// dialling connector nothing will close. Neither throws: a bind failure or
/// an unwritable manifest directory leaves the runtime not available, with
/// [unavailableReason] saying why.
///
/// When [port] is taken (a second window of the same product holds it), the
/// server binds a port the operating system assigns instead and the manifest
/// names that port, so the window is still a peer; [takenPort] says so.
class CruxCxpRuntime {
  /// Creates a runtime for [binding]. Nothing runs until [start].
  ///
  /// `handler` is called at each request, so a product can swap the handler a
  /// provider gives without restarting the server. The factories exist for
  /// tests; a runtime given `serverFactory` does not fall back to an
  /// assigned port when the server it builds cannot bind.
  ///
  /// `foregroundHandoff` and `bringForwardEnabled` are read at each send and
  /// each arrival, like `handler`; with no hand-off, or the setting off, a
  /// directed send hands nothing over and an arrival asks for attention.
  CruxCxpRuntime({
    required this.binding,
    required this.productVersion,
    required this.manifestDirectory,
    required this.port,
    required this._handler,
    this._onAttention,
    this._attentionEnabled,
    this._foregroundHandoff,
    this._bringForwardEnabled,
    this._serverFactory,
    CxpManifestWriter Function(String directory)? manifestWriterFactory,
    CxpDiscovery Function(String directory, String selfPeerId)?
    discoveryFactory,
    int? processId,
    DateTime Function()? clock,
  }) : _manifestWriterFactory =
           manifestWriterFactory ??
           ((dir) => CxpManifestWriter(manifestDirectory: dir)),
       _discoveryFactory =
           discoveryFactory ??
           ((dir, self) =>
               CxpDiscovery(manifestDirectory: dir, selfPeerId: self)),
       _processId = processId ?? pid,
       _clock = clock ?? DateTime.now;

  /// What is this product's own.
  final CruxCxpProductBinding binding;

  /// The version this build reports to peers.
  final String productVersion;

  /// The suite-shared discovery directory.
  final String manifestDirectory;

  /// The requested listening port. When it is taken, the server listens on
  /// a port the operating system assigns ([takenPort]).
  final int port;

  final CruxCxpRequestHandler Function() _handler;
  final void Function()? _onAttention;
  final bool Function()? _attentionEnabled;
  final CruxCxpForegroundHandoff? Function()? _foregroundHandoff;
  final bool Function()? _bringForwardEnabled;
  final LocalCxpServer Function(PeerIdentity self)? _serverFactory;
  final CxpManifestWriter Function(String directory) _manifestWriterFactory;
  final CxpDiscovery Function(String directory, String selfPeerId)
  _discoveryFactory;
  final int _processId;
  final DateTime Function() _clock;

  /// This process's identity: peer id `<product>-<pid>-<started ms>`, so two
  /// processes of one product on a machine stay distinct.
  late final PeerIdentity selfIdentity = PeerIdentity(
    peerId:
        '${binding.productName}-$_processId-'
        '${_clock().millisecondsSinceEpoch}',
    productName: binding.productName,
    productVersion: productVersion,
    capabilities: binding.advertisedCapabilities,
  );

  LocalCxpServer? _server;
  CxpManifestWriter? _manifestWriter;
  CxpDiscovery? _discovery;
  CxpPeerConnector? _connector;
  final List<StreamSubscription<Object?>> _subscriptions =
      <StreamSubscription<Object?>>[];
  bool _running = false;
  bool _stopped = false;
  bool _onAssignedPort = false;
  String? _unavailableReason;

  final StreamController<CrossProbeEvent> _events =
      StreamController<CrossProbeEvent>.broadcast();
  final StreamController<List<PeerIdentity>> _peerChanges =
      StreamController<List<PeerIdentity>>.broadcast();
  final StreamController<List<CxpDialFailure>> _unreachableChanges =
      StreamController<List<CxpDialFailure>>.broadcast();

  /// Whether the server is bound and accepting peers.
  bool get isAvailable => _running && _server?.boundPort != null;

  /// The bound port, or null when not available.
  int? get boundPort => _running ? _server?.boundPort : null;

  /// The requested [port] while it was taken and the server listens on
  /// [boundPort], a port the operating system assigned, instead; null when
  /// the server holds [port] itself or is not available.
  int? get takenPort => isAvailable && _onAssignedPort ? port : null;

  /// Why the runtime is not available, or degraded; null when it came up
  /// cleanly or has not started.
  String? get unavailableReason => _unavailableReason;

  /// Everything that happens, for the panel's event log: peers connecting
  /// and leaving, and every message sent or received.
  Stream<CrossProbeEvent> get events => _events.stream;

  /// A fresh [peers] snapshot whenever it may have changed.
  Stream<List<PeerIdentity>> get peerChanges => _peerChanges.stream;

  /// A fresh [unreachablePeers] snapshot whenever it may have changed.
  Stream<List<CxpDialFailure>> get unreachableChanges =>
      _unreachableChanges.stream;

  /// The connected peers, one entry per peer id, never this process.
  ///
  /// A peer's `hello` is fixed for its connection, so each entry carries the
  /// [PeerIdentity.activeDocument] of the peer's discovered manifest, which
  /// the peer rewrites when its active document changes (CXP §8.1).
  List<PeerIdentity> get peers {
    if (!_running) return const <PeerIdentity>[];
    final manifests = <String, PeerIdentity>{
      for (final manifest in _discovery?.peers ?? const <CxpPeerManifest>[])
        manifest.identity.peerId: manifest.identity,
    };
    final byId = <String, PeerIdentity>{};
    for (final peer in <PeerIdentity>[
      ...?_server?.connectedPeers,
      ...?_connector?.connectedPeers,
    ]) {
      if (peer.peerId == selfIdentity.peerId) continue;
      byId.putIfAbsent(peer.peerId, () {
        final announced = manifests[peer.peerId];
        return announced == null
            ? peer
            : peer.withActiveDocument(announced.activeDocument);
      });
    }
    return List<PeerIdentity>.unmodifiable(byId.values);
  }

  /// The design this window has open, as other peers are shown it, or null.
  String? get activeDocument => _activeDocument;
  String? _activeDocument;

  /// Announces [document] (a file name or a design's display name, never a
  /// directory; null clears it) as this window's open design: the manifest
  /// is rewritten at once, and peers show it beside this window's name in
  /// their "Cross-probe to" menus. Display only (CXP §8.1). Safe to call
  /// before [start]: the first manifest then carries it.
  Future<void> setActiveDocument(String? document) async {
    final normalized = PeerIdentity.normalizeActiveDocument(document);
    if (normalized == _activeDocument) return;
    _activeDocument = normalized;
    final writer = _manifestWriter;
    if (!_running || writer == null) return;
    try {
      await writer.updateIdentity(_announcedIdentity);
    } on Object {
      // Display only: the next heartbeat or change republishes it.
    }
  }

  PeerIdentity get _announcedIdentity =>
      selfIdentity.withActiveDocument(_activeDocument);

  /// Peers that were discovered but could not be dialled. Empty when the
  /// runtime is not running; a peer leaves once it connects or its manifest
  /// goes away.
  List<CxpDialFailure> get unreachablePeers => _running
      ? List<CxpDialFailure>.unmodifiable(
          _connector?.lastDialFailures.values ?? const <CxpDialFailure>[],
        )
      : const <CxpDialFailure>[];

  /// Starts the server, writes the manifest, and starts discovery and the
  /// connector. Idempotent; a no-op after [stop].
  Future<void> start() async {
    if (_running || _stopped) return;
    _unavailableReason = null;
    _onAssignedPort = false;
    var server = _newServer(port);
    _server = server;
    try {
      await server.start();
    } on Object catch (e) {
      // The port is taken, most often by another window of this product.
      // The manifest carries the port peers dial (CXP §4.1), so a port the
      // operating system assigns keeps this window a peer. A server from a
      // test's factory keeps the port it was built with, so it has no
      // fallback.
      if (port == 0 || _stopped || _serverFactory != null) {
        await _abortStart('CXP cross-probe unavailable (bind failed): $e');
        return;
      }
      try {
        await server.stop();
      } on Object {
        // It never bound; nothing to release.
      }
      server = _newServer(0);
      _server = server;
      try {
        await server.start();
      } on Object {
        await _abortStart('CXP cross-probe unavailable (bind failed): $e');
        return;
      }
      _onAssignedPort = true;
    }
    if (_stopped) {
      await server.stop();
      _server = null;
      return;
    }
    final bound = server.boundPort;
    if (bound == null) {
      await _abortStart('CXP cross-probe unavailable: the server did not bind');
      return;
    }
    _running = true;
    _subscriptions
      ..add(server.inbound.listen(_onInbound))
      ..add(server.presence.listen(_onPresence));
    try {
      final writer = _manifestWriterFactory(manifestDirectory);
      _manifestWriter = writer;
      await writer.write(
        identity: _announcedIdentity,
        host: '127.0.0.1',
        port: bound,
      );
      final discovery = _discoveryFactory(
        manifestDirectory,
        selfIdentity.peerId,
      );
      _discovery = discovery;
      _subscriptions
        ..add(discovery.events.listen((_) => _publishPeers()))
        ..add(discovery.identityChanges.listen((_) => _publishPeers()));
      await discovery.start();
      // `server:` routes every dialled link's frames into this server, so a
      // peer this process only dialled still reaches the request handlers
      // and receives broadcasts.
      final connector = CxpPeerConnector(
        selfIdentity: selfIdentity,
        discovery: discovery,
        server: server,
      );
      _connector = connector;
      // Subscribed before start(), so the first dial's failure is not lost.
      _subscriptions.add(
        connector.dialFailures.listen((_) => _publishUnreachable()),
      );
      connector.start();
    } on Object catch (e) {
      _unavailableReason = 'CXP peer discovery degraded: $e';
    }
    if (_stopped) {
      await stop();
      return;
    }
    _publishPeers();
  }

  LocalCxpServer _newServer(int port) =>
      _serverFactory?.call(selfIdentity) ??
      LocalCxpServer(
        selfIdentity: selfIdentity,
        port: port,
        nameResolver: binding.nameResolver,
        containment: binding.containment,
      );

  Future<void> _abortStart(String reason) async {
    _unavailableReason = reason;
    try {
      await _server?.stop();
    } on Object {
      // The server never bound; nothing to release.
    }
    _server = null;
    _running = false;
  }

  /// Says goodbye to every peer, removes the manifest and stops everything.
  /// Not gated on a finished [start], so it also unwinds one in flight.
  /// Idempotent. Afterwards [peers] and [unreachablePeers] are empty.
  Future<void> stop() async {
    _stopped = true;
    final wasRunning = _running;
    _running = false;
    final subscriptions = List<StreamSubscription<Object?>>.of(_subscriptions);
    _subscriptions.clear();
    final connector = _connector;
    _connector = null;
    final discovery = _discovery;
    _discovery = null;
    final writer = _manifestWriter;
    _manifestWriter = null;
    final server = _server;
    _server = null;
    _signalValuesRefused.clear();
    for (final subscription in subscriptions) {
      await subscription.cancel();
    }
    if (server != null && wasRunning) {
      try {
        server.broadcast(const Goodbye(reason: 'server_stopping'));
      } on Object {
        // Best effort.
      }
    }
    await connector?.stop();
    // A discovery scan that outlives its bounded wait is reported, but only
    // after the rest of the teardown has run: the manifest and the server
    // must not be left up because a directory listing was slow.
    Object? discoveryStopError;
    StackTrace? discoveryStopTrace;
    try {
      await discovery?.stop();
    } on TimeoutException catch (e, s) {
      discoveryStopError = e;
      discoveryStopTrace = s;
    }
    try {
      await writer?.remove();
    } on Object {
      // A manifest that cannot be removed is reaped by its peers.
    }
    await server?.stop();
    if (!_peerChanges.isClosed) _peerChanges.add(const <PeerIdentity>[]);
    if (!_unreachableChanges.isClosed) {
      _unreachableChanges.add(const <CxpDialFailure>[]);
    }
    if (discoveryStopError != null) {
      Error.throwWithStackTrace(discoveryStopError, discoveryStopTrace!);
    }
  }

  /// Stops and releases the event streams. The runtime cannot be restarted;
  /// a settings change creates a new one.
  Future<void> dispose() async {
    try {
      await stop();
    } finally {
      await _events.close();
      await _peerChanges.close();
      await _unreachableChanges.close();
    }
  }

  /// Announces [message] to every subscribed peer. A no-op when not
  /// running.
  ///
  /// A broadcast never hands the foreground over: nothing is yielded, and a
  /// `crux.bring_forward` key the caller put on a `request_highlight` is
  /// removed before it leaves.
  void broadcast(CxpMessage message, {String? summary}) {
    final server = _server;
    if (!_running || server == null) return;
    server.broadcast(
      message is RequestHighlight
          ? cruxCxpWithoutBringForward(message)
          : message,
    );
    if (_isContinuous(message)) return;
    _emit(
      CrossProbeEvent(
        kind: _outboundKind(message),
        direction: CrossProbeEventDirection.outbound,
        peerLabel: '(broadcast)',
        timestamp: _clock(),
        summary: summary ?? _summarize(message),
        messageKind: message.kind,
      ),
    );
  }

  /// Sends [message] to the peer [peerId]; false when that peer is not
  /// connected or the runtime is not running.
  ///
  /// Fire and forget, so it hands no foreground over: a `crux.bring_forward`
  /// key the caller put on a `request_highlight` is removed. Only
  /// [requestHighlight] hands the foreground to its target.
  bool sendTo(String peerId, CxpMessage message, {String? summary}) => _sendTo(
    peerId,
    message is RequestHighlight ? cruxCxpWithoutBringForward(message) : message,
    summary: summary,
  );

  bool _sendTo(String peerId, CxpMessage message, {String? summary}) {
    final server = _server;
    if (!_running || server == null) return false;
    final delivered = server.sendTo(peerId, message);
    if (delivered && !_isContinuous(message)) {
      _emit(
        CrossProbeEvent(
          kind: _outboundKind(message),
          direction: CrossProbeEventDirection.outbound,
          peerLabel: _labelOf(peerId),
          timestamp: _clock(),
          summary: summary ?? _summarize(message),
          messageKind: message.kind,
        ),
      );
    }
    return delivered;
  }

  /// Sends [request] to [peerId] and waits up to [timeout] for its
  /// acknowledgement. `delivered` is false when the peer was not reachable;
  /// `ack` is null when no acknowledgement came back in time.
  ///
  /// The user picked [peerId], so with the bring-the-target-forward setting
  /// on and a foreground hand-off wired, this app first yields the
  /// foreground to the peer's process and sends the activation token with
  /// the request (CXP §9.3.1 `crux.bring_forward`); the target brings its
  /// window forward when it honours the request. When the hand-off cannot be
  /// made, the request goes without the key and the target asks for
  /// attention instead.
  Future<CruxCxpHighlightDelivery> requestHighlight(
    String peerId,
    RequestHighlight request, {
    Duration timeout = kCruxCxpAckTimeout,
    String? summary,
  }) async {
    if (!_running || _server == null) return (delivered: false, ack: null);
    final outgoing = await _handOffForeground(peerId, request);
    final server = _server;
    if (!_running || server == null) return (delivered: false, ack: null);
    final completer = Completer<RequestHighlightAck>();
    // The next acknowledgement from this peer answers this request: an ack
    // is only ever a reply to a directed request_highlight, and directed
    // sends are its only source.
    final sub = server.inbound.listen((inbound) {
      final message = inbound.message;
      if (inbound.from.peerId == peerId &&
          message is RequestHighlightAck &&
          !completer.isCompleted) {
        completer.complete(message);
      }
    });
    if (!_sendTo(peerId, outgoing, summary: summary)) {
      await sub.cancel();
      return (delivered: false, ack: null);
    }
    RequestHighlightAck? ack;
    try {
      ack = await completer.future.timeout(timeout);
    } on TimeoutException {
      ack = null;
    } finally {
      await sub.cancel();
    }
    return (delivered: true, ack: ack);
  }

  /// Sends [request] to [peerId] and waits up to [timeout] for the
  /// acknowledgement that answers it (CXP §9.13).
  ///
  /// At most one request is outstanding to a peer, and only the latest
  /// instant is asked for, as §9.13 requires: a call made while another to
  /// the same peer is in flight waits for that one's acknowledgement or
  /// timeout, and a newer call made meanwhile replaces it, so the replaced
  /// call returns at once with `superseded` and is never sent. Call it at
  /// every cursor rest; the queue never grows past one.
  ///
  /// The answer is the acknowledgement whose `in_reply_to` names this
  /// request, so a late acknowledgement of an earlier request that timed
  /// out is never taken for it; an honoured one whose values do not answer
  /// [request] one for one is discarded. An `error_response` to the request
  /// returns at once with its code in `error`. After `unknown_kind` or
  /// `unsupported` the peer is not asked again on this connection: later
  /// calls return that code with `delivered: false` and send nothing.
  ///
  /// Show the values with the acknowledgement's `time`, which is the instant
  /// they are for, not the time asked for. Nothing is logged.
  Future<CruxCxpSignalValuesDelivery> requestSignalValues(
    String peerId,
    RequestSignalValues request, {
    Duration timeout = kCruxCxpAckTimeout,
  }) {
    final queue = _signalValuesQueues.putIfAbsent(
      peerId,
      _SignalValuesQueue.new,
    );
    if (!queue.busy) {
      queue.busy = true;
      return _driveSignalValues(peerId, queue, request, timeout);
    }
    queue.waiting?.done.complete(_signalValuesSuperseded);
    final waiting = _WaitingSignalValues(request, timeout);
    queue.waiting = waiting;
    return waiting.done.future;
  }

  final Map<String, _SignalValuesQueue> _signalValuesQueues =
      <String, _SignalValuesQueue>{};

  /// The `error_response` code each peer refused `request_signal_values`
  /// with (`unknown_kind` or `unsupported`), until it disconnects.
  final Map<String, String> _signalValuesRefused = <String, String>{};

  /// Sends [request], then the call that waited behind it, if any.
  Future<CruxCxpSignalValuesDelivery> _driveSignalValues(
    String peerId,
    _SignalValuesQueue queue,
    RequestSignalValues request,
    Duration timeout,
  ) async {
    try {
      return await _requestSignalValuesNow(peerId, request, timeout);
    } finally {
      final next = queue.waiting;
      queue.waiting = null;
      if (next == null) {
        queue.busy = false;
        if (identical(_signalValuesQueues[peerId], queue)) {
          _signalValuesQueues.remove(peerId);
        }
      } else {
        unawaited(
          _driveSignalValues(
            peerId,
            queue,
            next.request,
            next.timeout,
          ).then(next.done.complete, onError: next.done.completeError),
        );
      }
    }
  }

  Future<CruxCxpSignalValuesDelivery> _requestSignalValuesNow(
    String peerId,
    RequestSignalValues request,
    Duration timeout,
  ) async {
    final server = _server;
    if (!_running || server == null) return _signalValuesNotSent;
    final refused = _signalValuesRefused[peerId];
    if (refused != null) {
      return (delivered: false, ack: null, error: refused, superseded: false);
    }
    final reply = Completer<CxpMessage>();
    String? sentAs;
    // Listening before the send, so no reply can slip past; the id is set
    // synchronously by the send, before any reply can be delivered.
    final sub = server.inbound.listen((inbound) {
      final message = inbound.message;
      if (sentAs == null ||
          reply.isCompleted ||
          inbound.from.peerId != peerId) {
        return;
      }
      if (message is RequestSignalValuesAck &&
          message.inReplyTo == sentAs &&
          (!message.honored || message.answers(request))) {
        reply.complete(message);
      } else if (message is ErrorResponse && message.inReplyTo == sentAs) {
        reply.complete(message);
      }
    });
    sentAs = server.sendTrackedTo(peerId, request);
    if (sentAs == null) {
      await sub.cancel();
      return _signalValuesNotSent;
    }
    CxpMessage? answer;
    try {
      answer = await reply.future.timeout(timeout);
    } on TimeoutException {
      answer = null;
    } finally {
      await sub.cancel();
    }
    if (answer is ErrorResponse) {
      final code = answer.code;
      if (code == CxpErrorCode.unknownKind ||
          code == CxpErrorCode.unsupported) {
        _signalValuesRefused[peerId] = code;
      }
      return (delivered: true, ack: null, error: code, superseded: false);
    }
    return (
      delivered: true,
      ack: answer as RequestSignalValuesAck?,
      error: null,
      superseded: false,
    );
  }

  /// [request] ready to leave for [peerId]: carrying the activation token
  /// when this app yielded the foreground to the peer's process, without
  /// any `crux.bring_forward` key otherwise.
  Future<RequestHighlight> _handOffForeground(
    String peerId,
    RequestHighlight request,
  ) async {
    final plain = cruxCxpWithoutBringForward(request);
    if (!_setting(_bringForwardEnabled)) return plain;
    final handoff = _foregroundHandoff?.call();
    if (handoff == null) return plain;
    // Only a connected peer, which is on this machine (CXP §10.5). Its
    // process comes from the peer id's `<product>-<pid>-<started ms>` form.
    if (!peers.any((peer) => peer.peerId == peerId)) return plain;
    final processId = _pidOf(peerId);
    if (processId == null) return plain;
    String? token;
    try {
      token = await handoff.yieldTo(processId);
    } on Object {
      token = null;
    }
    return token == null ? plain : cruxCxpWithBringForward(plain, token);
  }

  static int? _pidOf(String peerId) {
    final segments = peerId.split('-');
    if (segments.length < 3) return null;
    final processId = int.tryParse(segments[segments.length - 2]);
    return processId == null || processId <= 0 ? null : processId;
  }

  static bool _setting(bool Function()? read) {
    try {
      return read?.call() ?? true;
    } on Object {
      return false;
    }
  }

  void _publishPeers() {
    if (!_peerChanges.isClosed) _peerChanges.add(peers);
    _publishUnreachable();
  }

  void _publishUnreachable() {
    if (!_unreachableChanges.isClosed) {
      _unreachableChanges.add(unreachablePeers);
    }
  }

  void _emit(CrossProbeEvent event) {
    if (!_events.isClosed) _events.add(event);
  }

  String _labelOf(String peerId) {
    for (final peer in peers) {
      if (peer.peerId == peerId) return cruxCxpDisplayName(peer.productName);
    }
    return peerId;
  }

  void _onPresence(PeerPresenceEvent event) {
    // A refusal holds for one connection (CXP §9.13): a peer that comes
    // back may be a newer build that answers the kind.
    if (!event.connected) _signalValuesRefused.remove(event.peer.peerId);
    final label = cruxCxpDisplayName(event.peer.productName);
    _emit(
      event.connected
          ? CrossProbeEvent.peerConnected(peerLabel: label, timestamp: _clock())
          : CrossProbeEvent.peerDisconnected(
              peerLabel: label,
              timestamp: _clock(),
            ),
    );
    _publishPeers();
  }

  Future<void> _onInbound(InboundCxpMessage inbound) async {
    final message = inbound.message;
    // Acknowledgements are replies, not traffic worth a row of their own.
    if (message is RequestHighlightAck ||
        message is RequestOpenSourceAck ||
        message is RequestOpenArtifactAck ||
        message is RequestSignalValuesAck) {
      return;
    }
    if (!_isContinuous(message)) {
      _emit(
        CrossProbeEvent(
          kind: _inboundKind(message),
          direction: CrossProbeEventDirection.inbound,
          peerLabel: inbound.from.productName.isEmpty
              ? inbound.from.peerId
              : cruxCxpDisplayName(inbound.from.productName),
          timestamp: _clock(),
          summary: _summarize(message),
          messageKind: message.kind,
        ),
      );
    }
    final handler = _handler();
    final from = inbound.from;
    final replyTo = inbound.envelope.messageId;
    switch (message) {
      case final RequestHighlight received:
        // The token is the runtime's to use; the product's handler never
        // sees it.
        final token = cruxCxpBringForwardToken(received);
        final request = cruxCxpWithoutBringForward(received);
        final result = await _invoke(() => handler.highlight(request, from));
        _reply(
          from.peerId,
          RequestHighlightAck(
            inReplyTo: replyTo,
            honored: result.honored,
            reason: result.reason,
          ),
        );
        if (result.honored) await _arrived(token);
      case final RequestOpenSource request:
        final result = await _invoke(() => handler.openSource(request, from));
        _reply(
          from.peerId,
          RequestOpenSourceAck(
            inReplyTo: replyTo,
            honored: result.honored,
            reason: result.reason,
          ),
        );
        if (result.honored) _attention();
      case final RequestOpenArtifact request:
        final result = await _invoke(() => handler.openArtifact(request, from));
        _reply(
          from.peerId,
          RequestOpenArtifactAck(
            inReplyTo: replyTo,
            honored: result.honored,
            reason: result.reason,
          ),
        );
        if (result.honored) _attention();
      case final NotifySelection selection:
        try {
          handler.selection(selection, from);
        } on Object {
          // A selection has no reply; a failing handler only loses it.
        }
      case final NotifyCursor cursor:
        try {
          handler.cursor(cursor, from);
        } on Object {
          // A cursor move has no reply; a failing handler only loses it.
        }
      case final RequestSignalValues request:
        // Every request is acknowledged (CXP §9.13), including by a product
        // that reads no trace: the handler's default declines.
        _reply(
          from.peerId,
          await _answerSignalValues(
            request,
            replyTo,
            () => handler.signalValues(request, from),
          ),
        );
      default:
        break;
    }
  }

  /// The acknowledgement of [request]: what [body] answered, or a decline
  /// with [handlerFailedReason] when it threw, answered something that is
  /// not a valid acknowledgement (no time, a read value and no root), or
  /// values that do not answer the request one for one.
  static Future<RequestSignalValuesAck> _answerSignalValues(
    RequestSignalValues request,
    String replyTo,
    Future<CruxCxpSignalValuesResult> Function() body,
  ) async {
    try {
      final result = await body();
      if (!result.honored) {
        return RequestSignalValuesAck.declined(
          inReplyTo: replyTo,
          reason: result.reason,
        );
      }
      final ack = RequestSignalValuesAck(
        inReplyTo: replyTo,
        honored: true,
        time: result.time,
        values: result.values,
        root: result.root,
        traceId: result.traceId,
      );
      if (ack.answers(request)) {
        // CXP §9.13.3: the character bounds do not bound the frame, since
        // a character JSON escapes takes up to six units. An answer the
        // requester's frame bound would drop the connection over is
        // declined instead.
        if (jsonEncode(ack.toJson()).length > kCruxCxpMaxSignalValuesPayload) {
          return RequestSignalValuesAck.declined(
            inReplyTo: replyTo,
            reason: valuesTooLargeReason,
          );
        }
        return ack;
      }
    } on Object {
      // Falls through to the fixed decline below.
    }
    return RequestSignalValuesAck.declined(
      inReplyTo: replyTo,
      reason: handlerFailedReason,
    );
  }

  void _reply(String peerId, CxpMessage message) {
    final server = _server;
    if (!_running || server == null) return;
    server.sendTo(peerId, message);
  }

  /// An honoured request from a peer on this machine (the only peers this
  /// runtime serves): bring the window forward when the sender handed the
  /// foreground over with [token] and the setting is on, and ask for
  /// attention when it did not, or the window did not come forward.
  Future<void> _arrived(String? token) async {
    if (token != null && _setting(_bringForwardEnabled)) {
      final handoff = _foregroundHandoff?.call();
      if (handoff != null) {
        try {
          if (await handoff.take(token)) return;
        } on Object {
          // The platform refused: fall back to the attention request.
        }
      }
    }
    _attention();
  }

  void _attention() {
    final enabled = _attentionEnabled?.call() ?? true;
    if (!enabled) return;
    try {
      _onAttention?.call();
    } on Object {
      // Attention is a courtesy; failing to ask for it changes nothing.
    }
  }

  /// The acknowledgement reason when a request handler throws. Fixed: the
  /// error itself can carry a path (a `FileSystemException` names the file)
  /// or the sender's own input, and a reason never repeats either (CXP
  /// §9.11, §11.3).
  static const String handlerFailedReason = 'the request could not be handled';

  /// The acknowledgement reason when the values read would make an
  /// acknowledgement longer than [kCruxCxpMaxSignalValuesPayload] (CXP
  /// §9.13.3). The requester asks for fewer signals.
  static const String valuesTooLargeReason =
      'the values are too long for one acknowledgement';

  static Future<CruxCxpHandlerResult> _invoke(
    Future<CruxCxpHandlerResult> Function() body,
  ) async {
    try {
      return await body();
    } on Object {
      return const CruxCxpHandlerResult(
        honored: false,
        reason: handlerFailedReason,
      );
    }
  }

  static CrossProbeEventKind _outboundKind(CxpMessage message) =>
      switch (message) {
        NotifySelection() => CrossProbeEventKind.selectionSent,
        RequestHighlight() => CrossProbeEventKind.highlightSent,
        RequestOpenArtifact() => CrossProbeEventKind.openArtifact,
        _ => CrossProbeEventKind.other,
      };

  static CrossProbeEventKind _inboundKind(CxpMessage message) =>
      switch (message) {
        NotifySelection() => CrossProbeEventKind.selectionReceived,
        RequestHighlight() => CrossProbeEventKind.highlightReceived,
        RequestOpenArtifact() => CrossProbeEventKind.openArtifact,
        _ => CrossProbeEventKind.other,
      };

  static String? _summarize(CxpMessage message) => switch (message) {
    NotifySelection(:final elements, :final displayName)
        when elements.isNotEmpty =>
      displayName ?? elements.first.path,
    RequestHighlight(:final element) => element.path,
    RequestOpenSource(:final filePath, :final line) => '$filePath:$line',
    RequestOpenArtifact(:final designId, :final artifactKind) =>
      '$designId, $artifactKind',
    _ => null,
  };
}

/// The suite's display name for a wire product name: `wavecrux` is
/// WaveCrux. A product outside the suite shows its own name with the first
/// letter capitalized.
String cruxCxpDisplayName(String productName) {
  switch (productName.toLowerCase()) {
    case 'wavecrux':
      return 'WaveCrux';
    case 'netcrux':
      return 'NetCrux';
    case 'lintcrux':
      return 'LintCrux';
    case 'simcrux':
      return 'SimCrux';
  }
  if (productName.isEmpty) return productName;
  return productName[0].toUpperCase() + productName.substring(1);
}
