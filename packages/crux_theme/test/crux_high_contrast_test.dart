// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

import 'package:crux_material/crux_material.dart';
import 'package:crux_theme/crux_theme.dart';
import 'package:flutter_test/flutter_test.dart';

// The oracle is WCAG 2.1, not the code under test and not Flutter's own
// luminance helper:
//
// - relative luminance, WCAG 2.1 "relative luminance" definition:
//   L = 0.2126 R + 0.7152 G + 0.0722 B, where each channel C of the sRGB
//   value (0..1) is C / 12.92 when C <= 0.03928, else ((C + 0.055) / 1.055)
//   raised to 2.4;
// - contrast ratio, WCAG 2.1 "contrast ratio" definition:
//   (L1 + 0.05) / (L2 + 0.05), L1 the lighter;
// - thresholds: 7:1 for text (success criterion 1.4.6, Contrast (Enhanced),
//   the level a high-contrast theme is for) and 3:1 for a component boundary
//   (success criterion 1.4.11, Non-text Contrast).
double _channel(double c) =>
    c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

double _luminance(Color c) =>
    0.2126 * _channel(c.r) + 0.7152 * _channel(c.g) + 0.0722 * _channel(c.b);

double _contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

const double _textLevel = 7;
const double _boundaryLevel = 3;

/// The four products' brand seeds, as each product's colour file states
/// them (WaveCrux `WavecruxColors.signalGreen`, NetCrux
/// `NetcruxColors.brandSeed`, LintCrux `LintcruxColors.brandSeed`, SimCrux
/// `SimcruxColors.brandSeed`), plus the preset preview's test seed.
const Map<String, Color> _seeds = {
  'WaveCrux': Color(0xFF4CAF50),
  'NetCrux': Color(0xFFD4A017),
  'LintCrux': Color(0xFF4DA3FF),
  'SimCrux': Color(0xFF5C6BC0),
  'preview': Color(0xFF4F5BD5),
};

/// Build one before the shared builder: Material's maximum-contrast scheme
/// alone (LintCrux, SimCrux and the preset preview).
ColorScheme _maxContrastBuild(Color seed, Brightness brightness) =>
    ColorScheme.fromSeed(
      seedColor: seed,
      brightness: brightness,
      contrastLevel: 1,
    );

/// Build two before the shared builder: the standard scheme with opaque
/// borders (NetCrux's `_build`, and WaveCrux's high-contrast branch, which
/// set these values literally).
ColorScheme _explicitBorderBuild(Color seed, Brightness brightness) {
  final dark = brightness == Brightness.dark;
  return ColorScheme.fromSeed(
    seedColor: seed,
    brightness: brightness,
  ).copyWith(
    outline: dark ? const Color(0xFFFFFFFF) : const Color(0xFF000000),
    outlineVariant: dark ? const Color(0xFFCCCCCC) : const Color(0xFF333333),
  );
}

/// The text pairs of a Material 3 scheme: (foreground, background).
Map<String, (Color, Color)> _textPairs(ColorScheme s) => {
  'onPrimary/primary': (s.onPrimary, s.primary),
  'onPrimaryContainer/primaryContainer': (
    s.onPrimaryContainer,
    s.primaryContainer,
  ),
  'onSecondary/secondary': (s.onSecondary, s.secondary),
  'onSecondaryContainer/secondaryContainer': (
    s.onSecondaryContainer,
    s.secondaryContainer,
  ),
  'onSecondaryFixed/secondaryFixedDim': (
    s.onSecondaryFixed,
    s.secondaryFixedDim,
  ),
  'onTertiary/tertiary': (s.onTertiary, s.tertiary),
  'onTertiaryContainer/tertiaryContainer': (
    s.onTertiaryContainer,
    s.tertiaryContainer,
  ),
  'onError/error': (s.onError, s.error),
  'onErrorContainer/errorContainer': (s.onErrorContainer, s.errorContainer),
  'onSurface/surface': (s.onSurface, s.surface),
  'onSurfaceVariant/surface': (s.onSurfaceVariant, s.surface),
  'onSurface/surfaceContainerLowest': (s.onSurface, s.surfaceContainerLowest),
  'onSurface/surfaceContainerLow': (s.onSurface, s.surfaceContainerLow),
  'onSurface/surfaceContainer': (s.onSurface, s.surfaceContainer),
  'onSurface/surfaceContainerHigh': (s.onSurface, s.surfaceContainerHigh),
  'onSurface/surfaceContainerHighest': (
    s.onSurface,
    s.surfaceContainerHighest,
  ),
  'onSurfaceVariant/surfaceContainerHighest': (
    s.onSurfaceVariant,
    s.surfaceContainerHighest,
  ),
  'onInverseSurface/inverseSurface': (s.onInverseSurface, s.inverseSurface),
  'primary/surface': (s.primary, s.surface),
  'error/surface': (s.error, s.surface),
};

