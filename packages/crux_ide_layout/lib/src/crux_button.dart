// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

import 'package:crux_a11y/crux_a11y.dart';
import 'package:crux_ide_layout/src/crux_control_style.dart';
import 'package:crux_ide_layout/src/crux_desktop_tokens.dart';
import 'package:crux_material/crux_material.dart';

/// The narrowest a [CruxButton] draws.
const double kCruxButtonMinWidth = 64;

/// The narrowest a [CruxButton] draws in a dialog's action row.
const double kCruxDialogButtonMinWidth = 72;

/// The side padding of a [CruxButton]'s label.
const double kCruxButtonPadding = 12;

/// The face height of a [CruxButton] under a theme without
/// `CruxDesktopTokens` (a phone or tablet layout); its target is
/// `kMinInteractiveDimension`.
const double kCruxButtonTouchHeight = 40;

/// How a [CruxButton] reads.
enum CruxButtonVariant {
  /// A neutral choice: Cancel, Close, Browse…. A flat face with a 1 px
  /// border that lifts on hover and press.
  normal,

  /// The default choice: OK, Save, Add. Filled with the primary colour.
  primary,

  /// A choice that destroys something: Delete, Discard. Filled with the
  /// error colour. Never give it `autofocus`; the safe choice takes focus.
  destructive,

  /// A low-emphasis choice beside the others: Learn more, Copy. The label
  /// alone, in the primary colour, with no face until hovered.
  tertiary,
}

/// The Crux Desktop push button, drawn by the suite rather than Material's
/// `FilledButton`, `OutlinedButton` and `TextButton`.
///
/// - **Look.** 28 px tall (`CruxDesktopTokens.controlHeight`), or 24 px with
///   [dense]; under a theme without `CruxDesktopTokens` (a phone or tablet
///   layout) a 40 px face in a 48 px target; at least [minWidth] wide;
///   12 px each side of the label; a 4 px radius. Faces and borders come
///   from the [ColorScheme] through [CruxControlStyle], so a product seed or
///   a theme pack carries through.
///   No ink and no motion: a neutral face takes a 6 % overlay on hover and
///   12 % on press, and a filled face darkens in both brightnesses.
/// - **Icon.** An optional 16 px [icon] before the label, in the label's
///   colour (in place of Material's `.icon` constructors).
/// - **Colour.** [foregroundColor] replaces the variant's label and glyph
///   colour while the button is enabled: a tertiary action on a coloured
///   strip takes the strip's own foreground (`onTertiaryContainer`, say).
/// - **Busy.** While [busy], a 16 px spinner takes the glyph's place (before
///   the label, whether or not the button has an [icon]), the button
///   ignores presses and draws disabled, and a screen reader hears
///   [busyLabel] as its value.
/// - **Target.** [minTargetHeight] pads the hit area above and below the
///   face without growing the face, as the touch layout's 48 px target
///   does.
/// - **Keyboard.** A Tab stop; Space and Enter activate it. The focus ring
///   shows on keyboard focus only, 2 px outside the button, painted over
///   the layout so focusing never moves anything.
/// - **Pointer.** The click cursor on Windows and Linux, the arrow on
///   macOS.
/// - **Screen reader.** One button named [label] (or [semanticLabel]).
/// - **Disabled** when [onPressed] is null: the label at 38 % and the face
///   at half alpha.
class CruxButton extends StatelessWidget {
  /// Creates a button.
  const CruxButton({
    required this.label,
    required this.onPressed,
    this.variant = CruxButtonVariant.normal,
    this.icon,
    this.foregroundColor,
    this.busy = false,
    this.busyLabel,
    this.minWidth = kCruxButtonMinWidth,
    this.minTargetHeight,
    this.dense = false,
    this.autofocus = false,
    this.focusNode,
    this.semanticLabel,
    super.key,
  }) : assert(
         !busy || busyLabel != null,
         'a busy button needs a busyLabel, so a screen reader hears it is '
         'busy and not only that it is disabled',
       );

  /// The localized label.
  final String label;

  /// Called on a click, Space or Enter; null disables the button.
  final VoidCallback? onPressed;

  /// How the button reads.
  final CruxButtonVariant variant;

  /// An optional glyph before the label.
  final IconData? icon;

  /// The label and glyph colour while the button is enabled, in place of the
  /// variant's; null keeps the variant's. A disabled or busy button keeps
  /// the disabled label colour.
  final Color? foregroundColor;

  /// Whether the action is running: a spinner in the glyph's place, presses
  /// ignored, and [busyLabel] as the accessible value.
  final bool busy;

  /// The localized accessible value while [busy], such as "Activating";
  /// required when [busy] is true.
  final String? busyLabel;

  /// The narrowest the button draws: [kCruxButtonMinWidth], or
  /// [kCruxDialogButtonMinWidth] in a dialog's action row.
  final double minWidth;

