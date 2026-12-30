// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

// Expected colours and metrics come from the Crux Desktop spec's text-field
// row and shared rules, written out here from the ColorScheme roles: the
// fill is the neutral face (`surfaceContainerHighest` dark,
// `surfaceContainerLowest` light) under a 1 px `outlineVariant` border that
// lifts to `outline` on hover (one step up each in high contrast); focus is a
// `primary` border plus the shared ring (1.5 px, 2.5 px in high contrast, 2 px
// outside); the caret is 1.5 px `primary` and the selection `primary` at
// 30 %; h 28, text padding 8. Error and disabled follow the pop-up button's
// rules (an `error` border; the face and border at half alpha, the text at
// 38 %).

import 'package:crux_a11y/crux_a11y.dart';
import 'package:crux_a11y/crux_a11y_testing.dart';
import 'package:crux_ide_layout/crux_ide_layout.dart';
import 'package:crux_material/crux_material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

ThemeData _theme(Brightness brightness) => ThemeData(
  colorScheme: ColorScheme.fromSeed(
    seedColor: const Color(0xFF5C6BC0),
    brightness: brightness,
  ),
  // A themed field outline, as cruxDesktopTheme sets: the owned field must
  // not draw it a second time inside its own frame.
  inputDecorationTheme: const InputDecorationThemeData(
    filled: true,
    fillColor: Color(0xFFFF00FF),
    constraints: BoxConstraints(minHeight: 28),
    enabledBorder: OutlineInputBorder(),
    focusedBorder: OutlineInputBorder(),
  ),
  extensions: const <ThemeExtension<dynamic>>[CruxDesktopTokens()],
);

Widget _host({
  required Widget child,
  Brightness brightness = Brightness.dark,
  double width = 240,
}) => MaterialApp(
  theme: _theme(brightness),
  home: Scaffold(
    body: Center(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          TextButton(onPressed: () {}, child: const Text('Before')),
          const SizedBox(width: 8),
          SizedBox(width: width, child: child),
          const SizedBox(width: 8),
          TextButton(onPressed: () {}, child: const Text('After')),
        ],
      ),
    ),
  ),
);

Finder get _field => find.byType(CruxTextField);

Finder get _frameFinder =>
    find.descendant(of: _field, matching: find.byType(Container)).first;

Container _frame(WidgetTester tester) => tester.widget<Container>(_frameFinder);

Color _face(WidgetTester tester) =>
    (_frame(tester).decoration! as BoxDecoration).color!;

Color _border(WidgetTester tester) =>
    ((_frame(tester).foregroundDecoration! as BoxDecoration).border! as Border)
        .top
        .color;

CruxFocusRing _ring(WidgetTester tester) => tester.widget<CruxFocusRing>(
  find.descendant(of: _field, matching: find.byType(CruxFocusRing)),
);

EditableText _editable(WidgetTester tester) =>
    tester.widget<EditableText>(find.byType(EditableText));

ColorScheme _scheme(WidgetTester tester) =>
    Theme.of(tester.element(_field)).colorScheme;

enum _State { rest, hover, focused, error, errorFocused, disabled }

Color _half(Color c) => c.withValues(alpha: c.a * 0.5);

/// The spec's face, border, ring (null when none) and text colour.
({Color face, Color border, Color? ring, Color text}) _expected(
  ColorScheme s,
  _State state, {
  required bool highContrast,
}) {
  final dark = s.brightness == Brightness.dark;
  final face = dark ? s.surfaceContainerHighest : s.surfaceContainerLowest;
  final rest = highContrast ? s.outline : s.outlineVariant;
  final lifted = highContrast ? s.onSurface : s.outline;
  return switch (state) {
    _State.rest => (face: face, border: rest, ring: null, text: s.onSurface),
    _State.hover => (face: face, border: lifted, ring: null, text: s.onSurface),
    _State.focused => (
      face: face,
      border: s.primary,
      ring: s.primary,
      text: s.onSurface,
    ),
    _State.error => (
      face: face,
      border: s.error,
      ring: null,
      text: s.onSurface,
    ),
    _State.errorFocused => (
      face: face,
      border: s.error,
      ring: s.error,
      text: s.onSurface,
    ),
    _State.disabled => (
      face: _half(face),
      border: _half(rest),
      ring: null,
      text: s.onSurface.withValues(alpha: 0.38),
    ),
  };
}

