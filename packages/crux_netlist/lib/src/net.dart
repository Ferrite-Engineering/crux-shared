// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_netlist/crux_netlist.dart' show Module;
import 'package:crux_netlist/src/bit_ref.dart';
import 'package:crux_netlist/src/json_shape.dart';
import 'package:crux_netlist/src/module.dart' show Module;
import 'package:meta/meta.dart';

/// A named net inside a [Module] — the Yosys equivalent of a `wire` /
/// `signal`. Carries a vector of [bits] in LSB-first order and any source
/// attributes attached to the declaration.
///
/// [offset] and [upto] are the declared range, as Yosys's `write_json`
/// records it: `input [31:2] a` has offset 2, `input [0:7] b` is up-to.
/// [hdlIndex] turns a position in [bits] into the index the source uses.
@immutable
class Net {
  /// Creates a named net.
  const Net({
    required this.name,
    required this.bits,
    required this.attributes,
    this.hideName = false,
    this.offset = 0,
    this.upto = false,
  });

  /// Parses a net from the JSON shape Yosys writes under
  /// `modules.<m>.netnames.<name>`.
  ///
  /// Throws [FormatException], naming the field, when a field has the wrong
  /// JSON type.
  factory Net.fromJson(String name, Map<String, Object?> json) {
    final hideName = readHideName(json);
    final rawBits = optionalJsonList(json, 'bits');
    final bits = <BitRef>[
      for (final bit in rawBits) BitRef.fromJson(bit),
    ];
    final attributesRaw = optionalJsonObject(json, 'attributes');
    final attributes = <String, String>{
      for (final entry in attributesRaw.entries)
        entry.key: jsonScalarString(entry.value, 'attributes.${entry.key}'),
    };
    return Net(
      name: name,
      bits: bits,
      attributes: attributes,
      hideName: hideName,
      offset: _readOffset(json),
      upto: _readUpto(json),
    );
  }

  static int _readOffset(Map<String, Object?> json) {
    final value = json['offset'];
    if (value == null) return 0;
    if (value is int) return value;
    throw FormatException(
      '"offset" is ${describeJsonValue(value)}, expected an integer',
    );
  }

  static bool _readUpto(Map<String, Object?> json) {
    final value = json['upto'];
    if (value == null) return false;
    if (value is int) return value != 0;
    if (value is bool) return value;
    throw FormatException(
      '"upto" is ${describeJsonValue(value)}, expected an integer',
    );
  }

  /// Net name as declared in the source HDL (or auto-generated when
  /// [hideName] is true).
  final String name;

  /// Bits making up this net, in LSB-first order.
  final List<BitRef> bits;

  /// Source attributes attached to the net (e.g. `src`, `keep`).
  final Map<String, String> attributes;

  /// Whether Yosys auto-generated the name (true) or it came from the
  /// source HDL (false).
  final bool hideName;

  /// The lowest index the source declares: 2 for `[31:2]`, 0 for `[7:0]`
  /// and for `[0:7]`. Yosys's `offset`; 0 when it writes none.
  final int offset;

  /// Whether the source declares the range up-to, lowest index first
  /// (`[0:7]`), so that [bits]' least significant bit has the highest
  /// index. Yosys's `upto`.
  final bool upto;

  /// Width of the net in bits.
  int get width => bits.length;

  /// The index the source uses for the bit at [position] in [bits]
  /// (position 0 is the least significant bit): `offset + position`, or for
  /// an up-to range `offset + width - 1 - position`, as Yosys's
  /// `RTLIL::Wire::to_hdl_index` reads its own `start_offset` and `upto`.
  int hdlIndex(int position) =>
      upto ? offset + width - 1 - position : offset + position;

  /// The position in [bits] of the bit the source calls [index], or null
  /// when the declared range does not hold it. The inverse of [hdlIndex].
  int? positionOf(int index) {
    final position = upto ? offset + width - 1 - index : index - offset;
    return position >= 0 && position < width ? position : null;
  }

  /// The declared range as the source writes it: `[31:2]`, `[0:7]`; `[0:0]`
  /// for an empty net.
  String get declaredRange {
    if (bits.isEmpty) return '[0:0]';
    final msb = hdlIndex(width - 1);
    final lsb = hdlIndex(0);
    return '[$msb:$lsb]';
  }

  /// Returns a copy with the given fields replaced.
  Net copyWith({
    String? name,
    List<BitRef>? bits,
    Map<String, String>? attributes,
    bool? hideName,
    int? offset,
    bool? upto,
  }) {
    return Net(
      name: name ?? this.name,
      bits: bits ?? this.bits,
      attributes: attributes ?? this.attributes,
      hideName: hideName ?? this.hideName,
      offset: offset ?? this.offset,
      upto: upto ?? this.upto,
    );
  }

  /// Yosys-compatible JSON map. Does not include the net's name (that key
  /// lives one level up in the enclosing map). `offset` and `upto` are
  /// written only when they differ from 0 and false, as Yosys writes them.
  Map<String, Object?> toJson() => <String, Object?>{
    'hide_name': hideName ? 1 : 0,
    'bits': <Object>[for (final bit in bits) bit.toJson()],
    if (offset != 0) 'offset': offset,
    if (upto) 'upto': 1,
    'attributes': attributes,
  };

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! Net) return false;
    if (other.name != name) return false;
    if (other.hideName != hideName) return false;
    if (other.offset != offset || other.upto != upto) return false;
    if (other.bits.length != bits.length) return false;
    for (var i = 0; i < bits.length; i++) {
      if (other.bits[i] != bits[i]) return false;
    }
    if (other.attributes.length != attributes.length) return false;
    for (final entry in attributes.entries) {
      if (other.attributes[entry.key] != entry.value) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    name,
    hideName,
    offset,
    upto,
    Object.hashAll(bits),
    _mapHash(attributes),
  );

  @override
  String toString() => 'Net(name: $name, width: $width)';
}

int _mapHash<K, V>(Map<K, V> map) {
  var hash = 0;
  for (final entry in map.entries) {
    hash ^= Object.hash(entry.key, entry.value);
  }
  return hash;
}
