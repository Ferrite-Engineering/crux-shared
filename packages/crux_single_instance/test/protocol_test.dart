// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';

import 'package:crux_single_instance/crux_single_instance.dart';
import 'package:crux_single_instance/src/protocol.dart';
import 'package:test/test.dart';

typedef _Encoder =
    List<int> Function(
      String clientNonce,
      String serverNonce,
      SingleInstanceDelivery delivery,
    );

List<int> _field(String value) {
  final bytes = utf8.encode(value);
  final n = bytes.length;
  return [n >> 24 & 0xFF, n >> 16 & 0xFF, n >> 8 & 0xFF, n & 0xFF, ...bytes];
}

void main() {
  group('second-version client message', () {
    // The layout in encodeSingleInstanceClientMessage's documentation, built
    // by hand: each field as its UTF-8 length in four big-endian bytes, then
    // the bytes.
    test('an activation request is six fields', () {
      final bytes = encodeSingleInstanceClientMessage(
        clientNonce: 'c',
        serverNonce: 's',
        delivery: const SingleInstanceActivate(),
      );
      expect(bytes, [
        0, 0, 0, 22, ...ascii.encode('crux-single-instance/2'),
        0, 0, 0, 6, ...ascii.encode('client'),
        0, 0, 0, 1, 0x63, // c
        0, 0, 0, 1, 0x73, // s
        0, 0, 0, 8, ...ascii.encode('activate'),
        0, 0, 0, 1, 0x30, // 0
      ]);
    });

    test('files carry their count and each path, lengths in bytes', () {
      final bytes = encodeSingleInstanceClientMessage(
        clientNonce: 'c',
        serverNonce: 's',
        delivery: SingleInstanceFiles(const ['/a b', 'é.vcd']),
      );
      expect(bytes, [
        0, 0, 0, 22, ...ascii.encode('crux-single-instance/2'),
        0, 0, 0, 6, ...ascii.encode('client'),
        0, 0, 0, 1, 0x63,
        0, 0, 0, 1, 0x73,
        0, 0, 0, 5, ...ascii.encode('files'),
        0, 0, 0, 1, 0x32, // 2
        0, 0, 0, 4, ...ascii.encode('/a b'),
        0, 0, 0, 6, 0xC3, 0xA9, ...ascii.encode('.vcd'), // é is two bytes
      ]);
    });

    // Expected values computed outside Dart, with Python's hmac module over
    // the same documented layout:
    //   f = [b'crux-single-instance/2', b'client', b'c', b's', <kind>,
    //        <count>, *items]
    //   m = b''.join(len(x).to_bytes(4, 'big') + x for x in f)
    //   hmac.new(b'token', m, hashlib.sha256).hexdigest()
    test('the proof is HMAC-SHA256 under the token over the message', () {
      expect(
        singleInstanceClientProof(
          token: 'token',
          clientNonce: 'c',
          serverNonce: 's',
          delivery: const SingleInstanceActivate(),
        ),
        'b2556534e32ebda6f4f34b813cb01820250a85ae0a2026b99b2dc7bcf5c0c91c',
      );
      expect(
        singleInstanceClientProof(
          token: 'token',
          clientNonce: 'c',
          serverNonce: 's',
          delivery: SingleInstanceFiles(const ['/a b', 'é.vcd']),
        ),
        'e5476eff0c1182a158fa1a2de083022c87e8d2652f004e4b72d08aa43a0be860',
      );
    });

    // Python: hmac.new(b'token', b'client:c:s:viewer://a',
    // hashlib.sha256).hexdigest()
    test('the first-version proof is unchanged', () {
      expect(
        singleInstanceClientProofV1(
          token: 'token',
          clientNonce: 'c',
          serverNonce: 's',
          link: 'viewer://a',
        ),
        '822951f68d5f0a31d63f90a36702ce01281005dc8744af58627da512d9bdda39',
      );
    });

    test('never starts as a first-version message does', () {
      final bytes = encodeSingleInstanceClientMessage(
        clientNonce: 'c',
        serverNonce: 's',
        delivery: const SingleInstanceLink('viewer://a'),
      );
      expect(bytes.take(4), [0, 0, 0, 22]);
      expect(utf8.decode(bytes.skip(4).take(22).toList()), isNot('client:'));
    });
  });

  group('no two deliveries share a proof', () {
    // Pairs a careless encoding would run together: a kind for another, a
    // separator inside an item for two items, an item split differently.
    final deliveries = <SingleInstanceDelivery>[
      const SingleInstanceLink('a'),
      SingleInstanceFiles(const ['a']),
      SingleInstanceFiles(const ['a b']),
      SingleInstanceFiles(const ['a', 'b']),
      SingleInstanceFiles(const ['ab']),
      SingleInstanceFiles(const ['a:b']),
      SingleInstanceFiles(const ['a', '']),
      SingleInstanceFiles(const ['', 'a']),
      SingleInstanceFiles(const ['a', 'b', 'c']),
      SingleInstanceFiles(const ['a b c']),
      SingleInstanceFiles(const ['activate']),
      const SingleInstanceLink('activate'),
      const SingleInstanceActivate(),
    ];

    /// The pairs of [deliveries] [encode] gives the same message.
    List<String> collisions(_Encoder encode) {
      final seen = <String, SingleInstanceDelivery>{};
      final found = <String>[];
      for (final delivery in deliveries) {
        final key = base64.encode(encode('c', 's', delivery));
        final earlier = seen[key];
        if (earlier != null) {
          found.add('$earlier = $delivery');
        } else {
          seen[key] = delivery;
        }
      }
      return found;
    }

    test('the canonical encoding keeps every delivery apart', () {
      expect(
        collisions(
          (c, s, d) => encodeSingleInstanceClientMessage(
            clientNonce: c,
            serverNonce: s,
            delivery: d,
          ),
        ),
        isEmpty,
      );
      final proofs = {
        for (final delivery in deliveries)
          singleInstanceClientProof(
            token: 'token',
            clientNonce: 'c',
            serverNonce: 's',
            delivery: delivery,
          ),
      };
      expect(proofs, hasLength(deliveries.length));
    });

    test('mutation: careless encodings are caught by the same cases', () {
      List<int> text(String s) => utf8.encode(s);
      final mutants = <String, _Encoder>{
        'joined with spaces': (c, s, d) => text(
          [
            'client',
            c,
            s,
            singleInstanceKindName(d),
            ...singleInstanceDeliveryItems(d),
          ].join(' '),
        ),
        'joined with colons, as the first version': (c, s, d) => text(
          'client:$c:$s:${singleInstanceKindName(d)}:'
          '${singleInstanceDeliveryItems(d).join(':')}',
        ),
        'items run together': (c, s, d) => [
          ..._field(singleInstanceKindName(d)),
          ..._field(singleInstanceDeliveryItems(d).join()),
        ],
        'kind left out': (c, s, d) => [
          ..._field('client'),
          ..._field(c),
          ..._field(s),
          for (final item in singleInstanceDeliveryItems(d)) ..._field(item),
        ],
      };
      for (final MapEntry(key: name, value: encode) in mutants.entries) {
        expect(collisions(encode), isNotEmpty, reason: name);
      }
    });
  });
}
