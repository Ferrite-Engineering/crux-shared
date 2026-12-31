// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:crux_flow/crux_flow.dart';
import 'package:test/test.dart';

// The three iCE40 cases written for the resolver's own rules (see
// PROVENANCE.md). Every expectation comes from
// `nextpnr/mapping_ice40_cases.expected.json`, written from the RTL in
// `nextpnr/rtl/` and, for the lists of combinational nets and of which
// flip-flop stores which register, read off the synthesized design's
// connections outside this package (PROVENANCE.md); none from the code
// under test.

const _fixtures = 'test/fixtures';

final Map<String, Object?> _expected =
    jsonDecode(
          File(
            '$_fixtures/nextpnr/mapping_ice40_cases.expected.json',
          ).readAsStringSync(),
        )
        as Map<String, Object?>;

Map<String, Object?> _case(String name) =>
    _expected[name]! as Map<String, Object?>;

String _text(String path) => File('$_fixtures/$path').readAsStringSync();

/// The worst register-to-register path of [name]'s report.
TimingPath _worst(String name) => const NextpnrReportReader()
    .parse(_text('nextpnr/$name/report.json'))
    .criticalPaths
    .firstWhere((p) => p.clockFrom != null && p.clockTo != null);

/// The registers as SimCrux reads them: from the synthesized design itself.
RtlRegisterSet _synthesizedRegisters(String design) =>
    RtlRegisterSet.parse(_text('synthesized/${design}_ice40.json'));

NetlistSrcIndex _index(String design) =>
    NetlistSrcIndex.parse(_text('synthesized/${design}_ice40.json'));

/// The registers as NetCrux reads them: from the source elaboration.
RtlRegisterSet _elaboratedRegisters(String design) =>
    RtlRegisterSet.parse(_text('elaboration/$design.json'));

