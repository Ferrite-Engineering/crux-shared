// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_liberty/src/liberty_function.dart';
import 'package:meta/meta.dart';

/// The direction a cell port is declared with in a Verilog stub of the cell.
///
/// Liberty's `internal` pins have no port and never reach this type; a
/// `pg_pin` (power or ground) is always [inout], as is a pin whose
/// direction is missing or unrecognized, since `inout` accepts any
/// connection. [LibertyPin.direction] keeps the direction as the file
/// declares it, `internal` included.
enum LibertyPortDirection {
  /// `direction : input`.
  input,

  /// `direction : output`.
  output,

  /// `direction : inout`, every `pg_pin`, and any pin without a usable
  /// direction.
  inout,
}

/// One port of a Liberty cell: a scalar `pin`, a `pg_pin`, or a `bus`
/// (a vector, when [msb] and [lsb] are set).
@immutable
class LibertyPort {
  /// Creates a port. [msb] and [lsb] are both set for a vector and both
  /// `null` for a scalar.
  const LibertyPort({
    required this.name,
    required this.direction,
    this.msb,
    this.lsb,
  }) : assert((msb == null) == (lsb == null), 'msb and lsb go together');

  /// Decodes a port written by [toJson].
  factory LibertyPort.fromJson(Map<String, Object?> json) => LibertyPort(
    name: json['name']! as String,
    direction: LibertyPortDirection.values.byName(json['dir']! as String),
    msb: json['msb'] as int?,
    lsb: json['lsb'] as int?,
  );

  /// The pin or bus name as the Liberty file spells it.
  final String name;

  /// The stub direction.
  final LibertyPortDirection direction;

  /// The left index of a vector's range, as declared (`[msb:lsb]`).
  final int? msb;

  /// The right index of a vector's range, as declared (`[msb:lsb]`).
  final int? lsb;

  /// Whether this port is a vector.
  bool get isVector => msb != null;

  /// The cache's JSON form.
  Map<String, Object?> toJson() => <String, Object?>{
    'name': name,
    'dir': direction.name,
    if (msb != null) 'msb': msb,
    if (lsb != null) 'lsb': lsb,
  };

  @override
  bool operator ==(Object other) =>
      other is LibertyPort &&
      other.name == name &&
      other.direction == direction &&
      other.msb == msb &&
      other.lsb == lsb;

  @override
  int get hashCode => Object.hash(name, direction, msb, lsb);

  @override
  String toString() =>
      'LibertyPort(${direction.name} '
      '${isVector ? '[$msb:$lsb] ' : ''}$name)';
}

/// The `direction` of a [LibertyPin] as the file declares it.
enum LibertyPinDirection {
  /// `direction : input`.
  input,

  /// `direction : output`.
  output,

  /// `direction : inout`.
  inout,

  /// `direction : internal`: a node inside the cell, never a port.
  internal,
}

/// One `pin`, `bus` or `bundle` group of a cell, with every simple attribute
/// it declares and the line of each.
///
/// Where [LibertyCell.ports] is the cell's interface as a stub declares it,
/// this is the data sheet: internal pins are kept, nothing is defaulted, and
/// each attribute can be cited at its own line. The groups inside a pin
/// (`timing`, `internal_power`, ...) are not read.
@immutable
class LibertyPin {
  /// Creates a pin.
  LibertyPin({
    required this.name,
    required this.group,
    this.line,
    this.direction,
    this.msb,
    this.lsb,
    Map<String, String> attributes = const <String, String>{},
    Map<String, int> attributeLines = const <String, int>{},
    List<String> memberNames = const <String>[],
    List<LibertyPin> members = const <LibertyPin>[],
  }) : assert((msb == null) == (lsb == null), 'msb and lsb go together'),
       attributes = Map<String, String>.unmodifiable(attributes),
       attributeLines = Map<String, int>.unmodifiable(attributeLines),
       memberNames = List<String>.unmodifiable(memberNames),
       members = List<LibertyPin>.unmodifiable(members);

  /// Decodes a pin written by [toJson].
  factory LibertyPin.fromJson(Map<String, Object?> json) {
    final direction = json['dir'] as String?;
    return LibertyPin(
      name: json['name']! as String,
      group: json['group']! as String,
      line: json['line'] as int?,
      direction: direction == null
          ? null
          : LibertyPinDirection.values.byName(direction),
      msb: json['msb'] as int?,
      lsb: json['lsb'] as int?,
      attributes: _stringMap(json['attrs']),
      attributeLines: _intMap(json['attr_lines']),
      memberNames: _stringList(json['member_names']),
      members: <LibertyPin>[
        for (final member
            in (json['members'] as List<Object?>?) ?? const <Object?>[])
          LibertyPin.fromJson(member! as Map<String, Object?>),
      ],
    );
  }

  /// The pin, bus or bundle name as the file spells it.
  final String name;

