// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crux_cxp/crux_cxp.dart';
import 'package:test/test.dart';

import 'poll.dart';

const PeerIdentity _serverId = PeerIdentity(
  peerId: 'wavecrux-values-1',
  productName: 'wavecrux',
  productVersion: '0.0.0',
);

const Map<String, Object?> _net = <String, Object?>{
  'kind': 'net',
  'path': 'top.cpu.alu.result',
};

/// CXP §9.12 to §9.14 (rev. 13) at the listener, as raw JSON from a peer
/// written from the specification, over a real socket: every malformed
/// `notify_cursor`, `request_signal_values` and `request_signal_values_ack`
/// the specification lists is `malformed_payload` naming the frame in
/// `in_reply_to`, the connection stays open, and a frame at the bounds is
/// dispatched; `notify_cursor` reaches only a peer subscribed to it with no
/// element filter (§9.12, §9.1.1); a tracked send reports the `message_id`
/// the peer receives.
void main() {
  late LocalCxpServer server;
  late List<InboundCxpMessage> inbound;
  final raws = <_RawPeer>[];

  setUp(() async {
    server = LocalCxpServer(selfIdentity: _serverId);
    await server.start();
    inbound = <InboundCxpMessage>[];
    server.inbound.listen(inbound.add);
  });

  tearDown(() async {
    for (final raw in raws) {
      await raw.close();
    }
    raws.clear();
    await server.stop();
  });

  Future<_RawPeer> connect(String peerId) async {
    final raw = await _RawPeer.connect(server.boundPort!, peerId);
    raws.add(raw);
    raw.send(
      kind: CxpMessageKind.hello,
      payload: Hello(
        identity: PeerIdentity(
          peerId: peerId,
          productName: 'rawpeer',
          productVersion: '0.0.0',
        ),
        token: server.authToken,
      ).toJson(),
      messageId: 'hello-$peerId',
    );
    await pollUntil(
      () => raw.ofKind(CxpMessageKind.helloAck).isNotEmpty,
      reason: 'handshake must complete',
    );
    return raw;
  }

  /// Sends a well-formed request after the frames under test and waits for
  /// it to dispatch: frames on one socket are handled in order, so every
  /// answer to the earlier frames has been written by then.
  Future<void> drain(_RawPeer raw, String id) async {
    raw.send(
      kind: CxpMessageKind.requestSignalValues,
      payload: const <String, Object?>{
        'time': '1ns',
        'elements': [_net],
      },
      messageId: id,
    );
    await pollUntil(
      () => inbound.any((m) => m.envelope.messageId == id),
      reason: 'the connection must survive to dispatch $id',
    );
  }

  Future<void> expectMalformed(
    _RawPeer raw,
    String kind,
    List<Map<String, Object?>> payloads,
  ) async {
    for (var i = 0; i < payloads.length; i++) {
      raw.send(kind: kind, payload: payloads[i], messageId: '$kind-$i');
    }
    await drain(raw, 'after-$kind');
    await pollUntil(
      () =>
          raw.errorPayloads(CxpErrorCode.malformedPayload).length >=
          payloads.length,
      reason: 'every malformed $kind is answered',
    );
    expect(
      [
        for (final e in raw.errorPayloads(CxpErrorCode.malformedPayload))
          e['in_reply_to'],
      ],
      [for (var i = 0; i < payloads.length; i++) '$kind-$i'],
    );
    expect(
      inbound.where((m) => m.envelope.messageId.startsWith('$kind-')),
      isEmpty,
      reason: 'a malformed $kind is never dispatched',
    );
  }

  String units(int n) => 'a' * n;

  test('every malformed notify_cursor of §9.12 is malformed_payload, and '
      'the connection survives', () async {
    final raw = await connect('raw-cursor-1');
    await expectMalformed(raw, CxpMessageKind.notifyCursor, [
      <String, Object?>{},
      {'time': 5},
      {'time': 'soon'},
      {'time': '1ns', 'design_id': 5},
      {'time': '1ns', 'trace_id': 5},
      {'time': '1ns', 'trace_id': units(257)},
    ]);
  });

  test('every malformed request_signal_values of §9.13 is malformed_payload, '
      'and the connection survives', () async {
    final raw = await connect('raw-request-1');
    final elements = [_net];
    await expectMalformed(raw, CxpMessageKind.requestSignalValues, [
      {'elements': elements},
      {'time': null, 'elements': elements},
      {'time': 5, 'elements': elements},
      {'time': 'soon', 'elements': elements},
      {'time': '1ns'},
      {'time': '1ns', 'elements': 'top.a'},
      {'time': '1ns', 'elements': <Object?>[]},
      {'time': '1ns', 'elements': List<Object?>.filled(257, _net)},
      {
        'time': '1ns',
        'elements': ['top.a'],
      },
      {
        'time': '1ns',
        'elements': [
          {'path': 'top.a'},
        ],
      },
      {
        'time': '1ns',
        'elements': [
          {'kind': '', 'path': 'top.a'},
        ],
      },
      {
        'time': '1ns',
        'elements': [
          {'kind': 'net', 'path': 5},
        ],
      },
      {
        'time': '1ns',
        'elements': [
          {'kind': 'net', 'path': ''},
        ],
      },
      {
        'time': '1ns',
        'elements': [
          {'kind': 'net', 'path': units(1025)},
        ],
      },
      {'time': '1ns', 'elements': elements, 'design_id': 5},
      {'time': '1ns', 'elements': elements, 'trace_id': 5},
      {'time': '1ns', 'elements': elements, 'root': 5},
      {'time': '1ns', 'elements': elements, 'radix_hint': 5},
      {'time': '1ns', 'elements': elements, 'trace_id': units(257)},
      {'time': '1ns', 'elements': elements, 'root': units(1025)},
    ]);
  });

  test('every malformed request_signal_values_ack of §9.14 is '
      'malformed_payload, and the connection survives', () async {
    final raw = await connect('raw-ack-1');
    Map<String, Object?> read(Map<String, Object?> value) => {
      'in_reply_to': 'r-1',
      'honored': true,
      'time': '1ns',
      'root': '',
      'values': [value],
    };
    const known = <String, Object?>{
      'path': 'top.a',
      'state': 'known',
      'value': '0f',
      'radix': 'hex',
      'width': 8,
    };
    await expectMalformed(raw, CxpMessageKind.requestSignalValuesAck, [
      {'in_reply_to': 5, 'honored': false},
      {'in_reply_to': 'r-1', 'honored': 'yes'},
      {
        'in_reply_to': 'r-1',
        'honored': true,
        'values': <Object?>[],
        'root': '',
      },
      {'in_reply_to': 'r-1', 'honored': true, 'time': '1ns'},
      {
        'in_reply_to': 'r-1',
        'honored': true,
        'time': 'soon',
        'values': <Object?>[],
      },
      read(const {'path': 'top.a'}),
      {
        ...read(known),
        'values': <Object?>['top.a'],
      },
      read(const {'path': 5, 'state': 'known'}),
      read(const {'path': 'top.a', 'state': 5}),
      read(const {'path': 'top.a', 'state': 'known', 'value': '0f'}),
      read({...known, 'width': 0}),
      read({...known, 'width': '8'}),
      read({...known, 'radix': 'text', 'value': 'v' * 1025}),
      read({...known, 'value': '0g'}),
      read({...known, 'value': 'f'}),
      {...read(known)}..remove('root'),
    ]);
  });

  test('frames at the bounds are dispatched, and unknown fields are '
      'ignored', () async {
    final raw = await connect('raw-bounds-1')
      ..send(
        kind: CxpMessageKind.requestSignalValues,
        payload: {
          'time': '41250ps',
          'elements': [
            for (var i = 0; i < 256; i++)
              {'kind': 'net', 'path': 't.${units(1022 - '$i'.length)}$i'},
          ],
          'trace_id': units(256),
          'root': units(1024),
          'radix_hint': 'hex',
          'a_later_field': {'any': 'thing'},
        },
        messageId: 'at-bounds',
      )
      ..send(
        kind: CxpMessageKind.notifyCursor,
        payload: {'time': null, 'a_later_field': 1},
        messageId: 'no-cursor',
      )
      ..send(
        kind: CxpMessageKind.notifyCursor,
        payload: {'time': '7', 'trace_id': units(256)},
        messageId: 'tick-cursor',
      );
    await drain(raw, 'after-bounds');

    expect(raw.ofKind(CxpMessageKind.errorResponse), isEmpty);
    InboundCxpMessage withId(String id) =>
        inbound.firstWhere((m) => m.envelope.messageId == id);
    final request = withId('at-bounds').message as RequestSignalValues;
    expect(request.elements, hasLength(256));
    expect(request.elements.first.path, hasLength(1024));
    expect(request.root, hasLength(1024));
    expect((withId('no-cursor').message as NotifyCursor).time, isNull);
    expect(
      (withId('tick-cursor').message as NotifyCursor).time,
      CxpTime.ticks(7),
    );
  });

  test('a broadcast notify_cursor reaches only a peer subscribed to it with '
      'no element filter', () async {
    // Each peer also subscribes to notify_selection, the marker: frames to
    // one peer are written in order, so once a peer has the marker it has
    // every cursor it was going to get.
    const selection = {'message_kind': 'notify_selection'};
    final all = await connect('raw-all-1');
    final selectionOnly = await connect('raw-selection-1');
    final filtered = await connect('raw-filtered-1');
    all.send(
      kind: CxpMessageKind.subscribe,
      payload: const Subscribe(subscriptions: cxpSubscribeToAll).toJson(),
      messageId: 'sub-all',
    );
    selectionOnly.send(
      kind: CxpMessageKind.subscribe,
      payload: const {
        'subscriptions': [selection],
      },
      messageId: 'sub-selection',
    );
    filtered.send(
      kind: CxpMessageKind.subscribe,
      payload: const {
        'subscriptions': [
          {
            'message_kind': 'notify_cursor',
            'element_kinds': ['signal'],
          },
          selection,
        ],
      },
      messageId: 'sub-filtered',
    );
    await pollUntil(
      () => [
        'raw-all-1',
        'raw-selection-1',
        'raw-filtered-1',
      ].every((id) => server.debugSubscriptionsOf(id).isNotEmpty),
      reason: 'every subscription must register',
    );

    server
      ..broadcast(NotifyCursor(time: CxpTime.parse('41250ps')))
      ..broadcast(
        const NotifySelection(
          elements: [ElementId(kind: ElementKind.signal, path: 'marker')],
        ),
      );
    await pollUntil(
      () => [
        all,
        selectionOnly,
        filtered,
      ].every((raw) => raw.ofKind(CxpMessageKind.notifySelection).isNotEmpty),
      reason: 'every peer must receive the marker',
    );

    expect(all.ofKind(CxpMessageKind.notifyCursor), hasLength(1));
    expect(
      all.ofKind(CxpMessageKind.notifyCursor).single['payload'],
      {'time': '41250ps'},
    );
    expect(selectionOnly.ofKind(CxpMessageKind.notifyCursor), isEmpty);
    expect(
      filtered.ofKind(CxpMessageKind.notifyCursor),
      isEmpty,
      reason:
          'an element filter is never satisfied by a kind that names '
          'no element',
    );
  });

  test('a tracked send reports the message_id the peer receives; an '
      'unreachable peer, or a link that cannot report one, sends '
      'nothing', () async {
    final raw = await connect('raw-tracked-1');
    final request = RequestSignalValues(
      time: CxpTime.parse('1ns'),
      elements: const [ElementId(kind: ElementKind.net, path: 'top.a')],
    );
    final id = server.sendTrackedTo('raw-tracked-1', request);
    expect(id, isNotNull);
    await pollUntil(
      () => raw.ofKind(CxpMessageKind.requestSignalValues).isNotEmpty,
      reason: 'the tracked request must arrive',
    );
    expect(
      raw.ofKind(CxpMessageKind.requestSignalValues).single['message_id'],
      id,
    );

    expect(server.sendTrackedTo('nobody-1-1', request), isNull);

    const untracked = PeerIdentity(
      peerId: 'link-untracked-1',
      productName: 'rawpeer',
      productVersion: '0.0.0',
    );
    final overUntracked = <CxpMessage>[];
    server.attachLinkedPeer(untracked, overUntracked.add);
    expect(server.sendTrackedTo(untracked.peerId, request), isNull);
    expect(overUntracked, isEmpty, reason: 'nothing goes out untracked');

    const tracked = PeerIdentity(
      peerId: 'link-tracked-1',
      productName: 'rawpeer',
      productVersion: '0.0.0',
    );
    final overTracked = <CxpMessage>[];
    server.attachLinkedPeer(
      tracked,
      overTracked.add,
      sendTracked: (message) {
        overTracked.add(message);
        return 'link-id-7';
      },
    );
    expect(server.sendTrackedTo(tracked.peerId, request), 'link-id-7');
    expect(overTracked.single, same(request));
  });
}

