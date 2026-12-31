// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_material/crux_material.dart' as crux;
import 'package:crux_material/crux_material_localizations.dart';
// The test compares against the deprecated libraries on purpose.
// ignore: deprecated_member_use, migrate_design_widgets
import 'package:flutter/material.dart' as sdk;
import 'package:flutter_localizations/flutter_localizations.dart' as sdk_l10n;
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('crux_material.dart', () {
    test('re-exports the in-SDK Material types, not a fork of them', () {
      // A ThemeData built from one library has to be accepted by a widget
      // from the other; that only holds when they are the same class.
      expect(crux.ThemeData, same(sdk.ThemeData));
      expect(crux.Theme, same(sdk.Theme));
      expect(crux.MaterialApp, same(sdk.MaterialApp));
      expect(crux.ColorScheme, same(sdk.ColorScheme));
      expect(crux.MaterialLocalizations, same(sdk.MaterialLocalizations));
    });

    testWidgets('a ThemeData from either library reaches the other', (
      tester,
    ) async {
      final theme = sdk.ThemeData(colorScheme: const sdk.ColorScheme.dark());
      late crux.ThemeData seen;
      await tester.pumpWidget(
        crux.MaterialApp(
          theme: theme,
          home: crux.Builder(
            builder: (context) {
              seen = crux.Theme.of(context);
              return const crux.SizedBox();
            },
          ),
        ),
      );
      expect(seen.colorScheme.brightness, crux.Brightness.dark);
    });
  });

  group('crux_material_localizations.dart', () {
    test('names the SDK delegates themselves', () {
      expect(
        cruxMaterialLocalizationsDelegate,
        // Compared against the deprecated SDK class on purpose.
        // ignore: deprecated_member_use
        same(sdk_l10n.GlobalMaterialLocalizations.delegate),
      );
      expect(
        cruxCupertinoLocalizationsDelegate,
        // Compared against the deprecated SDK class on purpose.
        // ignore: deprecated_member_use
        same(sdk_l10n.GlobalCupertinoLocalizations.delegate),
      );
      expect(cruxSdkLocalizationsDelegates, <Object>[
        cruxMaterialLocalizationsDelegate,
        cruxCupertinoLocalizationsDelegate,
        GlobalWidgetsLocalizations.delegate,
      ]);
    });

    testWidgets('in-SDK widgets read the localized strings they load', (
      tester,
    ) async {
      late crux.MaterialLocalizations material;
      await tester.pumpWidget(
        crux.MaterialApp(
          locale: const crux.Locale('de'),
          supportedLocales: const [crux.Locale('en'), crux.Locale('de')],
          localizationsDelegates: cruxSdkLocalizationsDelegates,
          home: crux.Builder(
            builder: (context) {
              material = crux.MaterialLocalizations.of(context);
              return const crux.SizedBox();
            },
          ),
        ),
      );
      expect(material.cancelButtonLabel, 'Abbrechen');
    });
  });
}
