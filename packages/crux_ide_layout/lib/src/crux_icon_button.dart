// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_a11y/crux_a11y.dart';
import 'package:crux_ide_layout/src/crux_control_style.dart';
import 'package:crux_ide_layout/src/crux_desktop_tokens.dart';
import 'package:crux_material/crux_material.dart';

/// The glyph size of a [CruxIconButton].
const double kCruxIconButtonGlyphSize = 18;

/// The Crux Desktop icon button: a glyph with no face until hovered, drawn
/// by the suite rather than Material's `IconButton`. The toolbar buttons and
/// the "⋯" overflow button are this button.
///
/// - **Look.** [size] square, 28 px by default
///   (`CruxDesktopTokens.controlHeight`; 48 px, the touch target, under a
///   theme without the tokens); an explicit [size] holds on every theme, so
///   a compact button in a short row stays compact on a phone. An
///   [iconSize] glyph, 18 px by
///   default, in `onSurfaceVariant` (or [color]). Hover lays `onSurface` at
///   8 % over a transparent face and lifts the glyph to `onSurface`; press
///   lays 12 %. A [toggled] button that is on takes the secondary container
///   as its face. No ink and no motion.
/// - **Tooltip.** [tooltip] shows on hover (and on a long press with a
///   finger, unless [tooltipOnHoverOnly]) and is the button's accessible
///   name. With [showTooltip] false nothing shows and [tooltip] is the name
///   alone: a `Tooltip` needs an `Overlay` above it, so a button in a strip
///   that renders above the app's `Navigator` (a sibling of the routed
///   content in `MaterialApp.builder`) draws none.
/// - **Keyboard.** A Tab stop; Space and Enter activate it. The focus ring
///   shows on keyboard focus only, 2 px outside the button, painted over
///   the layout.
/// - **Pointer.** The click cursor on Windows and Linux, the arrow on
///   macOS.
/// - **Screen reader.** One button named [tooltip], with the selected state
///   when [toggled] is given.
/// - **Disabled** when [onPressed] is null: the glyph at 38 %.
class CruxIconButton extends StatelessWidget {
  /// Creates an icon button.
  const CruxIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.toggled,
    this.size,
    this.iconSize = kCruxIconButtonGlyphSize,
    this.color,
    this.tooltipOnHoverOnly = false,
    this.showTooltip = true,
    this.autofocus = false,
    this.focusNode,
    super.key,
  });

  /// The glyph, normally an [Icon]. An [Icon] with no colour of its own
  /// takes the button's.
  final Widget icon;

  /// The localized tooltip, also the button's accessible name. With
  /// [showTooltip] false, the accessible name alone.
  final String tooltip;

  /// Called on a click, Space or Enter; null disables the button.
  final VoidCallback? onPressed;

  /// Whether an on/off button is on; null for a button that is not a
  /// toggle.
  final bool? toggled;

  /// The side of the square; null is the control height, or
  /// `kMinInteractiveDimension` under a theme without `CruxDesktopTokens`.
  final double? size;

  /// The glyph size.
  final double iconSize;

  /// The glyph colour at rest and on hover; null is `onSurfaceVariant` at
  /// rest and `onSurface` on hover.
  final Color? color;

  /// Shows the tooltip on hover only, never on a long press, so a long
  /// press stays free for a gesture of the host's (a split button's menu).
  final bool tooltipOnHoverOnly;

  /// Whether [tooltip] shows as a `Tooltip`. False draws none, so the button
  /// needs no `Overlay` above it: a strip that renders above the app's
  /// `Navigator` passes false. [tooltip] stays the accessible name either
  /// way.
  final bool showTooltip;

  /// Whether the button takes focus when first built.
  final bool autofocus;

  /// An optional focus node.
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final button = CruxPressable(
      onPressed: onPressed,
      semanticLabel: tooltip,
      selected: toggled,
      focusNode: focusNode,
      autofocus: autofocus,
      builder: (context, state) {
        final style = CruxControlStyle.of(context);
        final look = cruxIconButtonLook(
          style,
          state,
          toggled: toggled ?? false,
          color: color,
        );
        // Off a desktop theme (a phone or tablet layout), the touch target.
        final side =
            size ??
            (CruxDesktopTokens.isDesktop(context)
                ? style.height
                : kMinInteractiveDimension);
        return CruxFocusRing(
          focused: state.focused,
          color: style.focus,
          radius: style.radius,
          child: Container(
            width: side,
            height: side,
            decoration: BoxDecoration(
              color: look.face,
              borderRadius: BorderRadius.circular(style.radius),
            ),
            child: Center(
              child: IconTheme.merge(
                data: IconThemeData(size: iconSize, color: look.glyph),
                child: icon,
              ),
            ),
          ),
        );
      },
    );
    if (!showTooltip) return button;
    return Tooltip(
      message: tooltip,
      triggerMode: tooltipOnHoverOnly ? TooltipTriggerMode.manual : null,
      // The button's own node carries the tooltip as its name.
      excludeFromSemantics: true,
      child: button,
    );
  }
}

/// The face and glyph colours a [CruxIconButton] draws in [state].
({Color face, Color glyph}) cruxIconButtonLook(
  CruxControlStyle style,
  CruxPressState state, {
  required bool toggled,
  Color? color,
}) {
  const clear = Color(0x00000000);
  final base = toggled ? style.toggledFill : clear;
  if (!state.enabled) {
    return (
      face: toggled ? style.disabled(base) : clear,
      glyph: style.labelDisabled,
    );
  }
  final face = state.pressed
      ? style.pressed(base)
      : state.hovered
      ? style.iconHover(base)
      : base;
  final Color glyph;
  if (color != null) {
    glyph = color;
  } else if (toggled) {
    glyph = style.onToggled;
  } else {
    glyph = state.hovered || state.pressed ? style.label : style.labelSecondary;
  }
  return (face: face, glyph: glyph);
}
