// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';

import 'package:crux_yosys/src/yosys_diagnostic.dart';

/// Parses Yosys's stderr output into structured [YosysDiagnostic]s.
///
/// Yosys does not have a stable, machine-readable diagnostic format. Real
/// captures contain a mix of:
///
/// * `path/foo.v:3: ERROR: syntax error, unexpected '...'`
/// * `path/foo.v:3.5: ERROR: ...` (line.column)
/// * `path/foo.v:3:5: ERROR: ...` (colon-separated column)
/// * `ERROR: ...` (no source location)
/// * `Warning: ...`
/// * Untagged informational lines (banners, log messages)
///
/// The parser handles all of these conservatively: every captured line is
/// either matched against the location-prefixed pattern or against a
/// severity-prefixed pattern. Unmatched lines are dropped (they're log
/// noise the diagnostics panel doesn't need to render); callers can still
/// surface the raw stderr separately when they want full transparency.
///
/// Two kinds of `check` and `proc` findings carry their location somewhere
/// other than a prefix:
///
/// * **Continuation lines.** `Warning: found logic loop in module X:` is
///   followed by indented lines listing the loop's cells, each ending in
///   `source: file:line.col-line.col`. The indented lines after a
///   diagnostic belong to it, up to a blank or non-indented line (an
///   indented line that parses as a diagnostic of its own and has no
///   `source:` attribute starts a new one; an auto-named cell such as
///   `$auto$proc_dlatch.cc:559:...` stays a continuation). Their `source:`
///   spans, split on `|`, become the diagnostic's location (the first span)
///   and [YosysDiagnostic.relatedLocations] (the rest).
/// * **Process names.** `Latch inferred for signal ... from process
///   `\top.$proc$file.v:7$1'` names the file and line of the process. Newer
///   builds (0.70+186 on) write it `\top.$file.v:7$proc$1`.
///
/// An explicit location prefix always wins; continuation spans then all
/// become related locations. Without one, a continuation span wins over a
/// process name.
///
/// **Logger copies.** `logger -warn <regex>` (the runner adds one for
/// `YosysRunRequest.warnOnLatchInference`) prints
/// `Warning: Found log message matching -W regex:` and the matched log
/// message on the next line. The header is not a diagnostic; the message is
/// one, a warning. A Yosys that only logged the message (0.52 for a latch)
/// gives it as plain text; one that already warned (0.70) repeats its own
/// `Warning: ` line, and that copy is dropped, so each message is one
/// diagnostic on every version. Identical warnings Yosys printed itself are
/// kept as they are.
class YosysDiagnosticParser {
  /// Creates a parser. Stateless.
  const YosysDiagnosticParser();

  /// Splits [stderr] into lines and returns the structured diagnostics
  /// found. The order matches Yosys's output order.
  List<YosysDiagnostic> parse(String stderr) {
    final out = <YosysDiagnostic>[];
    // Indexes into [out] of the diagnostics read from a logger copy.
    final copies = <int>{};
    YosysDiagnostic? pending;
    var pendingIsCopy = false;
    var continuation = <String>[];
    // Set by a logger header: the next line is the message it matched.
    var awaitingCopy = false;
    void flush() {
      if (pending != null) {
        if (pendingIsCopy) copies.add(out.length);
        out.add(_locate(pending!, continuation));
      }
      pending = null;
      pendingIsCopy = false;
      continuation = <String>[];
    }

    for (final raw in const LineSplitter().convert(stderr)) {
      if (raw.trim().isEmpty) {
        awaitingCopy = false;
        flush();
        continue;
      }
      if (awaitingCopy) {
        awaitingCopy = false;
        flush();
        pending = _parseCopy(raw);
        pendingIsCopy = true;
        continue;
      }
      final diagnostic = _parseLine(raw);
      if (diagnostic != null && _isLoggerHeader(diagnostic)) {
        flush();
        awaitingCopy = true;
        continue;
      }
      // An indented line under a pending diagnostic continues it unless it
      // is a diagnostic of its own. A line with a `source:` attribute always
      // continues it: an auto-named cell such as
      // `cell $auto$proc_dlatch.cc:559:proc_dlatch$16 ($dlatch) source: ...`
      // reads like a `file:line:` prefix once trimmed.
      if (pending != null &&
          _isIndented(raw) &&
          (diagnostic == null || _sourcePattern.hasMatch(raw))) {
        continuation.add(raw);
        continue;
      }
      flush();
      pending = diagnostic;
    }
    flush();
    return _withoutRepeatedCopies(out, copies);
  }

