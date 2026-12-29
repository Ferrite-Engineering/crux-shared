// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:edacrux_cxp/src/cxp_time.dart';
import 'package:edacrux_cxp/src/element_id.dart';
import 'package:edacrux_cxp/src/messages/cxp_message.dart';
import 'package:meta/meta.dart';

/// The most elements one `request_signal_values` may name (CXP §9.13.3).
const int kCxpSignalValuesMaxElements = 256;

/// The longest element path a `request_signal_values` may carry, in UTF-16
/// code units (CXP §9.13.3).
const int kCxpSignalPathMaxLength = 1024;

/// The longest `value` string of a signal value, in characters (CXP §9.14.1).
const int kCxpSignalValueMaxLength = 1024;

/// The longest `trace_id` a peer may send (CXP §9.12, §9.13).
const int kCxpTraceIdMaxLength = 256;

/// The longest `root` a `request_signal_values` may carry, in UTF-16 code
/// units (CXP §9.13).
const int kCxpSignalRootMaxLength = 1024;

/// The shortest interval between two `notify_cursor` messages to one peer
/// (CXP §9.12). A sender coalesces a drag to at most one message per
/// interval and always sends the position the cursor comes to rest at.
const Duration kCxpCursorMinInterval = Duration(milliseconds: 100);

/// The `state` of one signal value (CXP §9.14). An open vocabulary: a state
/// this build does not know is read as [unavailable].
abstract final class CxpSignalState {
  /// Every bit is `0` or `1`.
  static const String known = 'known';

  /// Not every bit is `0` or `1`, and not every bit is `z`.
  static const String x = 'x';

  /// Every bit is `z`.
  static const String z = 'z';

  /// No such signal under the request's root (CXP §9.13.2).
  static const String unknownPath = 'unknown_path';

  /// The request has no root and the path's tail has one or more
  /// (CXP §9.13.2).
  static const String ambiguousPath = 'ambiguous_path';

  /// The receiver states no value: a kind it does not read, a signal that is
  /// not a bit vector, or a value too long even in hex.
  static const String unavailable = 'unavailable';

  /// The states this revision registers.
  static const List<String> registered = <String>[
    known,
    x,
    z,
    unknownPath,
    ambiguousPath,
    unavailable,
  ];

  /// Whether [state] carries a value, radix and width: `known`, `x`, `z`.
  static bool isRead(String state) =>
      state == known || state == x || state == z;
}

/// The radices CXP §9.14.1 registers for a signal value.
abstract final class CxpSignalRadix {
  /// One character per bit, most significant first.
  static const String binary = 'binary';

  /// One digit per three bits, counted from the least significant.
  static const String octal = 'octal';

  /// One digit per four bits, counted from the least significant.
  static const String hex = 'hex';

  /// The bits as an unsigned decimal number.
  static const String unsigned = 'unsigned';

  /// The bits as a two's complement decimal number.
  static const String signed = 'signed';

  /// The radices this revision registers.
  static const List<String> registered = <String>[
    binary,
    octal,
    hex,
    unsigned,
    signed,
  ];
}

/// Peer announces where its time cursor is (CXP §9.12, revision 13).
///
/// A statement, not a request: the instant the sender's user is looking at in
/// the trace the sender has open. It names no element, so it is never read as
/// a selection, and it goes only to peers subscribed to it. [time] is null
/// when the sender has no cursor; the key is still sent, as `null`.
///
/// A time with a unit counts from the start of the simulation; a tick count
/// counts ticks of the sender's own trace, which a peer uses only by sending
/// it back in a [RequestSignalValues] with the same [traceId].
@immutable
class NotifyCursor extends CxpMessage {
  /// Creates a NotifyCursor. [time] null says the sender has no cursor.
  ///
  /// Throws an [ArgumentError] when [traceId] is longer than
  /// [kCxpTraceIdMaxLength].
  NotifyCursor({required this.time, this.designId, this.traceId}) {
    _checkTraceId(traceId);
  }

