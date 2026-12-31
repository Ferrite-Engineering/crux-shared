// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:math' as math;

import 'package:crux_about_dialog/crux_about_dialog.dart';
import 'package:crux_app_info/crux_app_info.dart';
import 'package:crux_ide_layout/crux_ide_layout.dart' show CruxButton;
import 'package:crux_license/crux_license.dart';
import 'package:crux_material/crux_material.dart';
import 'package:crux_material/crux_material_localizations.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

// The square logo is the real one this package ships, so no test here leans on
// the banner's errorBuilder hiding a missing asset (crux-shared#102).
const _branding = ApplicationBranding(
  companyName: 'Ferrite Engineering',
  logoAssetPath: 'assets/logo.png',
  squareLogoAssetPath: kCruxFerriteSquareLogoAsset,
  copyrightYear: '2025',
  websiteUrl: 'https://example.com',
);

const _buildInfo = ApplicationBuildInfo(
  version: '1.2.3',
  buildNumber: '42',
  gitShortSha: 'abc1234',
  os: 'macOS 14.5',
  architecture: 'arm64',
  flutterSdkVersion: '3.27.0',
  dartSdkVersion: '3.12.0',
);

// WCAG 2.1 relative luminance: each sRGB channel C (0..1) linearised as
// C / 12.92 when C <= 0.03928, else ((C + 0.055) / 1.055)^2.4, weighted
// 0.2126 R + 0.7152 G + 0.0722 B; contrast ratio (L1 + 0.05) / (L2 + 0.05),
// L1 the lighter. 7:1 is success criterion 1.4.6.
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

/// Contrast of the chip labelled [label]'s text against its own fill, as
/// painted.
double _chipContrast(WidgetTester tester, String label) {
  final text = tester
      .renderObject<RenderParagraph>(find.text(label))
      .text
      .style!
      .color!;
  final chip = tester.widget<Container>(
    find.ancestor(of: find.text(label), matching: find.byType(Container)).first,
  );
  return _contrast(text, (chip.decoration! as BoxDecoration).color!);
}

/// Pumps the About dialog body widget directly (route form) so the test does
/// not depend on the desktop/mobile platform branch in [CruxAboutDialog.show].
Future<void> _pumpDialog(
  WidgetTester tester, {
  AsyncValue<ApplicationBuildInfo> buildInfo = const AsyncData(_buildInfo),
  String editionLabel = 'Pro',
  List<AboutAction> actions = const [],
  List<AboutAttributionSection> attributions = const [],
  List<Override> overrides = const [],
  Locale locale = const Locale('en'),
  bool? betaChipVisible,
  ThemeData? theme,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      key: theme == null ? null : UniqueKey(),
      overrides: overrides,
      child: MaterialApp(
        theme: theme,
        darkTheme: theme,
        highContrastTheme: theme,
        highContrastDarkTheme: theme,
        locale: locale,
        localizationsDelegates: const [
          cruxMaterialLocalizationsDelegate,
          GlobalWidgetsLocalizations.delegate,
          cruxCupertinoLocalizationsDelegate,
        ],
        supportedLocales: const [
          Locale('en'),
          Locale('zh', 'CN'),
          Locale('ja'),
          Locale('ko'),
        ],
        home: CruxAboutDialog(
          title: 'About TestApp',
          tagline: 'A test product',
          companyTagline: 'Ferrite Engineering',
          appIcon: const FlutterLogo(size: 80),
          branding: _branding,
          buildInfo: buildInfo,
          editionLabel: editionLabel,
          strings: const _AboutStringsEn(),
          actions: actions,
          attributions: attributions,
          betaChipVisible: betaChipVisible,
        ),
      ),
    ),
  );
  await tester.pump();
}

/// Pumps a button that drives the real [CruxAboutDialog.show] entry point,
/// exercising the desktop/mobile presentation branch.
Future<void> _pumpShowHarness(WidgetTester tester) async {
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        localizationsDelegates: const [
          cruxMaterialLocalizationsDelegate,
          GlobalWidgetsLocalizations.delegate,
          cruxCupertinoLocalizationsDelegate,
        ],
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => CruxAboutDialog.show(
              context,
              title: 'About TestApp',
              tagline: 'A test product',
              companyTagline: 'Ferrite Engineering',
              appIcon: const FlutterLogo(size: 80),
              branding: _branding,
              buildInfo: const AsyncData(_buildInfo),
              editionLabel: '',
              strings: const _AboutStringsEn(),
              actions: const [],
            ),
            child: const Text('open-about'),
          ),
        ),
      ),
    ),
  );
}

