// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_a11y/crux_a11y_testing.dart';
import 'package:crux_ide_layout/crux_ide_layout.dart'
    show CruxButton, CruxDesktopTokens, CruxIconButton;
import 'package:crux_license/crux_license.dart';
import 'package:crux_material/crux_material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _pump(
  WidgetTester tester, {
  int days = 3,
  VoidCallback? onDownload,
  VoidCallback? onDismiss,
  CruxBetaExpirySizing sizing = const CruxBetaExpirySizing(),
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: CruxBetaExpiryBanner(
          daysRemaining: days,
          onDownload: onDownload ?? () {},
          onDismiss: onDismiss ?? () {},
          sizing: sizing,
        ),
      ),
    ),
  );
}

void main() {
  group('CruxBetaExpiryBanner', () {
    testWidgets('renders the day count and the download action', (
      tester,
    ) async {
      await _pump(tester, days: 5);
      expect(find.text('This beta build expires in 5 days.'), findsOneWidget);
      expect(find.text('Download'), findsOneWidget);
    });

    testWidgets('uses the singular message at one day', (tester) async {
      await _pump(tester, days: 1);
      expect(find.text('This beta build expires tomorrow.'), findsOneWidget);
    });

    testWidgets('the callbacks fire from their keyed controls', (tester) async {
      var downloaded = 0;
      var dismissed = 0;
      await _pump(
        tester,
        onDownload: () => downloaded++,
        onDismiss: () => dismissed++,
      );

      await tester.tap(find.byKey(CruxBetaExpiryBanner.downloadButtonKey));
      await tester.tap(find.byKey(CruxBetaExpiryBanner.dismissButtonKey));
      await tester.pump();

      expect(downloaded, 1);
      expect(dismissed, 1);
    });

    testWidgets('the dismiss button carries an accessible name', (
      tester,
    ) async {
      // The regression this pins: the button has no visible label and cannot
      // use a Tooltip (it renders above the Navigator, so there is no Overlay
      // ancestor). Semantics is the only thing standing between it and being
      // announced as an unnamed "button".
      final handle = tester.ensureSemantics();
      await _pump(tester);

      expect(
        find.bySemanticsLabel('Dismiss'),
        findsOneWidget,
        reason:
            'The dismiss control must keep its semantic name; a Tooltip '
            'cannot work on this surface.',
      );
      handle.dispose();
    });

    testWidgets('each control is one named Tab stop', (tester) async {
      // A name on a parent Semantics node is not enough: the focused node is
      // the button's own, and it is the one a screen reader announces on Tab.
      // With the label on a wrapper this walk reported the dismiss stop as a
      // nameless "button".
      final handle = tester.ensureSemantics();
      await _pump(tester);

      final walk = await walkFocus(tester);
      expectCleanFocusWalk(walk);
      expect(walk.transcript, contains('Download'));
      expect(walk.transcript, contains('Dismiss'));
      handle.dispose();
    });

    testWidgets('honours the 44 dp touch-target floor by default', (
      tester,
    ) async {
      await _pump(tester);
      final size = tester.getSize(
        find.byKey(CruxBetaExpiryBanner.dismissButtonKey),
      );
      expect(size.width, greaterThanOrEqualTo(44));
      expect(size.height, greaterThanOrEqualTo(44));
    });

    testWidgets('a product can scale the strip up for touch', (tester) async {
      // WaveCrux is the only product with a device-class metrics system; this
      // is the seam it uses.
      await _pump(
        tester,
        sizing: const CruxBetaExpirySizing(
          iconSize: 28,
          touchTarget: 56,
          bodyTextSize: 18,
        ),
      );
      final size = tester.getSize(
        find.byKey(CruxBetaExpiryBanner.dismissButtonKey),
      );
      expect(size.width, greaterThanOrEqualTo(56));
    });
  });

  group('on a desktop theme, above the Navigator', () {
    // Where the products mount it: in `MaterialApp.builder`, beside the
    // Navigator, so no Overlay is above it, under a Crux Desktop theme.
    final theme = ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF5C6BC0)),
      extensions: const <ThemeExtension<dynamic>>[CruxDesktopTokens()],
    );
    Widget host({VoidCallback? onDismiss}) => Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: const MediaQueryData(size: Size(1000, 600)),
        child: Theme(
          data: theme,
          child: Align(
            alignment: Alignment.topCenter,
            child: CruxBetaExpiryBanner(
              daysRemaining: 3,
              onDownload: () {},
              onDismiss: onDismiss ?? () {},
            ),
          ),
        ),
      ),
    );

    testWidgets('builds with owned controls and no Overlay', (tester) async {
      var dismissed = 0;
      await tester.pumpWidget(host(onDismiss: () => dismissed++));
      expect(tester.takeException(), isNull);
      expect(find.byType(Overlay), findsNothing);
      expect(find.byType(TextButton), findsNothing);
      expect(find.byType(IconButton), findsNothing);
      expect(
        find.byKey(CruxBetaExpiryBanner.downloadButtonKey),
        findsOneWidget,
      );
      expect(
        tester.widget(find.byKey(CruxBetaExpiryBanner.downloadButtonKey)),
        isA<CruxButton>(),
      );
      expect(
        tester.widget(find.byKey(CruxBetaExpiryBanner.dismissButtonKey)),
        isA<CruxIconButton>(),
      );
      await tester.tap(find.byKey(CruxBetaExpiryBanner.dismissButtonKey));
      expect(dismissed, 1);
    });

    testWidgets('the action takes the strip foreground and keeps the 44 dp '
        'target around a 28 px face', (tester) async {
      await tester.pumpWidget(host());
      final download = find.byKey(CruxBetaExpiryBanner.downloadButtonKey);
      final label = tester.widget<Text>(
        find.descendant(of: download, matching: find.text('Download')),
      );
      expect(label.style!.color, theme.colorScheme.onTertiaryContainer);
      expect(tester.getSize(download).height, greaterThanOrEqualTo(44));
      expect(
        tester
            .getSize(
              find.descendant(of: download, matching: find.byType(Container)),
            )
            .height,
        28,
      );
      final dismiss = tester.getSize(
        find.byKey(CruxBetaExpiryBanner.dismissButtonKey),
      );
      expect(dismiss.width, greaterThanOrEqualTo(44));
      expect(dismiss.height, greaterThanOrEqualTo(44));
    });
  });
}
