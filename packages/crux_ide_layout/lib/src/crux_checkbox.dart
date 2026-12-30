// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_a11y/crux_a11y.dart';
import 'package:crux_ide_layout/src/crux_control_style.dart';
import 'package:crux_ide_layout/src/crux_desktop_tokens.dart';
import 'package:crux_material/crux_material.dart';
import 'package:flutter/foundation.dart';

/// The side of a [CruxCheckbox]'s box and the diameter of a `CruxRadio`.
const double kCruxCheckboxSize = 16;

/// The corner radius of a [CruxCheckbox]'s box.
const double kCruxCheckboxRadius = 3;

/// The face, border and glyph colours of a checkbox or radio button.
///
/// [on] is whether it is checked, mixed or selected: the box is filled with
/// the accent and draws its glyph. A null border draws none.
({Color face, Color? border, Color glyph}) cruxCheckLook(
  CruxControlStyle style,
  CruxPressState state, {
  required bool on,
}) {
  if (on) {
    if (!state.enabled) {
      return (
        face: style.disabled(style.accent),
        border: null,
        glyph: style.disabled(style.onAccent),
      );
    }
    return (
      face: state.pressed
          ? style.accentPressed(style.accent, on: style.onAccent)
          : state.hovered
          ? style.accentHover(style.accent, on: style.onAccent)
          : style.accent,
      border: null,
      glyph: style.onAccent,
    );
  }
  if (!state.enabled) {
    return (
      face: style.disabled(style.face),
      border: style.disabled(style.border),
      glyph: style.labelDisabled,
    );
  }
  return (
    face: state.pressed
        ? style.pressed(style.face)
        : state.hovered
        ? style.hover(style.face)
        : style.face,
    border: state.pressed || state.hovered ? style.borderStrong : style.border,
    glyph: style.onAccent,
  );
}

/// The value a checkbox moves to when activated, as Material's `Checkbox`
/// does: unchecked to checked, checked to unchecked (or to mixed when
/// [tristate]), mixed to unchecked.
bool? cruxCheckboxNext(bool? value, {required bool tristate}) =>
    switch (value) {
      false => true,
      true => tristate ? null : false,
      null => false,
    };

/// What a checkbox's box shows.
enum CruxCheckMark {
  /// An empty box.
  none,

  /// A check mark.
  check,

  /// A dash: the mixed state of a tristate checkbox.
  dash,
}

/// The Crux Desktop checkbox, drawn by the suite rather than Material's
/// `Checkbox`.
///
/// - **Look.** A 16 px box with a 3 px radius. Unchecked: the neutral control
///   face and a 1 px `outlineVariant` border that lifts to `outline` on hover
///   and press (one step up each in high contrast), the face taking 6 % and
///   12 % overlays. Checked: filled with the primary colour and an
///   `onPrimary` check mark; mixed: the same fill and a dash. A filled box
///   darkens on hover and press in both brightnesses. Under a theme without
///   `CruxDesktopTokens` (a phone or tablet layout) the box sits in a 48 px
///   target.
/// - **Tristate.** With [tristate] a null [value] is the mixed state, and
///   activating a checked box moves it to mixed, as Material's does.
/// - **Keyboard.** A Tab stop; Space and Enter toggle it. The focus ring
///   shows on keyboard focus only, 2 px outside the box.
/// - **Screen reader.** One checkbox node named [semanticLabel], checked or
///   not, and mixed when [tristate] and [value] is null. Inside a
///   `CruxFormRow.checkbox` the row's label names it.
/// - **Disabled** when [onChanged] is null: the face and border at half
///   alpha.
class CruxCheckbox extends StatelessWidget {
  /// Creates a checkbox.
  const CruxCheckbox({
    required this.value,
    required this.onChanged,
    this.tristate = false,
    this.semanticLabel,
    this.focusNode,
    this.autofocus = false,
    super.key,
  }) : assert(tristate || value != null, 'Only a tristate box can be mixed.');

  /// Whether the box is checked; null is mixed, for a [tristate] box.
  final bool? value;

  /// Called with the new value; null disables the box.
  final ValueChanged<bool?>? onChanged;