  /// Decodes a [NotifyCursor] from its JSON payload.
  ///
  /// Throws a [FormatException] (answered `malformed_payload`) when `time` is
  /// absent, or is neither `null` nor a time in the grammar of CXP §9.3.3,
  /// and when `design_id` or `trace_id` is present and not a string, or
  /// `trace_id` is too long.
  factory NotifyCursor.fromJson(Map<String, Object?> json) {
    if (!json.containsKey('time')) {
      throw const FormatException(
        'NotifyCursor.fromJson: missing "time" (null when there is no cursor)',
      );
    }
    final time = CxpTime.fromJson(json['time']);
    final designId = _optionalString(json, 'design_id', 'NotifyCursor');
    final traceId = _optionalString(json, 'trace_id', 'NotifyCursor');
    if (traceId != null && traceId.length > kCxpTraceIdMaxLength) {
      throw const FormatException('NotifyCursor.fromJson: "trace_id" too long');
    }
    return NotifyCursor(time: time, designId: designId, traceId: traceId);
  }

  /// The cursor's time, or null when the sender has no cursor.
  final CxpTime? time;

  /// The design the trace belongs to, when the sender knows it.
  final String? designId;

  /// The sender's opaque name for the trace whose cursor this is.
  final String? traceId;

  @override
  String get kind => CxpMessageKind.notifyCursor;

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'time': time?.toJson(),
    'design_id': ?designId,
    'trace_id': ?traceId,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is NotifyCursor &&
          other.time == time &&
          other.designId == designId &&
          other.traceId == traceId);

  @override
  int get hashCode => Object.hash(time, designId, traceId);

  @override
  String toString() =>
      'NotifyCursor(${time?.toJson() ?? 'no cursor'}'
      '${traceId == null ? '' : ', trace=$traceId'})';
}

/// Peer asks another for the values the named signals hold at one instant
/// of a trace it has open (CXP §9.13, revision 13).
///
/// Directed at one peer and answered by a [RequestSignalValuesAck], whether
/// or not the receiver read anything. The receiver answers from a trace it
/// already has open: [traceId] first, then [designId], then its active
/// window (§9.13.1). Paths are read under one root per request (§9.13.2,
/// `matchCxpSignalPaths`).
///
/// [elements] are what to read, not references in the sense of the delivery
/// predicate: the message is never routed by subscription, so
/// [referencedElements] stays empty.
@immutable
class RequestSignalValues extends CxpMessage {
  /// Creates a RequestSignalValues.
  ///
  /// Throws an [ArgumentError] for a request CXP §9.13 calls malformed: no
  /// elements or more than [kCxpSignalValuesMaxElements], an empty path or
  /// one longer than [kCxpSignalPathMaxLength], a [traceId] longer than
  /// [kCxpTraceIdMaxLength], a [root] longer than [kCxpSignalRootMaxLength].
  RequestSignalValues({
    required this.time,
    required List<ElementId> elements,
    this.designId,
    this.traceId,
    this.root,
    this.radixHint,
  }) : elements = List<ElementId>.unmodifiable(elements) {
    final problem = _elementsProblem(this.elements);
    if (problem != null) {
      throw ArgumentError.value(elements, 'elements', problem);
    }
    _checkTraceId(traceId);
    if (root != null && root!.length > kCxpSignalRootMaxLength) {
      throw ArgumentError.value(root, 'root', 'too long');
    }
  }

  /// Decodes a [RequestSignalValues] from its JSON payload.
  ///
  /// Throws a [FormatException] (answered `malformed_payload`) for each rule
  /// of CXP §9.13: `time` absent, `null` or outside the grammar; `elements`
  /// absent, not an array, empty or too long; an entry that is not an
  /// element reference or whose path is empty or too long; an optional field
  /// present and not a string; a `trace_id` or `root` too long.
  factory RequestSignalValues.fromJson(Map<String, Object?> json) {
    final time = CxpTime.fromJson(json['time']);
    if (time == null) {
      throw const FormatException(
        'RequestSignalValues.fromJson: missing "time"',
      );
    }
    final raw = json['elements'];
    if (raw is! List) {
      throw const FormatException(
        'RequestSignalValues.fromJson: missing or non-array "elements"',
      );
    }
    final elements = <ElementId>[];
    for (final entry in raw) {
      if (entry is! Map) {
        throw const FormatException(
          'RequestSignalValues.fromJson: an element is not an object',
        );
      }
      elements.add(ElementId.fromJson(entry.cast<String, Object?>()));
    }
    final problem = _elementsProblem(elements);
    if (problem != null) {
      throw FormatException('RequestSignalValues.fromJson: $problem');
    }
    final designId = _optionalString(json, 'design_id', 'RequestSignalValues');
    final traceId = _optionalString(json, 'trace_id', 'RequestSignalValues');
    final root = _optionalString(json, 'root', 'RequestSignalValues');
    final radixHint = _optionalString(
      json,
      'radix_hint',
      'RequestSignalValues',
    );
    if (traceId != null && traceId.length > kCxpTraceIdMaxLength) {
      throw const FormatException(
        'RequestSignalValues.fromJson: "trace_id" too long',
      );
    }
    if (root != null && root.length > kCxpSignalRootMaxLength) {
      throw const FormatException(
        'RequestSignalValues.fromJson: "root" too long',
      );
    }
    return RequestSignalValues(
      time: time,
      elements: elements,
      designId: designId,
      traceId: traceId,
      root: root,
      radixHint: radixHint,
    );
  }