void _highContrast(WidgetTester tester) {
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(highContrast: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

Future<void> _tabIn(WidgetTester tester) async {
  await tester.sendKeyEvent(LogicalKeyboardKey.tab);
  await tester.sendKeyEvent(LogicalKeyboardKey.tab);
  await tester.pump();
}

void main() {
  group('looks: every state, brightness and contrast', () {
    for (final brightness in Brightness.values) {
      for (final highContrast in <bool>[false, true]) {
        for (final state in _State.values) {
          final name =
              '${brightness.name}${highContrast ? ', high contrast' : ''}, '
              '${state.name}';
          testWidgets(name, (tester) async {
            if (highContrast) _highContrast(tester);
            final error = state == _State.error || state == _State.errorFocused;
            await tester.pumpWidget(
              _host(
                brightness: brightness,
                child: CruxTextField(
                  placeholder: 'Name',
                  errorText: error ? 'Required' : null,
                  enabled: state != _State.disabled,
                ),
              ),
            );
            TestGesture? mouse;
            switch (state) {
              case _State.hover:
                mouse = await tester.createGesture(
                  kind: PointerDeviceKind.mouse,
                );
                await mouse.addPointer(location: Offset.zero);
                await mouse.moveTo(tester.getCenter(_field));
                await tester.pump();
              case _State.focused:
              case _State.errorFocused:
                await _tabIn(tester);
              case _State.rest:
              case _State.error:
              case _State.disabled:
                break;
            }
            final want = _expected(
              _scheme(tester),
              state,
              highContrast: highContrast,
            );
            expect(_face(tester), want.face, reason: 'face');
            expect(_border(tester), want.border, reason: 'border');
            final ring = _ring(tester);
            expect(ring.focused, want.ring != null, reason: 'ring shown');
            if (want.ring != null) {
              expect(ring.color, want.ring, reason: 'ring colour');
            }
            expect(_editable(tester).style.color, want.text, reason: 'text');
            await mouse?.removePointer();
          });
        }
      }
    }
  });

  group('metrics', () {
    testWidgets('single line: 28 px tall, 24 px dense, text 8 px in', (
      tester,
    ) async {
      await tester.pumpWidget(_host(child: const CruxTextField()));
      expect(tester.getSize(_frameFinder).height, 28);
      final frame = tester.getRect(_frameFinder);
      final text = tester.getRect(find.byType(EditableText));
      expect(text.left - frame.left, 8);
      expect(frame.right - text.right, 8);
      await tester.pumpWidget(_host(child: const CruxTextField(dense: true)));
      expect(tester.getSize(_frameFinder).height, 24);
    });

    testWidgets('a multi-line field grows from 28 px with 6 px above and '
        'below', (tester) async {
      final controller = TextEditingController(text: 'one\ntwo\nthree');
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _host(
          child: CruxTextField(controller: controller, maxLines: 4),
        ),
      );
      final frame = tester.getRect(_frameFinder);
      final text = tester.getRect(find.byType(EditableText));
      expect(frame.height, greaterThan(28));
      expect(text.top - frame.top, 6);
      expect(frame.bottom - text.bottom, 6);
    });

    testWidgets('off a desktop theme: a 40 px frame in a 48 px target', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(width: 200, child: CruxTextField()),
            ),
          ),
        ),
      );
      expect(tester.getSize(_field).height, kMinInteractiveDimension);
      expect(tester.getSize(_frameFinder).height, 40);
    });

    for (final desktop in <bool>[true, false]) {
      testWidgets('at a 3x text scale the frame grows around the text '
          '(${desktop ? 'desktop' : 'touch'})', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 3;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final controller = TextEditingController(text: 'clk_main');
        addTearDown(controller.dispose);
        final field = CruxTextField(controller: controller);
        await tester.pumpWidget(
          desktop
              ? _host(child: field)
              : MaterialApp(
                  home: Scaffold(
                    body: Center(child: SizedBox(width: 240, child: field)),
                  ),
                ),
        );
        final frame = tester.getRect(_frameFinder);
        final text = tester.getRect(find.byType(EditableText));
        expect(frame.height, greaterThan(desktop ? 28 : 40));
        expect(text.top, greaterThanOrEqualTo(frame.top));
        expect(text.bottom, lessThanOrEqualTo(frame.bottom));
      });
    }

    testWidgets('the caret is 1.5 px primary, the selection primary at 30 %', (
      tester,
    ) async {
      await tester.pumpWidget(_host(child: const CruxTextField()));
      // The selection colour is given to the editor while it has focus.
      await tester.tap(find.byType(EditableText));
      await tester.pump();
      final editable = _editable(tester);
      final s = _scheme(tester);
      expect(editable.cursorWidth, 1.5);
      expect(editable.cursorColor, s.primary);
      expect(editable.selectionColor, s.primary.withValues(alpha: 0.3));
    });

    testWidgets("the theme's field outline, fill and height never draw "
        'inside the frame', (tester) async {
      await tester.pumpWidget(_host(child: const CruxTextField()));
      final decorator = tester.widget<InputDecorator>(
        find.byType(InputDecorator),
      );
      final d = decorator.decoration;
      expect(d.isCollapsed, isTrue);
      expect(d.filled, isFalse);
      expect(d.constraints, const BoxConstraints());
      for (final border in <InputBorder?>[
        d.border,
        d.enabledBorder,
        d.focusedBorder,
        d.disabledBorder,
        d.errorBorder,
        d.focusedErrorBorder,
      ]) {
        expect(border, InputBorder.none);
      }
    });

    testWidgets('leading and trailing sit inside the frame', (tester) async {
      await tester.pumpWidget(
        _host(
          child: CruxTextField(
            leading: const Icon(Icons.search),
            trailing: CruxIconButton(
              icon: const Icon(Icons.close),
              tooltip: 'Clear',
              onPressed: () {},
            ),
          ),
        ),
      );
      final frame = tester.getRect(_frameFinder);
      final glyph = tester.getRect(find.byIcon(Icons.search));
      expect(glyph.width, 16);
      expect(frame.contains(glyph.center), isTrue);
      expect(tester.getSize(_frameFinder).height, 28);
      final icon = tester.widget<Icon>(find.byIcon(Icons.search));
      final theme = IconTheme.of(tester.element(find.byIcon(Icons.search)));
      expect(icon.size ?? theme.size, 16);
      expect(theme.color, _scheme(tester).onSurfaceVariant);
    });
  });

  group('the focus ring', () {
    for (final highContrast in <bool>[false, true]) {
      testWidgets('is ${highContrast ? 2.5 : 1.5} px, 2 px outside the frame, '
          'never moves layout${highContrast ? ' (high contrast)' : ''}', (
        tester,
      ) async {
        if (highContrast) _highContrast(tester);
        await tester.pumpWidget(_host(child: const CruxTextField()));
        final before = tester.getRect(_frameFinder);
        final after = tester.getRect(find.text('After'));
        await _tabIn(tester);
        expect(_ring(tester).focused, isTrue);
        expect(tester.getRect(_frameFinder), before);
        expect(tester.getRect(find.text('After')), after);
        final painter =
            tester
                    .widget<CustomPaint>(
                      find
                          .descendant(
                            of: find.descendant(
                              of: _field,
                              matching: find.byType(CruxFocusRing),
                            ),
                            matching: find.byType(CustomPaint),
                          )
                          .first,
                    )
                    .foregroundPainter!
                as CruxFocusRingPainter;
        final width = highContrast ? 2.5 : 1.5;
        expect(painter.width, width);
        expect(painter.inset, isFalse);
        final size = before.size;
        final outer = painter.ringFor(size).outerRect.inflate(width / 2);
        // Outside the frame on every side, and within the room a clipping
        // parent must leave: 4 px (spec §6), 5 px in high contrast, whose
        // 2.5 px stroke reaches 4.5 px out.
        expect(outer, (Offset.zero & size).inflate(2 + width));
        expect(2 + width, lessThanOrEqualTo(highContrast ? 5 : 4));
      });
    }

    testWidgets('nothing between the frame and the ring clips it', (
      tester,
    ) async {
      await tester.pumpWidget(_host(child: const CruxTextField()));
      final clips = find.descendant(
        of: _field,
        matching: find.byWidgetPredicate(
          (w) => w is ClipRect || w is ClipRRect || w is ClipPath,
        ),
      );
      final ring = tester.getRect(
        find.descendant(of: _field, matching: find.byType(CruxFocusRing)),
      );
      for (final clip in clips.evaluate()) {
        final box = clip.renderObject! as RenderBox;
        final rect = box.localToGlobal(Offset.zero) & box.size;
        // A clip inside the text (the editable's own) is fine; one around
        // the whole frame would cut the ring off.
        expect(rect.contains(ring.topLeft), isFalse);
      }
    });

    testWidgets('a click focuses the field and shows the ring, as the caret '
        'shows', (tester) async {
      await tester.pumpWidget(_host(child: const CruxTextField()));
      await tester.tap(find.byType(EditableText));
      await tester.pump();
      expect(_ring(tester).focused, isTrue);
    });

    testWidgets('a click in the frame padding focuses the field', (
      tester,
    ) async {
      final node = FocusNode();
      addTearDown(node.dispose);
      await tester.pumpWidget(_host(child: CruxTextField(focusNode: node)));
      final frame = tester.getRect(_frameFinder);
      await tester.tapAt(frame.centerLeft + const Offset(3, 0));
      await tester.pump();
      expect(node.hasFocus, isTrue);
    });

    testWidgets('on a touch layout a scroll that starts on the field leaves '
        'it unfocused; a tap in the padding focuses it', (tester) async {
      final node = FocusNode();
      addTearDown(node.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              children: <Widget>[
                const SizedBox(height: 100),
                CruxTextField(focusNode: node),
                const SizedBox(height: 2000),
              ],
            ),
          ),
        ),
      );
      final start = tester.getRect(_frameFinder);
      await tester.dragFrom(
        start.centerLeft + const Offset(3, 0),
        const Offset(0, -50),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getRect(_frameFinder).top,
        lessThan(start.top),
        reason: 'the list scrolled',
      );
      expect(node.hasFocus, isFalse, reason: 'from the padding');

      await tester.drag(find.byType(EditableText), const Offset(0, 30));
      await tester.pumpAndSettle();
      expect(node.hasFocus, isFalse, reason: 'from the text');

      final frame = tester.getRect(_frameFinder);
      await tester.tapAt(frame.centerLeft + const Offset(3, 0));
      await tester.pump();
      expect(node.hasFocus, isTrue);
    });
  });

  group('keyboard', () {
    testWidgets('Tab reaches the field; a disabled one is skipped', (
      tester,
    ) async {
      final node = FocusNode();
      addTearDown(node.dispose);
      await tester.pumpWidget(
        _host(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              CruxTextField(focusNode: node),
              const CruxTextField(enabled: false, placeholder: 'Locked'),
            ],
          ),
        ),
      );
      await _tabIn(tester);
      expect(node.hasPrimaryFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.context?.widget,
        isNot(isA<EditableText>()),
      );
    });

    testWidgets('Enter submits the text', (tester) async {
      String? submitted;
      await tester.pumpWidget(
        _host(child: CruxTextField(onSubmitted: (v) => submitted = v)),
      );
      await tester.enterText(find.byType(EditableText), 'clk_main');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(submitted, 'clk_main');
    });

    testWidgets(
      'Escape is not swallowed: a dialog around the field still closes',
      (tester) async {
        var dismissed = 0;
        await tester.pumpWidget(
          _host(
            child: Shortcuts(
              shortcuts: const <ShortcutActivator, Intent>{
                SingleActivator(LogicalKeyboardKey.escape): DismissIntent(),
              },
              child: Actions(
                actions: <Type, Action<Intent>>{
                  DismissIntent: CallbackAction<DismissIntent>(
                    onInvoke: (_) => dismissed++,
                  ),
                },
                child: const CruxTextField(),
              ),
            ),
          ),
        );
        await tester.tap(find.byType(EditableText));
        await tester.pump();
        if (defaultTargetPlatform == TargetPlatform.macOS) {
          // On macOS the text system takes Escape and answers with the
          // cancelOperation: selector, which the field turns into a
          // DismissIntent for its ancestors.
          tester
              .state<EditableTextState>(find.byType(EditableText))
              .performSelector('cancelOperation:');
        } else {
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        }
        await tester.pump();
        expect(dismissed, 1);
      },
      variant: const TargetPlatformVariant(<TargetPlatform>{
        TargetPlatform.linux,
        TargetPlatform.windows,
        TargetPlatform.macOS,
      }),
    );

    testWidgets('an IME composition survives a rebuild: hover, error and '
        'focus border changes', (tester) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      String? error;
      late StateSetter rebuild;
      await tester.pumpWidget(
        _host(
          child: StatefulBuilder(
            builder: (context, setState) {
              rebuild = setState;
              return CruxTextField(controller: controller, errorText: error);
            },
          ),
        ),
      );
      await tester.tap(find.byType(EditableText));
      await tester.pump();
      final editable = tester.state<EditableTextState>(
        find.byType(EditableText),
      );
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: 'ni',
          selection: TextSelection.collapsed(offset: 2),
          composing: TextRange(start: 0, end: 2),
        ),
      );
      await tester.pump();
      expect(controller.value.composing, const TextRange(start: 0, end: 2));

      rebuild(() => error = 'Required');
      await tester.pump();
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: tester.getCenter(_frameFinder));
      await tester.pump();
      rebuild(() => error = null);
      await tester.pump();
      await mouse.removePointer();
      await tester.pump();

      expect(
        identical(
          tester.state<EditableTextState>(find.byType(EditableText)),
          editable,
        ),
        isTrue,
        reason: 'the editable kept its state',
      );
      expect(editable.widget.focusNode.hasFocus, isTrue);
      expect(controller.value.composing, const TextRange(start: 0, end: 2));
      expect(controller.text, 'ni');
    });

    testWidgets('an IME composition survives leading and trailing widgets '
        'appearing with the first character, with no controller', (
      tester,
    ) async {
      // A clear button shown only while there is text, and a glyph with it:
      // both appear at once as the first character is composed. The field's
      // own controller holds the text, so a rebuilt field would lose it.
      var text = '';
      await tester.pumpWidget(
        _host(
          child: StatefulBuilder(
            builder: (context, setState) => CruxTextField(
              onChanged: (v) => setState(() => text = v),
              leading: text.isEmpty ? null : const Icon(Icons.search),
              trailing: text.isEmpty
                  ? null
                  : CruxIconButton(
                      icon: const Icon(Icons.close),
                      tooltip: 'Clear',
                      onPressed: () {},
                    ),
            ),
          ),
        ),
      );
      await tester.tap(find.byType(EditableText));
      await tester.pump();
      final editable = tester.state<EditableTextState>(
        find.byType(EditableText),
      );
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: 'n',
          selection: TextSelection.collapsed(offset: 1),
          composing: TextRange(start: 0, end: 1),
        ),
      );
      await tester.pump();
      expect(find.byIcon(Icons.close), findsOneWidget, reason: 'shown');
      expect(find.byIcon(Icons.search), findsOneWidget, reason: 'shown');

      final now = tester.state<EditableTextState>(find.byType(EditableText));
      expect(
        identical(now, editable),
        isTrue,
        reason:
            'the editable kept its '
            'state',
      );
      expect(now.widget.focusNode.hasFocus, isTrue);
      expect(now.widget.controller.text, 'n');
      expect(
        now.widget.controller.value.composing,
        const TextRange(start: 0, end: 1),
      );
    });

    testWidgets('input formatters, maxLength and obscureText reach the '
        'editor', (tester) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _host(
          child: CruxTextField(
            controller: controller,
            maxLength: 4,
            inputFormatters: <TextInputFormatter>[
              FilteringTextInputFormatter.digitsOnly,
            ],
            obscureText: true,
          ),
        ),
      );
      await tester.enterText(find.byType(EditableText), 'a1b2c3d4e5');
      expect(controller.text, '1234');
      expect(_editable(tester).obscureText, isTrue);
      // No counter is drawn under the field.
      expect(find.text('4/4'), findsNothing);
    });
  });

  group('screen reader', () {
    testWidgets('one text field node: name, value, placeholder hint', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final controller = TextEditingController(text: 'clk');
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _host(
          child: CruxTextField(
            controller: controller,
            semanticLabel: 'Signal',
            placeholder: 'Signal name',
          ),
        ),
      );
      final node = tester.getSemantics(find.byType(EditableText));
      expect(
        node,
        isSemantics(
          label: 'Signal',
          value: 'clk',
          isTextField: true,
          isEnabled: true,
          isFocusable: true,
        ),
      );
      handle.dispose();
    });

    testWidgets('obscured text is obscured', (tester) async {
      final handle = tester.ensureSemantics();
      final controller = TextEditingController(text: 'secret');
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _host(
          child: CruxTextField(
            controller: controller,
            semanticLabel: 'Token',
            obscureText: true,
          ),
        ),
      );
      final node = tester.getSemantics(find.byType(EditableText));
      expect(
        node,
        isSemantics(label: 'Token', isTextField: true, isObscured: true),
      );
      expect(node.value, isNot(contains('secret')));
      handle.dispose();
    });

    testWidgets('the error is the hint, read once', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(
          child: const CruxTextField(
            semanticLabel: 'Width',
            errorText: 'Enter a number from 1 to 64.',
          ),
        ),
      );
      final node = tester.getSemantics(find.byType(EditableText));
      expect(node.hint, contains('Enter a number from 1 to 64.'));
      expect(node.label, 'Width');
      expect(find.text('Enter a number from 1 to 64.'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('Enter a number')),
        findsNothing,
        reason: 'the visible message is not a second node',
      );
      handle.dispose();
    });

    testWidgets('focus walk: named, obscured and disabled fields', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final token = TextEditingController(text: 'abc');
      addTearDown(token.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: _theme(Brightness.dark),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 240,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const CruxTextField(
                      semanticLabel: 'Signal',
                      placeholder: 'Signal name',
                    ),
                    const SizedBox(height: 8),
                    CruxTextField(
                      controller: token,
                      semanticLabel: 'Token',
                      obscureText: true,
                    ),
                    const SizedBox(height: 8),
                    const CruxTextField(
                      semanticLabel: 'Locked',
                      enabled: false,
                    ),
                    const SizedBox(height: 8),
                    const CruxTextField(
                      semanticLabel: 'Width',
                      errorText: 'Enter a number.',
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      final walk = await walkFocus(tester);
      expectCleanFocusWalk(walk);
      expectFocusWalkGolden(walk, 'test/goldens/crux_text_field.txt');
      handle.dispose();
    });
  });

  group('CruxTextFormField', () {
    testWidgets('validation round trip: error, fix, save, reset', (
      tester,
    ) async {
      final form = GlobalKey<FormState>();
      String? saved;
      await tester.pumpWidget(
        _host(
          child: Form(
            key: form,
            child: CruxTextFormField(
              initialValue: '8',
              semanticLabel: 'Width',
              validator: (v) => (int.tryParse(v ?? '') ?? 0) > 0
                  ? null
                  : 'Enter a positive number.',
              onSaved: (v) => saved = v,
            ),
          ),
        ),
      );
      expect(form.currentState!.validate(), isTrue);

      await tester.enterText(find.byType(EditableText), 'x');
      expect(form.currentState!.validate(), isFalse);
      await tester.pump();
      expect(find.text('Enter a positive number.'), findsOneWidget);
      expect(_border(tester), _scheme(tester).error);

      await tester.enterText(find.byType(EditableText), '16');
      expect(form.currentState!.validate(), isTrue);
      await tester.pump();
      expect(find.text('Enter a positive number.'), findsNothing);
      form.currentState!.save();
      expect(saved, '16');

      form.currentState!.reset();
      await tester.pump();
      expect(_editable(tester).controller.text, '8');
      expect(find.text('Enter a positive number.'), findsNothing);
    });

    testWidgets('with a controller: the controller is the value', (
      tester,
    ) async {
      final form = GlobalKey<FormState>();
      final controller = TextEditingController(text: 'top');
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _host(
          child: Form(
            key: form,
            child: CruxTextFormField(
              controller: controller,
              validator: (v) => (v ?? '').isEmpty ? 'Required' : null,
            ),
          ),
        ),
      );
      controller.text = '';
      expect(form.currentState!.validate(), isFalse);
      await tester.pump();
      expect(find.text('Required'), findsOneWidget);
      controller.text = 'core';
      expect(form.currentState!.validate(), isTrue);
      form.currentState!.reset();
      expect(controller.text, 'top');
    });

    testWidgets('with a controller, reset after the host rebuilds restores '
        'the first text', (tester) async {
      final form = GlobalKey<FormState>();
      final field = GlobalKey<FormFieldState<String>>();
      final controller = TextEditingController(text: 'top');
      addTearDown(controller.dispose);
      late StateSetter rebuild;
      await tester.pumpWidget(
        _host(
          child: StatefulBuilder(
            builder: (context, setState) {
              rebuild = setState;
              return Form(
                key: form,
                child: CruxTextFormField(key: field, controller: controller),
              );
            },
          ),
        ),
      );
      await tester.enterText(find.byType(EditableText), 'core');
      // A dialog that rebuilds as the user types (to enable its OK button).
      rebuild(() {});
      await tester.pump();
      expect(field.currentState!.value, 'core');

      form.currentState!.reset();
      await tester.pump();
      expect(controller.text, 'top');
      expect(field.currentState!.value, 'top');
      expect(_editable(tester).controller.text, 'top');
    });

    testWidgets('autovalidate shows the error as the user types', (
      tester,
    ) async {
      final changes = <String>[];
      await tester.pumpWidget(
        _host(
          child: Form(
            child: CruxTextFormField(
              autovalidateMode: AutovalidateMode.onUserInteraction,
              validator: (v) => (v ?? '').contains(' ') ? 'No spaces.' : null,
              onChanged: changes.add,
            ),
          ),
        ),
      );
      await tester.enterText(find.byType(EditableText), 'a b');
      await tester.pump();
      expect(find.text('No spaces.'), findsOneWidget);
      expect(changes, <String>['a b']);
    });

    testWidgets('a disabled form field is a disabled field', (tester) async {
      await tester.pumpWidget(
        _host(
          child: Form(child: CruxTextFormField(enabled: false)),
        ),
      );
      expect(_editable(tester).readOnly || !_isEnabled(tester), isTrue);
      expect(tester.widget<CruxTextField>(_field).enabled, isFalse);
    });
  });
}

bool _isEnabled(WidgetTester tester) =>
    tester.widget<TextField>(find.byType(TextField)).enabled ?? true;