  /// The group that declared it: `pin`, `bus` or `bundle`.
  final String group;

  /// The 1-based line of the group, or `null` when it was not recorded.
  final int? line;

  /// The declared direction, or `null` when the group has none or one the
  /// reader does not know (the text is still in [attributes]).
  final LibertyPinDirection? direction;

  /// The left index of a bus's resolved range, as for [LibertyPort.msb].
  final int? msb;

  /// The right index of a bus's resolved range, as for [LibertyPort.lsb].
  final int? lsb;

  /// Every simple attribute of the group by name, as written (quotes
  /// removed). An attribute declared twice keeps its last value.
  final Map<String, String> attributes;

  /// The 1-based line of each attribute in [attributes].
  final Map<String, int> attributeLines;

  /// A bundle's `members(...)`, in order; empty for a pin or a bus.
  final List<String> memberNames;

  /// The `pin` groups inside a bus or bundle, in declaration order.
  final List<LibertyPin> members;

  /// Whether this is a bus with a resolved range.
  bool get isVector => msb != null;

  /// The `function` text, or `null`.
  String? get function => attributes['function'];

  /// [function] parsed, or `null` when there is none or it does not parse.
  LibertyExpression? get functionExpression {
    final text = function;
    return text == null ? null : LibertyExpression.tryParse(text);
  }

  /// The `three_state` condition text, or `null`.
  String? get threeState => attributes['three_state'];

  /// Whether the pin declares `clock : true`.
  bool get isClock => attributes['clock']?.toLowerCase() == 'true';

  /// The `related_power_pin`, or `null`.
  String? get relatedPowerPin => attributes['related_power_pin'];

  /// The `related_ground_pin`, or `null`.
  String? get relatedGroundPin => attributes['related_ground_pin'];

  /// The `capacitance`, in the library's capacitive load unit, or `null`.
  double? get capacitance => _number(attributes['capacitance']);

  /// The `max_capacitance`, in the library's capacitive load unit, or
  /// `null`.
  double? get maxCapacitance => _number(attributes['max_capacitance']);

  /// The `max_fanout`, or `null`.
  double? get maxFanout => _number(attributes['max_fanout']);

  /// The `fanout_load`, or `null`.
  double? get fanoutLoad => _number(attributes['fanout_load']);

  /// The cache's JSON form.
  Map<String, Object?> toJson() => <String, Object?>{
    'name': name,
    'group': group,
    if (line != null) 'line': line,
    if (direction != null) 'dir': direction!.name,
    if (msb != null) 'msb': msb,
    if (lsb != null) 'lsb': lsb,
    if (attributes.isNotEmpty) 'attrs': attributes,
    if (attributeLines.isNotEmpty) 'attr_lines': attributeLines,
    if (memberNames.isNotEmpty) 'member_names': memberNames,
    if (members.isNotEmpty)
      'members': <Object?>[for (final member in members) member.toJson()],
  };

  @override
  String toString() => 'LibertyPin($group $name)';
}

/// One `pg_pin` group of a cell: a power or ground pin, with its attributes
/// and the line of each.
@immutable
class LibertyPgPin {
  /// Creates a power or ground pin.
  LibertyPgPin({
    required this.name,
    this.line,
    Map<String, String> attributes = const <String, String>{},
    Map<String, int> attributeLines = const <String, int>{},
  }) : attributes = Map<String, String>.unmodifiable(attributes),
       attributeLines = Map<String, int>.unmodifiable(attributeLines);

  /// Decodes a pin written by [toJson].
  factory LibertyPgPin.fromJson(Map<String, Object?> json) => LibertyPgPin(
    name: json['name']! as String,
    line: json['line'] as int?,
    attributes: _stringMap(json['attrs']),
    attributeLines: _intMap(json['attr_lines']),
  );

  /// The pin name as the file spells it.
  final String name;

  /// The 1-based line of the group, or `null` when it was not recorded.
  final int? line;

  /// Every simple attribute of the group by name, as written.
  final Map<String, String> attributes;

  /// The 1-based line of each attribute in [attributes].
  final Map<String, int> attributeLines;

  /// The `pg_type` in lower case (`primary_power`, `primary_ground`,
  /// `nwell`, ...), or `null`.
  String? get pgType => attributes['pg_type']?.toLowerCase();

  /// The `voltage_name`, or `null`.
  String? get voltageName => attributes['voltage_name'];

  /// The declared `direction` (`input`, `output` or `inout`), or `null`
  /// when the pin declares none or one the reader does not know.
  LibertyPinDirection? get direction =>
      switch (attributes['direction']?.toLowerCase()) {
        'input' => LibertyPinDirection.input,
        'output' => LibertyPinDirection.output,
        'inout' => LibertyPinDirection.inout,
        _ => null,
      };

