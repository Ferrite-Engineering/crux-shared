// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

import 'package:crux_ide_layout/crux_ide_layout.dart';
import 'package:crux_material/crux_material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';

// WCAG 2.1 relative luminance: each sRGB channel C (0..1) linearised as
// C / 12.92 when C <= 0.03928, else ((C + 0.055) / 1.055)^2.4, weighted
// 0.2126 R + 0.7152 G + 0.0722 B; contrast ratio (L1 + 0.05) / (L2 + 0.05),
// L1 the lighter. 7:1 is success criterion 1.4.6 (text), 4.5:1 is 1.4.3,
// 3:1 is 1.4.11 (a glyph that is not text).
double _channel(double c) =>
    c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

double _luminance(Color c) =>
    0.2126 * _channel(c.r) + 0.7152 * _channel(c.g) + 0.0722 * _channel(c.b);

double _contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// The four products' seed colours.
const _productSeeds = <String, Color>{
  'WaveCrux': Color(0xFF4CAF50),
  'NetCrux': Color(0xFFD4A017),
  'LintCrux': Color(0xFF4DA3FF),
  'SimCrux': Color(0xFF5C6BC0),
};

/// The colour [finder]'s paragraph paints its text in.
Color _paintedColor(WidgetTester tester, Finder finder) =>
    tester.renderObject<RenderParagraph>(finder).text.style!.color!;