  /// The header line of Yosys's `logger -warn <regex>` warning, without its
  /// `Warning: ` label. The log message it matched follows on the next line.
  static const String _loggerHeader = 'Found log message matching -W regex:';

  static bool _isLoggerHeader(YosysDiagnostic d) =>
      d.severity == YosysDiagnosticSeverity.warning &&
      d.filePath == null &&
      d.message == _loggerHeader;

  /// The log message a logger header introduces, as the warning the logger
  /// made it. A Yosys that warned on the message already repeats its
  /// `Warning: ` line, which parses as it did the first time; one that only
  /// logged it gives the plain text, which is a warning now, located by a
  /// `file:line:` prefix or (once the continuation is read) a process name.
  YosysDiagnostic _parseCopy(String raw) {
    final trimmed = raw.trim();
    final parsed = _parseLine(raw);
    if (_bareSeverityPattern.hasMatch(trimmed)) return parsed!;
    if (parsed != null) {
      // A `file:line:` prefix with no severity label after it, which
      // [_splitSeverity] would call an error.
      final located = _locationPattern.firstMatch(trimmed)!;
      if (_bareSeverityPattern.hasMatch(located.group(4)!)) return parsed;
      return parsed.copyWith(severity: YosysDiagnosticSeverity.warning);
    }
    return YosysDiagnostic(
      severity: YosysDiagnosticSeverity.warning,
      message: trimmed,
      rawLine: raw,
    );
  }

  /// [all] without each logger copy (index in [copies]) that repeats a
  /// diagnostic Yosys printed itself, or an earlier copy: a Yosys that
  /// already warns on a matched message prints it twice. Diagnostics Yosys
  /// printed itself are never merged.
  static List<YosysDiagnostic> _withoutRepeatedCopies(
    List<YosysDiagnostic> all,
    Set<int> copies,
  ) {
    if (copies.isEmpty) return all;
    String key(YosysDiagnostic d) => '${d.severity.name}\u0000${d.message}';
    final printed = <String>{
      for (final (i, d) in all.indexed)
        if (!copies.contains(i)) key(d),
    };
    final keptCopies = <String>{};
    return <YosysDiagnostic>[
      for (final (i, d) in all.indexed)
        if (!copies.contains(i) ||
            (!printed.contains(key(d)) && keptCopies.add(key(d))))
          d,
    ];
  }

  static bool _isIndented(String raw) =>
      raw.startsWith(' ') || raw.startsWith('\t');

  /// Fills in the location of [d] from its [continuation] lines' `source:`
  /// spans, or else from a process name in its message, when it has no
  /// explicit location prefix.
  static YosysDiagnostic _locate(
    YosysDiagnostic d,
    List<String> continuation,
  ) {
    final spans = <YosysSourceLocation>[];
    for (final line in continuation) {
      final source = _sourcePattern.firstMatch(line);
      if (source == null) continue;
      for (final piece in source.group(1)!.split('|')) {
        final span = _parseSpan(piece.trim());
        if (span != null && !spans.contains(span)) spans.add(span);
      }
    }

    if (d.filePath != null) {
      return spans.isEmpty ? d : d.copyWith(relatedLocations: spans);
    }
    if (spans.isNotEmpty) {
      final first = spans.first;
      return YosysDiagnostic(
        severity: d.severity,
        message: d.message,
        filePath: first.filePath,
        line: first.line,
        column: first.column,
        rawLine: d.rawLine,
        relatedLocations: List.unmodifiable(spans.skip(1)),
      );
    }
    final process =
        _processPattern.firstMatch(d.message) ??
        _suffixedProcessPattern.firstMatch(d.message);
    if (process != null) {
      final line = int.tryParse(process.group(2)!);
      if (line != null) {
        return d.copyWith(filePath: process.group(1), line: line);
      }
    }
    return d;
  }

  static YosysSourceLocation? _parseSpan(String span) {
    final m = _spanPattern.firstMatch(span);
    if (m == null) return null;
    final line = int.tryParse(m.group(2)!);
    if (line == null) return null;
    final column = m.group(3) == null ? null : int.tryParse(m.group(3)!);
    return YosysSourceLocation(
      filePath: m.group(1)!,
      line: line,
      column: column,
    );
  }