  /// The cache's JSON form.
  Map<String, Object?> toJson() => <String, Object?>{
    'name': name,
    if (line != null) 'line': line,
    if (attributes.isNotEmpty) 'attrs': attributes,
    if (attributeLines.isNotEmpty) 'attr_lines': attributeLines,
  };

  @override
  String toString() => 'LibertyPgPin($name)';
}

/// A small group read whole: its arguments, its simple and complex
/// attributes and their lines, with any group nested inside it skipped.
///
/// The reader keeps these for a cell's `leakage_power`, `statetable`,
/// `ff_bank`, `latch_bank` and `test_cell` groups ([LibertyCell.groups]) and
/// a library's `operating_conditions` ([LibertyLibrary.groups]).
@immutable
class LibertyGroup {
  /// Creates a group.
  LibertyGroup({
    required this.name,
    List<String> args = const <String>[],
    this.line,
    Map<String, String> attributes = const <String, String>{},
    Map<String, int> attributeLines = const <String, int>{},
    Map<String, List<List<String>>> complexAttributes =
        const <String, List<List<String>>>{},
  }) : args = List<String>.unmodifiable(args),
       attributes = Map<String, String>.unmodifiable(attributes),
       attributeLines = Map<String, int>.unmodifiable(attributeLines),
       complexAttributes = _unmodifiableComplex(complexAttributes);

  /// Decodes a group written by [toJson].
  factory LibertyGroup.fromJson(Map<String, Object?> json) => LibertyGroup(
    name: json['name']! as String,
    args: _stringList(json['args']),
    line: json['line'] as int?,
    attributes: _stringMap(json['attrs']),
    attributeLines: _intMap(json['attr_lines']),
    complexAttributes: _complexMap(json['complex']),
  );

  /// The group's name: `leakage_power`, `operating_conditions`, ...
  final String name;

  /// The group's arguments, `statetable ("A B", "IQ")` giving two.
  final List<String> args;

  /// The 1-based line of the group, or `null` when it was not recorded.
  final int? line;

  /// Every simple attribute by name, as written. An attribute declared
  /// twice keeps its last value.
  final Map<String, String> attributes;

  /// The 1-based line of each attribute in [attributes].
  final Map<String, int> attributeLines;

  /// Every complex attribute by name, each occurrence's arguments in order.
  final Map<String, List<List<String>>> complexAttributes;

  /// The cache's JSON form.
  Map<String, Object?> toJson() => <String, Object?>{
    'name': name,
    if (args.isNotEmpty) 'args': args,
    if (line != null) 'line': line,
    if (attributes.isNotEmpty) 'attrs': attributes,
    if (attributeLines.isNotEmpty) 'attr_lines': attributeLines,
    if (complexAttributes.isNotEmpty) 'complex': complexAttributes,
  };

  @override
  String toString() => 'LibertyGroup($name, $args)';
}

/// Which storage group a sequential cell declares.
enum LibertyStorageKind {
  /// An `ff` group: edge-triggered.
  flipFlop,

  /// A `latch` group: level-sensitive.
  latch,
}

/// The `ff` or `latch` group of a sequential cell: the names of its state
/// variables and the expressions that drive them, as the file writes them.
@immutable
class LibertyStorage {
  /// Creates a storage description.
  LibertyStorage({
    required this.kind,
    required List<String> stateNames,
    this.clockedOn,
    this.nextState,
    this.enable,
    this.dataIn,
    this.clear,
    this.preset,
    this.clearPresetVar1,
    this.clearPresetVar2,
    this.line,
    Map<String, int> attributeLines = const <String, int>{},
  }) : stateNames = List<String>.unmodifiable(stateNames),
       attributeLines = Map<String, int>.unmodifiable(attributeLines);

  /// Decodes a description written by [toJson].
  factory LibertyStorage.fromJson(Map<String, Object?> json) => LibertyStorage(
    kind: LibertyStorageKind.values.byName(json['kind']! as String),
    stateNames: <String>[
      for (final name in json['state']! as List<Object?>) name! as String,
    ],
    clockedOn: json['clocked_on'] as String?,
    nextState: json['next_state'] as String?,
    enable: json['enable'] as String?,
    dataIn: json['data_in'] as String?,
    clear: json['clear'] as String?,
    preset: json['preset'] as String?,
    clearPresetVar1: json['clear_preset_var1'] as String?,
    clearPresetVar2: json['clear_preset_var2'] as String?,
    line: json['line'] as int?,
    attributeLines: _intMap(json['attr_lines']),
  );

  /// Whether this is a flip-flop or a latch.
  final LibertyStorageKind kind;

  /// The group's arguments: the state variable and its complement
  /// (`ff (IQ, IQN)`), which output pin functions refer to.
  final List<String> stateNames;

  /// A flip-flop's `clocked_on` expression.
  final String? clockedOn;

  /// A flip-flop's `next_state` expression.
  final String? nextState;