void main() {
  group('aboutVersionInfoText', () {
    test('includes every field and the edition line', () {
      final text = aboutVersionInfoText(
        appName: 'TestApp',
        editionLabel: 'Pro',
        info: _buildInfo,
      );
      expect(text, contains('TestApp 1.2.3 (build 42)'));
      expect(text, contains('Edition: Pro'));
      expect(text, contains('Git SHA: abc1234'));
      expect(text, contains('OS: macOS 14.5'));
      expect(text, contains('Architecture: arm64'));
      expect(text, contains('Flutter: 3.27.0'));
      expect(text, contains('Dart: 3.12.0'));
    });

    test('omits the edition line when the label is empty', () {
      final text = aboutVersionInfoText(
        appName: 'TestApp',
        editionLabel: '',
        info: _buildInfo,
      );
      expect(text, isNot(contains('Edition:')));
    });
  });

  group('CruxAboutDialog', () {
    testWidgets('renders title, tagline, and build info', (tester) async {
      await _pumpDialog(tester);
      expect(find.text('About TestApp'), findsWidgets);
      expect(find.text('A test product'), findsOneWidget);
      expect(find.text('1.2.3'), findsOneWidget);
      expect(find.text('abc1234'), findsOneWidget);
      expect(find.text('arm64'), findsOneWidget);
    });

    testWidgets('shows a spinner while build info is loading', (tester) async {
      await _pumpDialog(
        tester,
        buildInfo: const AsyncLoading<ApplicationBuildInfo>(),
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('renders the edition chip when a label is supplied', (
      tester,
    ) async {
      await _pumpDialog(tester);
      expect(find.text('Pro'), findsOneWidget);
    });

    testWidgets('hides the edition chip when the label is empty', (
      tester,
    ) async {
      await _pumpDialog(tester, editionLabel: '');
      expect(find.text('Pro'), findsNothing);
    });

    testWidgets('shows the edition once under a Pro licence in a Pro build', (
      tester,
    ) async {
      await _pumpDialog(
        tester,
        overrides: [licenseTierProvider.overrideWithValue(LicenseTier.pro)],
      );
      expect(find.text('Pro'), findsNothing);
      expect(find.text('PRO'), findsOneWidget);
    });

    testWidgets('shows the edition once under an EDU licence', (tester) async {
      await _pumpDialog(
        tester,
        editionLabel: 'EDU',
        overrides: [licenseTierProvider.overrideWithValue(LicenseTier.edu)],
      );
      expect(find.text('EDU'), findsOneWidget);
    });

    testWidgets('shows both when the build and the licence differ', (
      tester,
    ) async {
      await _pumpDialog(
        tester,
        overrides: [
          licenseTierProvider.overrideWithValue(LicenseTier.enterprise),
        ],
      );
      expect(find.text('Pro'), findsOneWidget);
      expect(find.text('ENT'), findsOneWidget);
    });

    testWidgets('shows the beta chip when the beta period is active', (
      tester,
    ) async {
      await _pumpDialog(
        tester,
        overrides: [betaPeriodProvider.overrideWithValue(true)],
      );
      expect(find.text('Public Beta'), findsOneWidget);
    });

    testWidgets('hides the beta chip when the beta period is inactive', (
      tester,
    ) async {
      await _pumpDialog(
        tester,
        overrides: [betaPeriodProvider.overrideWithValue(false)],
      );
      expect(find.text('Public Beta'), findsNothing);
    });

    // `betaChipVisible` lets a host suppress the chip for a distribution
    // channel that forbids pre-release software while the product is still in
    // beta elsewhere. WaveCrux passes false on iOS/Android: Apple cited the
    // "Public Beta" chip among the signals when rejecting 0.1.0 (2) under
    // Guideline 2.2, but the desktop build is a genuine public beta and must
    // keep saying so.
    testWidgets('betaChipVisible: false hides the chip during the beta', (
      tester,
    ) async {
      await _pumpDialog(
        tester,
        overrides: [betaPeriodProvider.overrideWithValue(true)],
        betaChipVisible: false,
      );
      expect(find.text('Public Beta'), findsNothing);
    });

    testWidgets('betaChipVisible: true shows the chip outside the beta', (
      tester,
    ) async {
      await _pumpDialog(
        tester,
        overrides: [betaPeriodProvider.overrideWithValue(false)],
        betaChipVisible: true,
      );
      expect(find.text('Public Beta'), findsOneWidget);
    });

    testWidgets('betaChipVisible: null defers to the beta-period provider', (
      tester,
    ) async {
      // The default must stay provider-driven so the other suite products,
      // which never pass the flag, are unaffected by this seam existing.
      await _pumpDialog(
        tester,
        overrides: [betaPeriodProvider.overrideWithValue(true)],
      );
      expect(find.text('Public Beta'), findsOneWidget);
    });

    // The beta and edition chips are opaque containers under their matched
    // on-container text. A high-contrast scheme (the maximum-contrast seed
    // scheme the products use) turns the containers the other way, so text
    // in any other colour would fall to about 2:1 there; these pin that the
    // chips keep the matched pair, at least 7:1 and at least what the
    // standard scheme gives.
    for (final MapEntry(key: product, value: seed) in _productSeeds.entries) {
      for (final brightness in Brightness.values) {
        testWidgets('under high contrast the beta and edition chips read '
            '($product, ${brightness.name})', (tester) async {
          addTearDown(
            tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
          );
          Future<Map<String, double>> measure({
            required bool highContrast,
          }) async {
            tester.platformDispatcher.accessibilityFeaturesTestValue =
                FakeAccessibilityFeatures(highContrast: highContrast);
            await _pumpDialog(
              tester,
              overrides: [betaPeriodProvider.overrideWithValue(true)],
              theme: ThemeData(
                colorScheme: ColorScheme.fromSeed(
                  seedColor: seed,
                  brightness: brightness,
                  contrastLevel: highContrast ? 1 : 0,
                ),
              ),
            );
            return {
              for (final label in ['Public Beta', 'Pro'])
                label: _chipContrast(tester, label),
            };
          }

          final standard = await measure(highContrast: false);
          final high = await measure(highContrast: true);
          for (final label in ['Public Beta', 'Pro']) {
            expect(high[label], greaterThanOrEqualTo(7), reason: label);
            expect(
              high[label],
              greaterThanOrEqualTo(standard[label]!),
              reason: '$label against the standard scheme',
            );
          }
        });
      }
    }

    testWidgets('renders the EDU badge at the edu tier', (tester) async {
      await _pumpDialog(
        tester,
        overrides: [
          licenseTierProvider.overrideWithValue(LicenseTier.edu),
        ],
      );
      expect(find.text('EDU'), findsOneWidget);
    });

    testWidgets(
      'renders action buttons and invokes onTap with dialog context',
      (tester) async {
        BuildContext? tappedContext;
        await _pumpDialog(
          tester,
          actions: [
            AboutAction(
              label: 'Do Thing',
              icon: Icons.star,
              onTap: (ctx) => tappedContext = ctx,
            ),
          ],
        );
        expect(
          find.byWidgetPredicate(
            (w) => w is CruxButton && w.label == 'Do Thing',
          ),
          findsOneWidget,
        );
        await tester.tap(
          find.byWidgetPredicate(
            (w) => w is CruxButton && w.label == 'Do Thing',
          ),
        );
        expect(tappedContext, isNotNull);
      },
    );

    testWidgets('disables an action with a null onTap', (tester) async {
      await _pumpDialog(
        tester,
        actions: const [
          AboutAction(label: 'Disabled', icon: Icons.block),
        ],
      );
      final button = tester.widget<CruxButton>(
        find.byWidgetPredicate(
          (w) => w is CruxButton && w.label == 'Disabled',
        ),
      );
      expect(button.onPressed, isNull);
    });

    testWidgets('expands an attribution license disclosure on tap', (
      tester,
    ) async {
      await _pumpDialog(
        tester,
        attributions: const [
          AboutAttributionSection(
            title: 'Wellen',
            description: 'A VCD/FST parser.',
            licenseHeader: 'BSD 3-Clause License',
            licenseText: 'PLACEHOLDER-LICENCE-BODY',
          ),
        ],
      );
      final licenseBody = find.byWidgetPredicate(
        (w) => w is SelectableText && w.data == 'PLACEHOLDER-LICENCE-BODY',
      );
      expect(licenseBody, findsNothing);
      final disclosure = find.text('BSD 3-Clause License');
      await tester.ensureVisible(disclosure);
      await tester.pumpAndSettle();
      await tester.tap(disclosure);
      await tester.pumpAndSettle();
      expect(licenseBody, findsOneWidget);
    });

    testWidgets('show() presents a modal dialog on a desktop platform', (
      tester,
    ) async {
      // On web, defaultTargetPlatform reports the HOST OS, so this branch
      // also covers a desktop-browser web session (the mobile slide-in there
      // was the bug this heuristic change fixed).
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      await _pumpShowHarness(tester);
      await tester.tap(find.text('open-about'));
      await tester.pumpAndSettle();

      expect(find.byType(Dialog), findsOneWidget);
      // Dialog form has no app bar (the route form's scaffold does).
      expect(find.byType(AppBar), findsNothing);
      // Must be reset before the body ends — the binding's foundation-vars
      // invariant check runs before teardown callbacks.
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('show() pushes a full-screen route on a mobile platform', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await _pumpShowHarness(tester);
      await tester.tap(find.text('open-about'));
      await tester.pumpAndSettle();

      expect(find.byType(Dialog), findsNothing);
      expect(find.byType(AppBar), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('renders without exceptions across the locale sweep', (
      tester,
    ) async {
      for (final locale in const [
        Locale('en'),
        Locale('zh', 'CN'),
        Locale('ja'),
        Locale('ko'),
      ]) {
        await _pumpDialog(tester, locale: locale);
        expect(tester.takeException(), isNull, reason: 'locale $locale');
      }
    });
  });

  group('Ferrite square logo (crux-shared#102)', () {
    testWidgets('the banner image resolves with no error', (tester) async {
      await _pumpDialog(tester);

      final logo = find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image is AssetImage &&
            (widget.image as AssetImage).assetName ==
                kCruxFerriteSquareLogoAsset,
      );
      expect(logo, findsOneWidget);

      final error = await _resolveImageError(
        tester,
        tester.widget<Image>(logo).image,
        tester.element(logo),
      );
      expect(error, isNull, reason: 'the banner logo failed to load');
    });

    testWidgets('a missing asset is reported, not resolved', (tester) async {
      // The oracle's own check: the same probe on a path no package ships
      // reports the failure, so a pass above is not a probe that never fails.
      await _pumpDialog(tester);
      final error = await _resolveImageError(
        tester,
        const AssetImage('packages/crux_about_dialog/assets/missing.png'),
        tester.element(find.byType(CruxAboutDialog)),
      );
      expect(error, isNotNull);
    });
  });
}

/// Resolves [provider] for real (outside the test's fake clock) and returns the
/// error its [ImageStream] reported, or `null` once a frame decoded.
///
/// This watches the stream's own listener rather than the banner's
/// `errorBuilder`, which hides a failure by design.
Future<Object?> _resolveImageError(
  WidgetTester tester,
  ImageProvider provider,
  BuildContext context,
) async {
  final configuration = createLocalImageConfiguration(context);
  final outcome = await tester.runAsync(() async {
    // Drop anything the fake-clock pump started, so this resolve loads afresh.
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    final completer = Completer<Object?>();
    final stream = provider.resolve(configuration);
    final listener = ImageStreamListener(
      (_, _) {
        if (!completer.isCompleted) completer.complete();
      },
      onError: (error, _) {
        if (!completer.isCompleted) completer.complete(error);
      },
    );
    stream.addListener(listener);
    try {
      return await completer.future.timeout(const Duration(seconds: 20));
    } finally {
      stream.removeListener(listener);
    }
  });
  return outcome;
}

/// English [CruxAboutStrings] for these tests.
class _AboutStringsEn extends CruxAboutStrings {
  /// Creates the default English string set.
  const _AboutStringsEn();

  @override
  String get betaChip => 'Public Beta';

  @override
  String get sectionVersion => 'Version';

  @override
  String get buildNumberLabel => 'Build';

  @override
  String get gitShaLabel => 'Commit';

  @override
  String get sectionPlatform => 'Platform';

  @override
  String get operatingSystemLabel => 'OS';

  @override
  String get architectureLabel => 'Architecture';

  @override
  String get flutterVersionLabel => 'Flutter';

  @override
  String get dartVersionLabel => 'Dart';

  @override
  String get copiedConfirmation => 'Version info copied';

  @override
  LicenseBadgeStrings get licenseBadgeStrings => const LicenseBadgeStringsEn();
}
