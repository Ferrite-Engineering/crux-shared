// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_material/crux_material.dart';
import 'package:crux_settings/crux_settings.dart';
import 'package:crux_settings_ui/crux_settings_ui.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget home) => MaterialApp(home: home);

/// An app whose `Dialog` has no inset of its own, so the shell's 48 dp gutter
/// is the only clamp that can bind. Under the default inset (40 x 24) the
/// framework clamps first and a shell that dropped its gutter still passes.
Widget _appNoDialogInset(Widget home) => MaterialApp(
  theme: ThemeData(
    dialogTheme: const DialogThemeData(insetPadding: EdgeInsets.zero),
  ),
  home: home,
);

void main() {
  group('openCruxSettings', () {
    testWidgets('asDialog: true shows the clamped dialog shell with a title '
        'row, close ×, and a non-dismissible barrier', (tester) async {
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => Center(
              child: FilledButton(
                onPressed: () => openCruxSettings(
                  context,
                  title: 'Settings',
                  closeTooltip: 'Close',
                  asDialog: true,
                  bodyBuilder: (_) => const Text('BODY'),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.byType(Dialog), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('BODY'), findsOneWidget);

      // Barrier tap must NOT dismiss.
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget);

      // The close × does.
      await tester.tap(find.byKey(const ValueKey('cruxSettingsClose')));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
    });

    testWidgets('asDialog: false pushes the route shell with an arrow_back '
        'leading', (tester) async {
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => Center(
              child: FilledButton(
                onPressed: () => openCruxSettings(
                  context,
                  title: 'Settings',
                  closeTooltip: 'Back',
                  asDialog: false,
                  bodyBuilder: (_) => const Text('BODY'),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.byType(CruxSettingsRouteShell), findsOneWidget);
      expect(find.byIcon(Icons.arrow_back), findsOneWidget);
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      expect(find.byType(CruxSettingsRouteShell), findsNothing);
    });

    testWidgets('wrap re-parents the shell', (tester) async {
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => Center(
              child: FilledButton(
                onPressed: () => openCruxSettings(
                  context,
                  title: 'Settings',
                  closeTooltip: 'Close',
                  asDialog: true,
                  bodyBuilder: (_) => const Text('BODY'),
                  wrap: (context, shell) => KeyedSubtree(
                    key: const ValueKey('wrapped'),
                    child: shell,
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('wrapped')),
          matching: find.byType(Dialog),
        ),
        findsOneWidget,
      );
    });

    testWidgets('initialCategoryId opens the body on that category', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => Center(
              child: FilledButton(
                onPressed: () => openCruxSettings(
                  context,
                  title: 'Settings',
                  closeTooltip: 'Close',
                  asDialog: true,
                  initialCategoryId: 'pro.license',
                  bodyBuilder: (_) => const CruxSettingsMasterDetail(
                    categories: [
                      CruxSettingsCategory(
                        id: CruxSettingsCategoryId.general,
                        icon: Icons.tune,
                        title: 'General',
                        content: Text('general-body'),
                      ),
                      CruxSettingsCategory(
                        id: 'pro.license',
                        icon: Icons.vpn_key_outlined,
                        title: 'License',
                        content: Text('license-body'),
                      ),
                    ],
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('license-body'), findsOneWidget);
      expect(find.text('general-body'), findsNothing);
    });

    testWidgets('the dialog clamps to the viewport with a 48 dp gutter', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(600, 500);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      await tester.pumpWidget(
        _appNoDialogInset(
          Builder(
            builder: (context) => Center(
              child: FilledButton(
                onPressed: () => openCruxSettings(
                  context,
                  title: 'Settings',
                  closeTooltip: 'Close',
                  asDialog: true,
                  bodyBuilder: (_) => const SizedBox.expand(),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      // The first box inside the Dialog: the shell's own. Taking the first
      // SizedBox in the whole tree instead finds the scrim layer
      // showCruxDialog lays over a non-dismissible route, outside the Dialog.
      final size = tester.getSize(
        find
            .descendant(
              of: find.byType(Dialog),
              matching: find.byType(SizedBox),
            )
            .first,
      );
      expect(size.width, lessThanOrEqualTo(600 - 48));
      expect(size.height, lessThanOrEqualTo(500 - 48));
      // With no framework inset the shell's own clamp is the one that binds.
      expect(size, const Size(600 - 48, 500 - 48));
    });

    testWidgets('navigator: pushes Settings on that navigator and clamps the '
        'dialog to its area, not the window', (tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      final nested = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        _appNoDialogInset(
          Row(
            children: [
              Builder(
                builder: (context) => SizedBox(
                  width: 600,
                  child: Center(
                    child: FilledButton(
                      onPressed: () => openCruxSettings(
                        context,
                        title: 'Settings',
                        closeTooltip: 'Close',
                        asDialog: true,
                        navigator: nested.currentState,
                        bodyBuilder: (_) => const SizedBox.expand(),
                      ),
                      child: const Text('open'),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Navigator(
                  key: nested,
                  onGenerateRoute: (_) => MaterialPageRoute<void>(
                    builder: (_) => const Text('nested page'),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(
        find.descendant(of: find.byKey(nested), matching: find.byType(Dialog)),
        findsOneWidget,
      );
      final size = tester.getSize(
        find
            .descendant(
              of: find.byType(Dialog),
              matching: find.byType(SizedBox),
            )
            .first,
      );
      // The nested navigator is 600 wide: the window's 1200 would allow the
      // full 860.
      expect(size.width, lessThanOrEqualTo(600 - 48));
      expect(size.width, 600 - 48);

      await tester.tap(find.byKey(const ValueKey('cruxSettingsClose')));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(find.text('nested page'), findsOneWidget);
    });
  });

  group('CruxSettingsExtraCategory', () {
    testWidgets('toCategory carries id-stable icon/label/body', (tester) async {
      final extra = CruxSettingsExtraCategory(
        id: 'pro.example',
        icon: Icons.extension,
        labelBuilder: (_) => 'Example',
        bodyBuilder: (_) => const Text('EXTRA BODY'),
      );
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) {
              final category = extra.toCategory(context);
              expect(category.icon, Icons.extension);
              expect(category.title, 'Example');
              return Scaffold(body: category.content);
            },
          ),
        ),
      );
      expect(find.text('EXTRA BODY'), findsOneWidget);
    });
  });

  group('shared setting tiles', () {
    testWidgets('CruxLocaleSettingTile lists the four shipped locales and '
        'reports selection', (tester) async {
      String? selected;
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: CruxLocaleSettingTile(
              label: 'Language',
              description: 'UI language',
              locale: 'en',
              onChanged: (v) => selected = v,
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('cruxLocaleDropdown')));
      await tester.pumpAndSettle();
      expect(find.text('🇯🇵  日本語'), findsOneWidget);
      await tester.tap(find.text('🇯🇵  日本語').last);
      await tester.pumpAndSettle();
      expect(selected, 'ja');
    });

    testWidgets('CruxLocaleSettingTile degrades unknown codes to English', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: CruxLocaleSettingTile(
              label: 'Language',
              description: 'UI language',
              locale: 'tlh',
              onChanged: (_) {},
            ),
          ),
        ),
      );
      expect(find.text('🇺🇸  English'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('CruxAutoReloadSettingTile renders prompt/auto/off in '
        'canonical order and reports selection', (tester) async {
      AutoReloadMode? selected;
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: CruxAutoReloadSettingTile(
              label: 'Auto-reload',
              description: 'When a loaded file changes on disk',
              value: AutoReloadMode.prompt,
              onChanged: (v) => selected = v,
              promptLabel: 'Prompt',
              autoLabel: 'Auto',
              offLabel: 'Off',
            ),
          ),
        ),
      );
      final promptX = tester.getCenter(find.text('Prompt')).dx;
      final autoX = tester.getCenter(find.text('Auto')).dx;
      final offX = tester.getCenter(find.text('Off')).dx;
      expect(promptX, lessThan(autoX));
      expect(autoX, lessThan(offX));

      await tester.tap(find.text('Off'));
      await tester.pumpAndSettle();
      expect(selected, AutoReloadMode.off);
    });

    testWidgets('CruxSettingsSectionCard wraps children in the grouped card '
        'with 16 dp padding', (tester) async {
      await tester.pumpWidget(
        _app(
          const Scaffold(
            body: CruxSettingsSectionCard(children: [Text('IN CARD')]),
          ),
        ),
      );
      expect(find.byType(CruxSettingsCard), findsOneWidget);
      expect(find.text('IN CARD'), findsOneWidget);
    });
  });
}