/// Contrast of the error snack's message, action label and close glyph
/// against its fill, as painted under [scheme] with the platform's high
/// contrast setting [highContrast].
Future<({double message, double action, double close})> _errorSnackContrast(
  WidgetTester tester,
  ColorScheme scheme, {
  required bool highContrast,
}) async {
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      FakeAccessibilityFeatures(highContrast: highContrast);
  final theme = ThemeData(colorScheme: scheme);
  await tester.pumpWidget(
    MaterialApp(
      key: UniqueKey(),
      theme: theme,
      darkTheme: theme,
      highContrastTheme: theme,
      highContrastDarkTheme: theme,
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              onPressed: () => showCruxErrorSnack(
                context,
                'load failed',
                action: CruxToastAction(label: 'Retry', onPressed: () {}),
              ),
              child: const Text('go'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('go'));
  await tester.pumpAndSettle();
  final fill = tester.widget<SnackBar>(find.byType(SnackBar)).backgroundColor!;
  expect(fill, scheme.errorContainer);
  final close = find.descendant(
    of: find.descendant(
      of: find.byType(SnackBar),
      matching: find.byIcon(Icons.close),
    ),
    matching: find.byType(RichText),
  );
  return (
    message: _contrast(_paintedColor(tester, find.text('load failed')), fill),
    action: _contrast(_paintedColor(tester, find.text('Retry')), fill),
    close: _contrast(_paintedColor(tester, close), fill),
  );
}

Widget _snackHost(void Function(BuildContext) onPressed) {
  return MaterialApp(
    home: Scaffold(
      body: Builder(
        builder: (context) => Center(
          child: ElevatedButton(
            onPressed: () => onPressed(context),
            child: const Text('go'),
          ),
        ),
      ),
    ),
  );
}

void main() {
  group('showCruxInfoSnack', () {
    testWidgets('shows a floating snack with the 4 s standard duration', (
      tester,
    ) async {
      await tester.pumpWidget(
        _snackHost((context) => showCruxInfoSnack(context, 'saved')),
      );
      await tester.tap(find.text('go'));
      await tester.pump();

      expect(find.text('saved'), findsOneWidget);
      final snack = tester.widget<SnackBar>(find.byType(SnackBar));
      expect(snack.behavior, SnackBarBehavior.floating);
      expect(snack.duration, kCruxInfoSnackDuration);
      expect(kCruxInfoSnackDuration, const Duration(seconds: 4));
    });

    testWidgets('is a no-op without a ScaffoldMessenger', (tester) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Builder(
            builder: (context) {
              showCruxInfoSnack(context, 'nobody hears this');
              return const SizedBox();
            },
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('showCruxErrorSnack', () {
    testWidgets('shows a floating error snack that stays until dismissed', (
      tester,
    ) async {
      await tester.pumpWidget(
        _snackHost((context) => showCruxErrorSnack(context, 'load failed')),
      );
      await tester.tap(find.text('go'));
      await tester.pump();

      expect(find.text('load failed'), findsOneWidget);
      final snack = tester.widget<SnackBar>(find.byType(SnackBar));
      expect(snack.behavior, SnackBarBehavior.floating);
      expect(snack.persist, isTrue);
      expect(snack.showCloseIcon, isTrue);
      await tester.pump(const Duration(minutes: 2));
      await tester.pump();
      expect(find.text('load failed'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(find.text('load failed'), findsNothing);
    });

    testWidgets('uses the error-container palette', (tester) async {
      await tester.pumpWidget(
        _snackHost((context) => showCruxErrorSnack(context, 'load failed')),
      );
      final colorScheme = Theme.of(tester.element(find.text('go'))).colorScheme;
      await tester.tap(find.text('go'));
      await tester.pump();

      final snack = tester.widget<SnackBar>(find.byType(SnackBar));
      expect(snack.backgroundColor, colorScheme.errorContainer);
    });

    // The message, the action and the close glyph all sit on the error
    // container, so each takes its matched colour: Material's snack-bar
    // defaults (inversePrimary for the action, onInverseSurface for the
    // close glyph) are chosen for an inverse-surface fill and fail on the
    // error container in every scheme. The standard scheme is what the
    // products show with high contrast off; under high contrast they use
    // the maximum-contrast seed scheme (crux_theme's
    // cruxHighContrastColorScheme; its border overrides do not touch these
    // roles), whose error container is turned the other way.
    for (final MapEntry(key: product, value: seed) in _productSeeds.entries) {
      for (final brightness in Brightness.values) {
        testWidgets('the message, action and close glyph read on the error '
            'container ($product, ${brightness.name})', (tester) async {
          addTearDown(
            tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
          );
          final standard = await _errorSnackContrast(
            tester,
            ColorScheme.fromSeed(seedColor: seed, brightness: brightness),
            highContrast: false,
          );
          final high = await _errorSnackContrast(
            tester,
            ColorScheme.fromSeed(
              seedColor: seed,
              brightness: brightness,
              contrastLevel: 1,
            ),
            highContrast: true,
          );

          expect(standard.message, greaterThanOrEqualTo(4.5));
          expect(standard.action, greaterThanOrEqualTo(4.5));
          expect(standard.close, greaterThanOrEqualTo(3));
          expect(high.message, greaterThanOrEqualTo(7));
          expect(high.message, greaterThanOrEqualTo(standard.message));
          expect(high.action, greaterThanOrEqualTo(7));
          expect(high.action, greaterThanOrEqualTo(standard.action));
          expect(high.close, greaterThanOrEqualTo(3));
          expect(high.close, greaterThanOrEqualTo(standard.close));
        });
      }
    }
  });

  group('confirmCruxDestructiveAction', () {
    Widget host(void Function({required bool confirmed}) onResult) {
      return _snackHost((context) async {
        final ok = await confirmCruxDestructiveAction(
          context,
          title: 'Delete workspace?',
          body: 'This cannot be undone.',
          confirmLabel: 'Delete',
          cancelLabel: 'Cancel',
        );
        onResult(confirmed: ok);
      });
    }

    testWidgets('renders title, body and both buttons', (tester) async {
      await tester.pumpWidget(host(({required confirmed}) {}));
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();

      expect(find.text('Delete workspace?'), findsOneWidget);
      expect(find.text('This cannot be undone.'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);
    });

    testWidgets('cancel sits left of the destructive confirm', (tester) async {
      await tester.pumpWidget(host(({required confirmed}) {}));
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();

      final cancelX = tester.getCenter(find.text('Cancel')).dx;
      final confirmX = tester.getCenter(find.text('Delete')).dx;
      expect(cancelX, lessThan(confirmX));
    });

    testWidgets('the confirm button is destructive-styled', (tester) async {
      await tester.pumpWidget(host(({required confirmed}) {}));
      final colorScheme = Theme.of(tester.element(find.text('go'))).colorScheme;
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();

      final face = tester.widget<Container>(
        find.descendant(
          of: find.widgetWithText(CruxButton, 'Delete'),
          matching: find.byType(Container),
        ),
      );
      expect((face.decoration! as BoxDecoration).color, colorScheme.error);
    });

    testWidgets('confirm resolves true', (tester) async {
      bool? result;
      await tester.pumpWidget(
        host(({required confirmed}) => result = confirmed),
      );
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(result, isTrue);
    });

    testWidgets('cancel resolves false', (tester) async {
      bool? result;
      await tester.pumpWidget(
        host(({required confirmed}) => result = confirmed),
      );
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(result, isFalse);
    });

    testWidgets('barrier dismissal resolves false', (tester) async {
      bool? result;
      await tester.pumpWidget(
        host(({required confirmed}) => result = confirmed),
      );
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();

      // Tap outside the dialog.
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();

      expect(result, isFalse);
    });
  });
}