  /// `source: <span>[|<span>...]` at the end of a continuation line.
  static final RegExp _sourcePattern = RegExp(r'\bsource:\s*(\S.*?)\s*$');

  /// One `src` span: `file:line[.col][-endline.endcol]`. The file is matched
  /// lazily so a Windows drive colon stays in it.
  static final RegExp _spanPattern = RegExp(
    r'^(.+?):(\d+)(?:[.:](\d+))?(?:-\d+[.:]\d+)?$',
  );

  /// A Yosys process name, `$proc$<file>:<line>$<n>`, possibly with a
  /// column or range after the line. The file is matched lazily so a
  /// Windows drive colon stays in it, and never across a quote, so it
  /// cannot run on into the next quoted name (Yosys quotes names as
  /// `` `name' ``); the trailing `$<n>` anchors the line.
  static final RegExp _processPattern = RegExp(
    r"\$proc\$([^'`]+?):(\d+)(?:[.:]\d+)?(?:-\d+[.:]\d+)?\$\d+",
  );

  /// The newer process name, `<module>.$<file>:<line>$proc$<n>`. It starts
  /// at the `.$` after the module name, so a `$paramod` module name is not
  /// read as part of the file.
  static final RegExp _suffixedProcessPattern = RegExp(
    r"\.\$([^'`]+?):(\d+)(?:[.:]\d+)?(?:-\d+[.:]\d+)?\$proc\$\d+",
  );

  YosysDiagnostic? _parseLine(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    final locMatch = _locationPattern.firstMatch(trimmed);
    if (locMatch != null) {
      final file = locMatch.group(1)!;
      final line = int.tryParse(locMatch.group(2)!);
      final column = locMatch.group(3) != null
          ? int.tryParse(locMatch.group(3)!)
          : null;
      final rest = locMatch.group(4)!;
      final (severity, message) = _splitSeverity(rest);
      return YosysDiagnostic(
        severity: severity,
        message: message,
        filePath: file,
        line: line,
        column: column,
        rawLine: raw,
      );
    }

    final severityMatch = _bareSeverityPattern.firstMatch(trimmed);
    if (severityMatch != null) {
      final severity = _severityFromLabel(severityMatch.group(1)!);
      final message = severityMatch.group(2)!.trim();
      return YosysDiagnostic(
        severity: severity,
        message: message,
        rawLine: raw,
      );
    }
    return null;
  }

  /// Yosys location prefix:
  /// `path:line[(.|:)col][-endline(.|:)endcol]: rest`.
  ///
  /// Accepts either `.` or `:` between line and column to handle both
  /// shapes Yosys has emitted across versions.
  ///
  /// A Windows drive prefix (`C:\work\top.v`, `C:/work/top.v`) belongs to the
  /// path: its colon is not the separator before the line number. Without
  /// that, every diagnostic naming a file on a Windows drive parsed as no
  /// diagnostic at all.
  static final RegExp _locationPattern = RegExp(
    r'^((?:[A-Za-z]:[\\/])?[^:\s][^:]*?):(\d+)(?:[.:](\d+))?'
    r'(?:-\d+[.:]\d+)?:\s*(.*)$',
  );

  /// Bare severity prefix: `ERROR: msg`, `Warning: msg`, `Info: msg`.
  static final RegExp _bareSeverityPattern = RegExp(
    r'^(ERROR|Error|Warning|WARN|Info|INFO|NOTE|Note):\s*(.*)$',
  );

  static (YosysDiagnosticSeverity, String) _splitSeverity(String text) {
    final m = _bareSeverityPattern.firstMatch(text);
    if (m != null) {
      return (_severityFromLabel(m.group(1)!), m.group(2)!.trim());
    }
    // No explicit severity label after the location prefix → default to
    // error. Yosys's untagged "path:line: ..." messages are almost always
    // errors that crashed the run.
    return (YosysDiagnosticSeverity.error, text.trim());
  }

  static YosysDiagnosticSeverity _severityFromLabel(String label) {
    switch (label.toLowerCase()) {
      case 'error':
        return YosysDiagnosticSeverity.error;
      case 'warning':
      case 'warn':
        return YosysDiagnosticSeverity.warning;
      case 'info':
      case 'note':
        return YosysDiagnosticSeverity.info;
      default:
        return YosysDiagnosticSeverity.error;
    }
  }
}
