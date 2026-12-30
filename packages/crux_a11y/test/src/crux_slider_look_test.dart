// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

// The Crux Desktop slider spec, written out from the ColorScheme roles: the
// focus ring (`primary`, 1.5 px or 2.5 px in high contrast, 2 px outside the
// 6 px thumb) on keyboard focus; `onSurface` at 12 % while dragged and 6 %
// while hovered, drawn as a disc; nothing otherwise and nothing when
// disabled.

import 'package:crux_a11y/crux_a11y.dart';
import 'package:crux_a11y/crux_a11y_testing.dart';
import 'package:crux_material/crux_material.dart';
import 'package:flutter/semantics.dart' show SemanticsFlag;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const Color _clear = Color(0x00000000);

ThemeData _desktop(Brightness brightness) => ThemeData(
  colorScheme: ColorScheme.fromSeed(
    seedColor: const Color(0xFF5C6BC0),
    brightness: brightness,
  ),
  sliderTheme: const SliderThemeData(overlayShape: CruxSliderOverlayShape()),
);

class _Slider extends StatefulWidget {
  const _Slider({this.enabled = true});
  final bool enabled;
  @override
  State<_Slider> createState() => _SliderState();
}

class _SliderState extends State<_Slider> {
  double v = 4;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 240,
    child: CruxSlider(
      value: v,
      max: 10,
      divisions: 10,
      onChanged: widget.enabled ? (x) => setState(() => v = x) : null,
    ),
  );
}

Widget _app(ThemeData theme, {bool enabled = true}) => MaterialApp(
  theme: theme,
  home: Scaffold(
    body: Center(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          TextButton(onPressed: () {}, child: const Text('Before')),
          _Slider(enabled: enabled),
        ],
      ),
    ),
  ),
);

Slider _slider(WidgetTester tester) =>
    tester.widget<Slider>(find.byType(Slider));

Color? _overlayFor(WidgetTester tester, Set<WidgetState> states) =>
    _slider(tester).overlayColor?.resolve(states);

Future<void> _tabToSlider(WidgetTester tester) async {
  await tester.sendKeyEvent(LogicalKeyboardKey.tab);
  await tester.sendKeyEvent(LogicalKeyboardKey.tab);
  await tester.pumpAndSettle();
}