void main() {
  group('a worst path through LUTs on register-named nets', () {
    final facts = _case('lut_named_ice40');
    final line = facts['adder_statement_line']! as int;
    final declarations = (facts['declaration_lines']! as Map<String, Object?>)
        .cast<String, int>();
    final combinational =
        (facts['combinational_nets_named_with_a_flip_flop_output']! as List)
            .cast<String>();
    final ffNet = facts['flip_flop_output_net']! as Map<String, Object?>;
    final path = _worst('lut_named_ice40');
    final registers = _synthesizedRegisters('lut_named');

    test('the path runs over every net the expectations list', () {
      final nets = path.segments.map((s) => s.net).whereType<String>().toSet();
      expect(nets, containsAll(combinational));
    });

    for (final withIndex in const [true, false]) {
      final label = withIndex ? 'with the index' : 'without an index';
      test('$label, a LUT or carry output is the adder statement, '
          'never Register', () {
        final resolver = RtlRegisterResolver(
          registers,
          index: withIndex ? _index('lut_named') : null,
        );
        final mapping = resolver.resolvePath(path);
        for (final (i, s) in path.segments.indexed) {
          if (!combinational.contains(s.net)) continue;
          final m = mapping.segments[i];
          expect(m.fidelity, MappingFidelity.statement, reason: s.net);
          expect(m.spans.first.startLine, line, reason: s.net);
          expect(m.spans.first.file, 'lut_named.v', reason: s.net);
        }
      });
    }

    test('a flip-flop output net still names its register', () {
      final resolver = RtlRegisterResolver(
        registers,
        index: _index('lut_named'),
      );
      final net = ffNet['net']! as String;
      final register = ffNet['register']! as String;
      final m = resolver.resolve(net: net);
      expect(m.fidelity, MappingFidelity.register);
      expect(m.register, register);
      expect(m.spans.first.startLine, declarations[register]);
    });

    test('a combinational net alone, as a cross-probe asks, is not '
        'Register', () {
      final resolver = RtlRegisterResolver(
        registers,
        index: _index('lut_named'),
      );
      for (final net in combinational) {
        expect(
          resolver.resolve(net: net).fidelity,
          isNot(MappingFidelity.register),
          reason: net,
        );
      }
    });

    test('the synthesized design yields only registers the RTL declares', () {
      // Yosys names the nets around the inverted acc flip-flops after the
      // cells they connect (q_SB_LUT4_O_I3_SB_LUT4_O_I0 and the like); none
      // of those is a register of the source.
      final rtl = (facts['rtl_registers']! as List).cast<String>().toSet();
      final names = registers.registers.map((r) => r.name).toSet();
      expect(rtl.containsAll(names), isTrue, reason: '$names');
      expect(names.where((n) => n.startsWith('q_SB_LUT4')), isEmpty);
      final srcA = registers['src_a'];
      expect(srcA, isNotNull);
      expect(srcA!.declaration, hasLength(1));
      expect(srcA.declaration.single.file, 'lut_named.v');
      expect(srcA.declaration.single.startLine, declarations['src_a']);
    });

    for (final withIndex in const [true, false]) {
      final label = withIndex ? 'with the index' : 'without an index';
      test('$label, the worst path names no synthesis-made register', () {
        final start = facts['worst_path_start']! as Map<String, Object?>;
        expect(path.startpoint, start['cell']);
        final rtl = (facts['rtl_registers']! as List).cast<String>().toSet();
        final mapping = RtlRegisterResolver(
          registers,
          index: withIndex ? _index('lut_named') : null,
        ).resolvePath(path);
        // The start is an acc flip-flop; the synthesized design keeps no net
        // named acc, so it may be unnamed, never another register.
        expect(
          mapping.startpoint.register,
          anyOf(isNull, start['register']),
          reason: '${mapping.startpoint.register}',
        );
        for (final m in [mapping.endpoint, ...mapping.segments]) {
          if (m.register == null) continue;
          expect(rtl, contains(m.register));
        }
      });
    }

    for (final storage in const [true, null]) {
      final label = storage == null ? 'the index deciding' : 'storage given';
      test('$label, an acc flip-flop names acc or nothing, never src_a', () {
        // Every flip-flop that does not store a src_a bit stores an acc bit
        // (the RTL declares no other register; PROVENANCE.md). acc's
        // flip-flops share src_a's always block, but the synthesized design
        // keeps no net for them, so the block names no one register.
        final resolver = RtlRegisterResolver(
          registers,
          index: _index('lut_named'),
        );
        final cells = (facts['acc_flip_flops']! as List).cast<String>();
        expect(cells, hasLength(8));
        for (final cell in cells) {
          final m = resolver.resolve(cell: cell, storage: storage);
          expect(m.register, anyOf(isNull, 'acc'), reason: cell);
        }
      });
    }
  });

  group('a register stored partly inverted', () {
    // mixed_init.v: state powers up 4'b0001 and cnt 8'h05 in one always
    // block; iCE40 stores every bit that starts at one inverted, so the
    // declared net state holds a LUT output beside three flip-flop outputs.
    final facts = _case('mixed_init_ice40');
    final rtl = (facts['rtl_registers']! as List).cast<String>().toSet();
    final declarations = (facts['declaration_lines']! as Map<String, Object?>)
        .cast<String, int>();
    final owners = (facts['flip_flops']! as Map<String, Object?>)
        .cast<String, String>();
    final sets = {
      'synthesized': _synthesizedRegisters('mixed_init'),
      'elaborated': _elaboratedRegisters('mixed_init'),
    };

    for (final MapEntry(key: label, value: registers) in sets.entries) {
      test('the $label design yields every register the RTL declares', () {
        expect(registers.registers.map((r) => r.name).toSet(), rtl);
        for (final MapEntry(key: name, value: line) in declarations.entries) {
          expect(registers[name]!.declaration.single.file, 'mixed_init.v');
          expect(
            registers[name]!.declaration.single.startLine,
            line,
            reason: name,
          );
        }
      });

      test('against the $label design, every flip-flop names its own '
          'register or none', () {
        final resolver = RtlRegisterResolver(
          registers,
          index: _index('mixed_init'),
        );
        expect(owners, hasLength(12));
        for (final MapEntry(key: cell, value: owner) in owners.entries) {
          final m = resolver.resolve(cell: cell, storage: true);
          expect(m.register, anyOf(isNull, owner), reason: cell);
        }
      });

      test('against the $label design, the paths name their registers', () {
        final report = const NextpnrReportReader().parse(
          _text('nextpnr/mixed_init_ice40/report.json'),
        );
        final resolver = RtlRegisterResolver(
          registers,
          index: _index('mixed_init'),
        );
        final worst = facts['worst_path']! as Map<String, Object?>;
        final path = _worst('mixed_init_ice40');
        expect(path.startpoint, worst['start_cell']);
        expect(path.endpoint, worst['end_cell']);
        final mapping = resolver.resolvePath(path);
        expect(
          mapping.startpoint.register,
          anyOf(isNull, worst['start_register']),
        );
        expect(mapping.endpoint.register, worst['end_register']);

        // The input go reaches a state flip-flop.
        final input = facts['input_path_end']! as Map<String, Object?>;
        final fromInput = report.criticalPaths.firstWhere(
          (p) => p.endpoint == input['cell'],
        );
        final end = resolver.resolvePath(fromInput).endpoint;
        expect(end.fidelity, MappingFidelity.register);
        expect(end.register, input['register']);
        expect(end.spans.first.startLine, declarations[input['register']]);
      });
    }
  });

  test('the designed-path synthesis yields only registers the RTL '
      'declares', () {
    // path_adder.v declares src_a, src_b and sum_q
    // (nextpnr/mapping.expected.json); its synthesis also holds LUT input
    // buses Yosys named after the cells they connect, which bundle
    // flip-flop outputs with a LUT output.
    final expected =
        jsonDecode(_text('nextpnr/mapping.expected.json'))
            as Map<String, Object?>;
    final rtl = {
      ...(expected['start_registers']! as List).cast<String>(),
      expected['end_register']! as String,
    };
    final registers = _synthesizedRegisters('path_adder');
    expect(registers.registers.map((r) => r.name).toSet(), rtl);
    for (final r in registers.registers) {
      expect(r.declaration.single.file, 'path_adder.v', reason: r.name);
    }
  });

  group('a worst path ending at an inferred block RAM', () {
    final facts = _case('ram_end_ice40');
    final memory = facts['memory']! as String;
    final memoryLine = facts['memory_declaration_line']! as int;
    final writeLine = facts['write_statement_line']! as int;
    final starts = (facts['start_registers']! as List).cast<String>();
    final declarations = (facts['declaration_lines']! as Map<String, Object?>)
        .cast<String, int>();
    final cells = facts['ram_cell']! as Map<String, Object?>;
    final placed = cells['placed']! as String;
    final synthesized = cells['synthesized']! as String;
    final path = _worst('ram_end_ice40');

    test('the path ends at the RAM cell nextpnr placed', () {
      expect(path.endpoint, placed);
    });

    test('against the elaboration, the end is the memory at its '
        'declaration', () {
      final mapping = RtlRegisterResolver(
        _elaboratedRegisters('ram_end'),
        index: _index('ram_end'),
      ).resolvePath(path);
      expect(mapping.endpoint.fidelity, MappingFidelity.register);
      expect(mapping.endpoint.register, memory);
      expect(mapping.endpoint.spans.first.startLine, memoryLine);
      expect(mapping.endpoint.spans.first.file, 'ram_end.v');
      // The start is one of the adder's operands, the adder its write data.
      expect(mapping.startpoint.fidelity, MappingFidelity.register);
      expect(starts, contains(mapping.startpoint.register));
      expect(
        mapping.startpoint.spans.first.startLine,
        declarations[mapping.startpoint.register],
      );
      expect(
        mapping.segments.any(
          (m) =>
              m.fidelity == MappingFidelity.statement &&
              m.spans.first.startLine == writeLine &&
              m.register == memory,
        ),
        isTrue,
      );
    });

    test('the RAM cell alone, without a storage hint, is the memory', () {
      final resolver = RtlRegisterResolver(
        _elaboratedRegisters('ram_end'),
        index: _index('ram_end'),
      );
      for (final cell in [placed, synthesized]) {
        final m = resolver.resolve(cell: cell);
        expect(m.fidelity, MappingFidelity.register, reason: cell);
        expect(m.register, memory, reason: cell);
        expect(m.spans.first.startLine, memoryLine, reason: cell);
      }
    });

    test('the synthesized design yields only registers the RTL declares', () {
      final rtl = (facts['rtl_registers']! as List).cast<String>().toSet();
      final names = _synthesizedRegisters(
        'ram_end',
      ).registers.map((r) => r.name).toSet();
      expect(rtl.containsAll(names), isTrue, reason: '$names');
      expect(names, containsAll(starts));
      expect(names, contains(memory));
    });

    test('against the synthesized design alone, the end still names the '
        'memory', () {
      // SimCrux reads its registers from the synthesized netlist, where the
      // memory survives only as the RAM cell's name.
      final mapping = RtlRegisterResolver(
        _synthesizedRegisters('ram_end'),
        index: _index('ram_end'),
      ).resolvePath(path);
      expect(mapping.endpoint.fidelity, MappingFidelity.register);
      expect(mapping.endpoint.register, memory);
      for (final s in mapping.endpoint.spans) {
        expect(s.file, 'ram_end.v');
      }
    });
  });
}
