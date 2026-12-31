// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_ide_layout/crux_ide_layout.dart'
    show CruxButton, CruxButtonVariant, CruxDesktopTokens;
import 'package:crux_license/crux_license.dart';
import 'package:crux_license/src/widgets/license_settings_category.dart';
import 'package:crux_material/crux_material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The shared licence panel.
///
/// The properties worth guarding are the ones a well-meaning refactor would
/// break: that the panel renders with no licence at all, that it is not gated
/// on having one, and that every rejection reaches the user as a sentence
/// rather than an enum name or a stack trace.
/// A [CruxButton] by its label: one with a glyph draws glyph and label as
/// one run, which `find.text` does not match.
Finder _cruxButton(String label) =>
    find.byWidgetPredicate((w) => w is CruxButton && w.label == label);

void main() {
  const strings = CruxLicensePanelStringsEn();

  // The panel is a long scrolling settings pane. The default 800x600 test
  // surface puts its lower controls outside the window, where a tap silently
  // misses — so give it a desktop-sized viewport, which is where it runs.
  setUp(
    () =>
        TestWidgetsFlutterBinding.ensureInitialized()
            .platformDispatcher
            .views
            .first
          ..physicalSize = const Size(1400, 2400)
          ..devicePixelRatio = 1.0,
  );

  tearDown(
    () =>
        TestWidgetsFlutterBinding.ensureInitialized()
            .platformDispatcher
            .views
            .first
          ..resetPhysicalSize()
          ..resetDevicePixelRatio(),
  );

  /// The panel renders dates in the viewer's own timezone, so the expected
  /// text has to be derived the same way rather than hard-coded.
  String localDate(DateTime utc) {
    final at = utc.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${at.year}-${two(at.month)}-${two(at.day)}';
  }

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Widget host({
    CruxLicenseStatus status = CruxLicenseStatus.openCore,
    CruxLicenseActions actions = const UnsupportedLicenseActions(),
    Future<String?> Function(BuildContext)? onPickCredentialFile,
    bool desktop = false,
    LicenseCheckAttempt? lastAttempt,
  }) => ProviderScope(
    overrides: [
      licenseStatusProvider.overrideWithValue(status),
      licenseActionsProvider.overrideWithValue(actions),
      licenseLastAttemptProvider.overrideWith((ref) async => lastAttempt),
    ],
    child: MaterialApp(
      theme: ThemeData(
        extensions: desktop
            ? const <ThemeExtension<dynamic>>[CruxDesktopTokens()]
            : const <ThemeExtension<dynamic>>[],
      ),
      home: Scaffold(
        body: SingleChildScrollView(
          child: CruxLicensePanel(
            product: CruxProduct.waveCrux,
            onPickCredentialFile: onPickCredentialFile,
          ),
        ),
      ),
    ),
  );

  group('with no licence', () {
    testWidgets('renders as a complete panel, not an error', (tester) async {
      await tester.pumpWidget(host());

      expect(find.text(strings.licenseTierOpenCore), findsOneWidget);
      expect(find.text(strings.licenseStateOpenCoreBody), findsOneWidget);
      expect(find.text(strings.licenseActivateButton), findsOneWidget);
    });

    testWidgets('is never hidden by tier — that would be a deadlock', (
      tester,
    ) async {
      // The whole point of the panel is entering a first key, so an Open Core
      // user must be able to reach every control that leads to one.
      await tester.pumpWidget(host());
      expect(find.byType(TextField), findsWidgets);
      expect(find.text(strings.licenseActivateButton), findsOneWidget);
    });

    testWidgets('hides this-machine controls until a licence exists', (
      tester,
    ) async {
      await tester.pumpWidget(host());
      expect(find.text(strings.licenseMachineSectionTitle), findsNothing);
      expect(find.text(strings.licenseDeactivateButton), findsNothing);
    });
  });

  group('with a licence', () {
    final grant = LicenseGrant(
      issuerId: 'keygen',
      tier: LicenseTier.pro,
      products: const <CruxProduct>{CruxProduct.waveCrux},
      licenseId: 'lic-1',
      skuLookupKey: 'wavecrux-pro-monthly',
      email: 'buyer@example.com',
      expiry: DateTime.utc(2027, 3, 4),
    );

    testWidgets('shows tier, expiry and the facts support asks for', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          status: CruxLicenseStatus(
            activation: CruxLicenseActivation.active,
            grant: grant,
            seatsUsed: 2,
            seatsTotal: 3,
          ),
          actions: _RecordingActions(),
        ),
      );

      expect(find.text(strings.licenseTierPro), findsOneWidget);
      expect(
        find.textContaining(localDate(DateTime.utc(2027, 3, 4))),
        findsOneWidget,
      );
      expect(find.text('wavecrux-pro-monthly'), findsOneWidget);
      expect(find.text('lic-1'), findsOneWidget);
      expect(find.text(strings.licenseSeatsInUse(2, 3)), findsOneWidget);
    });

    testWidgets('offers deactivation, behind a confirmation', (tester) async {
      final actions = _RecordingActions();
      await tester.pumpWidget(
        host(
          status: CruxLicenseStatus(
            activation: CruxLicenseActivation.active,
            grant: grant,
          ),
          actions: actions,
        ),
      );

      await tapVisible(tester, find.text(strings.licenseDeactivateButton));
      expect(find.text(strings.licenseDeactivateConfirmTitle), findsOneWidget);

      await tapVisible(tester, find.text(strings.licenseCancelAction));
      expect(
        actions.deactivated,
        0,
        reason: 'cancelling a destructive confirm must do nothing',
      );

      await tapVisible(tester, find.text(strings.licenseDeactivateButton));
      await tapVisible(
        tester,
        find.text(strings.licenseDeactivateConfirmAction),
      );
      expect(actions.deactivated, 1);
    });

    testWidgets('grace shows days remaining and keeps the tier', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          status: CruxLicenseStatus(
            activation: CruxLicenseActivation.grace,
            grant: grant,
            graceEndsAt: DateTime.now().add(
              const Duration(days: 12, hours: 1),
            ),
          ),
          actions: _RecordingActions(),
        ),
      );

      expect(find.text(strings.licenseTierPro), findsOneWidget);
      // The state line names the date the licence expired, the date the
      // main window's expiry banner shows.
      expect(
        find.text(
          strings.licenseStateGraceSince(
            localDate(DateTime.utc(2027, 3, 4)),
            12,
          ),
        ),
        findsOneWidget,
      );
    });

    testWidgets('an EDU licence shows the edition badge', (tester) async {
      await tester.pumpWidget(
        host(
          status: CruxLicenseStatus(
            activation: CruxLicenseActivation.active,
            grant: LicenseGrant(
              issuerId: 'keygen',
              tier: LicenseTier.edu,
              products: CruxProduct.values.toSet(),
              expiry: DateTime.utc(2027, 3, 4),
            ),
          ),
          actions: _RecordingActions(),
        ),
      );

      expect(find.byType(EditionBadge), findsOneWidget);
      expect(find.text(strings.licenseTierEdu), findsOneWidget);
    });
  });

  group('activation', () {
    testWidgets('while busy, Activate shows a spinner, ignores presses and '
        'says it is activating', (tester) async {
      final handle = tester.ensureSemantics();
      final actions = _RecordingActions();
      await tester.pumpWidget(
        host(
          status: CruxLicenseStatus.openCore.copyWith(busy: true),
          actions: actions,
          desktop: true,
        ),
      );
      final activate = _cruxButton(strings.licenseActivateButton);
      expect(activate, findsOneWidget);
      expect(
        tester.widget<CruxButton>(activate).variant,
        CruxButtonVariant.primary,
      );
      expect(
        find.descendant(
          of: activate,
          matching: find.byType(CircularProgressIndicator),
        ),
        findsOneWidget,
      );
      expect(find.byType(FilledButton), findsNothing);
      await tester.tap(activate, warnIfMissed: false);
      await tester.pump();
      expect(actions.activatedWith, isEmpty);
      expect(
        tester.getSemantics(activate),
        matchesSemantics(
          label: strings.licenseActivateButton,
          value: strings.licenseActivatingValue,
          isButton: true,
          hasEnabledState: true,
        ),
      );
      handle.dispose();
    });

    testWidgets('an empty field is refused before any work happens', (
      tester,
    ) async {
      final actions = _RecordingActions();
      await tester.pumpWidget(host(actions: actions));

      await tapVisible(tester, find.text(strings.licenseActivateButton));

      expect(actions.activatedWith, isEmpty);
      expect(find.text(strings.licenseErrorMalformed), findsOneWidget);
    });

    testWidgets('a pasted credential reaches the service verbatim', (
      tester,
    ) async {
      final actions = _RecordingActions();
      await tester.pumpWidget(host(actions: actions));

      await tester.enterText(find.byType(TextField).first, '  key/abc.def  ');
      await tapVisible(tester, find.text(strings.licenseActivateButton));

      expect(actions.activatedWith, <String>['key/abc.def']);
    });

    for (final desktop in const [false, true]) {
      testWidgets(
        'the key field keeps its label once a key is pasted '
        '(desktop=$desktop)',
        (tester) async {
          final handle = tester.ensureSemantics();
          await tester.pumpWidget(host(desktop: desktop));

          expect(find.text(strings.licenseKeyFieldLabel), findsOneWidget);

          await tester.enterText(find.byType(TextField).first, 'key/abc.def');
          await tester.pumpAndSettle();

          // Visible in its own widget, not as an InputDecoration label that
          // the desktop theme hides while the field holds text.
          expect(find.text(strings.licenseKeyFieldLabel), findsOneWidget);
          expect(
            tester
                .widget<TextField>(find.byType(TextField).first)
                .decoration
                ?.labelText,
            isNull,
          );
          // And it is the field's accessible name, followed by the helper
          // text the field has always announced.
          final data = tester
              .getSemantics(find.byType(TextField).first)
              .getSemanticsData();
          expect(data.label, startsWith(strings.licenseKeyFieldLabel));
          expect(data.label, contains(strings.licenseKeyFieldHelper));
          expect(data.flagsCollection.isTextField, isTrue);
          expect(data.value, 'key/abc.def');
          handle.dispose();
        },
      );
    }

    testWidgets('the key field shows its error beside the label with '
        'semantics on', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(host(desktop: true));

      await tapVisible(tester, find.text(strings.licenseActivateButton));

      expect(find.text(strings.licenseErrorMalformed), findsOneWidget);
      expect(find.text(strings.licenseKeyFieldLabel), findsOneWidget);
      handle.dispose();
    });

    testWidgets('a successful activation clears the field', (tester) async {
      final actions = _RecordingActions();
      await tester.pumpWidget(host(actions: actions));

      await tester.enterText(find.byType(TextField).first, 'key/abc.def');
      await tapVisible(tester, find.text(strings.licenseActivateButton));

      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller?.text,
        isEmpty,
      );
      expect(find.text(strings.licenseActivatedMessage), findsOneWidget);
    });

    testWidgets('every rejection reaches the user as a sentence', (
      tester,
    ) async {
      // No enum name, no exception text. The mapping is exhaustive by the
      // switch in the panel; this proves each arm produces the right string.
      const expected = <LicenseRejection, String>{
        LicenseRejection.malformed: 'That does not look like a license key',
        LicenseRejection.undecodablePayload:
            'That does not look like a license key',
        LicenseRejection.unsupportedAlgorithm: 'license file is encrypted',
        LicenseRejection.untrustedIssuer: 'could not be verified',
        LicenseRejection.wrongAccount: 'not issued for this product family',
        LicenseRejection.unknownPolicy: 'newer than this version',
        LicenseRejection.productNotEntitled: 'different product in the suite',
        LicenseRejection.wrongMachine: 'different machine',
      };
      expect(
        expected.keys.toSet(),
        LicenseRejection.values.toSet(),
        reason: 'a new rejection needs a sentence, not a default',
      );

      for (final entry in expected.entries) {
        final actions = _RecordingActions(
          result: LicenseActionFailed(
            CruxLicenseActionFailure.rejected,
            rejection: entry.key,
          ),
        );
        await tester.pumpWidget(host(actions: actions));
        await tester.enterText(find.byType(TextField).first, 'key/abc.def');
        await tapVisible(tester, find.text(strings.licenseActivateButton));

        expect(
          find.textContaining(entry.value),
          findsOneWidget,
          reason: entry.key.name,
        );
      }
    });

    testWidgets('being offline says the licence keeps working', (
      tester,
    ) async {
      final actions = _RecordingActions(
        result: const LicenseActionFailed(CruxLicenseActionFailure.offline),
      );
      await tester.pumpWidget(host(actions: actions));
      await tester.enterText(find.byType(TextField).first, 'key/abc.def');
      await tapVisible(tester, find.text(strings.licenseActivateButton));

      expect(find.textContaining('keeps working'), findsOneWidget);
    });

    testWidgets('no credential store names the cause and both other routes', (
      tester,
    ) async {
      final actions = _RecordingActions(
        result: const LicenseActionFailed(
          CruxLicenseActionFailure.storeUnavailable,
          detail: 'credential store unavailable: secret service refused',
        ),
      );
      await tester.pumpWidget(host(actions: actions));
      await tester.enterText(find.byType(TextField).first, 'key/abc.def');
      await tapVisible(tester, find.text(strings.licenseActivateButton));

      expect(find.text(strings.licenseErrorStoreUnavailable), findsOneWidget);
      expect(strings.licenseErrorStoreUnavailable, contains('keyring'));
      expect(strings.licenseErrorStoreUnavailable, contains('license file'));
      expect(strings.licenseErrorStoreUnavailable, contains('policy file'));
      expect(find.text(strings.licenseErrorUnknown), findsNothing);
      expect(find.textContaining('secret service refused'), findsNothing);
    });
  });

  group('capabilities', () {
    testWidgets('unsupported actions hide their sections entirely', (
      tester,
    ) async {
      await tester.pumpWidget(host());
      expect(find.text(strings.licenseOfflineSectionTitle), findsNothing);
      expect(find.text(strings.licenseBuyButton), findsNothing);
    });

    testWidgets('supported actions render their sections', (tester) async {
      await tester.pumpWidget(host(actions: _RecordingActions()));
      expect(find.text(strings.licenseOfflineSectionTitle), findsOneWidget);
      expect(find.text(strings.licenseBuyButton), findsOneWidget);
    });

    testWidgets('Manage subscription is hidden with nowhere to send the user', (
      tester,
    ) async {
      // A "Manage subscription" link that 404s is worse than no link: the
      // user concludes their purchase is broken. The destination needs an
      // account page and a Stripe portal link that arrive later than the
      // pricing page, so the two capabilities are separate.
      final grant = LicenseGrant(
        issuerId: 'keygen',
        tier: LicenseTier.pro,
        products: const <CruxProduct>{CruxProduct.waveCrux},
        expiry: DateTime.utc(2027),
      );
      final status = CruxLicenseStatus(
        activation: CruxLicenseActivation.active,
        grant: grant,
      );

      await tester.pumpWidget(
        host(status: status, actions: _RecordingActions(manageLink: false)),
      );
      expect(find.text(strings.licenseManageButton), findsNothing);
      expect(find.text(strings.licenseBuyButton), findsOneWidget);

      await tester.pumpWidget(
        host(status: status, actions: _RecordingActions()),
      );
      expect(find.text(strings.licenseManageButton), findsOneWidget);
    });

    testWidgets('the file button appears only when a picker is supplied', (
      tester,
    ) async {
      await tester.pumpWidget(host(actions: _RecordingActions()));
      expect(_cruxButton(strings.licenseChooseFileButton), findsNothing);

      await tester.pumpWidget(
        host(
          actions: _RecordingActions(),
          onPickCredentialFile: (_) async => 'key/from.file',
        ),
      );
      expect(_cruxButton(strings.licenseChooseFileButton), findsOneWidget);

      await tapVisible(tester, _cruxButton(strings.licenseChooseFileButton));
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller?.text,
        'key/from.file',
      );
    });
  });

  group('the key field explains itself differently once licensed', () {
    // The field stays available on purpose: a licence is replaced more often
    // than it is first entered — EDU to Pro, Pro to Enterprise, a renewed
    // key, a personal key swapped for a company one. Hiding it would strand
    // all of those. What it must not do is keep reading like first-run text.
    testWidgets('first run invites a first key', (tester) async {
      await tester.pumpWidget(host(actions: _RecordingActions()));
      expect(find.text(strings.licenseKeyFieldHelper), findsOneWidget);
      expect(find.text(strings.licenseKeyFieldHelperActive), findsNothing);
    });

    testWidgets('once licensed it explains replacement', (tester) async {
      await tester.pumpWidget(
        host(
          status: CruxLicenseStatus(
            activation: CruxLicenseActivation.active,
            grant: LicenseGrant(
              issuerId: 'keygen',
              tier: LicenseTier.edu,
              products: CruxProduct.values.toSet(),
              expiry: DateTime.utc(2027, 8, 21),
            ),
          ),
          actions: _RecordingActions(),
        ),
      );

      expect(find.text(strings.licenseKeyFieldHelperActive), findsOneWidget);
      expect(find.text(strings.licenseKeyFieldHelper), findsNothing);
      expect(
        find.text(strings.licenseActivateButton),
        findsOneWidget,
        reason: 'an upgrade path must stay reachable',
      );
    });
  });

  group('the educational licence', () {
    testWidgets('is offered only while the user has none', (tester) async {
      // Offering it to somebody who already holds a licence invites them to
      // end up with two.
      await tester.pumpWidget(host(actions: _RecordingActions()));
      expect(find.text(strings.licenseEduSectionTitle), findsOneWidget);

      await tester.pumpWidget(
        host(
          status: CruxLicenseStatus(
            activation: CruxLicenseActivation.active,
            grant: LicenseGrant(
              issuerId: 'keygen',
              tier: LicenseTier.pro,
              products: const <CruxProduct>{CruxProduct.waveCrux},
              expiry: DateTime.utc(2027),
            ),
          ),
          actions: _RecordingActions(),
        ),
      );
      expect(find.text(strings.licenseEduSectionTitle), findsNothing);
    });

    testWidgets('hands the request to the browser, with no form', (
      tester,
    ) async {
      // The request page carries the bot check the issuing endpoint needs,
      // so the panel collects nothing: it says where the request is made
      // and opens it.
      final actions = _RecordingActions();
      await tester.pumpWidget(host(actions: actions));

      expect(find.text(strings.licenseEduHandOff), findsOneWidget);
      await tapVisible(
        tester,
        _cruxButton(strings.licenseEduOpenRequestPageButton),
      );

      expect(actions.eduPagesOpened, 1);
      // Only the licence-key field: no address is typed into the app.
      expect(find.byType(TextField), findsOneWidget);
    });

    testWidgets('a browser that cannot be opened is said so', (tester) async {
      final actions = _RecordingActions(
        result: const LicenseActionFailed(CruxLicenseActionFailure.unknown),
      );
      await tester.pumpWidget(host(actions: actions));

      await tapVisible(
        tester,
        _cruxButton(strings.licenseEduOpenRequestPageButton),
      );
      await tester.pump();

      expect(actions.eduPagesOpened, 1);
      expect(find.text(strings.licenseErrorUnknown), findsOneWidget);
    });
  });

  group('the offline section', () {
    final licensed = CruxLicenseStatus(
      activation: CruxLicenseActivation.active,
      grant: LicenseGrant(
        issuerId: 'keygen',
        tier: LicenseTier.enterprise,
        products: CruxProduct.values.toSet(),
        licenseId: 'lic-9',
        expiry: DateTime.utc(2027),
      ),
      seatsUsed: 3,
      seatsTotal: 25,
      machineLabel: 'lab-01',
      lastCheckedAt: DateTime.utc(2026, 9, 1, 14, 30),
    );

    testWidgets('exporting shows the request so it can be copied', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(status: licensed, actions: _RecordingActions()),
      );

      await tapVisible(tester, _cruxButton(strings.licenseExportRequestButton));
      expect(find.text(strings.licenseExportRequestTitle), findsOneWidget);
      expect(find.text('request-blob'), findsOneWidget);

      // Intercept the clipboard so the copy is deterministic and the payload
      // is checkable — the point of the button is what lands on the clipboard,
      // not that it was pressed.
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied =
                (call.arguments as Map<Object?, Object?>)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );

      await tapVisible(tester, find.text(strings.licenseCopyAction));
      expect(find.text(strings.licenseExportRequestTitle), findsNothing);
      await tester.pumpAndSettle();

      expect(copied, 'request-blob');
      expect(
        find.text(strings.licenseCopiedMessage),
        findsOneWidget,
        reason: 'a copy button with no feedback gets pressed twice',
      );
    });

    testWidgets('the export dialog closes without copying', (tester) async {
      await tester.pumpWidget(
        host(status: licensed, actions: _RecordingActions()),
      );
      await tapVisible(tester, _cruxButton(strings.licenseExportRequestButton));
      await tapVisible(tester, find.text(strings.licenseCloseAction));
      expect(find.text(strings.licenseExportRequestTitle), findsNothing);
    });

    testWidgets('importing an empty field is refused', (tester) async {
      final actions = _RecordingActions();
      await tester.pumpWidget(host(status: licensed, actions: actions));

      await tapVisible(tester, _cruxButton(strings.licenseImportTokenButton));
      expect(find.text(strings.licenseErrorMalformed), findsOneWidget);
    });

    testWidgets('importing a pasted token goes through activation', (
      tester,
    ) async {
      final actions = _RecordingActions();
      await tester.pumpWidget(host(status: licensed, actions: actions));

      await tester.enterText(find.byType(TextField).first, 'a-licence-file');
      await tapVisible(tester, _cruxButton(strings.licenseImportTokenButton));

      expect(find.text(strings.licenseActivatedMessage), findsOneWidget);
    });
  });

  group('the machine section', () {
    testWidgets('names the machine, the seats and the last check', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          status: CruxLicenseStatus(
            activation: CruxLicenseActivation.active,
            grant: LicenseGrant(
              issuerId: 'keygen',
              tier: LicenseTier.enterprise,
              products: CruxProduct.values.toSet(),
              email: 'team@example.com',
              expiry: DateTime.utc(2027),
            ),
            seatsUsed: 3,
            seatsTotal: 25,
            machineLabel: 'lab-01',
            lastCheckedAt: DateTime.utc(2026, 9, 1, 14, 30),
          ),
          actions: _RecordingActions(),
        ),
      );

      expect(find.text('lab-01'), findsOneWidget);
      expect(find.text(strings.licenseSeatsInUse(3, 25)), findsOneWidget);
      expect(find.text('team@example.com'), findsOneWidget);
      expect(find.textContaining('2026-09-01'), findsOneWidget);
      expect(find.text(strings.licenseTierEnterprise), findsOneWidget);
    });

    testWidgets('never having checked online is stated, not hidden', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          status: CruxLicenseStatus(
            activation: CruxLicenseActivation.active,
            grant: LicenseGrant(
              issuerId: 'keygen',
              tier: LicenseTier.pro,
              products: const <CruxProduct>{CruxProduct.waveCrux},
              expiry: DateTime.utc(2027),
            ),
          ),
          actions: _RecordingActions(),
        ),
      );

      expect(find.text(strings.licenseNeverChecked), findsOneWidget);
    });

    group('the last attempt', () {
      final checkedAt = DateTime.utc(2026, 9, 1, 14, 30);
      final attemptAt = DateTime.utc(2026, 9, 2, 8, 15);

      Future<void> pumpWith(
        WidgetTester tester,
        LicenseCheckAttempt? attempt,
      ) async {
        await tester.pumpWidget(
          host(
            status: CruxLicenseStatus(
              activation: CruxLicenseActivation.active,
              grant: LicenseGrant(
                issuerId: 'keygen',
                tier: LicenseTier.pro,
                products: const <CruxProduct>{CruxProduct.waveCrux},
                expiry: DateTime.utc(2027),
              ),
              lastCheckedAt: checkedAt,
            ),
            actions: _RecordingActions(),
            lastAttempt: attempt,
          ),
        );
        await tester.pumpAndSettle();
      }

      String attemptTime() => find
          .textContaining('Last attempt')
          .evaluate()
          .map((e) => (e.widget as Text).data!)
          .single;

      testWidgets('an unreachable server is said under the last check', (
        tester,
      ) async {
        await pumpWith(
          tester,
          LicenseCheckAttempt(attemptAt, LicenseCheckOutcome.notAttested),
        );

        expect(attemptTime(), startsWith('Last attempt 2026-09-0'));
        expect(attemptTime(), endsWith('could not be reached'));
        expect(find.textContaining('Last checked'), findsOneWidget);
      });

      testWidgets('a licence with no key says there is nothing to check', (
        tester,
      ) async {
        await pumpWith(
          tester,
          LicenseCheckAttempt(attemptAt, LicenseCheckOutcome.noKey),
        );

        expect(attemptTime(), endsWith('has no key to check online'));
      });

      testWidgets('a successful attempt adds no line', (tester) async {
        await pumpWith(
          tester,
          LicenseCheckAttempt(checkedAt, LicenseCheckOutcome.attested),
        );

        expect(find.textContaining('Last attempt'), findsNothing);
        expect(find.textContaining('Last checked'), findsOneWidget);
      });

      testWidgets('no recorded attempt adds no line', (tester) async {
        await pumpWith(tester, null);

        expect(find.textContaining('Last attempt'), findsNothing);
      });
    });

    testWidgets('a licence kept in a file says where, in one line', (
      tester,
    ) async {
      const path = '/home/eng/.local/share/crux/license/wavecrux.license';
      final grant = LicenseGrant(
        issuerId: 'keygen',
        tier: LicenseTier.pro,
        products: const <CruxProduct>{CruxProduct.waveCrux},
        expiry: DateTime.utc(2027),
      );
      await tester.pumpWidget(
        host(
          status: CruxLicenseStatus(
            activation: CruxLicenseActivation.active,
            grant: grant,
            credentialFile: path,
          ),
          actions: _RecordingActions(),
        ),
      );

      expect(find.text(strings.licenseStoredInFile(path)), findsOneWidget);

      await tester.pumpWidget(
        host(
          status: CruxLicenseStatus(
            activation: CruxLicenseActivation.active,
            grant: grant,
          ),
          actions: _RecordingActions(),
        ),
      );
      expect(find.textContaining('readable only by you'), findsNothing);
    });

    testWidgets('Check now reaches the service', (tester) async {
      final actions = _RecordingActions();
      await tester.pumpWidget(
        host(
          status: CruxLicenseStatus(
            activation: CruxLicenseActivation.active,
            grant: LicenseGrant(
              issuerId: 'keygen',
              tier: LicenseTier.pro,
              products: const <CruxProduct>{CruxProduct.waveCrux},
              expiry: DateTime.utc(2027),
            ),
          ),
          actions: actions,
        ),
      );

      await tapVisible(tester, _cruxButton(strings.licenseRefreshButton));
      expect(actions.refreshed, 1);
    });

    testWidgets('a stored credential that no longer validates says so', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          status: const CruxLicenseStatus(
            activation: CruxLicenseActivation.invalid,
            rejection: LicenseRejection.unknownPolicy,
          ),
          actions: _RecordingActions(),
        ),
      );

      expect(find.text(strings.licenseStateInvalid), findsOneWidget);
      expect(
        find.textContaining('newer than this version'),
        findsOneWidget,
        reason: 'the reason is shown, not just the fact',
      );
    });

    testWidgets('an expired licence falls back to Open Core wording', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          status: CruxLicenseStatus(
            activation: CruxLicenseActivation.expired,
            grant: LicenseGrant(
              issuerId: 'keygen',
              tier: LicenseTier.pro,
              products: const <CruxProduct>{CruxProduct.waveCrux},
              expiry: DateTime.utc(2026),
            ),
          ),
          actions: _RecordingActions(),
        ),
      );

      expect(find.text(strings.licenseStateExpired), findsOneWidget);
      expect(find.text(strings.licenseTierOpenCore), findsOneWidget);
    });

    testWidgets('a perpetual licence says so rather than showing no date', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          status: const CruxLicenseStatus(
            activation: CruxLicenseActivation.active,
            grant: LicenseGrant(
              issuerId: 'keygen',
              tier: LicenseTier.pro,
              products: <CruxProduct>{CruxProduct.waveCrux},
            ),
          ),
          actions: _RecordingActions(),
        ),
      );

      expect(find.text(strings.licenseStatePerpetual), findsOneWidget);
    });

    testWidgets('a valid key not yet registered says exactly that', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          status: CruxLicenseStatus(
            activation: CruxLicenseActivation.notActivatedOnThisMachine,
            grant: LicenseGrant(
              issuerId: 'keygen',
              tier: LicenseTier.pro,
              products: const <CruxProduct>{CruxProduct.waveCrux},
              expiry: DateTime.utc(2027),
            ),
          ),
          actions: _RecordingActions(),
        ),
      );

      expect(find.text(strings.licenseStateNotActivated), findsOneWidget);
      expect(find.text(strings.licenseTierPro), findsOneWidget);
    });
  });

  group('the settings category', () {
    test('carries the stable id and is not tier-aware', () {
      final category = cruxLicenseSettingsCategory(
        product: CruxProduct.netCrux,
        strings: (_) => strings,
      );
      expect(category.id, kCruxLicenseCategoryId);
      expect(category.id, 'pro.license');
      expect(category.icon, kCruxLicenseCategoryIcon);
    });

    testWidgets('builds the panel at Open Core', (tester) async {
      final category = cruxLicenseSettingsCategory(
        product: CruxProduct.simCrux,
        strings: (_) => strings,
      );
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: Builder(builder: category.bodyBuilder),
              ),
            ),
          ),
        ),
      );
      expect(find.byType(CruxLicensePanel), findsOneWidget);
      expect(find.text(strings.licenseTierOpenCore), findsOneWidget);
    });
  });

  group('an evaluation', () {
    final evaluation = LicenseGrant(
      issuerId: 'keygen',
      tier: LicenseTier.enterprise,
      products: const {CruxProduct.waveCrux},
      expiry: DateTime.utc(2027, 3, 4),
      isEvaluation: true,
    );

    testWidgets('reads "Evaluation, ends" and the date while it runs', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          status: CruxLicenseStatus(
            activation: CruxLicenseActivation.active,
            grant: evaluation,
          ),
        ),
      );
      expect(
        find.text(
          strings.licenseStateEvaluation(localDate(DateTime.utc(2027, 3, 4))),
        ),
        findsOneWidget,
      );
      expect(
        strings.licenseStateEvaluation('2027-03-04'),
        'Evaluation, ends 2027-03-04',
      );
    });

    testWidgets('says when it ended', (tester) async {
      await tester.pumpWidget(
        host(
          status: CruxLicenseStatus(
            activation: CruxLicenseActivation.expired,
            grant: evaluation,
          ),
        ),
      );
      expect(
        find.text(
          strings.licenseStateEvaluationEnded(
            localDate(DateTime.utc(2027, 3, 4)),
          ),
        ),
        findsOneWidget,
      );
    });

    testWidgets('says the clock ended it, and what to do', (tester) async {
      await tester.pumpWidget(
        host(
          status: CruxLicenseStatus(
            activation: CruxLicenseActivation.expired,
            grant: evaluation,
            clockSetBack: true,
          ),
        ),
      );
      expect(find.text(strings.licenseStateEvaluationClock), findsOneWidget);
    });
  });
}

