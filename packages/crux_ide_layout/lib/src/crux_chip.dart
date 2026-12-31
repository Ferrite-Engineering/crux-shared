// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_a11y/crux_a11y.dart';
import 'package:crux_ide_layout/src/crux_control_style.dart';
import 'package:crux_ide_layout/src/crux_desktop_tokens.dart';
import 'package:crux_material/crux_material.dart';

/// The face height of a [CruxChip].
const double kCruxChipHeight = 22;

/// The height an interactive [CruxChip] lays out at: its 22 px face with
/// 1 px of hit area above and below, the minimum pointer target.
const double kCruxChipTargetHeight = 24;

/// The face height of a [CruxChip] under a theme without
/// `CruxDesktopTokens` (a phone or tablet layout), as Material's chips. An
/// interactive chip lays out at `kMinInteractiveDimension` there, and the
/// delete button's target is this square.
const double kCruxChipTouchHeight = 32;

/// The side padding of a [CruxChip].
const double kCruxChipPadding = 6;

/// The glyph size of a [CruxChip]'s avatar, check and delete glyphs.
const double kCruxChipGlyphSize = 14;

enum _CruxChipKind { display, action, selectable }

/// The Crux Desktop chip, drawn by the suite rather than Material's `Chip`,
/// `InputChip`, `ActionChip`, `FilterChip` and `ChoiceChip`.
///
/// - **[CruxChip.new]**, a tag: a label and an optional [avatar], no Tab
///   stop. With [onDeleted] it ends in a delete button (`Chip`'s and
///   `InputChip`'s delete icon), which is a Tab stop of its own.
/// - **[CruxChip.action]**: a chip that does something when clicked.
/// - **[CruxChip.selectable]**: a filter or choice chip; selected, a check
///   glyph leads the label in place of the avatar.
///
/// - **Look.** A 22 px face ([kCruxChipHeight]), 4 px radius, 6 px each side
///   of a 12 px medium label, one line, ellipsized; a 14 px avatar in a 16 px
///   slot. An interactive chip lays out at 24 px ([kCruxChipTargetHeight]).
///   Under a theme without `CruxDesktopTokens` (a phone or tablet layout)
///   the face is 32 px ([kCruxChipTouchHeight]), an interactive chip lays
///   out at 48 px (`kMinInteractiveDimension`), and the delete button's hit
///   area is a 32 px square around its 16 px face.
///   Faces and borders come from the [ColorScheme] through
///   [CruxControlStyle]: the neutral face and a 1 px border lifting on hover
///   and press, the selected segment's fill when selected.
///   [faceColor] and [foregroundColor] tint a status chip.
/// - **Keyboard.** An action or selectable chip, and a delete button, is a
///   Tab stop; Space and Enter activate it. The focus ring shows on keyboard
///   focus only, 2 px outside, painted over the layout.
/// - **Pointer.** The click cursor on Windows and Linux, the arrow on macOS.
/// - **Screen reader.** One node named [label]: a button for an action or
///   selectable chip, with the selected state for a selectable one; plain
///   text for a tag. The delete button is a button named [deleteTooltip].
/// - **Disabled** when the callback is null: the label at 38 % and the face
///   at half alpha.
class CruxChip extends StatelessWidget {
  /// Creates a tag: a label, an optional avatar, and an optional delete
  /// button.
  const CruxChip({
    required this.label,
    this.avatar,
    this.onDeleted,
    this.deleteTooltip,
    this.faceColor,
    this.foregroundColor,
    super.key,
  }) : _kind = _CruxChipKind.display,
       onPressed = null,
       selected = false,
       onSelected = null,
       focusNode = null,
       autofocus = false;

  /// Creates a chip that calls [onPressed] when clicked.
  const CruxChip.action({
    required this.label,
    required this.onPressed,
    this.avatar,
    this.faceColor,
    this.foregroundColor,
    this.focusNode,
    this.autofocus = false,
    super.key,
  }) : _kind = _CruxChipKind.action,
       selected = false,
       onSelected = null,
       onDeleted = null,
       deleteTooltip = null;

