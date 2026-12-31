// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:crux_guards/src/guard_types.dart';
import 'package:crux_guards/src/marker_comments.dart';

/// The comment that marks a translucent container fill as already kept off
/// under high contrast. A reason follows it on the same line, naming the
/// branch: `// crux-hc: guarded, the row is outlined under high contrast`.
const String kCruxHighContrastGuardedMarker = 'crux-hc: guarded';

/// The `ColorScheme` container roles a high-contrast scheme turns the other
/// way (light on dark, dark on light).
const Set<String> _containerRoles = <String>{
  'primaryContainer',
  'secondaryContainer',
  'tertiaryContainer',
  'errorContainer',
};

/// The `Color` methods that make a colour translucent. `withValues` counts
/// only when it passes `alpha:`.
const Set<String> _alphaMethods = <String>{
  'withValues',
  'withOpacity',
  'withAlpha',
};

/// No translucent accent-container fill outside a high-contrast branch.
///
/// The maximum-contrast scheme a high-contrast theme uses turns
/// `primaryContainer`, `secondaryContainer`, `tertiaryContainer` and
/// `errorContainer` the other way: light on dark, dark on light. Laid over
/// the surface at part alpha, such a container lands mid-tone, and no text
/// colour reads on it (`onSurface` on the primary container at 45 % falls
/// from 11.1:1 to 6.1:1 on a dark surface). So every
/// `<role>.withValues(alpha: ...)`, `<role>.withOpacity(...)` and
/// `<role>.withAlpha(...)` on one of those four roles, under any receiver
/// (`scheme.primaryContainer`, `Theme.of(context).colorScheme
/// .errorContainer`, `colors?.tertiaryContainer`), is a finding, unless a
/// `//` or `///` comment holding [kCruxHighContrastGuardedMarker] and a
/// reason sits directly above the site or above an enclosing statement or
/// expression, up to and including its class member or top-level
/// declaration. The marker says a `MediaQuery.highContrastOf` branch already
/// draws the cue another way there (an outline, or a matched opaque pair:
/// the opaque container under its own `on…Container` colour).
///
/// **Exact accounting.** A marker without a reason is a finding (and covers
/// nothing); a marker that covers no site is a finding.
/// [CruxGuardResult.matchesSeen] is every site found, marked or not.
///
/// **What it cannot see.** The scan reads syntax, unresolved: a container
/// colour first stored in a variable or passed through a parameter and made
/// translucent there, `Color.lerp` or `Color.alphaBlend` over an opaque
/// container, and an opaque container under mismatched text (`onSurface` on
/// `primaryContainer`) are all invisible to it. A comment or a string never
/// matches.
CruxGuardResult cruxAuditTranslucentContainerFills({
  required Iterable<CruxGuardSource> sources,
}) {
  final findings = <CruxGuardFinding>[];
  var files = 0;
  var seen = 0;
  for (final file in sources) {
    files++;
    final unit = parseString(
      content: file.source,
      throwIfDiagnostics: false,
    ).unit;
    final markers = markerCommentsIn(unit, kCruxHighContrastGuardedMarker);
    final used = <int>{};
    final visitor = _FillVisitor();
    unit.accept(visitor);
    for (final (node, role) in visitor.found) {
      seen++;
      final marker = coveringMarkerComment(node, markers);
      if (marker != null) used.add(marker.offset);
      if (marker != null && marker.hasReason) continue;
      findings.add(
        CruxGuardFinding(
          path: file.path,
          line: lineOf(file.source, node.methodName.offset),
          detail:
              'a translucent $role fill: a high-contrast scheme turns '
              '$role the other way, so at part alpha it lands mid-tone and '
              'no text reads on it. Under MediaQuery.highContrastOf draw the '
              'cue as an outline or as the opaque container under its own '
              'on-container colour; once that branch keeps this fill off, '
              'put `// $kCruxHighContrastGuardedMarker, <where>` on the line '
              'above its statement or argument.',
        ),
      );
    }
    for (final marker in markers.values) {
      if (!marker.hasReason) {
        findings.add(
          CruxGuardFinding(
            path: file.path,
            line: lineOf(file.source, marker.offset),
            detail:
                'the $kCruxHighContrastGuardedMarker marker has no reason, '
                'so it covers nothing: name the high-contrast branch after '
                'it, `// $kCruxHighContrastGuardedMarker, <where>`.',
          ),
        );
      } else if (!used.contains(marker.offset)) {
        findings.add(
          CruxGuardFinding(
            path: file.path,
            line: lineOf(file.source, marker.offset),
            detail:
                'the $kCruxHighContrastGuardedMarker marker covers no '
                'translucent container fill: the fill moved or is gone, or '
                'another marker nearer to it covers it. Remove the marker.',
          ),
        );
      }
    }
  }
  return CruxGuardResult(
    findings: findings,
    filesScanned: files,
    matchesSeen: seen,
  );
}

class _FillVisitor extends RecursiveAstVisitor<void> {
  /// Each site's call and the container role it makes translucent.
  final List<(MethodInvocation, String)> found = <(MethodInvocation, String)>[];

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final method = node.methodName.name;
    if (_alphaMethods.contains(method) &&
        (method != 'withValues' || _passesAlpha(node))) {
      final role = _role(node.realTarget);
      if (role != null) found.add((node, role));
    }
    super.visitMethodInvocation(node);
  }

  static bool _passesAlpha(MethodInvocation node) =>
      node.argumentList.arguments.any(
        (a) => a is NamedArgument && a.name.lexeme == 'alpha',
      );

  /// The container role [target] names as its last member, if any.
  static String? _role(Expression? target) {
    var t = target;
    while (t is ParenthesizedExpression) {
      t = t.expression;
    }
    final name = switch (t) {
      PrefixedIdentifier(:final identifier) => identifier.name,
      PropertyAccess(:final propertyName) => propertyName.name,
      SimpleIdentifier(:final name) => name,
      _ => null,
    };
    return _containerRoles.contains(name) ? name : null;
  }
}