  /// The instant to read. A tick count counts ticks of the trace the
  /// receiver reads.
  final CxpTime time;

  /// What to read, 1 to [kCxpSignalValuesMaxElements] references. Kinds
  /// other than `signal`, `net` and `port` are answered `unavailable`.
  final List<ElementId> elements;

  /// The design whose trace to read.
  final String? designId;

  /// The trace to read, in the receiver's own naming.
  final String? traceId;

  /// The trace scope the design top stands for; the empty string is the
  /// trace's top level. Null lets the receiver choose (§9.13.2).
  final String? root;

  /// The radix the requester would like for a signal the receiver does not
  /// show (§9.14.1).
  final String? radixHint;

  @override
  String get kind => CxpMessageKind.requestSignalValues;

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'time': time.toJson(),
    'elements': elements.map((e) => e.toJson()).toList(growable: false),
    'design_id': ?designId,
    'trace_id': ?traceId,
    'root': ?root,
    'radix_hint': ?radixHint,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RequestSignalValues &&
          other.time == time &&
          _listEq(other.elements, elements) &&
          other.designId == designId &&
          other.traceId == traceId &&
          other.root == root &&
          other.radixHint == radixHint);

  @override
  int get hashCode => Object.hash(
    time,
    Object.hashAll(elements),
    designId,
    traceId,
    root,
    radixHint,
  );

  @override
  String toString() =>
      'RequestSignalValues(${elements.length} at ${time.toJson()})';
}

/// One signal's answer in a [RequestSignalValuesAck] (CXP §9.14).
///
/// A read value ([isRead]: state `known`, `x` or `z`) carries a [value]
/// string in [radix] and a [width] in bits; any other state carries none.
@immutable
final class CxpSignalValue {
  const CxpSignalValue._({
    required this.path,
    required this.state,
    this.value,
    this.radix,
    this.width,
  });

  /// A value that was read.
  ///
  /// Throws an [ArgumentError] when [state] is not `known`, `x` or `z`, or
  /// when [value] does not follow CXP §9.14.1 for [radix], [width] and
  /// [state] (see [cxpSignalValueProblem]).
  factory CxpSignalValue.read({
    required String path,
    required String state,
    required String value,
    required String radix,
    required int width,
  }) {
    if (!CxpSignalState.isRead(state)) {
      throw ArgumentError.value(state, 'state', 'not a state with a value');
    }
    final problem = cxpSignalValueProblem(
      state: state,
      value: value,
      radix: radix,
      width: width,
    );
    if (problem != null) throw ArgumentError(problem);
    return CxpSignalValue._(
      path: path,
      state: state,
      value: value,
      radix: radix,
      width: width,
    );
  }

  /// A path for which no value is stated: [state] is `unknown_path`,
  /// `ambiguous_path`, `unavailable`, or a state this build does not know.
  ///
  /// Throws an [ArgumentError] when [state] is `known`, `x` or `z`.
  factory CxpSignalValue.unread({required String path, required String state}) {
    if (CxpSignalState.isRead(state)) {
      throw ArgumentError.value(state, 'state', 'needs a value');
    }
    return CxpSignalValue._(path: path, state: state);
  }