void main() {
  group('cruxHighContrastColorScheme', () {
    for (final MapEntry(key: product, value: seed) in _seeds.entries) {
      for (final brightness in Brightness.values) {
        final label = '$product ${brightness.name}';
        final scheme = cruxHighContrastColorScheme(
          seedColor: seed,
          brightness: brightness,
        );
        final before = [
          _maxContrastBuild(seed, brightness),
          _explicitBorderBuild(seed, brightness),
        ];

        test('$label: onSurface on surface is at least 7:1 and at least '
            'both earlier builds', () {
          final ratio = _contrast(scheme.onSurface, scheme.surface);
          expect(ratio, greaterThanOrEqualTo(_textLevel));
          for (final old in before) {
            expect(
              ratio,
              greaterThanOrEqualTo(_contrast(old.onSurface, old.surface)),
            );
          }
        });

        test('$label: primary and onPrimary are at least 7:1 and at least '
            'both earlier builds', () {
          final ratio = _contrast(scheme.primary, scheme.onPrimary);
          expect(ratio, greaterThanOrEqualTo(_textLevel));
          for (final old in before) {
            expect(
              ratio,
              greaterThanOrEqualTo(_contrast(old.primary, old.onPrimary)),
            );
          }
        });

        test('$label: outline on surface is at least 3:1 and at least both '
            'earlier builds', () {
          final ratio = _contrast(scheme.outline, scheme.surface);
          expect(ratio, greaterThanOrEqualTo(_boundaryLevel));
          for (final old in before) {
            expect(
              ratio,
              greaterThanOrEqualTo(_contrast(old.outline, old.surface)),
            );
          }
        });

        test('$label: outlineVariant on surface is at least 3:1 and at least '
            'both earlier builds', () {
          final ratio = _contrast(scheme.outlineVariant, scheme.surface);
          expect(ratio, greaterThanOrEqualTo(_boundaryLevel));
          for (final old in before) {
            expect(
              ratio,
              greaterThanOrEqualTo(_contrast(old.outlineVariant, old.surface)),
            );
          }
        });

        test('$label: outline holds 3:1 on the highest surface container, '
            'where headers and selected tabs sit', () {
          expect(
            _contrast(scheme.outline, scheme.surfaceContainerHighest),
            greaterThanOrEqualTo(_boundaryLevel),
          );
        });

        // The shared controls' selection (CruxControlStyle): the secondary
        // container under onSecondaryContainer in dark, the dim secondary
        // fixed tone under onSecondaryFixed in light. Both builds are
        // compared in both brightnesses, since a product may draw either.
        for (final (pair, select)
            in <(String, (Color, Color) Function(ColorScheme))>[
              (
                'onSecondaryContainer/secondaryContainer',
                (s) => (s.onSecondaryContainer, s.secondaryContainer),
              ),
              (
                'onSecondaryFixed/secondaryFixedDim',
                (s) => (s.onSecondaryFixed, s.secondaryFixedDim),
              ),
            ]) {
          test('$label: the selection pair $pair is at least 7:1 and at '
              'least both earlier builds', () {
            final (fg, bg) = select(scheme);
            final ratio = _contrast(fg, bg);
            expect(ratio, greaterThanOrEqualTo(_textLevel));
            for (final old in before) {
              final (ofg, obg) = select(old);
              expect(ratio, greaterThanOrEqualTo(_contrast(ofg, obg)));
            }
          });
        }

        test('$label: every matched text pair listed is at least 7:1', () {
          final failures = <String>[
            for (final MapEntry(key: pair, value: (fg, bg)) in _textPairs(
              scheme,
            ).entries)
              if (_contrast(fg, bg) < _textLevel)
                '$pair ${_contrast(fg, bg).toStringAsFixed(2)}:1',
          ];
          expect(failures, isEmpty);
        });

        test('$label: keeps the brand: the seed scheme, not a fixed '
            'palette', () {
          final other = cruxHighContrastColorScheme(
            seedColor: const Color(0xFFE53935),
            brightness: brightness,
          );
          expect(scheme.primary, isNot(other.primary));
          expect(scheme.brightness, brightness);
        });
      }
    }
  });
}
