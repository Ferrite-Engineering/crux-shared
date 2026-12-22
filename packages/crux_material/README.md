# crux_material

The suite's one import of Flutter's in-SDK Material library.

Flutter 3.50 deprecates the `package:flutter/material.dart` library, and the
SDK's `GlobalMaterialLocalizations` / `GlobalCupertinoLocalizations`, in favour
of `package:material_ui` and `package:cupertino_ui`. Every import of the
deprecated library is a `deprecated_member_use` info, fatal under the suite's
`--fatal-infos` analyze.

`material_ui` is a fork that has already diverged: its `ThemeData`, `Theme`,
`MaterialApp` and route types are different classes from the SDK's, so it
cannot be adopted file by file, and adopting it changes pixels. This package
keeps the in-SDK widgets (a 3.50 build renders as a 3.47 build did) and keeps
the deprecation in one place.

## Use

| Instead of | Import |
|---|---|
| `package:flutter/material.dart` | `package:crux_material/crux_material.dart` |
| `GlobalMaterialLocalizations.delegate` | `cruxMaterialLocalizationsDelegate` from `package:crux_material/crux_material_localizations.dart` |
| `GlobalCupertinoLocalizations.delegate` | `cruxCupertinoLocalizationsDelegate` (same library) |
| the three SDK delegates | `cruxSdkLocalizationsDelegates` (same library) |

`show` / `hide` combinators carry over unchanged. Only the library-level
deprecation is absorbed: a symbol deprecated in its own right still reports
where it is used.

The generated `AppLocalizations.localizationsDelegates` still names
`GlobalMaterialLocalizations.delegate`; silence that one generated file with
`header: "// ignore_for_file: deprecated_member_use"` in `l10n.yaml`.

## Moving to material_ui

Change the export in `lib/crux_material.dart` (and the delegates in
`lib/crux_material_localizations.dart`) to the fork's, fix what the fork
renamed, and re-take the goldens: one deliberate commit instead of one per file
in nine repositories.