/// Records what the panel asked for, and answers with a fixed result.
class _RecordingActions implements CruxLicenseActions {
  _RecordingActions({
    this.result = const LicenseActionSucceeded(),
    this.manageLink = true,
  });

  final bool manageLink;

  final CruxLicenseActionResult result;
  final List<String> activatedWith = <String>[];
  final List<String> eduRequests = <String>[];
  int eduPagesOpened = 0;
  int deactivated = 0;
  int refreshed = 0;

  @override
  Future<CruxLicenseActionResult> activate(String credential) async {
    activatedWith.add(credential);
    return result;
  }

  @override
  Future<CruxLicenseActionResult> deactivateThisMachine() async {
    deactivated++;
    return result;
  }

  @override
  Future<CruxLicenseActionResult> refresh() async {
    refreshed++;
    return result;
  }

  @override
  Future<CruxLicenseActionResult> exportOfflineRequest() async =>
      const LicenseActionSucceeded(payload: 'request-blob');

  @override
  Future<CruxLicenseActionResult> importOfflineToken(String token) async =>
      result;

  @override
  Future<CruxLicenseActionResult> openPurchasePage() async => result;

  @override
  Future<CruxLicenseActionResult> openManagePage() async => result;

  @override
  bool get supportsDeactivation => true;

  @override
  bool get supportsOfflineActivation => true;

  @override
  Future<CruxLicenseActionResult> requestEducationalLicense(
    String email,
  ) async {
    eduRequests.add(email);
    return result;
  }

  @override
  Future<CruxLicenseActionResult> openEducationalRequestPage() async {
    eduPagesOpened++;
    return result;
  }

  @override
  bool get supportsPurchaseLinks => true;

  @override
  bool get supportsManageLink => manageLink;

  @override
  bool get supportsEducationalRequest => true;
}
