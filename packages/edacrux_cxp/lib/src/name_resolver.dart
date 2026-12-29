// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:edacrux_cxp/src/element_id.dart';
import 'package:meta/meta.dart';

/// Maps product-local element references into and out of canonical
/// [ElementId] form.
///
/// Each Crux product implements its own resolver as part of its CXP
/// integration phase. WaveCrux maps hierarchical signal paths
/// (`top.cpu.alu.sum[31:0]`) to [ElementKind.signal] [ElementId]s; future
/// Crux products map their own domains (elaborated names, rule sites,
/// breakpoints and tests. The resolver is the seam at which products
/// agree on a common name space.
///
/// Implementations must be stateless and thread-safe - the same resolver
/// instance is used concurrently from inbound and outbound message paths.
abstract class NameResolver {
  /// Convert a product-local reference [local] of the given [kind] into
  /// canonical form.
  ///
  /// Returns `null` if the resolver cannot map the local reference (e.g.
  /// the kind is not handled, or the local form is malformed). Callers
  /// must handle `null` by skipping the outbound message.
  ElementId? toCanonical({required ElementKind kind, required String local});

  /// Convert a canonical [id] into a product-local reference.
  ///
  /// Returns `null` if the resolver cannot map the canonical form back to
  /// a local object (e.g. the referenced element does not exist in this
  /// product's current state). Callers must handle `null` by sending an
  /// `ErrorResponse` when a request cannot be honoured.
  String? toLocal(ElementId id);
}

/// Resolver that maps every kind/path combination to `null`.
///
/// Used in tests and in default no-op CXP server registrations so the
/// CXP infrastructure starts up cleanly before a product has wired in
/// its concrete resolver.
@immutable
class NoopNameResolver implements NameResolver {
  /// Const constructor - there is no state.
  const NoopNameResolver();

  @override
  ElementId? toCanonical({required ElementKind kind, required String local}) =>
      null;

  @override
  String? toLocal(ElementId id) => null;
}

/// Resolver that treats every local reference as already canonical.
///
/// Useful for proof-of-concept integrations where the product has not yet
/// implemented its own name canonicalisation, and for tests that exercise
/// the protocol without exercising the name-mapping layer.
@immutable
class IdentityNameResolver implements NameResolver {
  /// Const constructor - there is no state.
  const IdentityNameResolver();

  @override
  ElementId? toCanonical({required ElementKind kind, required String local}) =>
      ElementId(kind: kind, path: local);

  @override
  String? toLocal(ElementId id) => id.path;
}

/// Splits a hierarchical signal path into its segments, as CXP §9.13.2 reads
/// one.
///
/// `.` separates segments, except inside square brackets (`mem[a.b]` is one
/// segment) and inside a Verilog escaped identifier, which runs from `\` to
/// the white space that ends it and is returned without the `\` and the white
/// space (`top.\a.b .q` is `top`, `a.b`, `q`). `/` is not a separator. An
/// empty segment (`top..q`) is dropped.
List<String> cxpSplitSignalPath(String path) {
  final segments = <String>[];
  final current = StringBuffer();
  var depth = 0;
  var i = 0;
  while (i < path.length) {
    final ch = path[i];
    if (current.isEmpty && depth == 0 && ch == r'\') {
      var end = i + 1;
      while (end < path.length && !_isWhiteSpace(path.codeUnitAt(end))) {
        end++;
      }
      current.write(path.substring(i + 1, end));
      i = end < path.length ? end + 1 : end;
      continue;
    }
    if (ch == '[') depth++;
    if (ch == ']' && depth > 0) depth--;
    if (depth == 0 && ch == '.') {
      if (current.isNotEmpty) segments.add(current.toString());
      current.clear();
    } else {
      current.write(ch);
    }
    i++;
  }
  if (current.isNotEmpty) segments.add(current.toString());
  return segments;
}

bool _isWhiteSpace(int unit) =>
    unit == 0x20 || unit == 0x09 || unit == 0x0A || unit == 0x0D;

