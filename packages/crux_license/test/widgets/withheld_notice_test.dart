// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

// The one GUI shape of "withheld", as a screen reader and a keyboard meet it.
//
// The transcripts in goldens/withheld_*.txt are what a screen reader reads,
// one Tab at a time; `flutter test --update-goldens` rewrites them, and the
// diff is the review. Text, so they do not depend on the renderer.

import 'package:crux_a11y/crux_a11y_testing.dart';
import 'package:crux_ide_layout/crux_ide_layout.dart' show CruxButton;
import 'package:crux_license/crux_license.dart';
import 'package:crux_material/crux_material.dart';
import 'package:flutter_test/flutter_test.dart';

class _ProductDialogStrings extends CruxUpgradeDialogStrings {
  const _ProductDialogStrings();
  @override
  String get title => 'Upgrade Required';
  @override
  String body(String featureName, String tierName) =>
      '“$featureName” requires $tierName.';
  @override
  String get tierNamePro => 'WaveCrux Pro';
  @override
  String get tierNameEnterprise => 'WaveCrux Enterprise';
  @override
  String get dismissLabel => 'OK';
  @override
  String get seePricingLabel => 'See pricing';
}

const _dialog = _ProductDialogStrings();
const _proSentence =
    '“SPI Decoder” requires WaveCrux Pro and was left out; the rest stands.';

Widget _host(Widget child, {Locale? locale, double width = 400}) => MaterialApp(
  home: Scaffold(
    body: Column(
      children: <Widget>[
        ElevatedButton(onPressed: () {}, child: const Text('Before')),
        SizedBox(
          width: width,
          child: locale == null
              ? child
              : Builder(
                  builder: (context) => Localizations.override(
                    context: context,
                    locale: locale,
                    child: child,
                  ),
                ),
        ),
        ElevatedButton(onPressed: () {}, child: const Text('After')),
      ],
    ),
  ),
);

CruxWithheldNotice _notice({
  CruxWithheldNoticeLayout layout = CruxWithheldNoticeLayout.panel,
  LicenseTier requiredTier = LicenseTier.pro,
  Future<void> Function()? onSeePricing,
  VoidCallback? onActivate,
  String featureName = 'SPI Decoder',
}) => CruxWithheldNotice(
  featureName: featureName,
  requiredTier: requiredTier,
  badgeStrings: const LicenseBadgeStringsEn(),
  dialogStrings: _dialog,
  layout: layout,
  onSeePricing: onSeePricing,
  onActivate: onActivate,
);

Future<void> _noop() async {}

