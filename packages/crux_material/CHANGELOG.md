# Changelog

## Unreleased

- Initial release (0.1.0) for the Flutter 3.50 upgrade.
- `crux_material.dart`: re-exports `package:flutter/material.dart`, whose
  library Flutter 3.50 deprecates, behind the one sanctioned ignore.
- `crux_material_localizations.dart`: `cruxMaterialLocalizationsDelegate`,
  `cruxCupertinoLocalizationsDelegate` and `cruxSdkLocalizationsDelegates`
  (the SDK's own delegates, whose classes 3.50 deprecates), and a re-export of
  `GlobalWidgetsLocalizations`.
