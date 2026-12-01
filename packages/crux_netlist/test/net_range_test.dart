// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

// A net's declared range: Yosys's `offset` and `upto`, and the index the
// source gives each bit.
//
// The documents below are what Yosys 0.70's `write_json` writes, after
// `read_verilog; proc`, for
//
//   module m(input [0:7] b, input [31:2] a, output [3:0] y, output [0:3] z);
//     assign y = ~a[5:2];
//     assign z = b[2:5];
//   endmodule
//
// trimmed to the nets. The expected indices are derived by hand from the
// format: `bits` is least significant first; a bit at position p has index
// `offset + p`, or `offset + width - 1 - p` when `upto` is set (Yosys's
// RTLIL::Wire::to_hdl_index). So `a`'s bits 10..39 are a[2]..a[31], and
// `b`'s bits 2..9 are b[7]..b[0]; `z = b[2:5]` makes z's bits 4..7, which
// are b[5]..b[2].

import 'package:crux_netlist/crux_netlist.dart';
import 'package:test/test.dart';

Net _net(String name, Map<String, Object?> json) => Net.fromJson(name, json);

void main() {
  final a = _net('a', <String, Object?>{
    'hide_name': 0,
    'bits': <Object>[for (var i = 10; i <= 39; i++) i],
    'offset': 2,
  });
  final b = _net('b', <String, Object?>{
    'hide_name': 0,
    'bits': <Object>[2, 3, 4, 5, 6, 7, 8, 9],
    'upto': 1,
  });
  final y = _net('y', <String, Object?>{
    'hide_name': 0,
    'bits': <Object>[40, 41, 42, 43],
  });

  group('the declared range is read', () {
    test('offset 2 for [31:2]', () {
      expect(a.offset, 2);
      expect(a.upto, isFalse);
      expect(a.declaredRange, '[31:2]');
    });

    test('up-to for [0:7]', () {
      expect(b.offset, 0);
      expect(b.upto, isTrue);
      expect(b.declaredRange, '[0:7]');
    });

    test('neither, for [3:0]', () {
      expect(y.offset, 0);
      expect(y.upto, isFalse);
      expect(y.declaredRange, '[3:0]');
    });

    test('a wrong-typed offset or upto is a FormatException naming it', () {
      expect(
        () => _net('n', <String, Object?>{
          'bits': <Object>[2],
          'offset': '2',
        }),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('"offset"'),
          ),
        ),
      );
      expect(
        () => _net('n', <String, Object?>{
          'bits': <Object>[2],
          'upto': 'yes',
        }),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('"upto"'),
          ),
        ),
      );
    });
  });

  group('the index the source gives each bit', () {
    test('[31:2]: position p is index p + 2', () {
      expect(a.hdlIndex(0), 2);
      expect(a.hdlIndex(3), 5);
      expect(a.hdlIndex(29), 31);
      // a[5:2] is the $not's A, bits 10..13: positions 0..3.
      expect(a.positionOf(2), 0);
      expect(a.positionOf(5), 3);
      expect(a.positionOf(31), 29);
      expect(a.positionOf(1), isNull);
      expect(a.positionOf(32), isNull);
    });

    test('[0:7]: position p is index 7 - p', () {
      expect(b.hdlIndex(0), 7);
      expect(b.hdlIndex(7), 0);
      // z = b[2:5] is bits 4..7 of the netlist, b's positions 2..5.
      expect(b.positionOf(5), 2);
      expect(b.positionOf(2), 5);
      expect(b.bits[b.positionOf(5)!], const NetBit(4));
      expect(b.bits[b.positionOf(2)!], const NetBit(7));
      expect(b.positionOf(8), isNull);
      expect(b.positionOf(-1), isNull);
    });

    test('[3:0]: position and index agree', () {
      for (var i = 0; i < 4; i++) {
        expect(y.hdlIndex(i), i);
        expect(y.positionOf(i), i);
      }
      expect(y.positionOf(4), isNull);
    });
  });

  group('the range survives a round trip and counts for equality', () {
    test('toJson writes offset and upto as Yosys does, only when set', () {
      expect(a.toJson()['offset'], 2);
      expect(a.toJson().containsKey('upto'), isFalse);
      expect(b.toJson()['upto'], 1);
      expect(b.toJson().containsKey('offset'), isFalse);
      expect(y.toJson().containsKey('offset'), isFalse);
      expect(y.toJson().containsKey('upto'), isFalse);
      for (final net in <Net>[a, b, y]) {
        expect(Net.fromJson(net.name, net.toJson()), net);
      }
    });

    test('another offset or direction is another net', () {
      expect(a.copyWith(offset: 0), isNot(a));
      expect(b.copyWith(upto: false), isNot(b));
      expect(a.copyWith(offset: 0).hdlIndex(0), 0);
      expect(a.copyWith(), a);
    });
  });
}