  /// Creates a filter or choice chip: [onSelected] gets the new state.
  const CruxChip.selectable({
    required this.label,
    required this.selected,
    required this.onSelected,
    this.avatar,
    this.faceColor,
    this.foregroundColor,
    this.focusNode,
    this.autofocus = false,
    super.key,
  }) : _kind = _CruxChipKind.selectable,
       onPressed = null,
       onDeleted = null,
       deleteTooltip = null;

  final _CruxChipKind _kind;

  /// The localized label, also the chip's accessible name.
  final String label;

  /// An optional glyph before the label, normally an [Icon]; an [Icon] with
  /// no colour of its own takes the chip's.
  final Widget? avatar;

  /// An action chip's callback; null disables it.
  final VoidCallback? onPressed;

  /// Whether a selectable chip is selected.
  final bool selected;

  /// A selectable chip's callback, given the new state; null disables it.
  final ValueChanged<bool>? onSelected;

  /// A tag's delete callback; null draws no delete button.
  final VoidCallback? onDeleted;

  /// The delete button's tooltip and accessible name; null is Material's
  /// localized "Delete".
  final String? deleteTooltip;

  /// The face at rest (or, selected, the selected face) of a status chip;
  /// null is the scheme's.
  final Color? faceColor;

  /// The label, avatar and check colour of a status chip; null is the
  /// scheme's.
  final Color? foregroundColor;

  /// An optional focus node for an action or selectable chip.
  final FocusNode? focusNode;

  /// Whether an action or selectable chip takes focus when first built.
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    switch (_kind) {
      case _CruxChipKind.display:
        return _face(context, const CruxPressState(), semantic: true);
      case _CruxChipKind.action:
      case _CruxChipKind.selectable:
        final selectable = _kind == _CruxChipKind.selectable;
        final activate = selectable
            ? (onSelected == null ? null : () => onSelected!(!selected))
            : onPressed;
        // Off a desktop theme (a phone or tablet layout), the touch target.
        final touch = !CruxDesktopTokens.isDesktop(context);
        final margin = touch
            ? (kMinInteractiveDimension - kCruxChipTouchHeight) / 2
            : (kCruxChipTargetHeight - kCruxChipHeight) / 2;
        return CruxPressable(
          onPressed: activate,
          semanticLabel: label,
          selected: selectable ? selected : null,
          focusNode: focusNode,
          autofocus: autofocus,
          builder: (context, state) => Padding(
            padding: EdgeInsets.symmetric(vertical: margin),
            child: _face(context, state, semantic: false),
          ),
        );
    }
  }

  Widget _face(
    BuildContext context,
    CruxPressState state, {
    required bool semantic,
  }) {
    final style = CruxControlStyle.of(context);
    final desktop = CruxDesktopTokens.of(context);
    final tokens = desktop ?? const CruxDesktopTokens();
    final faceHeight = desktop == null ? kCruxChipTouchHeight : kCruxChipHeight;
    final isSelected = _kind == _CruxChipKind.selectable && selected;
    final look = cruxChipLook(
      style,
      state,
      selected: isSelected,
      faceColor: faceColor,
      foregroundColor: foregroundColor,
    );
    final leading = isSelected ? const Icon(Icons.check) : avatar;
    // One text run, the glyph inline before the label (as CruxButton), so a
    // narrow slot ellipsizes the label and an unbounded one (a Row) sizes the
    // chip to it.
    Widget body = Text.rich(
      TextSpan(
        children: <InlineSpan>[
          if (leading != null)
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Padding(
                padding: const EdgeInsetsDirectional.only(end: 4),
                child: SizedBox.square(
                  dimension: 16,
                  child: Center(
                    child: IconTheme.merge(
                      data: IconThemeData(
                        size: kCruxChipGlyphSize,
                        color: look.glyph,
                      ),
                      child: leading,
                    ),
                  ),
                ),
              ),
            ),
          TextSpan(text: label),
        ],
      ),
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
      style: style.button.copyWith(
        fontSize: tokens.secondaryFontSize,
        color: look.label,
      ),
    );
    if (semantic) {
      body = Semantics(
        container: true,
        label: label,
        child: ExcludeSemantics(child: body),
      );
    }
    final delete = onDeleted;
    return CruxFocusRing(
      focused: state.focused,
      color: style.focus,
      radius: style.radius,
      child: Container(
        height: faceHeight,
        padding: EdgeInsetsDirectional.only(
          start: kCruxChipPadding,
          end: delete == null ? kCruxChipPadding : 3,
        ),
        decoration: BoxDecoration(
          color: look.face,
          borderRadius: BorderRadius.circular(style.radius),
        ),
        // Painted over the face rather than laid out, so a bordered and an
        // unbordered chip with the same label are the same width.
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(style.radius),
          border: Border.all(color: look.border),
        ),
        child: delete == null
            ? Center(widthFactor: 1, child: body)
            : _withDelete(
                body,
                _CruxChipDeleteButton(
                  onPressed: delete,
                  tooltip:
                      deleteTooltip ??
                      MaterialLocalizations.of(context).deleteButtonTooltip,
                  color: look.glyph,
                  target: desktop == null ? kCruxChipTouchHeight : null,
                ),
              ),
      ),
    );
  }

  // The label shrinks before the delete button does in a bounded slot; in an
  // unbounded one (a Row) both take their natural width.
  static Widget _withDelete(Widget body, Widget delete) => LayoutBuilder(
    builder: (context, constraints) => Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (constraints.hasBoundedWidth) Flexible(child: body) else body,
        const SizedBox(width: 2),
        delete,
      ],
    ),
  );
}

