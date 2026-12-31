// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_guards/crux_guards.dart';
import 'package:test/test.dart';

CruxGuardResult _scan(String source) => cruxAuditTranslucentContainerFills(
  sources: [CruxGuardSource(path: 'lib/a.dart', source: source)],
);

List<int> _lines(CruxGuardResult result) => [
  for (final f in result.findings) f.line,
];

void main() {
  test('each of the four roles, under any receiver and each alpha method, '
      'is a site', () {
    const source = '''
final a = scheme.primaryContainer.withValues(alpha: 0.45);
final b = Theme.of(context).colorScheme.secondaryContainer.withOpacity(0.5);
final c = colors?.tertiaryContainer.withAlpha(90);
final d = (scheme.errorContainer).withValues(alpha: 0.4, red: 1);
final e = scheme.primaryContainer
    .withValues(alpha: 0.2);
''';
    final result = _scan(source);
    expect(result.matchesSeen, 5);
    expect(_lines(result), [1, 2, 3, 4, 6]);
    expect(result.filesScanned, 1);
    expect(result.findings.first.detail, contains('primaryContainer'));
    expect(result.findings.first.detail, contains('crux-hc: guarded'));
  });

  test('opaque containers, other roles, other channels, prose and strings '
      'are not sites', () {
    const source = '''
// scheme.primaryContainer.withValues(alpha: 0.5) in a comment is prose.
const note = 'scheme.errorContainer.withOpacity(0.5) in a string is text';
final a = scheme.primaryContainer;
final b = scheme.onPrimaryContainer.withValues(alpha: 0.7);
final c = scheme.surfaceContainerHigh.withValues(alpha: 0.5);
final d = scheme.primary.withValues(alpha: 0.12);
final e = scheme.secondaryContainer.withValues(red: 0.5);
final f = scheme.primaryContainer.toARGB32();
''';
    final result = _scan(source);
    expect(result.matchesSeen, 0);
    expect(result.isClean, isTrue, reason: result.describe());
  });

  test('a marker with a reason above the argument, the statement or the '
      'member covers the site', () {
    const source = '''
class Row extends StatelessWidget {
  Widget build(BuildContext context) {
    final outlined = MediaQuery.highContrastOf(context);
    return Container(
      // crux-hc: guarded, outlined instead under high contrast
      color: outlined ? null : scheme.primaryContainer.withValues(alpha: 0.6),
    );
  }

  // crux-hc: guarded, the caller passes null under high contrast
  Color get tint => scheme.errorContainer.withOpacity(0.4);

  void paint() {
    // crux-hc: guarded, the painter strokes instead under high contrast
    final fill = scheme.tertiaryContainer.withAlpha(80);
  }
}
''';
    final result = _scan(source);
    expect(result.matchesSeen, 3);
    expect(result.isClean, isTrue, reason: result.describe());
  });

  test('a marker covers only its own member, never the class', () {
    const source = '''
// crux-hc: guarded, a class-wide claim covers nothing
class Row {
  Color get a => scheme.primaryContainer.withValues(alpha: 0.5);
}
''';
    final result = _scan(source);
    expect(result.matchesSeen, 1);
    // The fill is a finding, and the marker, which covers no site, is one.
    expect(_lines(result), [3, 1]);
  });

  test('a marker without a reason covers nothing and is a finding', () {
    const source = '''
// crux-hc: guarded
final a = scheme.primaryContainer.withValues(alpha: 0.5);
''';
    final result = _scan(source);
    expect(result.matchesSeen, 1);
    expect(_lines(result), [2, 1]);
    expect(result.findings.last.detail, contains('no reason'));
  });

  test('a marker that covers no site is a finding', () {
    const source = '''
// crux-hc: guarded, the fill this named has moved
final a = scheme.primaryContainer;
''';
    final result = _scan(source);
    expect(result.matchesSeen, 0);
    expect(_lines(result), [1]);
    expect(result.findings.single.detail, contains('covers no'));
  });

  test('the Crux Desktop marker does not cover a fill', () {
    const source = '''
// crux-desktop: phone-only, the phone layout keeps Material 3
final a = scheme.primaryContainer.withValues(alpha: 0.5);
''';
    expect(_lines(_scan(source)), [2]);
  });
}