  /// Encodes [bits] (most significant first) as CXP §9.14.1 says, in
  /// [radix], one of [CxpSignalRadix.registered].
  ///
  /// Each bit is `0`, `1`, `x` or `z`, in either case; a nine-valued signal's
  /// `L` and `H` read as `0` and `1`, and `U`, `W` and `-` as `x`. The state
  /// follows from the bits. A value longer than [kCxpSignalValueMaxLength]
  /// characters is sent in hex instead, and one longer than that even in hex
  /// is `unavailable`.
  ///
  /// Throws an [ArgumentError] when [bits] is empty or holds another
  /// character, or [radix] is not registered.
  factory CxpSignalValue.fromBits({
    required String path,
    required String bits,
    required String radix,
  }) {
    if (!CxpSignalRadix.registered.contains(radix)) {
      throw ArgumentError.value(radix, 'radix', 'not a registered radix');
    }
    if (bits.isEmpty) {
      throw ArgumentError.value(bits, 'bits', 'must not be empty');
    }
    final normalized = StringBuffer();
    for (final unit in bits.split('')) {
      final bit = _bitOf(unit);
      if (bit == null) {
        throw ArgumentError.value(bits, 'bits', 'holds "$unit"');
      }
      normalized.write(bit);
    }
    final b = normalized.toString();
    final state = _stateOfBits(b);
    var chosen = radix;
    var value = _encode(b, state, chosen);
    if (value.length > kCxpSignalValueMaxLength &&
        chosen != CxpSignalRadix.hex) {
      chosen = CxpSignalRadix.hex;
      value = _encode(b, state, chosen);
    }
    if (value.length > kCxpSignalValueMaxLength) {
      return CxpSignalValue._(path: path, state: CxpSignalState.unavailable);
    }
    return CxpSignalValue._(
      path: path,
      state: state,
      value: value,
      radix: chosen,
      width: b.length,
    );
  }

  /// Decodes one value of an acknowledgement.
  ///
  /// Throws a [FormatException] when [json] is not an object with string
  /// `path` and `state`, or when a read state lacks a string `value` and
  /// `radix` and an integer `width` of at least 1, or its value does not
  /// follow CXP §9.14.1. A state this build does not know keeps only its
  /// path and state.
  factory CxpSignalValue.fromJson(Object? json) {
    if (json is! Map) {
      throw const FormatException('CxpSignalValue.fromJson: not an object');
    }
    final path = json['path'];
    final state = json['state'];
    if (path is! String) {
      throw const FormatException('CxpSignalValue.fromJson: missing "path"');
    }
    if (state is! String) {
      throw const FormatException('CxpSignalValue.fromJson: missing "state"');
    }
    if (!CxpSignalState.isRead(state)) {
      return CxpSignalValue._(path: path, state: state);
    }
    final value = json['value'];
    final radix = json['radix'];
    final width = json['width'];
    if (value is! String || radix is! String || width is! int) {
      throw const FormatException(
        'CxpSignalValue.fromJson: a read value needs "value", "radix" and '
        '"width"',
      );
    }
    final problem = cxpSignalValueProblem(
      state: state,
      value: value,
      radix: radix,
      width: width,
    );
    if (problem != null) {
      throw FormatException('CxpSignalValue.fromJson: $problem');
    }
    return CxpSignalValue._(
      path: path,
      state: state,
      value: value,
      radix: radix,
      width: width,
    );
  }

  /// The requested path, exactly as it was sent.
  final String path;

  /// One of [CxpSignalState], or a state this build does not know.
  final String state;

  /// The value in [radix]; null unless [isRead].
  final String? value;

  /// The radix of [value]; null unless [isRead].
  final String? radix;

  /// The number of bits; null unless [isRead].
  final int? width;

  /// Whether a value was read (state `known`, `x` or `z`).
  bool get isRead => CxpSignalState.isRead(state);

  /// The state a requester acts on: [state] when this build knows it, and
  /// `unavailable` otherwise (the vocabulary is open, CXP §9.14).
  String get effectiveState => CxpSignalState.registered.contains(state)
      ? state
      : CxpSignalState.unavailable;

