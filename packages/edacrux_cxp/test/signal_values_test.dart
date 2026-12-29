// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

// Cursor following and signal values, CXP §9.12 to §9.14 (specification
// revision 13). Every expected value comes from the specification text or a
// hand derivation written next to it, never from the code under test.

import 'dart:convert';

import 'package:edacrux_cxp/edacrux_cxp.dart';
import 'package:test/test.dart';

/// Decodes [payload] as [kind] after a JSON round trip, as a receiver would.
CxpMessage? _decode(String kind, Map<String, Object?> payload) =>
    decodeCxpMessage(
      kind,
      jsonDecode(jsonEncode(payload)) as Map<String, Object?>,
    );

Matcher get _malformed => throwsA(isA<FormatException>());

Map<String, Object?> _net(String path) => <String, Object?>{
  'kind': 'net',
  'path': path,
};

void main() {
  group('notify_cursor (§9.12)', () {
    test('round-trips through the decoder, with and without its optional '
        'fields', () {
      final full = NotifyCursor(
        time: CxpTime.parse('41250ps'),
        designId: '3f2a9c1d4e5b6708',
        traceId: 'tab-2',
      );
      expect(full.toJson(), <String, Object?>{
        'time': '41250ps',
        'design_id': '3f2a9c1d4e5b6708',
        'trace_id': 'tab-2',
      });
      expect(_decode(CxpMessageKind.notifyCursor, full.toJson()), full);

      final bare = NotifyCursor(time: CxpTime.ticks(42));
      expect(bare.toJson(), <String, Object?>{'time': '42'});
      expect(_decode(CxpMessageKind.notifyCursor, bare.toJson()), bare);
    });

    test('no cursor is the key with null, never an absent key', () {
      final none = NotifyCursor(time: null);
      expect(none.toJson(), <String, Object?>{'time': null});
      expect(none.toJson().containsKey('time'), isTrue);
      final decoded =
          _decode(CxpMessageKind.notifyCursor, <String, Object?>{'time': null})
              as NotifyCursor?;
      expect(decoded?.time, isNull);
    });

    test('names no element, so it is never a selection and an element '
        'filter never routes it', () {
      final cursor = NotifyCursor(time: CxpTime.parse('1ns'));
      expect(cursor.referencedElements, isEmpty);
      expect(
        cxpSubscribeToAll.any((s) => s.matches(cursor)),
        isTrue,
        reason: 'the default subscription carries cursor moves',
      );
      final filtered = CxpSubscription(
        messageKind: CxpMessageKind.notifyCursor,
        elementKinds: {ElementKind.signal},
      );
      expect(filtered.matches(cursor), isFalse);
      const byPath = CxpSubscription(
        messageKind: CxpMessageKind.notifyCursor,
        pathPrefix: 'top.',
      );
      expect(byPath.matches(cursor), isFalse);
    });

    test('unknown fields are ignored', () {
      expect(
        _decode(CxpMessageKind.notifyCursor, <String, Object?>{
          'time': '5ns',
          'future_field': <String, Object?>{'a': 1},
        }),
        NotifyCursor(time: CxpTime.parse('5ns')),
      );
    });

    test('each malformed payload of §9.12 is refused', () {
      void refused(Map<String, Object?> payload) => expect(
        () => _decode(CxpMessageKind.notifyCursor, payload),
        _malformed,
        reason: '$payload',
      );
      refused(<String, Object?>{}); // the key is required
      refused(<String, Object?>{'time': 42}); // a JSON number
      refused(<String, Object?>{'time': '4.2'}); // a fraction of a tick
      refused(<String, Object?>{'time': '5NS'}); // a unit in another case
      refused(<String, Object?>{'time': '5ns', 'trace_id': 7});
      refused(<String, Object?>{'time': '5ns', 'design_id': false});
      refused(<String, Object?>{'time': '5ns', 'trace_id': 'x' * 257});
    });

    test('a trace id of 256 characters is the limit, both ways', () {
      final id = 't' * kCxpTraceIdMaxLength;
      expect(
        (_decode(CxpMessageKind.notifyCursor, <String, Object?>{
                  'time': '1s',
                  'trace_id': id,
                })
                as NotifyCursor?)
            ?.traceId,
        id,
      );
      expect(
        () => NotifyCursor(time: null, traceId: '${id}t'),
        throwsArgumentError,
      );
    });

    test('a sender coalesces to one message per 100 ms', () {
      expect(kCxpCursorMinInterval, const Duration(milliseconds: 100));
    });
  });

  group('request_signal_values (§9.13)', () {
    // The example of §9.13, as JSON.
    final example = <String, Object?>{
      'time': '41250ps',
      'elements': [
        _net('picorv32.genblk2.pcpi_div.pcpi_rd'),
        _net('picorv32.mem_addr[7:0]'),
      ],
      'design_id': '3f2a9c1d4e5b6708',
      'trace_id': 'tab-2',
      'radix_hint': 'hex',
    };

    test("the specification's example decodes and encodes to itself", () {
      final request =
          _decode(CxpMessageKind.requestSignalValues, example)!
              as RequestSignalValues;
      expect(request.time, CxpTime.parse('41250ps'));
      expect(request.elements.map((e) => e.path), <String>[
        'picorv32.genblk2.pcpi_div.pcpi_rd',
        'picorv32.mem_addr[7:0]',
      ]);
      expect(request.radixHint, 'hex');
      expect(request.root, isNull);
      expect(request.toJson(), example);
      expect(request.kind, 'request_signal_values');
    });

    test('a root, including the empty root, round-trips', () {
      for (final root in <String>['testbench.uut', '']) {
        final request = RequestSignalValues(
          time: CxpTime.ticks(3),
          elements: const [ElementId(kind: ElementKind.signal, path: 'a.b')],
          root: root,
        );
        expect(request.toJson()['root'], root);
        expect(
          _decode(CxpMessageKind.requestSignalValues, request.toJson()),
          request,
        );
      }
    });

    test('is directed: its elements are not referenced elements, so no '
        'subscription routes it', () {
      final request = RequestSignalValues(
        time: CxpTime.parse('1ns'),
        elements: const [ElementId(kind: ElementKind.net, path: 'top.a')],
      );
      expect(request.referencedElements, isEmpty);
      expect(cxpSubscribeToAll.any((s) => s.matches(request)), isFalse);
    });

    test('an element of another kind is not malformed', () {
      final request =
          _decode(CxpMessageKind.requestSignalValues, <String, Object?>{
                'time': '1ns',
                'elements': [
                  {'kind': 'rule', 'path': 'W-001'},
                  {'kind': 'widget', 'path': 'x'},
                ],
              })!
              as RequestSignalValues;
      expect(request.elements.map((e) => e.kind.name), ['rule', 'widget']);
    });

    test('unknown fields are ignored', () {
      final request = _decode(
        CxpMessageKind.requestSignalValues,
        <String, Object?>{...example, 'window': 3},
      );
      expect(request, isA<RequestSignalValues>());
    });

    test('each malformed payload of §9.13 is refused', () {
      final ok = <String, Object?>{
        'time': '1ns',
        'elements': [_net('top.a')],
      };
      void refused(Map<String, Object?> payload, String why) => expect(
        () => _decode(CxpMessageKind.requestSignalValues, payload),
        _malformed,
        reason: why,
      );
      refused(<String, Object?>{'elements': ok['elements']}, 'no time');
      refused(<String, Object?>{...ok, 'time': null}, 'time null');
      refused(<String, Object?>{...ok, 'time': 1000}, 'time a number');
      refused(<String, Object?>{...ok, 'time': '1e3ns'}, 'an exponent');
      refused(<String, Object?>{'time': '1ns'}, 'no elements');
      refused(<String, Object?>{...ok, 'elements': _net('a')}, 'not an array');
      refused(<String, Object?>{...ok, 'elements': <Object?>[]}, 'empty');
      refused(<String, Object?>{
        ...ok,
        'elements': [for (var i = 0; i < 257; i++) _net('top.n$i')],
      }, '257 elements');
      refused(<String, Object?>{
        ...ok,
        'elements': ['top.a'],
      }, 'an entry that is not an object');
      refused(<String, Object?>{
        ...ok,
        'elements': [
          {'kind': 'net'},
        ],
      }, 'an entry without a path');
      refused(<String, Object?>{
        ...ok,
        'elements': [
          {'kind': '', 'path': 'top.a'},
        ],
      }, 'an empty kind');
      refused(<String, Object?>{
        ...ok,
        'elements': [_net('')],
      }, 'an empty path');
      refused(<String, Object?>{
        ...ok,
        'elements': [_net('p' * 1025)],
      }, 'a 1,025-unit path');
      refused(<String, Object?>{...ok, 'design_id': 1}, 'design_id a number');
      refused(<String, Object?>{...ok, 'trace_id': true}, 'trace_id a bool');
      refused(<String, Object?>{...ok, 'root': 3}, 'root a number');
      refused(<String, Object?>{...ok, 'radix_hint': 16}, 'radix_hint');
      refused(<String, Object?>{
        ...ok,
        'trace_id': 't' * 257,
      }, 'a 257-character trace_id');
      refused(<String, Object?>{...ok, 'root': 'r' * 1025}, 'a long root');
    });

    test('the bounds are accepted at their limits', () {
      final request =
          _decode(CxpMessageKind.requestSignalValues, <String, Object?>{
                'time': '1ns',
                'elements': [
                  _net('p' * kCxpSignalPathMaxLength),
                  for (var i = 1; i < kCxpSignalValuesMaxElements; i++)
                    _net('top.n$i'),
                ],
                'root': 'r' * kCxpSignalRootMaxLength,
                'trace_id': 't' * kCxpTraceIdMaxLength,
              })!
              as RequestSignalValues;
      expect(request.elements, hasLength(256));
      expect(kCxpSignalValuesMaxElements, 256);
      expect(kCxpSignalPathMaxLength, 1024);
    });

    test('a sender cannot build a request §9.13 calls malformed', () {
      final time = CxpTime.parse('1ns');
      expect(
        () => RequestSignalValues(time: time, elements: const []),
        throwsArgumentError,
      );
      expect(
        () => RequestSignalValues(
          time: time,
          elements: [
            for (var i = 0; i < 257; i++)
              ElementId(kind: ElementKind.net, path: 'top.n$i'),
          ],
        ),
        throwsArgumentError,
      );
      expect(
        () => RequestSignalValues(
          time: time,
          elements: const [ElementId(kind: ElementKind.net, path: '')],
        ),
        throwsArgumentError,
      );
      expect(
        () => RequestSignalValues(
          time: time,
          elements: const [ElementId(kind: ElementKind.net, path: 'a')],
          traceId: 't' * 257,
        ),
        throwsArgumentError,
      );
      expect(
        () => RequestSignalValues(
          time: time,
          elements: const [ElementId(kind: ElementKind.net, path: 'a')],
          root: 'r' * 1025,
        ),
        throwsArgumentError,
      );
    });
  });

  group('request_signal_values_ack (§9.14)', () {
    // The example of §9.14, as JSON.
    final example = <String, Object?>{
      'in_reply_to': 'm-1',
      'honored': true,
      'time': '41250ps',
      'root': 'testbench.uut',
      'trace_id': 'tab-2',
      'values': [
        {
          'path': 'picorv32.genblk2.pcpi_div.pcpi_rd',
          'state': 'known',
          'value': '0000beef',
          'radix': 'hex',
          'width': 32,
        },
        {
          'path': 'picorv32.mem_addr[7:0]',
          'state': 'x',
          'value': 'x4',
          'radix': 'hex',
          'width': 8,
        },
      ],
    };

    test("the specification's example decodes and encodes to itself", () {
      final ack =
          _decode(CxpMessageKind.requestSignalValuesAck, example)!
              as RequestSignalValuesAck;
      expect(ack.honored, isTrue);
      expect(ack.time, CxpTime.parse('41250ps'));
      expect(ack.root, 'testbench.uut');
      expect(ack.values.first.value, '0000beef');
      expect(ack.values.last.state, CxpSignalState.x);
      expect(ack.toJson(), example);
    });

    test('a decline carries only its reason, whatever else it holds', () {
      final ack =
          _decode(CxpMessageKind.requestSignalValuesAck, <String, Object?>{
                'in_reply_to': 'm-2',
                'honored': false,
                'reason': 'no trace open',
                'time': 'not a time',
                'values': 'nonsense',
              })!
              as RequestSignalValuesAck;
      expect(ack.honored, isFalse);
      expect(ack.reason, 'no trace open');
      expect(ack.values, isEmpty);
      expect(ack.toJson(), <String, Object?>{
        'in_reply_to': 'm-2',
        'honored': false,
        'reason': 'no trace open',
      });
      expect(
        RequestSignalValuesAck.declined(inReplyTo: 'm-2').toJson(),
        <String, Object?>{'in_reply_to': 'm-2', 'honored': false},
      );
    });

    test('unread states carry no value, and a state this build does not '
        'know is kept and read as unavailable', () {
      final ack =
          _decode(CxpMessageKind.requestSignalValuesAck, <String, Object?>{
                'in_reply_to': 'm-3',
                'honored': true,
                'time': '7',
                'values': [
                  {'path': 'top.a', 'state': 'unknown_path'},
                  {'path': 'top.b', 'state': 'ambiguous_path'},
                  {'path': 'top.c', 'state': 'unavailable'},
                  {'path': 'top.d', 'state': 'sampled', 'value': 3},
                ],
              })!
              as RequestSignalValuesAck;
      expect(ack.root, isNull, reason: 'no value was read, so no root');
      expect(ack.values.map((v) => v.isRead), everyElement(isFalse));
      expect(ack.values.last.state, 'sampled');
      expect(ack.values.last.effectiveState, CxpSignalState.unavailable);
      expect(ack.values.last.toJson(), <String, Object?>{
        'path': 'top.d',
        'state': 'sampled',
      });
    });

    test('each malformed acknowledgement of §9.14 is refused', () {
      final ok = Map<String, Object?>.of(example);
      Map<String, Object?> withValue(Map<String, Object?> value) =>
          <String, Object?>{
            ...ok,
            'values': [value],
          };
      final good = <String, Object?>{
        'path': 'top.a',
        'state': 'known',
        'value': '0f',
        'radix': 'hex',
        'width': 8,
      };
      void refused(Map<String, Object?> payload, String why) => expect(
        () => _decode(CxpMessageKind.requestSignalValuesAck, payload),
        _malformed,
        reason: why,
      );
      refused(<String, Object?>{...ok}..remove('in_reply_to'), 'no reply id');
      refused(<String, Object?>{...ok, 'honored': 'yes'}, 'honored a string');
      refused(<String, Object?>{...ok}..remove('time'), 'honoured, no time');
      refused(<String, Object?>{...ok, 'time': 41250}, 'time a number');
      refused(<String, Object?>{...ok}..remove('values'), 'no values');
      refused(<String, Object?>{...ok, 'values': 'x'}, 'values not an array');
      refused(<String, Object?>{
        ...ok,
        'values': ['top.a'],
      }, 'a value not an object');
      refused(withValue({...good}..remove('path')), 'a value without a path');
      refused(withValue({...good, 'state': 1}), 'a state not a string');
      refused(withValue({...good}..remove('width')), 'read, no width');
      refused(withValue({...good}..remove('radix')), 'read, no radix');
      refused(withValue({...good}..remove('value')), 'read, no value');
      refused(withValue({...good, 'width': 0}), 'width 0');
      refused(withValue({...good, 'width': 8.0}), 'width not an integer');
      refused(withValue({...good, 'state': 'x'}), 'digits say known');
      refused(withValue({...good, 'value': '0F'}), 'an uppercase digit');
      refused(withValue({...good, 'value': 'f'}), 'one digit for 8 bits');
      refused(
        withValue({...good, 'radix': 'ascii', 'value': 'v' * 1025}),
        'a 1,025-character value in an unregistered radix',
      );
      refused(<String, Object?>{...ok}..remove('root'), 'read, no root');
      refused(<String, Object?>{...ok, 'root': 4}, 'root not a string');
    });

    test('a sender cannot build an acknowledgement §9.14 calls malformed', () {
      expect(
        () => RequestSignalValuesAck(inReplyTo: 'm', honored: true),
        throwsArgumentError,
        reason: 'an honoured ack names its time',
      );
      expect(
        () => RequestSignalValuesAck(
          inReplyTo: 'm',
          honored: true,
          time: CxpTime.parse('1ns'),
          values: [
            CxpSignalValue.fromBits(
              path: 'top.a',
              bits: '1',
              radix: CxpSignalRadix.binary,
            ),
          ],
        ),
        throwsArgumentError,
        reason: 'a read value needs the root',
      );
      expect(
        () => CxpSignalValue.read(
          path: 'top.a',
          state: 'unknown_path',
          value: '1',
          radix: 'binary',
          width: 1,
        ),
        throwsArgumentError,
      );
      expect(
        () => CxpSignalValue.unread(path: 'top.a', state: 'known'),
        throwsArgumentError,
      );
      expect(
        () => CxpSignalValue.read(
          path: 'top.a',
          state: 'known',
          value: '2',
          radix: 'binary',
          width: 1,
        ),
        throwsArgumentError,
      );
    });

    test('answers: one value per element, in order, each with its path', () {
      final request = RequestSignalValues(
        time: CxpTime.parse('1ns'),
        elements: const [
          ElementId(kind: ElementKind.net, path: 'top.a'),
          ElementId(kind: ElementKind.net, path: 'top.b'),
        ],
      );
      RequestSignalValuesAck ackOf(List<String> paths) =>
          RequestSignalValuesAck(
            inReplyTo: 'm',
            honored: true,
            time: CxpTime.parse('1ns'),
            values: [
              for (final p in paths)
                CxpSignalValue.unread(path: p, state: 'unknown_path'),
            ],
          );
      expect(ackOf(['top.a', 'top.b']).answers(request), isTrue);
      expect(ackOf(['top.b', 'top.a']).answers(request), isFalse);
      expect(ackOf(['top.a']).answers(request), isFalse);
      expect(ackOf(['top.a', 'top.b', 'top.c']).answers(request), isFalse);
      expect(
        RequestSignalValuesAck.declined(inReplyTo: 'm').answers(request),
        isFalse,
      );
    });
  });

  group('value encoding (§9.14.1)', () {
    String? encoded(String bits, String radix) =>
        CxpSignalValue.fromBits(path: 'p', bits: bits, radix: radix).value;
    String stateOf(String bits) =>
        CxpSignalValue.fromBits(path: 'p', bits: bits, radix: 'hex').state;

    test('a known byte in every registered radix', () {
      // 0000_1111 = 15. Octal groups from the least significant bit:
      // 111 = 7, 001 = 1, 00 = 0.
      expect(encoded('00001111', 'binary'), '00001111');
      expect(encoded('00001111', 'octal'), '017');
      expect(encoded('00001111', 'hex'), '0f');
      expect(encoded('00001111', 'unsigned'), '15');
      expect(encoded('00001111', 'signed'), '15');
      // 1111_1111 = 255, or -1 in two's complement over 8 bits; octal
      // 111 = 7, 111 = 7, 11 = 3.
      expect(encoded('11111111', 'octal'), '377');
      expect(encoded('11111111', 'hex'), 'ff');
      expect(encoded('11111111', 'unsigned'), '255');
      expect(encoded('11111111', 'signed'), '-1');
      // 1000_0000 is the most negative 8-bit value.
      expect(encoded('10000000', 'signed'), '-128');
      expect(encoded('00000000', 'unsigned'), '0');
      expect(encoded('00000000', 'signed'), '0');
      expect(stateOf('00001111'), CxpSignalState.known);
    });

    test('a width that is not a multiple of the group leaves the top digit '
        'the remaining bits', () {
      // 1_0101: hex 0101 = 5 under a top digit of 1; octal 101 = 5 under 10.
      expect(encoded('10101', 'hex'), '15');
      expect(encoded('10101', 'octal'), '25');
      // One bit.
      expect(encoded('1', 'hex'), '1');
      expect(encoded('1', 'signed'), '-1');
      expect(encoded('1', 'unsigned'), '1');
    });

    test('the x and z digit rule: all z is z, any other unknown bit is x', () {
      // 0x01: the low group of three holds the x, the top group is 0.
      expect(encoded('0x01', 'binary'), '0x01');
      expect(encoded('0x01', 'hex'), 'x');
      expect(encoded('0x01', 'octal'), '0x');
      expect(encoded('0x01', 'unsigned'), 'x');
      expect(stateOf('0x01'), CxpSignalState.x);
      expect(encoded('zzzz', 'hex'), 'z');
      expect(encoded('zzzz', 'signed'), 'z');
      expect(stateOf('zzzz'), CxpSignalState.z);
      // A group mixing z with known bits is x, and so is the state.
      expect(encoded('zz01', 'hex'), 'x');
      expect(encoded('zzzz0001', 'hex'), 'z1');
      expect(stateOf('zzzz0001'), CxpSignalState.x);
      // §9.14's example: x in the high nibble, 4 in the low one.
      expect(encoded('0x000100', 'hex'), 'x4');
    });

    test('a nine-valued signal is read as bits first', () {
      // L -> 0, H -> 1, Z -> z, U W X - -> x; either case.
      expect(encoded('LH', 'binary'), '01');
      expect(encoded('HLZ', 'binary'), '10z');
      expect(encoded('UWX-', 'binary'), 'xxxx');
      expect(encoded('hl', 'binary'), '10');
      expect(stateOf('LHHL'), CxpSignalState.known);
    });

    test('wider than 1,024 characters goes to hex, then unavailable', () {
      final wide = CxpSignalValue.fromBits(
        path: 'p',
        bits: '1' * 1025,
        radix: 'binary',
      );
      // ceil(1025 / 4) = 257 hex digits: a top digit of one bit, then 256 f.
      expect(wide.radix, 'hex');
      expect(wide.value, '1${'f' * 256}');
      expect(wide.width, 1025);
      final widest = CxpSignalValue.fromBits(
        path: 'p',
        bits: '1' * 4097,
        radix: 'binary',
      );
      // ceil(4097 / 4) = 1025 digits: over the limit even in hex.
      expect(widest.state, CxpSignalState.unavailable);
      expect(widest.isRead, isFalse);
      final limit = CxpSignalValue.fromBits(
        path: 'p',
        bits: '0' * 4096,
        radix: 'hex',
      );
      expect(limit.value, '0' * 1024);
    });

    test('an empty vector, another character or an unregistered radix is '
        'an ArgumentError', () {
      expect(
        () => CxpSignalValue.fromBits(path: 'p', bits: '', radix: 'hex'),
        throwsArgumentError,
      );
      expect(
        () => CxpSignalValue.fromBits(path: 'p', bits: '012', radix: 'hex'),
        throwsArgumentError,
      );
      expect(
        () => CxpSignalValue.fromBits(path: 'p', bits: '01', radix: 'ascii'),
        throwsArgumentError,
      );
    });

    test('cxpSignalValueProblem: what a value must be for its radix, width '
        'and state', () {
      String? problem(String state, String value, String radix, int width) =>
          cxpSignalValueProblem(
            state: state,
            value: value,
            radix: radix,
            width: width,
          );
      // Accepted.
      expect(problem('known', '0f', 'hex', 8), isNull);
      expect(problem('x', 'x4', 'hex', 8), isNull);
      expect(problem('z', 'zz', 'hex', 8), isNull);
      expect(problem('x', 'z1', 'hex', 8), isNull);
      expect(problem('known', '15', 'hex', 5), isNull);
      expect(problem('known', '377', 'octal', 8), isNull);
      expect(problem('x', '0x01', 'binary', 4), isNull);
      expect(problem('known', '255', 'unsigned', 8), isNull);
      expect(problem('known', '-128', 'signed', 8), isNull);
      expect(problem('known', '127', 'signed', 8), isNull);
      expect(problem('x', 'x', 'signed', 8), isNull);
      expect(problem('z', 'z', 'unsigned', 8), isNull);
      expect(problem('known', 'anything', 'ascii', 3), isNull);
      // Refused.
      expect(problem('known', '0f', 'hex', 0), isNotNull, reason: 'width 0');
      expect(problem('known', '', 'ascii', 1), isNotNull, reason: 'empty');
      expect(problem('known', 'f', 'hex', 8), isNotNull, reason: 'digits');
      expect(problem('known', '0F', 'hex', 8), isNotNull, reason: 'case');
      expect(problem('known', '0g', 'hex', 8), isNotNull, reason: 'alphabet');
      expect(problem('known', '25', 'hex', 5), isNotNull, reason: 'top digit');
      expect(problem('known', '8', 'octal', 3), isNotNull, reason: 'octal 8');
      expect(problem('known', '012', 'binary', 3), isNotNull);
      expect(problem('x', '0f', 'hex', 8), isNotNull, reason: 'known digits');
      expect(problem('known', 'x4', 'hex', 8), isNotNull, reason: 'an x');
      expect(problem('x', 'zz', 'hex', 8), isNotNull, reason: 'all z');
      expect(problem('z', 'z1', 'hex', 8), isNotNull, reason: 'not all z');
      expect(problem('known', '007', 'unsigned', 8), isNotNull);
      expect(problem('known', '256', 'unsigned', 8), isNotNull);
      expect(problem('known', '-1', 'unsigned', 8), isNotNull);
      expect(problem('known', '128', 'signed', 8), isNotNull);
      expect(problem('known', '-129', 'signed', 8), isNotNull);
      expect(problem('known', '-0', 'signed', 8), isNotNull);
      expect(problem('known', 'x', 'unsigned', 8), isNotNull);
      expect(problem('x', '0', 'unsigned', 8), isNotNull);
      expect(problem('z', 'x', 'signed', 8), isNotNull);
      expect(problem('known', 'v' * 1025, 'ascii', 8), isNotNull);
    });

    test('every value fromBits makes is one cxpSignalValueProblem accepts', () {
      const vectors = <String>[
        '0',
        '1',
        'x',
        'z',
        '10101',
        '0x01',
        'zzzz0001',
        '11111111',
        '10000000',
        'zzzzzzzzz',
        '1x0z1x0z1',
      ];
      for (final bits in vectors) {
        for (final radix in CxpSignalRadix.registered) {
          final v = CxpSignalValue.fromBits(
            path: 'p',
            bits: bits,
            radix: radix,
          );
          expect(
            cxpSignalValueProblem(
              state: v.state,
              value: v.value!,
              radix: v.radix!,
              width: v.width!,
            ),
            isNull,
            reason: '$bits in $radix is ${v.value}',
          );
        }
      }
    });
  });

  group('path matching (§9.13.2)', () {
    // A testbench holding picorv32 as `uut`, with the child's port and the
    // parent's net of the same name (`pcpi_rd`), as the §9.13.2 rationale
    // describes.
    const trace = <String>[
      'testbench.clk',
      'testbench.resetn',
      'testbench.tb_only',
      'testbench.uut.clk',
      'testbench.uut.resetn',
      'testbench.uut.mem_addr',
      'testbench.uut.pcpi_rd',
      'testbench.uut.genblk2.pcpi_div.pcpi_rd',
    ];

    test('cxpSplitSignalPath: dots separate, except in brackets and in an '
        'escaped identifier', () {
      expect(cxpSplitSignalPath('top.cpu.alu'), ['top', 'cpu', 'alu']);
      expect(cxpSplitSignalPath(r'top.\a.b .q'), ['top', 'a.b', 'q']);
      expect(cxpSplitSignalPath('top.mem[a.b].x'), ['top', 'mem[a.b]', 'x']);
      expect(cxpSplitSignalPath('top.genblk1[3].sum'), [
        'top',
        'genblk1[3]',
        'sum',
      ]);
      expect(cxpSplitSignalPath('top..q'), ['top', 'q']);
      expect(cxpSplitSignalPath('a/b.c'), ['a/b', 'c'], reason: 'no /');
      expect(cxpSplitSignalPath(r'top.\esc'), ['top', 'esc']);
    });

    test('the root serving the most paths is chosen, and the parent net is '
        'never read from the child port of the same name', () {
      final result = matchCxpSignalPaths(
        paths: const [
          'picorv32.clk',
          'picorv32.genblk2.pcpi_div.pcpi_rd',
          'picorv32.pcpi_rd',
          'picorv32.nothing',
          'picorv32',
        ],
        traceSignals: trace,
      );
      // Roots: clk {testbench, testbench.uut}; pcpi_div's port {uut};
      // pcpi_rd {uut, uut.genblk2.pcpi_div}. uut serves three paths.
      expect(result.root, 'testbench.uut');
      expect(result.matches.map((m) => m.traceSignal), [
        'testbench.uut.clk',
        'testbench.uut.genblk2.pcpi_div.pcpi_rd',
        'testbench.uut.pcpi_rd',
        null,
        null,
      ]);
      expect(result.matches.map((m) => m.outcome), [
        CxpSignalPathOutcome.matched,
        CxpSignalPathOutcome.matched,
        CxpSignalPathOutcome.matched,
        CxpSignalPathOutcome.unknownPath,
        CxpSignalPathOutcome.unknownPath,
      ]);
    });

    test('a path only under another root is unknown, never read there', () {
      final result = matchCxpSignalPaths(
        paths: const [
          'picorv32.clk',
          'picorv32.genblk2.pcpi_div.pcpi_rd',
          'picorv32.pcpi_rd',
          'picorv32.tb_only',
        ],
        traceSignals: trace,
      );
      // testbench serves clk and tb_only (2); testbench.uut serves three.
      expect(result.root, 'testbench.uut');
      expect(result.matches.last.outcome, CxpSignalPathOutcome.unknownPath);
    });

    test('a tie between roots is ambiguous, never a guess, and a given root '
        'settles it', () {
      const paths = ['picorv32.clk', 'picorv32.resetn'];
      final tied = matchCxpSignalPaths(paths: paths, traceSignals: trace);
      expect(tied.root, isNull);
      expect(
        tied.matches.map((m) => m.outcome),
        everyElement(CxpSignalPathOutcome.ambiguousPath),
      );
      final uut = matchCxpSignalPaths(
        paths: paths,
        traceSignals: trace,
        root: 'testbench.uut',
      );
      expect(uut.root, 'testbench.uut');
      expect(uut.matches.map((m) => m.traceSignal), [
        'testbench.uut.clk',
        'testbench.uut.resetn',
      ]);
      final tb = matchCxpSignalPaths(
        paths: paths,
        traceSignals: trace,
        root: 'testbench',
      );
      expect(tb.matches.first.traceSignal, 'testbench.clk');
    });

    test('a given root that serves a path not at all makes it unknown', () {
      final result = matchCxpSignalPaths(
        paths: const ['picorv32.genblk2.pcpi_div.pcpi_rd'],
        traceSignals: trace,
        root: 'testbench',
      );
      expect(result.root, 'testbench');
      expect(result.matches.single.outcome, CxpSignalPathOutcome.unknownPath);
    });

    test('the empty root is the trace top level; a design-rooted trace '
        'roots at the top name', () {
      final bare = matchCxpSignalPaths(
        paths: const ['top.genblk2.x', 'top.y'],
        traceSignals: const ['genblk2.x', 'y'],
      );
      expect(bare.root, '');
      expect(bare.matches.map((m) => m.traceSignal), ['genblk2.x', 'y']);
      expect(
        matchCxpSignalPaths(
          paths: const ['top.y'],
          traceSignals: const ['genblk2.x', 'y'],
          root: '',
        ).matches.single.traceSignal,
        'y',
      );
      final named = matchCxpSignalPaths(
        paths: const ['picorv32.clk'],
        traceSignals: const ['picorv32.clk', 'picorv32.mem_addr'],
      );
      expect(named.root, 'picorv32');
      expect(named.matches.single.traceSignal, 'picorv32.clk');
    });

    test('one path alone infers its own root, and the root says so', () {
      // §9.13.2: an inferred root is a majority of the request's own paths.
      // A single path whose tail exists only inside a submodule infers it;
      // the acknowledgement's root is what lets a requester see that.
      final result = matchCxpSignalPaths(
        paths: const ['top.q'],
        traceSignals: const ['tb.uut.sub.q'],
      );
      expect(result.root, 'tb.uut.sub');
      expect(result.matches.single.traceSignal, 'tb.uut.sub.q');
    });

    test('escaped identifiers and bracketed segments match by segment, and '
        'a chosen root is written back so it reads the same', () {
      final result = matchCxpSignalPaths(
        paths: const [r'top.\cnt.q ', 'top.mem[a.b]', 'top.clk'],
        traceSignals: const [
          r'tb.\u.0 .\cnt.q ',
          r'tb.\u.0 .mem[a.b]',
          r'tb.\u.0 .clk',
        ],
      );
      expect(result.root, r'tb.\u.0 ');
      expect(
        result.matches.map((m) => m.outcome),
        everyElement(CxpSignalPathOutcome.matched),
      );
      // The written root, sent back, selects the same root.
      final again = matchCxpSignalPaths(
        paths: const ['top.clk'],
        traceSignals: const [r'tb.\u.0 .clk', 'tb.clk'],
        root: result.root,
      );
      expect(again.matches.single.traceSignal, r'tb.\u.0 .clk');
    });

    test('a bit or part select resolves against the vector, and a select in '
        "the trace's own name matches as written", () {
      final result = matchCxpSignalPaths(
        paths: const [
          'picorv32.mem_addr[7:0]',
          'picorv32.mem_addr[3]',
          'picorv32.clk',
        ],
        traceSignals: trace,
      );
      expect(result.root, 'testbench.uut');
      expect(result.matches[0].traceSignal, 'testbench.uut.mem_addr');
      expect(
        (result.matches[0].selectFrom, result.matches[0].selectTo),
        (
          7,
          0,
        ),
      );
      expect(
        (result.matches[1].selectFrom, result.matches[1].selectTo),
        (
          3,
          3,
        ),
      );
      expect(result.matches[2].selectFrom, isNull);

      final literal = matchCxpSignalPaths(
        paths: const ['top.data[7:0]'],
        traceSignals: const ['tb.data[7:0]', 'tb.data'],
      );
      expect(literal.matches.single.traceSignal, 'tb.data[7:0]');
      expect(literal.matches.single.selectFrom, isNull);
    });
  });
}
