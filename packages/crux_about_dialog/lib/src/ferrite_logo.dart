// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

/// Asset key of the Ferrite Engineering square logo that the About dialog's
/// branding banner shows.
///
/// The PNG ships inside this package (declared under `flutter: assets:` in its
/// pubspec), so every app that depends on `crux_about_dialog` bundles it under
/// this `packages/crux_about_dialog/` key, whether it is an open core or an
/// overlay build that depends on one. Hosts pass this constant as
/// `ApplicationBranding.squareLogoAssetPath`; an unqualified
/// `assets/branding/...` path only resolves when the running app itself
/// declares the file, which an overlay build does not.
const String kCruxFerriteSquareLogoAsset =
    'packages/crux_about_dialog/assets/branding/'
    'ferrite_engineering_logo_square.png';