/// A raw TCP peer speaking newline-JSON, written from the specification.
class _RawPeer {
  _RawPeer._(this._socket, this.peerId) {
    _socket
        .cast<List<int>>()
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(
          (line) {
            if (line.isEmpty) return;
            _envelopes.add((jsonDecode(line) as Map).cast<String, Object?>());
          },
          onError: (Object _) {},
          cancelOnError: false,
        );
  }

  static Future<_RawPeer> connect(int port, String peerId) async =>
      _RawPeer._(await Socket.connect('127.0.0.1', port), peerId);

  final Socket _socket;
  final String peerId;
  final List<Map<String, Object?>> _envelopes = <Map<String, Object?>>[];

  void send({
    required String kind,
    required Map<String, Object?> payload,
    required String messageId,
  }) {
    _socket.write(
      '${jsonEncode(<String, Object?>{
        'cxp_version': '1.3',
        'message_id': messageId,
        'from': peerId,
        'kind': kind,
        'payload': payload,
      })}\n',
    );
  }

  Iterable<Map<String, Object?>> ofKind(String kind) =>
      _envelopes.where((e) => e['kind'] == kind);

  List<Map<String, Object?>> errorPayloads(String code) => [
    for (final envelope in ofKind(CxpMessageKind.errorResponse))
      if ((envelope['payload']! as Map).cast<String, Object?>()['code'] == code)
        (envelope['payload']! as Map).cast<String, Object?>(),
  ];

  Future<void> close() async {
    _socket.destroy();
  }
}
