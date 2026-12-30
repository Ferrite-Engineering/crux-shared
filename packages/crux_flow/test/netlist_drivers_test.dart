// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:crux_flow/crux_flow.dart';
import 'package:test/test.dart';

/// A hand-written one-module design: a flip-flop `ff` (Q on bit 10), a LUT
/// `lut` (O on bit 11), a carry `co` whose port directions are not written
/// (CO on bit 12), and nets over them. Every expectation below is read off
/// this literal.
String _design() => jsonEncode({
  'creator': 'hand-written',
  'modules': {
    't': {
      'attributes': {'top': '1'},
      'cells': {
        'ff': {
          'type': 'SB_DFF',
          'port_directions': {'C': 'input', 'D': 'input', 'Q': 'output'},
          'connections': {
            'C': [2],
            'D': [11],
            'Q': [10],
          },
        },
        'lut': {
          'type': 'SB_LUT4',
          'port_directions': {'I0': 'input', 'I1': 'input', 'O': 'output'},
          'connections': {
            'I0': [10],
            'I1': [3],
            'O': [11],
          },
        },
        'co': {
          'type': r'$_CARRY_',
          'connections': {
            'A': [10],
            'CO': [12],
          },
        },
      },
      'netnames': {
        // One bit each.
        'q': {
          'hide_name': 0,
          'bits': [10],
          'attributes': <String, Object?>{},
        },
        'in': {
          'hide_name': 0,
          'bits': [3],
          'attributes': <String, Object?>{},
        },
        // A bus naming a flip-flop's, a LUT's and a carry's output together,
        // with a constant: what Yosys writes for a LUT's input bus.
        'bus': {
          'hide_name': 0,
          'bits': ['0', 10, 11, 12],
          'attributes': <String, Object?>{},
        },
        // Declared [5:2]: bit 2 is the first.
        'hi': {
          'hide_name': 0,
          'bits': [11, 10, 12, 3],
          'offset': 2,
          'attributes': <String, Object?>{},
        },
        // Declared [0:3]: bit 0 is the last.
        'up': {
          'hide_name': 0,
          'bits': [11, 10, 12, 3],
          'upto': 1,
          'attributes': <String, Object?>{},
        },
        // A one-bit net whose own name carries a select, as LibreLane writes
        // them; it shadows `hi[3]`'s reading only for its own name.
        'sum_q[23]': {
          'hide_name': 0,
          'bits': [11],
          'attributes': <String, Object?>{},
        },
      },
    },
  },
});

void main() {
  final index = NetlistSrcIndex.parse(_design());

  group('driverOfNet', () {
    test('a one-bit net names its driver and port', () {
      expect(index.driverOfNet('q'), (cell: 'ff', port: 'Q'));
    });

    test('a bit of a bus, by the index the source uses', () {
      expect(index.driverOfNet('bus[1]'), (cell: 'ff', port: 'Q'));
      expect(index.driverOfNet('bus[2]'), (cell: 'lut', port: 'O'));
      // `co` writes no directions: CO is one of Yosys's own output names.
      expect(index.driverOfNet('bus[3]'), (cell: 'co', port: 'CO'));
      expect(index.driverOfNet('hi[2]'), (cell: 'lut', port: 'O'));
      expect(index.driverOfNet('hi[3]'), (cell: 'ff', port: 'Q'));
      expect(index.driverOfNet('up[3]'), (cell: 'lut', port: 'O'));
      expect(index.driverOfNet('up[0]'), isNull);
    });

    test('a one-bit net named with a select is matched by its own name', () {
      expect(index.driverOfNet('sum_q[23]'), (cell: 'lut', port: 'O'));
    });

    test('none for a constant, an input, a whole bus, or a name not there', () {
      expect(index.driverOfNet('bus[0]'), isNull);
      expect(index.driverOfNet('in'), isNull);
      expect(index.driverOfNet('bus'), isNull);
      expect(index.driverOfNet('bus[4]'), isNull);
      expect(index.driverOfNet('hi[1]'), isNull);
      expect(index.driverOfNet('absent'), isNull);
      expect(index.driverOfNet('absent[0]'), isNull);
    });
  });

  group('isStorageOutput', () {
    test('true only where a flip-flop drives the bit', () {
      expect(index.isStorageOutput('q'), isTrue);
      expect(index.isStorageOutput('bus[1]'), isTrue);
      expect(index.isStorageOutput('hi[3]'), isTrue);
    });

    test('false for a bit of the design that anything else drives, or '
        'nothing', () {
      expect(index.isStorageOutput('bus[2]'), isFalse);
      expect(index.isStorageOutput('bus[3]'), isFalse);
      expect(index.isStorageOutput('bus[0]'), isFalse);
      expect(index.isStorageOutput('in'), isFalse);
      expect(index.isStorageOutput('sum_q[23]'), isFalse);
    });

    test('null when the name is not one bit of the design', () {
      expect(index.isStorageOutput('bus'), isNull);
      expect(index.isStorageOutput('bus[9]'), isNull);
      expect(index.isStorageOutput('absent'), isNull);
      expect(index.isStorageOutput(r'd$SB_IO_IN'), isNull);
    });
  });

  test('over the synthesized iCE40 design, as nextpnr names the nets', () {
    final synthesized = NetlistSrcIndex.parse(
      File(
        'test/fixtures/synthesized/lut_named_ice40.json',
      ).readAsStringSync(),
    );
    // src_a is a shift register: every bit is an SB_DFF's Q.
    for (var i = 0; i < 8; i++) {
      expect(synthesized.isStorageOutput('src_a[$i]'), isTrue, reason: '$i');
      final driver = synthesized.driverOfNet('src_a[$i]')!;
      expect(synthesized.typeOfCell(driver.cell), 'SB_DFF');
      expect(driver.port, 'Q');
    }
    // One of the adder's input buses: bit 1 a flip-flop, bit 2 a LUT, bit 3
    // a carry (read off the design's connections).
    const bus = 'q_SB_LUT4_O_I3_SB_LUT4_O_I1_SB_LUT4_I3_O';
    expect(
      synthesized.typeOfCell(synthesized.driverOfNet('$bus[2]')!.cell),
      'SB_LUT4',
    );
    expect(synthesized.isStorageOutput('$bus[2]'), isFalse);
    expect(
      synthesized.typeOfCell(synthesized.driverOfNet('$bus[3]')!.cell),
      'SB_CARRY',
    );
    expect(synthesized.isStorageOutput('$bus[1]'), isTrue);
  });
}