  /// A latch's `enable` expression.
  final String? enable;

  /// A latch's `data_in` expression.
  final String? dataIn;

  /// The `clear` expression, when the cell has one.
  final String? clear;

  /// The `preset` expression, when the cell has one.
  final String? preset;

  /// The `clear_preset_var1` value (`L`, `H`, `N`, `T` or `X`), when the
  /// cell has one.
  final String? clearPresetVar1;

  /// The `clear_preset_var2` value, when the cell has one.
  final String? clearPresetVar2;

  /// The 1-based line of the group, or `null` when it was not recorded.
  final int? line;

  /// The 1-based line of each attribute the group declares, by name.
  final Map<String, int> attributeLines;

  /// This description with only the state names and the six expressions:
  /// no `clear_preset_var1`/`2` and no lines. See
  /// [LibertyLibrary.withoutDetails].
  LibertyStorage withoutDetails() => LibertyStorage(
    kind: kind,
    stateNames: stateNames,
    clockedOn: clockedOn,
    nextState: nextState,
    enable: enable,
    dataIn: dataIn,
    clear: clear,
    preset: preset,
  );

  /// The cache's JSON form.
  Map<String, Object?> toJson() => <String, Object?>{
    'kind': kind.name,
    'state': stateNames,
    if (clockedOn != null) 'clocked_on': clockedOn,
    if (nextState != null) 'next_state': nextState,
    if (enable != null) 'enable': enable,
    if (dataIn != null) 'data_in': dataIn,
    if (clear != null) 'clear': clear,
    if (preset != null) 'preset': preset,
    if (clearPresetVar1 != null) 'clear_preset_var1': clearPresetVar1,
    if (clearPresetVar2 != null) 'clear_preset_var2': clearPresetVar2,
    if (line != null) 'line': line,
    if (attributeLines.isNotEmpty) 'attr_lines': attributeLines,
  };
}

Map<String, LibertyPortDirection> _pgDirectionsOf(List<LibertyPgPin> pins) =>
    <String, LibertyPortDirection>{
      for (final pin in pins)
        if (pin.direction case final direction?)
          if (direction != LibertyPinDirection.internal)
            pin.name: LibertyPortDirection.values.byName(direction.name),
    };

/// One `cell` group: its name and its ports in declaration order, and the
/// parts of its data sheet the suite reads: the function of each output
/// pin, which pins are clocks and which are tri-state, the type of each
/// power and ground pin, its storage group and its area; and, for checks
/// that cite the file, every pin and attribute with its line.
@immutable
class LibertyCell {
  /// Creates a cell.
  LibertyCell({
    required this.name,
    required List<LibertyPort> ports,
    this.area,
    Map<String, String> functions = const <String, String>{},
    List<String> clockPins = const <String>[],
    List<String> threeStatePins = const <String>[],
    Map<String, String?> pgPins = const <String, String?>{},
    this.storage,
    this.hasOtherStorage = false,
    List<String> stateNames = const <String>[],
    this.line,
    Map<String, String> attributes = const <String, String>{},
    Map<String, int> attributeLines = const <String, int>{},
    List<LibertyPin> pins = const <LibertyPin>[],
    List<LibertyPgPin> pgPinDetails = const <LibertyPgPin>[],
    List<LibertyGroup> groups = const <LibertyGroup>[],
    Map<String, LibertyPortDirection>? pgPinDirections,
  }) : ports = List<LibertyPort>.unmodifiable(ports),
       functions = Map<String, String>.unmodifiable(functions),
       clockPins = List<String>.unmodifiable(clockPins),
       threeStatePins = List<String>.unmodifiable(threeStatePins),
       pgPins = Map<String, String?>.unmodifiable(pgPins),
       stateNames = List<String>.unmodifiable(stateNames),
       attributes = Map<String, String>.unmodifiable(attributes),
       attributeLines = Map<String, int>.unmodifiable(attributeLines),
       pins = List<LibertyPin>.unmodifiable(pins),
       pgPinDetails = List<LibertyPgPin>.unmodifiable(pgPinDetails),
       groups = List<LibertyGroup>.unmodifiable(groups),
       pgPinDirections = Map<String, LibertyPortDirection>.unmodifiable(
         pgPinDirections ?? _pgDirectionsOf(pgPinDetails),
       );