  /// The JSON form.
  Map<String, Object?> toJson() => <String, Object?>{
    'path': path,
    'state': state,
    if (isRead) ...<String, Object?>{
      'value': value,
      'radix': radix,
      'width': width,
    },
  };

  @override
  bool operator ==(Object other) =>
      other is CxpSignalValue &&
      other.path == path &&
      other.state == state &&
      other.value == value &&
      other.radix == radix &&
      other.width == width;

  @override
  int get hashCode => Object.hash(path, state, value, radix, width);

  @override
  String toString() => isRead
      ? 'CxpSignalValue($path = $value $radix/$width, $state)'
      : 'CxpSignalValue($path, $state)';
}

/// Acknowledgement of a [RequestSignalValues] (CXP §9.14).
///
/// When [honored], [time] is the instant the values are for (the requester
/// shows it, not the time it asked for), [values] holds one entry per
/// requested element in order, and [root] names the root they were read
/// under whenever one was read.
@immutable
class RequestSignalValuesAck extends CxpMessage {
  /// Creates a RequestSignalValuesAck.
  ///
  /// Throws an [ArgumentError] when [honored] is true without a [time], or
  /// when a value was read and [root] is null.
  RequestSignalValuesAck({
    required this.inReplyTo,
    required this.honored,
    this.reason,
    this.time,
    List<CxpSignalValue> values = const <CxpSignalValue>[],
    this.root,
    this.traceId,
  }) : values = List<CxpSignalValue>.unmodifiable(values) {
    if (honored && time == null) {
      throw ArgumentError.value(time, 'time', 'an honoured ack names the time');
    }
    if (honored && root == null && this.values.any((v) => v.isRead)) {
      throw ArgumentError.value(root, 'root', 'a read value needs the root');
    }
  }

  /// An acknowledgement that reads nothing, saying why.
  factory RequestSignalValuesAck.declined({
    required String inReplyTo,
    String? reason,
  }) => RequestSignalValuesAck(
    inReplyTo: inReplyTo,
    honored: false,
    reason: reason,
  );

  /// Decodes a [RequestSignalValuesAck] from its JSON payload.
  ///
  /// Throws a [FormatException] (answered `malformed_payload`) for each rule
  /// of CXP §9.14. An acknowledgement with `honored: false` keeps only its
  /// reason; its other fields are not read.
  factory RequestSignalValuesAck.fromJson(Map<String, Object?> json) {
    final inReplyTo = json['in_reply_to'];
    final honored = json['honored'];
    if (inReplyTo is! String) {
      throw const FormatException(
        'RequestSignalValuesAck.fromJson: missing "in_reply_to"',
      );
    }
    if (honored is! bool) {
      throw const FormatException(
        'RequestSignalValuesAck.fromJson: missing "honored"',
      );
    }
    final reason = json['reason'];
    if (!honored) {
      return RequestSignalValuesAck(
        inReplyTo: inReplyTo,
        honored: false,
        reason: reason is String ? reason : null,
      );
    }
    final time = CxpTime.fromJson(json['time']);
    if (time == null) {
      throw const FormatException(
        'RequestSignalValuesAck.fromJson: an honoured ack needs "time"',
      );
    }
    final rawValues = json['values'];
    if (rawValues is! List) {
      throw const FormatException(
        'RequestSignalValuesAck.fromJson: an honoured ack needs "values"',
      );
    }
    final values = <CxpSignalValue>[
      for (final entry in rawValues) CxpSignalValue.fromJson(entry),
    ];
    final root = _optionalString(json, 'root', 'RequestSignalValuesAck');
    if (root == null && values.any((v) => v.isRead)) {
      throw const FormatException(
        'RequestSignalValuesAck.fromJson: a read value needs "root"',
      );
    }
    final traceId = _optionalString(json, 'trace_id', 'RequestSignalValuesAck');
    return RequestSignalValuesAck(
      inReplyTo: inReplyTo,
      honored: true,
      reason: reason is String ? reason : null,
      time: time,
      values: values,
      root: root,
      traceId: traceId,
    );
  }

  /// The [CxpEnvelope.messageId] of the request this acknowledges.
  final String inReplyTo;

  /// Whether the receiver read values.
  final bool honored;

  /// Why not, when [honored] is false.
  final String? reason;

