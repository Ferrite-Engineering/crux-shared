# Changelog

This file was backfilled during the CS documentation sweep, so the entry below
describes the package's surface as of 0.1.0 rather than reconstructing the
increments that built it. Changes from here on get their own entries.

## Unreleased

- The About box's close and back buttons are `CruxIconButton`s and its action buttons are `CruxButton`s, drawn by the suite rather than Material's `IconButton` and `OutlinedButton.icon`.

- **Fix: the Ferrite logo ships with the dialog** (crux-shared#102). The
  square logo PNG is now an asset of this package, keyed
  `kCruxFerriteSquareLogoAsset`
  (`packages/crux_about_dialog/assets/branding/ferrite_engineering_logo_square.png`).
  Hosts pass that constant as `ApplicationBranding.squareLogoAssetPath`, so
  every app that depends on this package, overlay builds included, bundles
  and resolves it. An unqualified path showed an empty box wherever the
  running app did not declare the file itself.

- **Fix: the edition shows once** (crux-shared#88). When the build's
  `editionLabel` names the same edition as the licence badge ("Pro" and PRO,
  "Enterprise" and ENT, EDU), only the badge is drawn. A mismatch, such as an
  Enterprise key in a Pro build, still shows both.

- The desktop About box opens through `showCruxDialog` in a `CruxDialog`
  frame: the title is the dialog's accessible name and the close button is
  in its title row. New dependency on `crux_ide_layout`.

- Removed `CruxAboutStringsEn`. No product used it; every product passes its
  own localized `CruxAboutStrings`.

## 0.1.0

- Initial release. `CruxAboutDialog` — one About dialog for the whole suite,
  presented via `CruxAboutDialog.show` as a modal on desktop and a pushed
  full-screen route on mobile.
- The host supplies branding, build metadata, edition label, localized chrome
  strings (`CruxAboutStrings`, with `CruxAboutStringsEn` as the English
  default), an app icon, optional `AboutAttributionSection`s, and the ordered
  list of `AboutAction` buttons.
- Tier and beta-period state are read from `crux_license` providers, so the
  embedded EDU badge and "Public Beta" chip stay consistent across products
  without each one re-deriving them.
- `AboutSectionHeader` is shared between the dialog body and the attribution
  section but deliberately kept off the public surface.