  /// Decodes a cell written by [toJson].
  factory LibertyCell.fromJson(Map<String, Object?> json) {
    final storage = json['storage'];
    final directions = json['pg_dir'] as Map<String, Object?>?;
    return LibertyCell(
      pgPinDirections: directions == null
          ? null
          : <String, LibertyPortDirection>{
              for (final entry in directions.entries)
                entry.key: LibertyPortDirection.values.byName(
                  entry.value! as String,
                ),
            },
      name: json['name']! as String,
      ports: <LibertyPort>[
        for (final port in json['ports']! as List<Object?>)
          LibertyPort.fromJson(port! as Map<String, Object?>),
      ],
      area: (json['area'] as num?)?.toDouble(),
      functions: _stringMap(json['functions']),
      clockPins: _stringList(json['clocks']),
      threeStatePins: _stringList(json['three_state']),
      pgPins: <String, String?>{
        for (final entry
            in ((json['pg'] as Map<String, Object?>?) ??
                    const <String, Object?>{})
                .entries)
          entry.key: entry.value as String?,
      },
      storage: storage == null
          ? null
          : LibertyStorage.fromJson(storage as Map<String, Object?>),
      hasOtherStorage: json['other_storage'] == true,
      stateNames: _stringList(json['state_names']),
      line: json['line'] as int?,
      attributes: _stringMap(json['attrs']),
      attributeLines: _intMap(json['attr_lines']),
      pins: <LibertyPin>[
        for (final pin in (json['pins'] as List<Object?>?) ?? const <Object?>[])
          LibertyPin.fromJson(pin! as Map<String, Object?>),
      ],
      pgPinDetails: <LibertyPgPin>[
        for (final pin
            in (json['pg_pins'] as List<Object?>?) ?? const <Object?>[])
          LibertyPgPin.fromJson(pin! as Map<String, Object?>),
      ],
      groups: <LibertyGroup>[
        for (final group
            in (json['groups'] as List<Object?>?) ?? const <Object?>[])
          LibertyGroup.fromJson(group! as Map<String, Object?>),
      ],
    );
  }

  /// The cell name, which is the module name a design instantiates.
  final String name;

  /// The cell's ports, in the order the Liberty file declares them.
  final List<LibertyPort> ports;

  /// The `area` attribute, in the library's units (square micrometres in
  /// every common library), or `null` when the cell has none.
  final double? area;

  /// The `function` of each pin that has one, by pin name, as written.
  final Map<String, String> functions;

  /// The pins marked `clock : true`, in declaration order.
  final List<String> clockPins;

  /// The pins with a `three_state` attribute, which can drive high
  /// impedance, in declaration order.
  final List<String> threeStatePins;

  /// Every `pg_pin` by name, with its `pg_type` (`primary_power`,
  /// `primary_ground`, `nwell`, ...) or `null` when it declares none.
  final Map<String, String?> pgPins;

  /// The `direction` each `pg_pin` declares, by name, for the pins that
  /// declare `input`, `output` or `inout`; a pin with no direction, or
  /// another value, is absent. An `output` `pg_pin` is the switched rail a
  /// power switch or regulator cell drives. The Verilog port of every
  /// `pg_pin` stays [LibertyPortDirection.inout] in [ports] whatever this
  /// says. Unlike [pgPinDetails], [withoutDetails] keeps it.
  final Map<String, LibertyPortDirection> pgPinDirections;

  /// The cell's single `ff` or `latch` group, or `null`.
  final LibertyStorage? storage;

  /// Whether the cell describes its state some other way: more than one
  /// storage group, an `ff_bank` or `latch_bank`, or a `statetable`.
  final bool hasOtherStorage;

  /// The state variables of every `ff` and `latch` group of the cell, in
  /// declaration order, whether the cell has one such group ([storage]) or
  /// several (then [storage] is `null`). The arguments of an `ff_bank`,
  /// `latch_bank` or `statetable` are in [groups], not here. Empty for a
  /// cell read from a cache written before this field existed.
  final List<String> stateNames;

  /// The 1-based line of the `cell` group, or `null` when it was not
  /// recorded.
  final int? line;

  /// Every simple attribute of the cell group by name, as written. An
  /// attribute declared twice keeps its last value.
  final Map<String, String> attributes;

  /// The 1-based line of each attribute in [attributes].
  final Map<String, int> attributeLines;

  /// Every `pin`, `bus` and `bundle` group of the cell in declaration
  /// order, internal pins included; a group naming several pins gives one
  /// entry each. A name declared twice keeps its first declaration.
  final List<LibertyPin> pins;

  /// Every `pg_pin` group in declaration order, with its attributes.
  final List<LibertyPgPin> pgPinDetails;

  /// The cell's `leakage_power`, `statetable`, `ff_bank`, `latch_bank` and
  /// `test_cell` groups, in declaration order.
  final List<LibertyGroup> groups;

  /// Whether the cell declares `dont_use : true`; `null` when it does not
  /// declare `dont_use` at all.
  bool? get dontUse {
    final value = attributes['dont_use'];
    return value == null ? null : value.toLowerCase() == 'true';
  }

  /// The `cell_leakage_power`, in the library's leakage power unit, or
  /// `null`.
  double? get cellLeakagePower => _number(attributes['cell_leakage_power']);

  /// The cell's `leakage_power` groups, in declaration order.
  List<LibertyGroup> get leakagePowers => <LibertyGroup>[
    for (final group in groups)
      if (group.name == 'leakage_power') group,
  ];