  /// The instant the values are for; set when [honored].
  final CxpTime? time;

  /// One value per requested element, in the request's order; empty unless
  /// [honored].
  final List<CxpSignalValue> values;

  /// The root the values were read under; the empty string is the trace's
  /// top level.
  final String? root;

  /// The trace read, in the receiver's own naming.
  final String? traceId;

  /// Whether these [values] answer [request] one for one and in order, each
  /// with the requested path. A requester discards an acknowledgement that
  /// does not (CXP §9.14).
  bool answers(RequestSignalValues request) {
    if (!honored || values.length != request.elements.length) return false;
    for (var i = 0; i < values.length; i++) {
      if (values[i].path != request.elements[i].path) return false;
    }
    return true;
  }

  @override
  String get kind => CxpMessageKind.requestSignalValuesAck;

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'in_reply_to': inReplyTo,
    'honored': honored,
    'reason': ?reason,
    if (honored) ...<String, Object?>{
      'time': time!.toJson(),
      'values': values.map((v) => v.toJson()).toList(growable: false),
      'root': ?root,
      'trace_id': ?traceId,
    },
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RequestSignalValuesAck &&
          other.inReplyTo == inReplyTo &&
          other.honored == honored &&
          other.reason == reason &&
          other.time == time &&
          _listEq(other.values, values) &&
          other.root == root &&
          other.traceId == traceId);

  @override
  int get hashCode => Object.hash(
    inReplyTo,
    honored,
    reason,
    time,
    Object.hashAll(values),
    root,
    traceId,
  );

  @override
  String toString() =>
      'RequestSignalValuesAck(replyTo=$inReplyTo, honored=$honored'
      '${honored ? ', ${values.length} at ${time!.toJson()}' : ''}'
      '${reason == null ? '' : ', reason=$reason'})';
}

/// Why [value] does not follow CXP §9.14.1 for [radix], [width] and [state],
/// or null when it does.
///
/// Every value: [width] at least 1 and [value] at most
/// [kCxpSignalValueMaxLength] characters. A registered radix also fixes the
/// digit count and alphabet, the top digit's range for a width that is not a
/// multiple of the group, and the [state] the digits imply; a decimal value
/// is in range for [width] and is `x` or `z` for those states. A radix this
/// build does not know is checked only for length, and is never converted.
String? cxpSignalValueProblem({
  required String state,
  required String value,
  required String radix,
  required int width,
}) {
  if (width < 1) return 'the width must be at least 1';
  if (value.isEmpty) return 'the value is empty';
  if (value.length > kCxpSignalValueMaxLength) return 'the value is too long';
  switch (radix) {
    case CxpSignalRadix.binary:
      return _groupedProblem(value, state, width, 1);
    case CxpSignalRadix.octal:
      return _groupedProblem(value, state, width, 3);
    case CxpSignalRadix.hex:
      return _groupedProblem(value, state, width, 4);
    case CxpSignalRadix.unsigned:
    case CxpSignalRadix.signed:
      return _decimalProblem(value, state, width, signed: radix == 'signed');
    default:
      return null;
  }
}

// ---------------------------------------------------------------------------

final BigInt _two = BigInt.two;

String? _groupedProblem(String value, String state, int width, int group) {
  final digits = (width + group - 1) ~/ group;
  if (value.length != digits) {
    return 'expected $digits digits for $width bits, got ${value.length}';
  }
  final topBits = width - (digits - 1) * group;
  var anyKnownDigit = false;
  var anyZ = false;
  var anyX = false;
  for (var i = 0; i < value.length; i++) {
    final digit = value[i];
    if (digit == 'x') {
      anyX = true;
      continue;
    }
    if (digit == 'z') {
      anyZ = true;
      continue;
    }
    final n = int.tryParse(digit, radix: 1 << group);
    if (n == null || digit != digit.toLowerCase()) {
      return 'the value holds "$digit"';
    }
    if (i == 0 && n >= (1 << topBits)) {
      return 'the top digit "$digit" is wider than its $topBits bits';
    }
    anyKnownDigit = true;
  }
  final implied = (!anyX && !anyZ)
      ? CxpSignalState.known
      : (anyZ && !anyX && !anyKnownDigit)
      ? CxpSignalState.z
      : CxpSignalState.x;
  if (implied != state) {
    return 'the digits say "$implied", the state says "$state"';
  }
  return null;
}

