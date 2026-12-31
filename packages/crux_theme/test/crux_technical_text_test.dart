// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:crux_material/crux_material.dart';
import 'package:crux_theme/crux_theme.dart';
import 'package:crux_theme/src/crux_desktop_theme.dart' show cruxDesktopTheme;
import 'package:crux_theme/src/crux_technical_text.dart'
    show debugResetCruxBundledFontLicenses, kCruxMonoFontLicenseAsset;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const String _dir = 'assets/fonts/jetbrains_mono';
const List<String> _faces = <String>[
  '$_dir/JetBrainsMonoNL-Regular.ttf',
  '$_dir/JetBrainsMonoNL-Bold.ttf',
];

/// Answers the license asset from the package's own file.
class _DiskBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    expect(key, kCruxMonoFontLicenseAsset);
    final bytes = File('$_dir/OFL.txt').readAsBytesSync();
    return ByteData.sublistView(Uint8List.fromList(bytes));
  }
}

void main() {
  group('the bundled font', () {
    test('the pubspec declares the family the constant names', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      expect(pubspec, contains('- family: JetBrainsMono\n'));
      for (final face in _faces) {
        expect(pubspec, contains('- asset: $face'));
      }
      expect(pubspec, contains('- $_dir/OFL.txt'));
      // Flutter names a package's font packages/<package>/<family>.
      expect(kCruxMonoFontFamily, 'packages/crux_theme/JetBrainsMono');
      expect(
        kCruxMonoFontLicenseAsset,
        'packages/crux_theme/$_dir/OFL.txt',
      );
    });

    test('the faces are TrueType files and the license is OFL 1.1', () {
      for (final face in _faces) {
        final bytes = File(face).readAsBytesSync();
        // The sfnt version of a TrueType-outline font: 0x00010000.
        expect(bytes.sublist(0, 4), <int>[0, 1, 0, 0], reason: face);
        expect(bytes.length, greaterThan(100000), reason: face);
      }
      final license = File('$_dir/OFL.txt').readAsStringSync();
      expect(
        license,
        startsWith(
          'Copyright 2020 The JetBrains Mono Project Authors '
          '(https://github.com/JetBrains/JetBrainsMono)',
        ),
      );
      expect(license, contains('SIL OPEN FONT LICENSE Version 1.1'));
    });

    test('it loads and draws every character the same width', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final loader = FontLoader(kCruxMonoFontFamily);
      for (final face in _faces) {
        final bytes = File(face).readAsBytesSync();
        loader.addFont(Future.syncValue(ByteData.sublistView(bytes)));
      }
      await loader.load();

      double width(String text, {FontWeight? weight}) {
        final painter = TextPainter(
          text: TextSpan(
            text: text,
            style: kCruxTechnicalValueStyle.copyWith(
              fontSize: 20,
              fontWeight: weight,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final w = painter.width;
        painter.dispose();
        return w;
      }

      // A monospace face: a narrow and a wide glyph take the same advance,
      // and so do the operators a ligature would have joined.
      final narrow = width('iiiiiiii');
      // JetBrains Mono advances 600 units of its 1000-unit em, so eight
      // characters at 20 px are 96 px. The test font (Ahem) would draw a
      // full em, 160 px: a family that failed to load is caught here.
      expect(narrow, closeTo(96, 0.5));
      expect(width('MMMMMMMM'), narrow);
      expect(width('!=->=<=='), narrow);
      expect(width('MMMMMMMM', weight: FontWeight.bold), narrow);
    });
  });

  group('the technical-value style', () {
    test('is the family and its fallbacks, nothing else', () {
      expect(kCruxTechnicalValueStyle.fontFamily, kCruxMonoFontFamily);
      expect(
        kCruxTechnicalValueStyle.fontFamilyFallback,
        kCruxMonoFontFamilyFallback,
      );
      expect(kCruxTechnicalValueStyle.fontSize, isNull);
      expect(kCruxTechnicalValueStyle.fontWeight, isNull);
      expect(kCruxTechnicalValueStyle.color, isNull);
      expect(kCruxMonoFontFamilyFallback.last, 'monospace');
    });

    testWidgets('at the body size of the desktop theme', (tester) async {
      late TextStyle plain;
      late TextStyle custom;
      await tester.pumpWidget(
        MaterialApp(
          theme: cruxDesktopTheme(
            ColorScheme.fromSeed(seedColor: const Color(0xFF3366CC)),
            highContrast: false,
          ),
          home: Builder(
            builder: (context) {
              plain = cruxTechnicalValueTextStyle(context);
              custom = cruxTechnicalValueTextStyle(
                context,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF112233),
              );
              return const SizedBox();
            },
          ),
        ),
      );
      expect(plain.fontFamily, kCruxMonoFontFamily);
      expect(plain.fontFamilyFallback, kCruxMonoFontFamilyFallback);
      expect(plain.fontSize, 13);
      expect(custom.fontFamily, kCruxMonoFontFamily);
      expect(custom.fontSize, 12);
      expect(custom.fontWeight, FontWeight.w700);
      expect(custom.color, const Color(0xFF112233));
    });
  });

  group('one face for technical values across crux-shared', () {
    // The packages live beside this one; the test runs from its root.
    final packages = Directory('..');
    const fallbackFile = 'crux_theme/lib/src/crux_technical_text.dart';
    final literal = RegExp(
      '''['"](monospace|JetBrainsMono|JetBrains Mono)['"]''',
    );

    List<String> offenders() {
      final found = <String>[];
      for (final pkg in packages.listSync().whereType<Directory>()) {
        final lib = Directory('${pkg.path}/lib');
        if (!lib.existsSync()) continue;
        for (final file in lib.listSync(recursive: true).whereType<File>()) {
          if (!file.path.endsWith('.dart')) continue;
          final rel = file.path
              .replaceAll(r'\', '/')
              .replaceFirst(RegExp('^../'), '');
          final lines = file.readAsLinesSync();
          for (var i = 0; i < lines.length; i++) {
            final line = lines[i];
            if (line.trimLeft().startsWith('//')) continue;
            if (!literal.hasMatch(line)) continue;
            found.add('$rel:${i + 1}: ${line.trim()}');
          }
        }
      }
      return found;
    }

    test('no lib/ names a monospace face by hand; the fallback list is the '
        'one place', () {
      final found = offenders();
      final outside = found
          .where((line) => !line.startsWith('$fallbackFile:'))
          .toList();
      expect(
        outside,
        isEmpty,
        reason:
            'use kCruxTechnicalValueStyle (or kCruxMonoFontFamily) from '
            'crux_theme instead:\n${outside.join('\n')}',
      );
      // The scan reads what it should: the fallback list is found.
      expect(
        found.where((line) => line.startsWith('$fallbackFile:')),
        isNotEmpty,
      );
    });
  });

  group('the license page', () {
    setUp(() {
      LicenseRegistry.reset();
      debugResetCruxBundledFontLicenses();
    });
    tearDown(() {
      LicenseRegistry.reset();
      debugResetCruxBundledFontLicenses();
    });

    test('carries the OFL once, however often it is registered', () async {
      final bundle = _DiskBundle();
      cruxRegisterBundledFontLicenses(bundle: bundle);
      cruxRegisterBundledFontLicenses(bundle: bundle);
      final entries = await LicenseRegistry.licenses.toList();
      final mono = entries
          .where((e) => e.packages.contains('JetBrains Mono'))
          .toList();
      expect(mono, hasLength(1));
      final text = mono.single.paragraphs.map((p) => p.text).join('\n');
      expect(text, contains('SIL OPEN FONT LICENSE Version 1.1'));
      expect(text, contains('The JetBrains Mono Project Authors'));
    });
  });
}