/// How [matchCxpSignalPaths] resolved one requested path.
enum CxpSignalPathOutcome {
  /// Read from [CxpSignalPathMatch.traceSignal] under the request's root.
  matched,

  /// No such signal under the request's root: the path has one segment, its
  /// tail has no root, or its roots do not include the request's.
  unknownPath,

  /// The request has no root (two or more tied) and the tail has one or more.
  ambiguousPath,
}

/// One requested path, resolved (CXP §9.13.2).
@immutable
class CxpSignalPathMatch {
  /// Creates a result.
  const CxpSignalPathMatch({
    required this.outcome,
    this.traceSignal,
    this.selectFrom,
    this.selectTo,
  });

  /// What became of the path.
  final CxpSignalPathOutcome outcome;

  /// The trace signal to read, exactly as it was given in `traceSignals`;
  /// set when [outcome] is [CxpSignalPathOutcome.matched].
  final String? traceSignal;

  /// The first (most significant) index of a bit or part select the path
  /// ended in and the trace signal does not, or null for the whole signal.
  /// The receiver reads bits [selectFrom] through [selectTo] of the vector,
  /// and answers `unknown_path` when either is outside its declared range.
  final int? selectFrom;

  /// The last index of the select; equal to [selectFrom] for `[i]`.
  final int? selectTo;

  @override
  bool operator ==(Object other) =>
      other is CxpSignalPathMatch &&
      other.outcome == outcome &&
      other.traceSignal == traceSignal &&
      other.selectFrom == selectFrom &&
      other.selectTo == selectTo;

  @override
  int get hashCode => Object.hash(outcome, traceSignal, selectFrom, selectTo);

  @override
  String toString() =>
      'CxpSignalPathMatch(${outcome.name}'
      '${traceSignal == null ? '' : ', $traceSignal'}'
      '${selectFrom == null ? '' : '[$selectFrom:$selectTo]'})';
}

/// The outcome of [matchCxpSignalPaths] for one request.
@immutable
class CxpSignalPathMatches {
  /// Creates the outcome.
  const CxpSignalPathMatches({required this.root, required this.matches});

  /// The request's root on the wire (the acknowledgement's `root`): the
  /// request's own when it gave one, else the root chosen; null when no root
  /// could be chosen. The empty string is the trace's top level.
  final String? root;

  /// One result per requested path, in order.
  final List<CxpSignalPathMatch> matches;
}

final RegExp _trailingSelect = RegExp(r'^(.+)\[([0-9]+)(?::([0-9]+))?\]$');