final RegExp _unsignedDecimal = RegExp(r'^(0|[1-9][0-9]*)$');
final RegExp _signedDecimal = RegExp(r'^(0|-?[1-9][0-9]*)$');

String? _decimalProblem(
  String value,
  String state,
  int width, {
  required bool signed,
}) {
  if (state == CxpSignalState.x || state == CxpSignalState.z) {
    return value == state
        ? null
        : 'a decimal value in state $state is "$state"';
  }
  final pattern = signed ? _signedDecimal : _unsignedDecimal;
  if (!pattern.hasMatch(value)) {
    return value == 'x' || value == 'z'
        ? 'the digits say "$value", the state says "$state"'
        : 'not a decimal number';
  }
  final n = BigInt.parse(value);
  final BigInt low;
  final BigInt high;
  if (signed) {
    low = -_two.pow(width - 1);
    high = _two.pow(width - 1);
  } else {
    low = BigInt.zero;
    high = _two.pow(width);
  }
  if (n < low || n >= high) return 'out of range for $width bits';
  return null;
}

String? _bitOf(String unit) => switch (unit) {
  '0' || 'l' || 'L' => '0',
  '1' || 'h' || 'H' => '1',
  'z' || 'Z' => 'z',
  'x' || 'X' || 'u' || 'U' || 'w' || 'W' || '-' => 'x',
  _ => null,
};

String _stateOfBits(String bits) {
  var allZ = true;
  var allKnown = true;
  for (var i = 0; i < bits.length; i++) {
    final bit = bits[i];
    if (bit != 'z') allZ = false;
    if (bit != '0' && bit != '1') allKnown = false;
  }
  if (allKnown) return CxpSignalState.known;
  if (allZ) return CxpSignalState.z;
  return CxpSignalState.x;
}

String _encode(String bits, String state, String radix) {
  switch (radix) {
    case CxpSignalRadix.binary:
      return bits;
    case CxpSignalRadix.octal:
      return _grouped(bits, 3);
    case CxpSignalRadix.hex:
      return _grouped(bits, 4);
    default:
      if (state != CxpSignalState.known) return state;
      final unsignedValue = BigInt.parse(bits, radix: 2);
      if (radix == CxpSignalRadix.signed && bits[0] == '1') {
        return (unsignedValue - _two.pow(bits.length)).toString();
      }
      return unsignedValue.toString();
  }
}

/// [bits] in groups of [group] counted from the least significant bit, each
/// group a digit, `z` when all its bits are `z`, `x` when any other bit is
/// not `0` or `1`.
String _grouped(String bits, int group) {
  final digits = <String>[];
  var end = bits.length;
  while (end > 0) {
    final start = end - group < 0 ? 0 : end - group;
    final chunk = bits.substring(start, end);
    digits.add(_digitOf(chunk));
    end = start;
  }
  return digits.reversed.join();
}

String _digitOf(String chunk) {
  if (chunk.split('').every((b) => b == 'z')) return 'z';
  if (chunk.split('').any((b) => b != '0' && b != '1')) return 'x';
  return int.parse(chunk, radix: 2).toRadixString(16);
}

String? _elementsProblem(List<ElementId> elements) {
  if (elements.isEmpty) return 'no elements';
  if (elements.length > kCxpSignalValuesMaxElements) {
    return 'more than $kCxpSignalValuesMaxElements elements';
  }
  for (final element in elements) {
    if (element.path.isEmpty) return 'an empty path';
    if (element.path.length > kCxpSignalPathMaxLength) {
      return 'a path longer than $kCxpSignalPathMaxLength code units';
    }
  }
  return null;
}

void _checkTraceId(String? traceId) {
  if (traceId != null && traceId.length > kCxpTraceIdMaxLength) {
    throw ArgumentError.value(traceId, 'traceId', 'too long');
  }
}

String? _optionalString(Map<String, Object?> json, String key, String type) {
  final value = json[key];
  if (value == null || value is String) return value as String?;
  throw FormatException('$type.fromJson: "$key" is not a string');
}

bool _listEq<T>(List<T> a, List<T> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