  /// Whether the box has a mixed state.
  final bool tristate;

  /// The accessible name. Leave it null inside a `CruxFormRow.checkbox`,
  /// whose label names the box.
  final String? semanticLabel;

  /// An optional focus node.
  final FocusNode? focusNode;

  /// Whether the box takes focus when first built.
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final change = onChanged;
    return CruxPressable(
      onPressed: change == null
          ? null
          : () => change(cruxCheckboxNext(value, tristate: tristate)),
      button: false,
      semanticLabel: semanticLabel,
      checked: value ?? false,
      mixed: tristate ? value == null : null,
      focusNode: focusNode,
      autofocus: autofocus,
      builder: (context, state) {
        final style = CruxControlStyle.of(context);
        final mark = switch (value) {
          true => CruxCheckMark.check,
          false => CruxCheckMark.none,
          null => CruxCheckMark.dash,
        };
        final look = cruxCheckLook(
          style,
          state,
          on: mark != CruxCheckMark.none,
        );
        return _touchTarget(
          context,
          CruxFocusRing(
            focused: state.focused,
            color: style.focus,
            radius: kCruxCheckboxRadius,
            child: CustomPaint(
              size: const Size.square(kCruxCheckboxSize),
              painter: CruxCheckboxPainter(
                face: look.face,
                border: look.border,
                glyph: look.glyph,
                mark: mark,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Centres [box] in a `kMinInteractiveDimension` square under a theme
/// without `CruxDesktopTokens`; on desktop the box is its own size.
Widget _touchTarget(BuildContext context, Widget box) {
  if (CruxDesktopTokens.isDesktop(context)) return box;
  return SizedBox.square(
    dimension: kMinInteractiveDimension,
    child: Center(child: box),
  );
}

/// Paints a [CruxCheckbox]'s box.
@immutable
class CruxCheckboxPainter extends CustomPainter {
  /// Creates the painter.
  const CruxCheckboxPainter({
    required this.face,
    required this.border,
    required this.glyph,
    required this.mark,
  });

  /// The box's fill.
  final Color face;

  /// The 1 px border; null draws none.
  final Color? border;

  /// The check mark or dash colour.
  final Color glyph;

  /// What the box shows.
  final CruxCheckMark mark;

  @override
  void paint(Canvas canvas, Size size) {
    final box = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(kCruxCheckboxRadius),
    );
    canvas.drawRRect(box, Paint()..color = face);
    if (border case final Color line) {
      canvas.drawRRect(
        box.deflate(0.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = line,
      );
    }
    final s = size.width;
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = s / 8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = glyph;
    switch (mark) {
      case CruxCheckMark.none:
        break;
      case CruxCheckMark.check:
        canvas.drawPath(
          Path()
            ..moveTo(s * 0.26, s * 0.52)
            ..lineTo(s * 0.43, s * 0.69)
            ..lineTo(s * 0.74, s * 0.32),
          pen,
        );
      case CruxCheckMark.dash:
        canvas.drawLine(Offset(s * 0.28, s / 2), Offset(s * 0.72, s / 2), pen);
    }
  }

  @override
  bool shouldRepaint(CruxCheckboxPainter oldDelegate) =>
      oldDelegate.face != face ||
      oldDelegate.border != border ||
      oldDelegate.glyph != glyph ||
      oldDelegate.mark != mark;
}

/// The Crux Desktop radio button, drawn by the suite rather than Material's
/// `Radio`. It belongs to the [RadioGroup] of its type above it, which holds
/// the chosen value.
///
/// - **Look.** A 16 px circle. Unselected: the neutral control face and a
///   1 px `outlineVariant` border that lifts to `outline` on hover and press;
///   selected: filled with the primary colour around a 6 px `onPrimary` dot.
///   A filled circle darkens on hover and press in both brightnesses. Under a
///   theme without `CruxDesktopTokens` the circle sits in a 48 px target.
/// - **Keyboard.** The group is one Tab stop, landing on the selected button
///   (the first one when none is); the arrow keys move the selection,
///   wrapping; Space and Enter select the focused button, or clear it when
///   [toggleable]. The ring shows on keyboard focus only.
/// - **Screen reader.** One radio button node named [semanticLabel], in a
///   mutually exclusive group, checked when selected (and selected on macOS
///   and iOS, as Material's `Radio` reports it there). The group is a
///   radio-group node.
/// - **Disabled** when [enabled] is false: skipped by Tab and the arrows.
class CruxRadio<T> extends StatefulWidget {
  /// Creates a radio button for [value].
  const CruxRadio({
    required this.value,
    this.enabled = true,
    this.toggleable = false,
    this.semanticLabel,
    this.focusNode,
    this.autofocus = false,
    super.key,
  });

  /// The value this button stands for.
  final T value;

  /// Whether the button takes input.
  final bool enabled;

  /// Whether activating the selected button clears the group's value.
  final bool toggleable;

  /// The accessible name.
  final String? semanticLabel;

  /// An optional focus node.
  final FocusNode? focusNode;

  /// Whether the button takes focus when first built.
  final bool autofocus;

  @override
  State<CruxRadio<T>> createState() => _CruxRadioState<T>();
}

class _CruxRadioState<T> extends State<CruxRadio<T>> with RadioClient<T> {
  FocusNode? _ownFocus;

  @override
  FocusNode get focusNode =>
      widget.focusNode ?? (_ownFocus ??= FocusNode(debugLabel: 'CruxRadio'));

  @override
  T get radioValue => widget.value;

  @override
  bool get tristate => widget.toggleable;

  @override
  bool get enabled => widget.enabled && registry != null;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    registry = RadioGroup.maybeOf<T>(context);
  }

  @override
  void dispose() {
    registry = null;
    _ownFocus?.dispose();
    super.dispose();
  }

  void _activate() {
    final group = registry;
    if (group == null) return;
    if (group.groupValue != widget.value) {
      group.onChanged(widget.value);
    } else if (widget.toggleable) {
      group.onChanged(null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final group = RadioGroup.maybeOf<T>(context);
    assert(
      group != null || !widget.enabled,
      'A CruxRadio<$T> needs a RadioGroup<$T> above it.',
    );
    final selected = group != null && group.groupValue == widget.value;
    final apple = switch (defaultTargetPlatform) {
      TargetPlatform.iOS || TargetPlatform.macOS => true,
      _ => false,
    };
    return CruxPressable(
      onPressed: enabled ? _activate : null,
      button: false,
      semanticLabel: widget.semanticLabel,
      checked: selected,
      selected: apple ? selected : null,
      inMutuallyExclusiveGroup: true,
      focusNode: focusNode,
      autofocus: widget.autofocus,
      builder: (context, state) {
        final style = CruxControlStyle.of(context);
        final look = cruxCheckLook(style, state, on: selected);
        return _touchTarget(
          context,
          CruxFocusRing(
            focused: state.focused,
            color: style.focus,
            radius: kCruxCheckboxSize / 2,
            child: CustomPaint(
              size: const Size.square(kCruxCheckboxSize),
              painter: CruxRadioPainter(
                face: look.face,
                border: look.border,
                dot: selected ? look.glyph : null,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The diameter of a selected `CruxRadio`'s dot.
const double kCruxRadioDotSize = 6;

/// Paints a [CruxRadio]'s circle.
@immutable
class CruxRadioPainter extends CustomPainter {
  /// Creates the painter.
  const CruxRadioPainter({
    required this.face,
    required this.border,
    required this.dot,
  });

  /// The circle's fill.
  final Color face;

  /// The 1 px border; null draws none.
  final Color? border;

  /// The selected dot's colour; null draws none.
  final Color? dot;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    canvas.drawCircle(centre, radius, Paint()..color = face);
    if (border case final Color line) {
      canvas.drawCircle(
        centre,
        radius - 0.5,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = line,
      );
    }
    if (dot case final Color fill) {
      canvas.drawCircle(centre, kCruxRadioDotSize / 2, Paint()..color = fill);
    }
  }

  @override
  bool shouldRepaint(CruxRadioPainter oldDelegate) =>
      oldDelegate.face != face ||
      oldDelegate.border != border ||
      oldDelegate.dot != dot;
}