class _CruxChipDeleteButton extends StatelessWidget {
  const _CruxChipDeleteButton({
    required this.onPressed,
    required this.tooltip,
    required this.color,
    required this.target,
  });

  final VoidCallback onPressed;
  final String tooltip;
  final Color color;

  /// The side of the square hit area around the 16 px button, off a desktop
  /// theme; null on desktop, where the button is its own target.
  final double? target;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    // The button's own node carries the tooltip as its name.
    excludeFromSemantics: true,
    child: CruxPressable(
      onPressed: onPressed,
      semanticLabel: tooltip,
      builder: (context, state) {
        final style = CruxControlStyle.of(context);
        const clear = Color(0x00000000);
        final side = target;
        final button = _button(style, state, clear);
        if (side == null) return button;
        return SizedBox.square(
          dimension: side,
          child: Center(child: button),
        );
      },
    ),
  );

  Widget _button(CruxControlStyle style, CruxPressState state, Color clear) =>
      CruxFocusRing(
        focused: state.focused,
        color: style.focus,
        radius: 2,
        child: Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            color: state.pressed
                ? style.pressed(clear)
                : state.hovered
                ? style.iconHover(clear)
                : clear,
            borderRadius: BorderRadius.circular(2),
          ),
          child: Icon(Icons.close, size: kCruxChipGlyphSize, color: color),
        ),
      );
}

/// The face, border, label and glyph colours a [CruxChip] draws in
/// [state]: [selected] for a selected selectable chip; [faceColor] and
/// [foregroundColor] are a status chip's tints.
({Color face, Color border, Color label, Color glyph}) cruxChipLook(
  CruxControlStyle style,
  CruxPressState state, {
  required bool selected,
  Color? faceColor,
  Color? foregroundColor,
}) {
  final base = faceColor ?? (selected ? style.selectedFill : style.face);
  final label = foregroundColor ?? (selected ? style.onSelected : style.label);
  final glyph =
      foregroundColor ?? (selected ? style.onSelected : style.labelSecondary);
  if (!state.enabled) {
    return (
      face: style.disabled(base),
      border: style.disabled(selected ? style.borderStrong : style.border),
      label: style.labelDisabled,
      glyph: style.labelDisabled,
    );
  }
  return (
    face: state.pressed
        ? style.pressed(base)
        : state.hovered
        ? style.hover(base)
        : base,
    border: selected || state.hovered || state.pressed
        ? style.borderStrong
        : style.border,
    label: label,
    glyph: glyph,
  );
}