void main() {
  group('CruxWithheldNotice', () {
    testWidgets('panel: the sentence, the lock, the badge, See pricing', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      var priced = 0;
      await tester.pumpWidget(
        _host(_notice(onSeePricing: () async => priced++)),
      );

      expect(find.text(_proSentence), findsOneWidget);
      expect(find.byIcon(Icons.lock_outline), findsOneWidget);
      expect(find.text('PRO'), findsOneWidget);
      await tester.tap(find.text('See pricing'));
      expect(priced, 1);

      final walk = await walkFocus(tester);
      expectCleanFocusWalk(walk);
      expectFocusWalkGolden(walk, 'test/widgets/goldens/withheld_panel.txt');
      handle.dispose();
    });

    testWidgets('panel: no pricing action, no See pricing', (tester) async {
      await tester.pumpWidget(_host(_notice()));
      expect(find.text(_proSentence), findsOneWidget);
      expect(find.text('See pricing'), findsNothing);
    });

    testWidgets('panel: in a small tile under the touch metrics, See pricing '
        'shares the badge line and stays inside the tile', (tester) async {
      // A Stage tile's body at 240 x 180 is 224 x 135. The test font draws
      // the sentence on five lines, which leaves room for one 48 px line of
      // actions and not two.
      var priced = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 224,
                height: 135,
                child: _notice(onSeePricing: () async => priced++),
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);

      final tile = tester.getRect(find.byType(CruxWithheldNotice));
      final button = tester.getRect(find.byType(CruxButton));
      // The face is the 40 px between the touch target's 4 px margins.
      final face = Rect.fromLTRB(
        button.left,
        button.top + 4,
        button.right,
        button.bottom - 4,
      );
      expect(face.top, greaterThanOrEqualTo(tile.top));
      expect(face.bottom, lessThanOrEqualTo(tile.bottom));
      expect(
        tester.getCenter(find.text('See pricing')).dy,
        moreOrLessEquals(tester.getCenter(find.text('PRO')).dy, epsilon: 1),
      );

      await tester.tap(find.text('See pricing'));
      expect(priced, 1);
    });

    testWidgets('panel: a narrow tile wraps See pricing to its own line', (
      tester,
    ) async {
      var priced = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 150,
                child: _notice(onSeePricing: () async => priced++),
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(
        tester.getCenter(find.text('See pricing')).dy,
        greaterThan(tester.getRect(find.text('PRO')).bottom),
      );
      await tester.tap(find.text('See pricing'));
      expect(priced, 1);
    });

    testWidgets('panel: lays out in a list, where height is unbounded', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(children: <Widget>[_notice(onSeePricing: _noop)]),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text(_proSentence), findsOneWidget);
    });

    testWidgets('row: one button that speaks the sentence and opens the '
        'upgrade dialog', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(_notice(layout: CruxWithheldNoticeLayout.row)),
      );

      expect(find.text(_proSentence), findsOneWidget);
      expect(find.text('PRO'), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel(_proSentence)),
        matchesSemantics(
          label: _proSentence,
          isButton: true,
          hasTapAction: true,
          isFocusable: true,
          hasFocusAction: true,
        ),
      );

      final walk = await walkFocus(tester);
      expectCleanFocusWalk(walk);
      expectFocusWalkGolden(walk, 'test/widgets/goldens/withheld_row.txt');

      await tester.tap(find.byIcon(Icons.lock_outline));
      await tester.pumpAndSettle();
      expect(find.text('Upgrade Required'), findsOneWidget);
      expect(find.text('“SPI Decoder” requires WaveCrux Pro.'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('row: narrow, it keeps the sentence and drops the badge', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(_notice(layout: CruxWithheldNoticeLayout.row), width: 100),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('PRO'), findsNothing);
      expect(find.byIcon(Icons.lock_outline), findsOneWidget);
    });

    testWidgets('chip: the lock and the badge; the sentence is the label', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      var activated = 0;
      await tester.pumpWidget(
        _host(
          Align(
            alignment: Alignment.centerLeft,
            child: _notice(
              layout: CruxWithheldNoticeLayout.chip,
              onActivate: () => activated++,
            ),
          ),
        ),
      );

      expect(find.text(_proSentence), findsNothing);
      expect(find.bySemanticsLabel(_proSentence), findsOneWidget);
      expect(find.text('PRO'), findsOneWidget);

      final walk = await walkFocus(tester);
      expectCleanFocusWalk(walk);
      expectFocusWalkGolden(walk, 'test/widgets/goldens/withheld_chip.txt');

      await tester.tap(find.byIcon(Icons.lock_outline));
      await tester.pumpAndSettle();
      expect(activated, 1);
      expect(find.text('Upgrade Required'), findsNothing);
      handle.dispose();
    });

    testWidgets('Enterprise items name and badge Enterprise', (tester) async {
      await tester.pumpWidget(
        _host(
          _notice(
            requiredTier: LicenseTier.enterprise,
            featureName: 'Org packs',
          ),
        ),
      );
      expect(
        find.text(
          '“Org packs” requires WaveCrux Enterprise and was left out; '
          'the rest stands.',
        ),
        findsOneWidget,
      );
      expect(find.text('ENT'), findsOneWidget);
    });

    testWidgets('an EDU or Open Core requirement still names and badges Pro', (
      tester,
    ) async {
      for (final tier in <LicenseTier>[LicenseTier.edu, LicenseTier.openCore]) {
        await tester.pumpWidget(_host(_notice(requiredTier: tier)));
        expect(find.text(_proSentence), findsOneWidget);
        expect(find.text('PRO'), findsOneWidget);
      }
    });

    testWidgets('a product badge builder gets the decided tier', (
      tester,
    ) async {
      final asked = <LicenseTier>[];
      Widget builder(LicenseTier tier) {
        asked.add(tier);
        return Text('badge:${tier.name}');
      }

      await tester.pumpWidget(
        _host(
          CruxWithheldNotice(
            featureName: 'SPI Decoder',
            requiredTier: LicenseTier.edu,
            badgeStrings: const LicenseBadgeStringsEn(),
            dialogStrings: _dialog,
            badgeBuilder: builder,
          ),
        ),
      );
      expect(find.text('badge:pro'), findsOneWidget);
      await tester.pumpWidget(
        _host(
          CruxWithheldBanner(
            items: const <String>['Only item.'],
            requiredTier: LicenseTier.enterprise,
            badgeStrings: const LicenseBadgeStringsEn(),
            dialogStrings: _dialog,
            badgeBuilder: builder,
          ),
          width: 800,
        ),
      );
      expect(find.text('badge:enterprise'), findsOneWidget);
      expect(asked, <LicenseTier>[LicenseTier.pro, LicenseTier.enterprise]);
    });

    testWidgets('a trailing ellipsis is dropped from the feature name', (
      tester,
    ) async {
      await tester.pumpWidget(_host(_notice(featureName: 'SPI Decoder…')));
      expect(find.text(_proSentence), findsOneWidget);
    });

    testWidgets('the words follow the ambient locale', (tester) async {
      await tester.pumpWidget(
        _host(_notice(), locale: const Locale('ja')),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(
          CruxWithheldNoticeStrings.forLanguage(
            'ja',
          ).item('SPI Decoder', 'WaveCrux Pro'),
        ),
        findsOneWidget,
      );
    });
  });

  group('CruxWithheldBanner', () {
    CruxWithheldBanner banner(
      List<String> items, {
      Future<void> Function()? onSeePricing,
    }) => CruxWithheldBanner(
      items: items,
      requiredTier: LicenseTier.pro,
      badgeStrings: const LicenseBadgeStringsEn(),
      dialogStrings: _dialog,
      onSeePricing: onSeePricing,
    );

    testWidgets('the title, every line in the order given, the actions', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(
          banner(<String>['First item.', 'Second item.'], onSeePricing: _noop),
          width: 800,
        ),
      );

      const title = 'Left out: these require WaveCrux Pro; the rest stands.';
      expect(find.text(title), findsOneWidget);
      expect(find.text('PRO'), findsOneWidget);
      final first = tester.getTopLeft(find.text('First item.')).dy;
      final second = tester.getTopLeft(find.text('Second item.')).dy;
      expect(first, lessThan(second));
      expect(find.text('See pricing'), findsOneWidget);

      final walk = await walkFocus(tester);
      expectCleanFocusWalk(walk);
      expectFocusWalkGolden(walk, 'test/widgets/goldens/withheld_banner.txt');

      await tester.tap(find.text('Dismiss'));
      await tester.pump();
      expect(find.text(title), findsNothing);
      handle.dispose();
    });

    testWidgets('an empty set draws nothing', (tester) async {
      await tester.pumpWidget(_host(banner(const <String>[])));
      expect(find.byType(MaterialBanner), findsNothing);
      expect(find.text('Dismiss'), findsNothing);
    });

    testWidgets('no pricing action, no See pricing', (tester) async {
      await tester.pumpWidget(
        _host(banner(<String>['Only item.']), width: 800),
      );
      expect(find.text('See pricing'), findsNothing);
      expect(find.text('Dismiss'), findsOneWidget);
    });
  });
}