  /// The pin, bus or bundle named [name], or `null`.
  LibertyPin? pin(String name) {
    for (final pin in pins) {
      if (pin.name == name) return pin;
    }
    return null;
  }

  /// This cell with only its interface and the data-sheet fields a
  /// schematic draws ([name], [ports], [area], [functions], [clockPins],
  /// [threeStatePins], [pgPins], [pgPinDirections], [storage] without its
  /// details, [hasOtherStorage] and [stateNames]): no [line], [attributes],
  /// [pins], [pgPinDetails] or [groups]. See [LibertyLibrary.withoutDetails].
  LibertyCell withoutDetails() => LibertyCell(
    name: name,
    ports: ports,
    area: area,
    functions: functions,
    clockPins: clockPins,
    threeStatePins: threeStatePins,
    pgPins: pgPins,
    pgPinDirections: pgPinDirections,
    storage: storage?.withoutDetails(),
    hasOtherStorage: hasOtherStorage,
    stateNames: stateNames,
  );

  /// The cache's JSON form.
  Map<String, Object?> toJson() => <String, Object?>{
    'name': name,
    'ports': <Object?>[for (final port in ports) port.toJson()],
    if (area != null) 'area': area,
    if (functions.isNotEmpty) 'functions': functions,
    if (clockPins.isNotEmpty) 'clocks': clockPins,
    if (threeStatePins.isNotEmpty) 'three_state': threeStatePins,
    if (pgPins.isNotEmpty) 'pg': pgPins,
    if (pgPinDirections.isNotEmpty)
      'pg_dir': <String, String>{
        for (final entry in pgPinDirections.entries)
          entry.key: entry.value.name,
      },
    if (storage != null) 'storage': storage!.toJson(),
    if (hasOtherStorage) 'other_storage': true,
    if (stateNames.isNotEmpty) 'state_names': stateNames,
    if (line != null) 'line': line,
    if (attributes.isNotEmpty) 'attrs': attributes,
    if (attributeLines.isNotEmpty) 'attr_lines': attributeLines,
    if (pins.isNotEmpty)
      'pins': <Object?>[for (final pin in pins) pin.toJson()],
    if (pgPinDetails.isNotEmpty)
      'pg_pins': <Object?>[for (final pin in pgPinDetails) pin.toJson()],
    if (groups.isNotEmpty)
      'groups': <Object?>[for (final group in groups) group.toJson()],
  };

  @override
  String toString() => 'LibertyCell($name, $ports)';
}

/// The cells read from one Liberty file, with the library-level attributes
/// that name its corner and its units.
@immutable
class LibertyLibrary {
  /// Creates a library read from [path].
  LibertyLibrary({
    required this.path,
    required List<LibertyCell> cells,
    this.name,
    List<String> warnings = const <String>[],
    this.line,
    this.isGzip = false,
    Map<String, String> attributes = const <String, String>{},
    Map<String, int> attributeLines = const <String, int>{},
    Map<String, List<List<String>>> complexAttributes =
        const <String, List<List<String>>>{},
    List<LibertyGroup> groups = const <LibertyGroup>[],
    List<({String name, int firstLine, int line})> duplicateCells =
        const <({String name, int firstLine, int line})>[],
  }) : cells = List<LibertyCell>.unmodifiable(cells),
       warnings = List<String>.unmodifiable(warnings),
       attributes = Map<String, String>.unmodifiable(attributes),
       attributeLines = Map<String, int>.unmodifiable(attributeLines),
       complexAttributes = _unmodifiableComplex(complexAttributes),
       groups = List<LibertyGroup>.unmodifiable(groups),
       duplicateCells =
           List<({String name, int firstLine, int line})>.unmodifiable(
             duplicateCells,
           );

  /// Decodes a library written by [toJson].
  factory LibertyLibrary.fromJson(Map<String, Object?> json) => LibertyLibrary(
    path: json['path']! as String,
    name: json['name'] as String?,
    cells: <LibertyCell>[
      for (final cell in json['cells']! as List<Object?>)
        LibertyCell.fromJson(cell! as Map<String, Object?>),
    ],
    warnings: <String>[
      for (final warning in json['warnings']! as List<Object?>)
        warning! as String,
    ],
    line: json['line'] as int?,
    isGzip: json['gzip'] == true,
    attributes: _stringMap(json['attrs']),
    attributeLines: _intMap(json['attr_lines']),
    complexAttributes: _complexMap(json['complex']),
    groups: <LibertyGroup>[
      for (final group
          in (json['groups'] as List<Object?>?) ?? const <Object?>[])
        LibertyGroup.fromJson(group! as Map<String, Object?>),
    ],
    duplicateCells: <({String name, int firstLine, int line})>[
      for (final entry
          in ((json['duplicates'] as List<Object?>?) ?? const <Object?>[])
              .cast<Map<String, Object?>>())
        (
          name: entry['name']! as String,
          firstLine: entry['first_line']! as int,
          line: entry['line']! as int,
        ),
    ],
  );

