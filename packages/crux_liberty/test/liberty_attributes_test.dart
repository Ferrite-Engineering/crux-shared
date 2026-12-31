// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

// Expected lines come from searching the fixture text itself ([_lineOf]),
// and expected values from the text as written or, for units, from the SI
// prefixes the Liberty reference uses; never from the reader's own output.

import 'package:crux_liberty/crux_liberty.dart';
import 'package:test/test.dart';

/// A library with each attribute the reader keeps beyond the ports: the
/// corner and its units, cell and pin attributes, power pins, leakage
/// groups, a bus, a bundle, an internal pin, a state table and a cell
/// declared twice.
const String _lib = r'''
library (fx_tt_025C_1v80) {
  delay_model : table_lookup ;
  time_unit : "1ns" ;
  voltage_unit : "1V" ;
  current_unit : "1mA" ;
  leakage_power_unit : "1nW" ;
  capacitive_load_unit (1, pf) ;
  voltage_map (VPWR, 1.8) ;
  voltage_map (VGND, 0) ;
  nom_process : 1.0 ;
  nom_voltage : 1.80 ;
  nom_temperature : 25.0 ;
  default_max_fanout : 8 ;
  default_operating_conditions : tt_025C_1v80 ;
  operating_conditions (tt_025C_1v80) {
    process : 1.0 ;
    voltage : 1.80 ;
    temperature : 25.0 ;
  }
  cell (NAND2) {
    area : 3.75 ;
    cell_leakage_power : 2.0 ;
    dont_use : false ;
    leakage_power () {
      when : "A&B" ;
      related_pg_pin : VPWR ;
      value : 1.0 ;
    }
    leakage_power () { when : "!A" ; value : 0.5 ; }
    pg_pin (VPWR) { pg_type : primary_power ; voltage_name : VPWR ; }
    pg_pin (VGND) {
      pg_type : primary_ground ;
    }
    pin (A) {
      direction : input ;
      capacitance : 0.0017 ;
      related_power_pin : VPWR ;
      related_ground_pin : VGND ;
    }
    pin (B) { direction : input ; }
    pin (Y) {
      direction : output ;
      function : "!(A&B)" ;
      max_capacitance : 0.12 ;
      max_fanout : 10 ;
      related_power_pin : VPWR ;
      related_ground_pin : VGND ;
      timing () { related_pin : "A" ; }
    }
  }
  cell (BUF_X16) {
    dont_use : true ;
    pin (A) { direction : input ; }
    pin (Y) { direction : output ; function : "A &" ; }
  }
  cell (DFF) {
    ff (IQ, IQN) {
      next_state : "D" ;
      clocked_on : "CK" ;
      clear_preset_var1 : L ;
    }
    pin (D) { direction : input ; }
    pin (CK) { direction : input ; clock : true ; }
    pin (Q) { direction : output ; function : "IQ" ; }
    pin (IQ) { direction : internal ; }
  }
  cell (ICG) {
    statetable ("CLK ENA", "IQ") {
      table : "L L : - : L, \
               L H : - : H" ;
    }
    pin (CLK) { direction : input ; clock : true ; }
    pin (ENA) { direction : input ; }
    pin (GCLK) { direction : output ; state_function : "CLK IQ" ; }
  }
  type (bus2) { base_type : array ; data_type : bit ; bit_width : 2 ;
    bit_from : 1 ; bit_to : 0 ; downto : true ; }
  cell (REG2) {
    bus (D) {
      bus_type : bus2 ;
      direction : input ;
      capacitance : 0.003 ;
      pin (D[0]) { related_power_pin : VPWR ; }
    }
    bundle (Q) {
      members (Q0, Q1) ;
      direction : output ;
      pin (Q1) { function : "D[1]" ; }
    }
  }
  cell (NAND2) {
    pin (Z) { direction : output ; }
  }
}
''';

/// The 1-based line of the first line of [_lib] that contains [needle],
/// counted from [after] (a line number) onwards.
int _lineOf(String needle, {int after = 0}) {
  final lines = _lib.split('\n');
  for (var i = after; i < lines.length; i++) {
    if (lines[i].contains(needle)) return i + 1;
  }
  throw StateError('"$needle" is not in the fixture');
}

