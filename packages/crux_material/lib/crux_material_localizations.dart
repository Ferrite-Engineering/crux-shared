// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

/// The SDK's Material and Cupertino localization delegates, without their
/// deprecation.
///
/// Flutter 3.50 deprecates `GlobalMaterialLocalizations` and
/// `GlobalCupertinoLocalizations` (and every generated per-locale class under
/// them) in favour of the copies in `package:material_ui` and
/// `package:cupertino_ui`. Those copies produce the forks' own
/// `MaterialLocalizations` type, which the in-SDK widgets that
/// `package:crux_material/crux_material.dart` keeps cannot read. So the suite
/// keeps the SDK delegates, and names them here once:
///
/// ```dart
/// import 'package:crux_material/crux_material_localizations.dart';
///
/// localizationsDelegates: const [
///   AppLocalizations.delegate,
///   cruxMaterialLocalizationsDelegate,   // was GlobalMaterialLocalizations.delegate
///   cruxCupertinoLocalizationsDelegate,  // was GlobalCupertinoLocalizations.delegate
///   GlobalWidgetsLocalizations.delegate, // not deprecated; re-exported here
/// ],
/// ```
///
/// `flutter gen-l10n` still writes `GlobalMaterialLocalizations.delegate` into
/// the generated `AppLocalizations.localizationsDelegates`; a product silences
/// that one generated file with `header:` in its `l10n.yaml` rather than
/// editing generated code.
library;

// The deprecated libraries are imported for their types only.
// ignore: deprecated_member_use, migrate_design_widgets
import 'package:flutter/cupertino.dart' show CupertinoLocalizations;
// The in-SDK type the delegates below produce; see crux_material.dart.
// ignore: deprecated_member_use, migrate_design_widgets
import 'package:flutter/material.dart' show MaterialLocalizations;
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

export 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;

/// The SDK's Material localizations delegate:
/// `GlobalMaterialLocalizations.delegate`, for the in-SDK widgets
/// `crux_material` re-exports.
const LocalizationsDelegate<MaterialLocalizations>
cruxMaterialLocalizationsDelegate =
    // The SDK's own delegate, kept on purpose; see the library doc.
    // ignore: deprecated_member_use
    GlobalMaterialLocalizations.delegate;

/// The SDK's Cupertino localizations delegate:
/// `GlobalCupertinoLocalizations.delegate`. Material widgets read
/// `CupertinoLocalizations` too (the text-selection toolbar on iOS), so an app
/// lists it beside [cruxMaterialLocalizationsDelegate].
const LocalizationsDelegate<CupertinoLocalizations>
cruxCupertinoLocalizationsDelegate =
    // The SDK's own delegate, kept on purpose; see the library doc.
    // ignore: deprecated_member_use
    GlobalCupertinoLocalizations.delegate;

/// The three SDK delegates in the order `flutter gen-l10n` lists them after an
/// app's own: Material, Cupertino, Widgets.
const List<LocalizationsDelegate<Object?>> cruxSdkLocalizationsDelegates =
    <LocalizationsDelegate<Object?>>[
      cruxMaterialLocalizationsDelegate,
      cruxCupertinoLocalizationsDelegate,
      GlobalWidgetsLocalizations.delegate,
    ];