  /// The Liberty file the cells came from.
  final String path;

  /// The name the `library (...)` group gives, which for a characterised
  /// library usually names its corner (`..._tt_025C_1v80`); `null` when the
  /// group has none.
  final String? name;

  /// Every cell in the file, in declaration order; a cell declared twice
  /// keeps its first declaration.
  final List<LibertyCell> cells;

  /// Things the reader noticed but read past, such as a cell declared
  /// twice in the same file.
  final List<String> warnings;

  /// The 1-based line of the `library` group, or `null` when it was not
  /// recorded.
  final int? line;

  /// Whether the file was gzip-compressed.
  final bool isGzip;

  /// Every simple attribute of the library group by name, as written
  /// (`time_unit`, `nom_voltage`, `default_max_fanout`, ...). An attribute
  /// declared twice keeps its last value.
  final Map<String, String> attributes;

  /// The 1-based line of each attribute in [attributes].
  final Map<String, int> attributeLines;

  /// Every complex attribute of the library group by name, each
  /// occurrence's arguments in order (`capacitive_load_unit (1, pf)`, each
  /// `voltage_map (VDD, 1.8)`).
  final Map<String, List<List<String>>> complexAttributes;

  /// The library's `operating_conditions` groups, in declaration order.
  final List<LibertyGroup> groups;

  /// Each cell declared more than once: its name, the line of the
  /// declaration kept and the line of the one read past.
  final List<({String name, int firstLine, int line})> duplicateCells;

  /// The `operating_conditions` groups, in declaration order.
  List<LibertyGroup> get operatingConditions => <LibertyGroup>[
    for (final group in groups)
      if (group.name == 'operating_conditions') group,
  ];

  /// The `default_operating_conditions`, or `null`.
  String? get defaultOperatingConditions =>
      attributes['default_operating_conditions'];

  /// The `nom_process`, or `null`.
  double? get nomProcess => _number(attributes['nom_process']);

  /// The `nom_voltage`, in the library's voltage unit, or `null`.
  double? get nomVoltage => _number(attributes['nom_voltage']);

  /// The `nom_temperature`, in degrees Celsius, or `null`.
  double? get nomTemperature => _number(attributes['nom_temperature']);

  /// The `default_max_fanout`, or `null`.
  double? get defaultMaxFanout => _number(attributes['default_max_fanout']);

  /// The `default_max_capacitance`, or `null`.
  double? get defaultMaxCapacitance =>
      _number(attributes['default_max_capacitance']);

  /// The `default_fanout_load`, or `null`.
  double? get defaultFanoutLoad => _number(attributes['default_fanout_load']);

  /// The `time_unit` text (`1ns`), or `null`.
  String? get timeUnit => attributes['time_unit'];

  /// The `leakage_power_unit` text (`1nW`), or `null`.
  String? get leakagePowerUnit => attributes['leakage_power_unit'];

  /// The `voltage_unit` text (`1V`), or `null`.
  String? get voltageUnit => attributes['voltage_unit'];

  /// The `current_unit` text (`1mA`), or `null`.
  String? get currentUnit => attributes['current_unit'];

  /// The `capacitive_load_unit` as written (`1pf`), or `null` when the
  /// library has none or it is not a number and a unit.
  String? get capacitiveLoadUnit {
    final args = complexAttributes['capacitive_load_unit']?.last;
    if (args == null || args.length != 2) return null;
    return '${args[0]}${args[1]}';
  }

  /// [timeUnit] in seconds, or `null` when absent or not a unit of time.
  double? get timeUnitSeconds => _unitScale(timeUnit, 's');

  /// [leakagePowerUnit] in watts, or `null` when absent or not a unit of
  /// power.
  double? get leakagePowerUnitWatts => _unitScale(leakagePowerUnit, 'w');

  /// [voltageUnit] in volts, or `null` when absent or not a unit of
  /// voltage.
  double? get voltageUnitVolts => _unitScale(voltageUnit, 'v');

  /// [currentUnit] in amperes, or `null` when absent or not a unit of
  /// current.
  double? get currentUnitAmperes => _unitScale(currentUnit, 'a');

  /// [capacitiveLoadUnit] in farads, or `null` when absent or not a unit of
  /// capacitance.
  double? get capacitiveLoadUnitFarads => _unitScale(capacitiveLoadUnit, 'f');

  /// The cell named [name], or `null`.
  LibertyCell? cell(String name) {
    for (final cell in cells) {
      if (cell.name == name) return cell;
    }
    return null;
  }