void main() {
  SemanticsOrphanTestBinding.ensureInitialized();

  group('cruxSliderOverlayColor', () {
    final s = ColorScheme.fromSeed(seedColor: const Color(0xFF5C6BC0));
    final cases = <(Set<WidgetState>, Color)>[
      (<WidgetState>{}, _clear),
      (<WidgetState>{WidgetState.hovered}, s.onSurface.withValues(alpha: 0.06)),
      (<WidgetState>{WidgetState.dragged}, s.onSurface.withValues(alpha: 0.12)),
      (<WidgetState>{WidgetState.focused}, s.primary),
      (<WidgetState>{WidgetState.focused, WidgetState.hovered}, s.primary),
      (
        <WidgetState>{WidgetState.focused, WidgetState.dragged},
        s.onSurface.withValues(alpha: 0.12),
      ),
      (<WidgetState>{WidgetState.disabled, WidgetState.focused}, _clear),
      (<WidgetState>{WidgetState.disabled, WidgetState.hovered}, _clear),
    ];
    for (final (states, want) in cases) {
      test(states.isEmpty ? 'rest' : states.map((e) => e.name).join(' + '), () {
        expect(cruxSliderOverlayColor(s, states), want);
      });
    }
  });

  group('CruxSliderOverlayShape', () {
    test('equal by value, so a rebuilt slider theme is unchanged', () {
      // A runtime ring width, as the theme and the slider build it.
      final ringWidth = <double>[1.5].single;
      final a = CruxSliderOverlayShape(ringWidth: ringWidth);
      final b = CruxSliderOverlayShape(ringWidth: ringWidth);
      expect(identical(a, b), isFalse);
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(
        SliderThemeData(overlayShape: a),
        SliderThemeData(overlayShape: b),
      );
      expect(a, isNot(const CruxSliderOverlayShape(ringWidth: 2.5)));
      expect(a, isNot(const CruxSliderOverlayShape(thumbRadius: 8)));
      expect(a, isNot(const CruxSliderOverlayShape(height: 30)));
    });
  });

  group('under the desktop theme', () {
    for (final brightness in Brightness.values) {
      testWidgets('${brightness.name}: Tab draws the ring; a click neither '
          'focuses nor draws it', (tester) async {
        await tester.pumpWidget(_app(_desktop(brightness)));
        final s = Theme.of(tester.element(find.byType(Slider))).colorScheme;
        expect(_overlayFor(tester, {WidgetState.focused}), s.primary);
        expect(
          tester.renderObject(find.byType(Slider)),
          isNot(paints..circle(style: PaintingStyle.stroke)),
        );

        await tester.tap(find.byType(Slider));
        await tester.pumpAndSettle();
        expect(
          tester.renderObject(find.byType(Slider)),
          isNot(paints..circle(style: PaintingStyle.stroke)),
          reason: 'a click draws no ring',
        );

        await _tabToSlider(tester);
        expect(
          tester.renderObject(find.byType(Slider)),
          paints..circle(
            radius: 6 + 2 + 0.75,
            style: PaintingStyle.stroke,
            strokeWidth: 1.5,
            color: s.primary,
          ),
        );
      });
    }

    testWidgets('high contrast: a 2.5 px ring', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(highContrast: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pumpWidget(_app(_desktop(Brightness.light)));
      final shape =
          SliderTheme.of(tester.element(find.byType(Slider))).overlayShape!
              as CruxSliderOverlayShape;
      expect(shape.ringWidth, 2.5);
      await _tabToSlider(tester);
      expect(
        tester.renderObject(find.byType(Slider)),
        paints..circle(
          radius: 6 + 2 + 1.25,
          style: PaintingStyle.stroke,
          strokeWidth: 2.5,
        ),
      );
    });

    testWidgets('a drag draws the 12 % disc, never the ring', (tester) async {
      await tester.pumpWidget(_app(_desktop(Brightness.dark)));
      final s = Theme.of(tester.element(find.byType(Slider))).colorScheme;
      final g = await tester.startGesture(
        tester.getCenter(find.byType(Slider)),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await g.moveBy(const Offset(30, 0));
      await tester.pumpAndSettle();
      final slider = tester.renderObject(find.byType(Slider));
      expect(
        slider,
        paints
          ..circle(radius: 6 + 4, color: s.onSurface.withValues(alpha: 0.12)),
      );
      expect(slider, isNot(paints..circle(style: PaintingStyle.stroke)));
      await g.up();
      await tester.pumpAndSettle();
    });

    testWidgets('24 px tall: the overlay box', (tester) async {
      await tester.pumpWidget(_app(_desktop(Brightness.dark)));
      final box = tester.renderObject<RenderBox>(find.byType(Slider));
      expect(box.getMinIntrinsicHeight(240), 24);
    });

    testWidgets('a disabled slider resolves no overlay', (tester) async {
      await tester.pumpWidget(_app(_desktop(Brightness.dark), enabled: false));
      expect(
        _overlayFor(tester, {WidgetState.disabled, WidgetState.focused}),
        _clear,
      );
    });

    testWidgets('in a dialog it orphans nothing and stays one slider node', (
      tester,
    ) async {
      SemanticsOrphanGuard.instance.reset();
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          theme: _desktop(Brightness.dark),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => const AlertDialog(content: _Slider()),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      final g = await tester.startGesture(
        tester.getCenter(find.byType(Slider)),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await g.moveBy(const Offset(40, 0));
      await tester.pump(const Duration(milliseconds: 300));
      await g.up();
      await tester.pumpAndSettle();
      expect(find.semantics.byFlag(SemanticsFlag.isSlider), findsOneWidget);
      handle.dispose();
      SemanticsOrphanGuard.instance.check(context: 'desktop CruxSlider');
    });
  });

  group('under a phone or tablet theme', () {
    testWidgets('the stock slider: no overlay colour of its own and no '
        'theme of its own', (tester) async {
      await tester.pumpWidget(_app(ThemeData()));
      expect(_slider(tester).overlayColor, isNull);
      expect(
        SliderTheme.of(tester.element(find.byType(Slider))).overlayShape,
        isNot(isA<CruxSliderOverlayShape>()),
      );
    });
  });
}
