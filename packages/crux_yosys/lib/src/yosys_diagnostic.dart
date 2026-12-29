// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'dart:collection';

import 'package:meta/meta.dart';

/// Severity of a single Yosys diagnostic line.
enum YosysDiagnosticSeverity {
  /// Hard error — Yosys could not continue.
  error,

  /// Warning — Yosys continued but flagged something suspicious.
  warning,

  /// Informational note (rare in real Yosys output but accepted by the
  /// parser so we don't drop them silently).
  info,
}

/// A source position Yosys cited: a file, a 1-based line and, when Yosys
/// gave one, a 1-based column.
@immutable
class YosysSourceLocation {
  /// Creates a source location.
  const YosysSourceLocation({
    required this.filePath,
    required this.line,
    this.column,
  });

  /// Absolute or relative path of the source file, as Yosys wrote it.
  final String filePath;

  /// 1-based line number.
  final int line;

  /// 1-based column number, if Yosys gave one.
  final int? column;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is YosysSourceLocation &&
        other.filePath == filePath &&
        other.line == line &&
        other.column == column;
  }

  @override
  int get hashCode => Object.hash(filePath, line, column);

  @override
  String toString() =>
      column == null ? '$filePath:$line' : '$filePath:$line:$column';
}

/// One diagnostic from Yosys's stderr stream.
///
/// `file:line:col` style messages (the common Verilator-like shape) yield
/// a diagnostic with [filePath], [line], and optionally [column]
/// populated. Free-form `ERROR: ...` lines without a file prefix yield a
/// diagnostic with only [severity] and [message] set, unless the parser
/// finds the location elsewhere: in the `source:` spans of the indented
/// lines that follow (a logic loop's cells), or in a process name the
/// message cites (a latch). Every further span lands in [relatedLocations].
@immutable
class YosysDiagnostic {
  /// Creates a diagnostic.
  ///
  /// [relatedLocations] is not copied: pass a list nobody mutates (the
  /// parser passes unmodifiable ones). Readers get an unmodifiable view.
  const YosysDiagnostic({
    required this.severity,
    required this.message,
    this.filePath,
    this.line,
    this.column,
    this.rawLine,
    List<YosysSourceLocation> relatedLocations = const [],
  }) // A private named initializing formal reads as `_relatedLocations` to
    // older analyzers (the API snapshot tool's among them), so the public
    // name is spelled out and assigned here.
    // ignore: prefer_initializing_formals
    : _relatedLocations = relatedLocations;

  /// The severity level.
  final YosysDiagnosticSeverity severity;

  /// Free-form message text after the severity prefix and source range.
  final String message;

  /// Absolute or relative path of the source file Yosys cited, if any.
  final String? filePath;

  /// 1-based line number Yosys cited, if any.
  final int? line;

  /// 1-based column number Yosys cited, if any.
  final int? column;

  /// The original line from the stderr stream that produced this
  /// diagnostic, preserved for diagnostics-panel display.
  final String? rawLine;

  final List<YosysSourceLocation> _relatedLocations;

  /// Further source locations the diagnostic cites, in Yosys's order, after
  /// the one in [filePath], [line] and [column]: the other cells of a logic
  /// loop, say. Empty for a single-line diagnostic. Unmodifiable.
  List<YosysSourceLocation> get relatedLocations =>
      UnmodifiableListView(_relatedLocations);

  /// Returns a copy with the given fields replaced.
  YosysDiagnostic copyWith({
    YosysDiagnosticSeverity? severity,
    String? message,
    String? filePath,
    int? line,
    int? column,
    String? rawLine,
    List<YosysSourceLocation>? relatedLocations,
  }) {
    return YosysDiagnostic(
      severity: severity ?? this.severity,
      message: message ?? this.message,
      filePath: filePath ?? this.filePath,
      line: line ?? this.line,
      column: column ?? this.column,
      rawLine: rawLine ?? this.rawLine,
      relatedLocations: relatedLocations == null
          ? _relatedLocations
          : List<YosysSourceLocation>.unmodifiable(relatedLocations),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! YosysDiagnostic) return false;
    return other.severity == severity &&
        other.message == message &&
        other.filePath == filePath &&
        other.line == line &&
        other.column == column &&
        other.rawLine == rawLine &&
        _listEquals(other._relatedLocations, _relatedLocations);
  }

  @override
  int get hashCode => Object.hash(
    severity,
    message,
    filePath,
    line,
    column,
    rawLine,
    Object.hashAll(_relatedLocations),
  );

  @override
  String toString() {
    final pos = filePath == null
        ? ''
        : line == null
        ? '$filePath: '
        : column == null
        ? '$filePath:$line: '
        : '$filePath:$line:$column: ';
    final related = _relatedLocations.isEmpty
        ? ''
        : ' (also ${_relatedLocations.join(', ')})';
    return '$pos${severity.name.toUpperCase()}: $message$related';
  }

  static bool _listEquals(
    List<YosysSourceLocation> a,
    List<YosysSourceLocation> b,
  ) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