void main() {
  final lib = LibertyParser.parseString(_lib, path: 'fx_tt.lib');
  LibertyCell cell(String name) => lib.cell(name)!;

  group('library', () {
    test('name, line and corner', () {
      expect(lib.name, 'fx_tt_025C_1v80');
      expect(lib.line, _lineOf('library (fx_tt_025C_1v80)'));
      expect(lib.nomProcess, 1.0);
      expect(lib.nomVoltage, 1.8);
      expect(lib.nomTemperature, 25.0);
      expect(lib.defaultMaxFanout, 8);
      expect(lib.defaultOperatingConditions, 'tt_025C_1v80');
      expect(lib.attributeLines['nom_voltage'], _lineOf('nom_voltage'));
    });

    test('operating conditions are kept as groups', () {
      final conditions = lib.operatingConditions.single;
      expect(conditions.args, <String>['tt_025C_1v80']);
      expect(conditions.line, _lineOf('operating_conditions ('));
      expect(conditions.attributes, <String, String>{
        'process': '1.0',
        'voltage': '1.80',
        'temperature': '25.0',
      });
      expect(
        conditions.attributeLines['voltage'],
        _lineOf('voltage : 1.80', after: _lineOf('operating_conditions (')),
      );
    });

    test('units as written and in SI base units', () {
      expect(lib.timeUnit, '1ns');
      expect(lib.leakagePowerUnit, '1nW');
      expect(lib.voltageUnit, '1V');
      expect(lib.currentUnit, '1mA');
      expect(lib.capacitiveLoadUnit, '1pf');
      expect(lib.timeUnitSeconds, 1e-9);
      expect(lib.leakagePowerUnitWatts, 1e-9);
      expect(lib.voltageUnitVolts, 1);
      expect(lib.currentUnitAmperes, 1e-3);
      expect(lib.capacitiveLoadUnitFarads, 1e-12);
    });

    test('complex attributes keep every occurrence in order', () {
      expect(lib.complexAttributes['voltage_map'], <List<String>>[
        <String>['VPWR', '1.8'],
        <String>['VGND', '0'],
      ]);
    });

    test('a cell declared twice is recorded with both lines', () {
      expect(lib.cells.where((c) => c.name == 'NAND2'), hasLength(1));
      expect(cell('NAND2').pin('Z'), isNull, reason: 'the first one is kept');
      final first = _lineOf('cell (NAND2)');
      expect(lib.duplicateCells, <({String name, int firstLine, int line})>[
        (
          name: 'NAND2',
          firstLine: first,
          line: _lineOf('cell (NAND2)', after: first),
        ),
      ]);
      expect(lib.warnings.single, contains('"NAND2"'));
    });
  });

  group('units', () {
    LibertyLibrary withUnits(String body) =>
        LibertyParser.parseString('library (u) {\n$body\n}\n');

    test('every prefix the Liberty reference uses', () {
      const watts = <String, double>{
        '1mW': 1e-3,
        '100uW': 1e-4,
        '10uW': 1e-5,
        '1uW': 1e-6,
        '100nW': 1e-7,
        '10nW': 1e-8,
        '1nW': 1e-9,
        '100pW': 1e-10,
        '10pW': 1e-11,
        '1pW': 1e-12,
        '1fW': 1e-15,
      };
      for (final entry in watts.entries) {
        final scale = withUnits(
          'leakage_power_unit : "${entry.key}" ;',
        ).leakagePowerUnitWatts;
        expect(
          scale,
          closeTo(entry.value, entry.value * 1e-9),
          reason: entry.key,
        );
      }
      const seconds = <String, double>{
        '1ps': 1e-12,
        '10ps': 1e-11,
        '100ps': 1e-10,
        '1ns': 1e-9,
      };
      for (final entry in seconds.entries) {
        final scale = withUnits('time_unit : "${entry.key}" ;').timeUnitSeconds;
        expect(
          scale,
          closeTo(entry.value, entry.value * 1e-9),
          reason: entry.key,
        );
      }
      expect(
        withUnits('capacitive_load_unit (1, ff) ;').capacitiveLoadUnitFarads,
        closeTo(1e-15, 1e-24),
      );
      expect(
        withUnits('capacitive_load_unit (1000, ff) ;').capacitiveLoadUnitFarads,
        closeTo(1e-12, 1e-21),
      );
    });

    test('an absent or unreadable unit is null, never a guess', () {
      final none = withUnits('delay_model : table_lookup ;');
      expect(none.leakagePowerUnitWatts, isNull);
      expect(none.timeUnitSeconds, isNull);
      expect(none.capacitiveLoadUnitFarads, isNull);
      expect(
        withUnits('leakage_power_unit : "1xW" ;').leakagePowerUnitWatts,
        isNull,
      );
      expect(
        withUnits('leakage_power_unit : "1ns" ;').leakagePowerUnitWatts,
        isNull,
      );
      expect(
        withUnits('leakage_power_unit : "nW" ;').leakagePowerUnitWatts,
        isNull,
      );
      expect(
        withUnits('capacitive_load_unit (pf) ;').capacitiveLoadUnitFarads,
        isNull,
      );
    });
  });

  group('cell', () {
    test('line, area, leakage and dont_use', () {
      final nand = cell('NAND2');
      expect(nand.line, _lineOf('cell (NAND2)'));
      expect(nand.area, 3.75);
      expect(nand.cellLeakagePower, 2.0);
      expect(nand.dontUse, isFalse);
      expect(nand.attributeLines['area'], _lineOf('area : 3.75'));
      expect(cell('BUF_X16').dontUse, isTrue);
      expect(
        cell('BUF_X16').attributeLines['dont_use'],
        _lineOf('dont_use : true'),
      );
      expect(cell('DFF').dontUse, isNull, reason: 'not declared');
    });

    test('leakage_power groups with their condition, rail and value', () {
      final groups = cell('NAND2').leakagePowers;
      expect(groups, hasLength(2));
      expect(groups[0].line, _lineOf('leakage_power () {'));
      expect(groups[0].attributes, <String, String>{
        'when': 'A&B',
        'related_pg_pin': 'VPWR',
        'value': '1.0',
      });
      expect(groups[1].attributes, <String, String>{
        'when': '!A',
        'value': '0.5',
      });
    });

    test('pg_pins with their attributes and lines', () {
      final pg = cell('NAND2').pgPinDetails;
      expect(pg.map((p) => p.name), <String>['VPWR', 'VGND']);
      expect(pg[0].pgType, 'primary_power');
      expect(pg[0].voltageName, 'VPWR');
      expect(pg[0].line, _lineOf('pg_pin (VPWR)'));
      expect(pg[1].line, _lineOf('pg_pin (VGND)'));
      expect(
        pg[1].attributeLines['pg_type'],
        _lineOf('pg_type : primary_ground'),
      );
      expect(cell('NAND2').pgPins, <String, String?>{
        'VPWR': 'primary_power',
        'VGND': 'primary_ground',
      });
    });

    test('a pg_pin direction, declared or not', () {
      final pins = LibertyParser.parseString('''
library (l) {
  cell (X) {
    pg_pin (VPWR) { pg_type : primary_power ; direction : "input" ; }
    pg_pin (VOUT) { pg_type : internal_power ; direction : output ; }
    pg_pin (VGND) { pg_type : primary_ground ; }
  }
}
''').cells.single.pgPinDetails;
      expect(pins.map((p) => p.direction), <LibertyPinDirection?>[
        LibertyPinDirection.input,
        LibertyPinDirection.output,
        null,
      ]);
    });

    test('a state table is kept and still marks other storage', () {
      final icg = cell('ICG');
      expect(icg.hasOtherStorage, isTrue);
      final table = icg.groups.single;
      expect(table.name, 'statetable');
      expect(table.args, <String>['CLK ENA', 'IQ']);
      expect(table.line, _lineOf('statetable ('));
      expect(table.attributes['table'], contains('L H : - : H'));
      expect(icg.pin('GCLK')!.attributes['state_function'], 'CLK IQ');
    });

    // Expected names are the arguments as written in the text below.
    test('stateNames lists every ff and latch group, banks excluded', () {
      final cells = LibertyParser.parseString('''
library (s) {
  cell (ONE) { ff (A, AN) { next_state : "D" ; } }
  cell (TWO) {
    ff (B0, BN0) { next_state : "D" ; }
    latch (B1, BN1) { enable : "G" ; data_in : "D" ; }
  }
  cell (MIX) {
    ff_bank (IQ, IQN, 4) { next_state : "D" ; }
    ff (X, XN) { next_state : "D" ; }
  }
  cell (BANK) { ff_bank (IQ, IQN, 4) { next_state : "D" ; } }
  cell (NONE) { }
}
''').cells;
      List<String> names(String cell) =>
          cells.singleWhere((c) => c.name == cell).stateNames;
      expect(names('ONE'), <String>['A', 'AN']);
      expect(names('TWO'), <String>['B0', 'BN0', 'B1', 'BN1']);
      expect(names('MIX'), <String>['X', 'XN']);
      expect(names('BANK'), isEmpty);
      expect(names('NONE'), isEmpty);
      final two = cells.singleWhere((c) => c.name == 'TWO');
      expect(two.storage, isNull, reason: 'storage stays the single group');
      expect(two.hasOtherStorage, isTrue);
      final back = LibertyCell.fromJson(two.toJson());
      expect(back.stateNames, two.stateNames);
      expect(
        LibertyCell.fromJson(const <String, Object?>{
          'name': 'OLD',
          'ports': <Object?>[],
          'other_storage': true,
        }).stateNames,
        isEmpty,
        reason: 'a cache without the field',
      );
    });

    test('the ff group keeps its line and each expression line', () {
      final storage = cell('DFF').storage!;
      expect(storage.line, _lineOf('ff (IQ, IQN)'));
      expect(storage.attributeLines['next_state'], _lineOf('next_state'));
      expect(storage.clearPresetVar1, 'L');
    });
  });

  group('pins', () {
    test('lines and the attributes the checks read', () {
      final a = cell('NAND2').pin('A')!;
      expect(a.group, 'pin');
      expect(a.line, _lineOf('pin (A) {'));
      expect(a.direction, LibertyPinDirection.input);
      expect(a.capacitance, 0.0017);
      expect(a.relatedPowerPin, 'VPWR');
      expect(a.relatedGroundPin, 'VGND');
      expect(
        a.attributeLines['related_power_pin'],
        _lineOf('related_power_pin : VPWR'),
      );
      final y = cell('NAND2').pin('Y')!;
      expect(y.function, '!(A&B)');
      expect(y.attributeLines['function'], _lineOf('function : "!(A&B)"'));
      expect(y.maxCapacitance, 0.12);
      expect(y.maxFanout, 10);
      expect(y.isClock, isFalse);
      expect(cell('NAND2').pin('B')!.relatedPowerPin, isNull);
    });

    test('a function is kept as text and parsed', () {
      final y = cell('NAND2').pin('Y')!;
      final expression = y.functionExpression!;
      // NAND over A, B: false only when both are true (row 3).
      expect(
        <bool>[
          for (var row = 0; row < 4; row++)
            expression.evaluate(<String>['A', 'B'], row),
        ],
        <bool>[true, true, true, false],
      );
      final broken = cell('BUF_X16').pin('Y')!;
      expect(broken.function, 'A &');
      expect(broken.functionExpression, isNull);
      expect(cell('NAND2').pin('A')!.functionExpression, isNull);
    });

    test('an internal pin is a pin with its own direction, not a port', () {
      final dff = cell('DFF');
      expect(dff.pin('IQ')!.direction, LibertyPinDirection.internal);
      expect(dff.ports.map((p) => p.name), isNot(contains('IQ')));
      expect(dff.pin('CK')!.isClock, isTrue);
      expect(dff.pins.map((p) => p.name), <String>['D', 'CK', 'Q', 'IQ']);
    });

    test('a bus keeps its range, attributes and member pins', () {
      final d = cell('REG2').pin('D')!;
      expect(d.group, 'bus');
      expect(d.line, _lineOf('bus (D)'));
      expect(d.direction, LibertyPinDirection.input);
      expect((d.msb, d.lsb), (1, 0));
      expect(d.capacitance, 0.003);
      expect(d.members.single.name, 'D[0]');
      expect(d.members.single.relatedPowerPin, 'VPWR');
      expect(d.members.single.line, _lineOf('pin (D[0])'));
    });

    test('a bundle keeps its members list and member pins', () {
      final q = cell('REG2').pin('Q')!;
      expect(q.group, 'bundle');
      expect(q.direction, LibertyPinDirection.output);
      expect(q.memberNames, <String>['Q0', 'Q1']);
      expect(q.members.single.function, 'D[1]');
      expect(q.isVector, isFalse);
    });

    test('an unknown direction is null, its text kept', () {
      final odd = LibertyParser.parseString('''
library (l) {
  cell (X) { pin (A) { direction : sideways ; } pin (B) { capacitance : 1 ; } }
}
''').cells.single;
      expect(odd.pin('A')!.direction, isNull);
      expect(odd.pin('A')!.attributes['direction'], 'sideways');
      expect(odd.pin('B')!.direction, isNull);
      // The port view still declares both, as before.
      expect(odd.ports.map((p) => p.direction), <LibertyPortDirection>[
        LibertyPortDirection.inout,
        LibertyPortDirection.inout,
      ]);
    });

    test('a pin group naming several pins gives each its own entry', () {
      final cell = LibertyParser.parseString('''
library (l) {
  cell (X) {
    pin (A, B) { direction : input ; related_power_pin : VDD ; }
  }
}
''').cells.single;
      expect(cell.pins.map((p) => p.name), <String>['A', 'B']);
      expect(cell.pins.map((p) => p.relatedPowerPin), <String>['VDD', 'VDD']);
      expect(cell.pins.map((p) => p.line), <int>[3, 3]);
    });
  });

  group('JSON', () {
    test('every field survives a round trip', () {
      final json = lib.toJson();
      expect(LibertyLibrary.fromJson(json).toJson(), json);
      expect(json['duplicates'], isNotEmpty);
      expect(json['groups'], isNotEmpty);
    });

    test('a JSON form without the new fields still reads', () {
      final old = LibertyLibrary.fromJson(const <String, Object?>{
        'path': 'a.lib',
        'cells': <Object?>[
          <String, Object?>{
            'name': 'INV',
            'ports': <Object?>[
              <String, Object?>{'name': 'A', 'dir': 'input'},
            ],
          },
        ],
        'warnings': <Object?>[],
      });
      expect(old.cells.single.pins, isEmpty);
      expect(old.cells.single.line, isNull);
      expect(old.isGzip, isFalse);
      expect(old.duplicateCells, isEmpty);
    });
  });

  group('without details', () {
    test('keeps the interface and the drawn data sheet, written by hand', () {
      final slim = LibertyParser.parseString('''
library (s) {
  time_unit : "1ns" ;
  cell (DFF) {
    area : 5 ;
    ff (IQ, IQN) { next_state : "D" ; clocked_on : "CK" ; clear_preset_var1 : L ; }
    pg_pin (VPWR) { pg_type : primary_power ; }
    pin (D) { direction : input ; capacitance : 0.002 ; }
    pin (CK) { direction : input ; clock : true ; }
    pin (Q) { direction : output ; function : "IQ" ; related_power_pin : VPWR ; }
    pin (IQ) { direction : internal ; }
  }
}
''', path: 's.lib').withoutDetails();
      expect(slim.toJson(), <String, Object?>{
        'path': 's.lib',
        'name': 's',
        'cells': <Object?>[
          <String, Object?>{
            'name': 'DFF',
            'ports': <Object?>[
              <String, Object?>{'name': 'VPWR', 'dir': 'inout'},
              <String, Object?>{'name': 'D', 'dir': 'input'},
              <String, Object?>{'name': 'CK', 'dir': 'input'},
              <String, Object?>{'name': 'Q', 'dir': 'output'},
            ],
            'area': 5,
            'functions': <String, Object?>{'Q': 'IQ'},
            'clocks': <Object?>['CK'],
            'pg': <String, Object?>{'VPWR': 'primary_power'},
            'storage': <String, Object?>{
              'kind': 'flipFlop',
              'state': <Object?>['IQ', 'IQN'],
              'clocked_on': 'CK',
              'next_state': 'D',
            },
            'state_names': <Object?>['IQ', 'IQN'],
          },
        ],
        'warnings': <Object?>[],
      });
    });

    test('drops every detail and changes no field it keeps', () {
      final slim = lib.withoutDetails();
      expect(slim.attributes, isEmpty);
      expect(slim.complexAttributes, isEmpty);
      expect(slim.groups, isEmpty);
      expect(slim.duplicateCells, isEmpty);
      expect(slim.line, isNull);
      expect(slim.name, lib.name);
      expect(slim.warnings, lib.warnings);
      expect(slim.warnings, isNotEmpty, reason: 'NAND2 is declared twice');
      expect(slim.cells.map((c) => c.name), lib.cells.map((c) => c.name));
      for (final (i, cell) in slim.cells.indexed) {
        final full = lib.cells[i];
        expect(cell.pins, isEmpty);
        expect(cell.pgPinDetails, isEmpty);
        expect(cell.groups, isEmpty);
        expect(cell.attributes, isEmpty);
        expect(cell.line, isNull);
        expect(cell.storage?.line, isNull);
        expect(cell.storage?.clearPresetVar1, isNull);
        expect(cell.ports, full.ports);
        expect(cell.area, full.area);
        expect(cell.functions, full.functions);
        expect(cell.clockPins, full.clockPins);
        expect(cell.threeStatePins, full.threeStatePins);
        expect(cell.pgPins, full.pgPins);
        expect(cell.hasOtherStorage, full.hasOtherStorage);
        expect(cell.stateNames, full.stateNames);
        expect(cell.storage?.nextState, full.storage?.nextState);
        expect(cell.storage?.clockedOn, full.storage?.clockedOn);
      }
      expect(cell('DFF').storage!.clearPresetVar1, 'L', reason: 'full read');
      expect(LibertyLibrary.fromJson(slim.toJson()).toJson(), slim.toJson());
    });
  });

  group('pg_pin direction map', () {
    const text = '''
library (pgdir) {
  cell (HDR) {
    pg_pin (VPWR) { pg_type : primary_power ; direction : input ; }
    pg_pin (VGND) { pg_type : primary_ground ; }
    pg_pin (VVDD) { pg_type : internal_power ; direction : OUTPUT ; }
    pg_pin (VX) { direction : internal ; }
  }
  cell (TIE) {
    pg_pin (VDD) { direction : inout ; pg_type : primary_power ; }
  }
}
''';
    final lib = LibertyParser.parseString(text, path: 'pgdir.lib');
    final hdr = lib.cells.firstWhere((c) => c.name == 'HDR');

    test('keeps input, output and inout; a missing or other one is absent', () {
      expect(hdr.pgPinDirections, <String, LibertyPortDirection>{
        'VPWR': LibertyPortDirection.input,
        'VVDD': LibertyPortDirection.output,
      });
      expect(
        lib.cells.firstWhere((c) => c.name == 'TIE').pgPinDirections,
        <String, LibertyPortDirection>{'VDD': LibertyPortDirection.inout},
      );
    });

    test('withoutDetails and the cache form keep it', () {
      final slim = lib.withoutDetails().cells.first;
      expect(slim.pgPinDetails, isEmpty);
      expect(slim.pgPinDirections, hdr.pgPinDirections);
      final back = LibertyLibrary.fromJson(lib.withoutDetails().toJson());
      expect(back.cells.first.pgPinDirections, hdr.pgPinDirections);
    });

    test('a cache entry without directions reads as none', () {
      final cell = LibertyCell.fromJson(const <String, Object?>{
        'name': 'OLD',
        'ports': <Object?>[],
        'pg': <String, Object?>{'VDD': 'primary_power'},
      });
      expect(cell.pgPinDirections, isEmpty);
    });
  });
}