  /// The least height of the hit area. The face keeps its height and the
  /// target pads it above and below; null is the face height on a desktop
  /// theme and `kMinInteractiveDimension` under a theme without
  /// `CruxDesktopTokens`.
  final double? minTargetHeight;

  /// Whether the button takes the dense height of dock strips.
  final bool dense;

  /// Whether the button takes focus when first built.
  final bool autofocus;

  /// An optional focus node.
  final FocusNode? focusNode;

  /// The accessible name when it should differ from [label].
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) => CruxPressable(
    onPressed: busy ? null : onPressed,
    semanticLabel: semanticLabel ?? label,
    semanticValue: busy ? busyLabel : null,
    focusNode: focusNode,
    autofocus: autofocus,
    builder: (context, state) {
      final style = CruxControlStyle.of(context, dense: dense);
      final variantLook = cruxButtonLook(style, variant, state);
      final look = foregroundColor != null && state.enabled
          ? (
              face: variantLook.face,
              border: variantLook.border,
              label: foregroundColor!,
            )
          : variantLook;
      // Off a desktop theme (a phone or tablet layout) the button keeps a
      // touch-sized face and a 48 px target, as the Material buttons did.
      final touch = !CruxDesktopTokens.isDesktop(context);
      final faceHeight = touch ? kCruxButtonTouchHeight : style.height;
      final targetHeight = math.max(
        touch ? kMinInteractiveDimension : faceHeight,
        minTargetHeight ?? 0,
      );
      final glyph = busy
          ? SizedBox.square(
              key: const ValueKey<String>('cruxButtonBusy'),
              dimension: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: look.label,
              ),
            )
          : icon == null
          ? null
          : Icon(icon, size: 16, color: look.label);
      final face = CruxFocusRing(
        focused: state.focused,
        color: style.focus,
        radius: style.radius,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: minWidth),
          child: Container(
            height: faceHeight,
            padding: const EdgeInsets.symmetric(horizontal: kCruxButtonPadding),
            decoration: BoxDecoration(
              color: look.face,
              borderRadius: BorderRadius.circular(style.radius),
            ),
            // The border is painted over the face rather than laid out, so
            // every variant puts its label 12 px from the edge and a bordered
            // button is as wide as a filled one with the same label.
            foregroundDecoration: look.border == null
                ? null
                : BoxDecoration(
                    borderRadius: BorderRadius.circular(style.radius),
                    border: Border.all(color: look.border!),
                  ),
            // One text run, the icon inline before the label, so a narrow
            // slot ellipsizes the label rather than overflowing.
            child: Center(
              widthFactor: 1,
              child: switch (glyph) {
                null => Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: style.button.copyWith(color: look.label),
                ),
                final Widget leading => Text.rich(
                  TextSpan(
                    children: <InlineSpan>[
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: Padding(
                          padding: const EdgeInsetsDirectional.only(end: 6),
                          child: leading,
                        ),
                      ),
                      TextSpan(text: label),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: style.button.copyWith(color: look.label),
                ),
              },
            ),
          ),
        ),
      );
      if (targetHeight <= faceHeight) return face;
      return Padding(
        padding: EdgeInsets.symmetric(
          vertical: (targetHeight - faceHeight) / 2,
        ),
        child: face,
      );
    },
  );
}

/// The face, border and label colours a [CruxButton] of [variant] draws in
/// [state]. A null border draws none.
({Color face, Color? border, Color label}) cruxButtonLook(
  CruxControlStyle style,
  CruxButtonVariant variant,
  CruxPressState state,
) {
  switch (variant) {
    case CruxButtonVariant.normal:
      final face = state.pressed
          ? style.pressed(style.face)
          : state.hovered
          ? style.hover(style.face)
          : style.face;
      if (!state.enabled) {
        return (
          face: style.disabled(style.face),
          border: style.disabled(style.border),
          label: style.labelDisabled,
        );
      }
      return (
        face: face,
        border: state.pressed || state.hovered
            ? style.borderStrong
            : style.border,
        label: style.label,
      );
    case CruxButtonVariant.primary:
    case CruxButtonVariant.destructive:
      final primary = variant == CruxButtonVariant.primary;
      final base = primary ? style.accent : style.destructive;
      final on = primary ? style.onAccent : style.onDestructive;
      if (!state.enabled) {
        return (
          face: style.disabled(base),
          border: null,
          label: style.labelDisabled,
        );
      }
      return (
        face: state.pressed
            ? style.accentPressed(base, on: on)
            : state.hovered
            ? style.accentHover(base, on: on)
            : base,
        border: null,
        label: on,
      );
    case CruxButtonVariant.tertiary:
      const clear = Color(0x00000000);
      if (!state.enabled) {
        return (face: clear, border: null, label: style.labelDisabled);
      }
      return (
        face: state.pressed
            ? style.pressed(clear)
            : state.hovered
            ? style.hover(clear)
            : clear,
        border: null,
        label: style.accent,
      );
  }
}