/// Matches the [paths] of one `request_signal_values` against the signal
/// names of the trace being read, as CXP §9.13.2 specifies.
///
/// The first segment of each path names the design top and is not matched;
/// the rest, the tail, is. A root of a tail is a run of zero or more
/// segments that, followed by the tail, names one of [traceSignals]. Every
/// path is read under one root: [root] when the request gave one, otherwise
/// the root of the most paths, and none when two or more tie. A path whose
/// tail is under the root is matched; a path whose tail has roots but the
/// request has none is ambiguous; anything else is unknown. When a tail as
/// written has no root and ends in a decimal select (`[i]`, `[i:j]`), it is
/// matched without the select, and the select is returned.
///
/// Never matches on the last segment alone: a name used at two levels of a
/// design then reads the other wire. An inferred root is a majority of these
/// [paths] and only as good as they are (one path whose tail exists only in
/// a submodule infers that submodule), which is why the acknowledgement
/// names the root and a requester sends it back once it knows it.
CxpSignalPathMatches matchCxpSignalPaths({
  required List<String> paths,
  required Iterable<String> traceSignals,
  String? root,
}) {
  final byLeaf = <String, List<(List<String>, String)>>{};
  for (final name in traceSignals) {
    final segments = cxpSplitSignalPath(name);
    if (segments.isEmpty) continue;
    byLeaf.putIfAbsent(segments.last, () => <(List<String>, String)>[]).add((
      segments,
      name,
    ));
  }

  // The roots of [tail]: root key -> the trace signal under it.
  Map<String, (List<String>, String)> rootsOf(List<String> tail) {
    final found = <String, (List<String>, String)>{};
    for (final (segments, name)
        in byLeaf[tail.last] ?? const <(List<String>, String)>[]) {
      if (segments.length < tail.length) continue;
      final offset = segments.length - tail.length;
      var same = true;
      for (var k = 0; k < tail.length; k++) {
        if (segments[offset + k] != tail[k]) {
          same = false;
          break;
        }
      }
      if (!same) continue;
      final rootSegments = segments.sublist(0, offset);
      found.putIfAbsent(_rootKey(rootSegments), () => (rootSegments, name));
    }
    return found;
  }

  final candidates = <Map<String, (List<String>, String)>>[];
  final selects = <(int, int)?>[];
  for (final path in paths) {
    final segments = cxpSplitSignalPath(path);
    if (segments.length < 2) {
      candidates.add(const {});
      selects.add(null);
      continue;
    }
    final tail = segments.sublist(1);
    var found = rootsOf(tail);
    (int, int)? select;
    if (found.isEmpty) {
      final m = _trailingSelect.firstMatch(tail.last);
      if (m != null) {
        final bare = <String>[...tail.sublist(0, tail.length - 1), m.group(1)!];
        final from = int.tryParse(m.group(2)!);
        final to = int.tryParse(m.group(3) ?? m.group(2)!);
        if (from != null && to != null) {
          found = rootsOf(bare);
          if (found.isNotEmpty) select = (from, to);
        }
      }
    }
    candidates.add(found);
    selects.add(select);
  }

  String? chosenKey;
  String? wireRoot;
  if (root != null) {
    chosenKey = _rootKey(cxpSplitSignalPath(root));
    wireRoot = root;
  } else {
    final counts = <String, int>{};
    final segmentsOf = <String, List<String>>{};
    for (final found in candidates) {
      for (final entry in found.entries) {
        counts[entry.key] = (counts[entry.key] ?? 0) + 1;
        segmentsOf[entry.key] = entry.value.$1;
      }
    }
    var best = 0;
    var tied = false;
    for (final entry in counts.entries) {
      if (entry.value > best) {
        best = entry.value;
        chosenKey = entry.key;
        tied = false;
      } else if (entry.value == best) {
        tied = true;
      }
    }
    if (tied) chosenKey = null;
    if (chosenKey != null) wireRoot = _wireRoot(segmentsOf[chosenKey]!);
  }

  final matches = <CxpSignalPathMatch>[];
  for (var i = 0; i < candidates.length; i++) {
    final found = candidates[i];
    final hit = chosenKey == null ? null : found[chosenKey];
    if (hit != null) {
      final select = selects[i];
      matches.add(
        CxpSignalPathMatch(
          outcome: CxpSignalPathOutcome.matched,
          traceSignal: hit.$2,
          selectFrom: select?.$1,
          selectTo: select?.$2,
        ),
      );
    } else if (chosenKey == null && found.isNotEmpty) {
      matches.add(
        const CxpSignalPathMatch(outcome: CxpSignalPathOutcome.ambiguousPath),
      );
    } else {
      matches.add(
        const CxpSignalPathMatch(outcome: CxpSignalPathOutcome.unknownPath),
      );
    }
  }
  return CxpSignalPathMatches(
    root: wireRoot,
    matches: List<CxpSignalPathMatch>.unmodifiable(matches),
  );
}

/// A key no two different segment lists share.
String _rootKey(List<String> segments) => segments.join('\u0000');

/// [segments] written as a path that [cxpSplitSignalPath] reads back: a
/// segment it would not read back as itself (one holding a `.` outside
/// brackets, or starting with `\`) is written as an escaped identifier.
String _wireRoot(List<String> segments) => segments
    .map((s) {
      final read = cxpSplitSignalPath(s);
      return read.length == 1 && read.first == s ? s : '\\$s ';
    })
    .join('.');