  /// This library with only what a gate-level reader or a schematic needs:
  /// [path], [name], [warnings] and each cell's
  /// [LibertyCell.withoutDetails]. No attribute map, group, line, pin
  /// detail or [isGzip] is kept.
  ///
  /// The detail is what library checks cite, and it is most of the model:
  /// on a typical standard-cell library it is many times the JSON and
  /// several times the memory of the interfaces alone. A reader that keeps
  /// libraries for a long time, caches them, or copies them between
  /// isolates, and cites nothing, keeps this form.
  LibertyLibrary withoutDetails() => LibertyLibrary(
    path: path,
    name: name,
    cells: <LibertyCell>[for (final cell in cells) cell.withoutDetails()],
    warnings: warnings,
  );

  /// The cache's JSON form.
  Map<String, Object?> toJson() => <String, Object?>{
    'path': path,
    if (name != null) 'name': name,
    'cells': <Object?>[for (final cell in cells) cell.toJson()],
    'warnings': warnings,
    if (line != null) 'line': line,
    if (isGzip) 'gzip': true,
    if (attributes.isNotEmpty) 'attrs': attributes,
    if (attributeLines.isNotEmpty) 'attr_lines': attributeLines,
    if (complexAttributes.isNotEmpty) 'complex': complexAttributes,
    if (groups.isNotEmpty)
      'groups': <Object?>[for (final group in groups) group.toJson()],
    if (duplicateCells.isNotEmpty)
      'duplicates': <Object?>[
        for (final entry in duplicateCells)
          <String, Object?>{
            'name': entry.name,
            'first_line': entry.firstLine,
            'line': entry.line,
          },
      ],
  };
}

/// Thrown when a Liberty file cannot be read as Liberty: a syntax error,
/// an unterminated group or string, or a file that cannot be opened.
@immutable
class LibertyParseException implements Exception {
  /// Creates an exception for [path], at [line] when there is one.
  const LibertyParseException(this.path, this.message, {this.line});

  /// The Liberty file that failed.
  final String path;

  /// What went wrong, in English.
  final String message;

  /// The 1-based line the problem was found on, when it has one.
  final int? line;

  /// `path, line N: message`, the form shown to the user.
  String get description =>
      line == null ? '$path: $message' : '$path, line $line: $message';

  @override
  String toString() => 'LibertyParseException: $description';
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

/// [text] as a number, or `null` when absent or not a number.
double? _number(String? text) => text == null ? null : double.tryParse(text);

/// The SI prefixes a Liberty unit may carry, as powers of ten.
const Map<String, double> _prefixes = <String, double>{
  '': 1,
  'k': 1e3,
  'm': 1e-3,
  'u': 1e-6,
  'n': 1e-9,
  'p': 1e-12,
  'f': 1e-15,
};

/// The size in SI base units of a Liberty unit such as `1ns`, `100ps`,
/// `1nW` or `1pf`: a number, an optional SI prefix and the [base] unit
/// letter, compared without case. `null` when [text] is absent or not of
/// that form, so a unit the reader cannot read is never guessed.
double? _unitScale(String? text, String base) {
  if (text == null) return null;
  final match = RegExp(
    r'^\s*([0-9]*\.?[0-9]+(?:[eE][-+]?[0-9]+)?)\s*([a-zA-Z]+)\s*$',
  ).firstMatch(text);
  if (match == null) return null;
  final value = double.parse(match.group(1)!);
  final unit = match.group(2)!.toLowerCase();
  if (!unit.endsWith(base)) return null;
  final prefix = unit.substring(0, unit.length - base.length);
  final scale = _prefixes[prefix];
  return scale == null ? null : value * scale;
}

Map<String, String> _stringMap(Object? json) => <String, String>{
  for (final entry
      in ((json as Map<String, Object?>?) ?? const <String, Object?>{}).entries)
    entry.key: entry.value! as String,
};

Map<String, int> _intMap(Object? json) => <String, int>{
  for (final entry
      in ((json as Map<String, Object?>?) ?? const <String, Object?>{}).entries)
    entry.key: entry.value! as int,
};

List<String> _stringList(Object? json) => <String>[
  for (final value in (json as List<Object?>?) ?? const <Object?>[])
    value! as String,
];

Map<String, List<List<String>>> _complexMap(
  Object? json,
) => <String, List<List<String>>>{
  for (final entry
      in ((json as Map<String, Object?>?) ?? const <String, Object?>{}).entries)
    entry.key: <List<String>>[
      for (final args in entry.value! as List<Object?>) _stringList(args),
    ],
};

Map<String, List<List<String>>> _unmodifiableComplex(
  Map<String, List<List<String>>> source,
) => Map<String, List<List<String>>>.unmodifiable(<String, List<List<String>>>{
  for (final entry in source.entries)
    entry.key: List<List<String>>.unmodifiable(<List<String>>[
      for (final args in entry.value) List<String>.unmodifiable(args),
    ]),
});
