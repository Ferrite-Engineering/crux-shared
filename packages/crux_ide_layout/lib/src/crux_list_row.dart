// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_a11y/crux_a11y.dart';
import 'package:crux_ide_layout/src/crux_control_style.dart';
import 'package:crux_ide_layout/src/crux_desktop_tokens.dart';
import 'package:crux_material/crux_material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The narrowest a [CruxListRow]'s leading slot is.
const double kCruxListRowLeadingWidth = 20;

/// The leading glyph size of a [CruxListRow].
const double kCruxListRowGlyphSize = 16;

/// The gap between a [CruxListRow]'s leading, text and trailing parts.
const double kCruxListRowGap = 8;

/// The height of a one-line [CruxListRow] under a theme without
/// `CruxDesktopTokens` (a phone or tablet layout): the touch target,
/// `kMinInteractiveDimension`, as Material's one-line `ListTile`.
const double kCruxListRowTouchHeight = 48;

/// The height of a two-line [CruxListRow] under a theme without
/// `CruxDesktopTokens`, as Material's two-line `ListTile`.
const double kCruxListRowTouchTwoLineHeight = 64;

/// The Crux Desktop list row, drawn by the suite rather than Material's
/// `ListTile`.
///
/// - **Look.** 24 px for one line (`CruxDesktopTokens.rowHeight`), 40 px
///   with a [subtitle] (`CruxDesktopTokens.twoLineRowHeight`), taller only
///   when the platform's text scale needs it. Under a theme without
///   `CruxDesktopTokens` (a phone or tablet layout) the touch heights:
///   48 px for one line ([kCruxListRowTouchHeight]), 64 px with a subtitle
///   ([kCruxListRowTouchTwoLineHeight]), the whole height the tap target.
///   The title is 13 px `onSurface`, the subtitle 12 px `onSurfaceVariant`,
///   each one line, ellipsized. A [leading] glyph of 16 px in a slot at
///   least 20 px wide; [trailing] at the end, whose text and glyphs take
///   the subtitle's style unless they draw their own; 8 px between the parts
///   and 8 px each side ([padding]). No border: a list of rows reads as one
///   surface. A tappable row takes a 6 % `onSurface` overlay on hover and
///   12 % on press; a [selected] row the selected segment's fill.
/// - **Keyboard.** A row with [onTap] is a Tab stop; Space and Enter
///   activate it. The focus ring shows on keyboard focus only, inside the
///   row, where a neighbour or a scroll view cannot cover it. A row
///   without [onTap] is no Tab stop; its trailing controls keep theirs.
/// - **Pointer.** The click cursor on Windows and Linux, the arrow on macOS.
/// - **Screen reader.** One node per row: the title and subtitle are read
///   together; a button when [onTap] is given; selected when [selected]. A
///   trailing control keeps its own node.
/// - **Disabled** when [enabled] is false: the text, the leading glyph and
///   a trailing value or glyph at 38 %, no hover, no focus, no tap.
class CruxListRow extends StatefulWidget {
  /// Creates a row.
  const CruxListRow({
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.selected = false,
    this.onTap,
    this.enabled = true,
    this.padding = const EdgeInsets.symmetric(horizontal: kCruxListRowGap),
    this.focusNode,
    this.autofocus = false,
    super.key,
  });

  /// The first line, normally a [Text].
  final Widget title;

  /// The second line, normally a [Text]; makes the row two-line.
  final Widget? subtitle;

  /// A glyph before the text, normally an [Icon]; an [Icon] with no size or
  /// colour of its own takes the row's.
  final Widget? leading;

  /// A widget at the end: a value, a glyph or a control. A [Text] or an
  /// [Icon] with no style of its own takes the subtitle's size and colour
  /// (the 16 px glyph size for an [Icon]), so it follows the selected and
  /// disabled states; a control that draws its own colours keeps them.
  final Widget? trailing;

  /// Whether the row is the selected one.
  final bool selected;

  /// Called on a click, Space or Enter; null makes the row inert.
  final VoidCallback? onTap;

  /// Whether the row can be used.
  final bool enabled;

  /// The space before the leading part and after the trailing part.
  final EdgeInsetsGeometry padding;

  /// An optional focus node for a tappable row.
  final FocusNode? focusNode;

  /// Whether a tappable row takes focus when first built.
  final bool autofocus;

  @override
  State<CruxListRow> createState() => _CruxListRowState();
}

class _CruxListRowState extends State<CruxListRow> {
  bool _pressed = false;
  bool _hovered = false;
  bool _focused = false;

  bool get _interactive => widget.onTap != null && widget.enabled;

  @override
  void didUpdateWidget(CruxListRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_interactive) _pressed = false;
  }

  void _activate() {
    if (!_interactive) return;
    widget.onTap!();
  }

  @override
  Widget build(BuildContext context) {
    final interactive = _interactive;
    final state = CruxPressState(
      pressed: _pressed && interactive,
      hovered: _hovered && interactive,
      focused: _focused && interactive,
      enabled: widget.enabled,
    );
    final style = CruxControlStyle.of(context);
    final desktop = CruxDesktopTokens.of(context);
    final tokens = desktop ?? const CruxDesktopTokens();
    final look = cruxListRowLook(style, state, selected: widget.selected);
    final twoLine = widget.subtitle != null;
    // Off a desktop theme (a phone or tablet layout), the touch heights.
    final minHeight = desktop == null
        ? (twoLine ? kCruxListRowTouchTwoLineHeight : kCruxListRowTouchHeight)
        : (twoLine ? tokens.twoLineRowHeight : tokens.rowHeight);
    final mac = defaultTargetPlatform == TargetPlatform.macOS;
    final secondaryText = style.value.copyWith(
      fontSize: tokens.secondaryFontSize,
      color: look.secondary,
    );
    final secondaryGlyph = IconThemeData(
      size: kCruxListRowGlyphSize,
      color: look.secondary,
    );

    final text = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        DefaultTextStyle(
          style: style.value.copyWith(color: look.title),
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          child: widget.title,
        ),
        if (twoLine)
          DefaultTextStyle(
            style: secondaryText,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            child: widget.subtitle!,
          ),
      ],
    );

    final row = CruxFocusRing(
      focused: state.focused,
      color: style.focus,
      radius: style.radius,
      inset: true,
      child: Container(
        constraints: BoxConstraints(minHeight: minHeight),
        padding: widget.padding,
        color: look.face,
        // The row centres its parts in the held height; no Align, which
        // would stretch the row to a bounded parent's height.
        child: Row(
          children: <Widget>[
            if (widget.leading != null) ...<Widget>[
              ConstrainedBox(
                constraints: const BoxConstraints(
                  minWidth: kCruxListRowLeadingWidth,
                ),
                child: IconTheme.merge(
                  data: secondaryGlyph,
                  child: Center(widthFactor: 1, child: widget.leading),
                ),
              ),
              const SizedBox(width: kCruxListRowGap),
            ],
            Expanded(child: text),
            if (widget.trailing != null) ...<Widget>[
              const SizedBox(width: kCruxListRowGap),
              // A trailing value or glyph follows the row's state like the
              // subtitle; a control that draws its own colours ignores both.
              IconTheme.merge(
                data: secondaryGlyph,
                child: DefaultTextStyle.merge(
                  style: secondaryText,
                  child: widget.trailing!,
                ),
              ),
            ],
          ],
        ),
      ),
    );

    final tappable = widget.onTap != null;
    return Semantics(
      container: true,
      button: tappable ? true : null,
      enabled: tappable ? widget.enabled : null,
      selected: widget.selected ? true : null,
      onTap: interactive ? _activate : null,
      child: FocusableActionDetector(
        focusNode: widget.focusNode,
        autofocus: widget.autofocus,
        enabled: interactive,
        mouseCursor: interactive && !mac
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.numpadEnter): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _activate();
              return null;
            },
          ),
        },
        onShowFocusHighlight: (value) => setState(() => _focused = value),
        onShowHoverHighlight: (value) => setState(() => _hovered = value),
        // The tap action is the row node's; the text merges into it, and a
        // trailing control keeps its own node.
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTapDown: interactive
              ? (_) => setState(() => _pressed = true)
              : null,
          onTapUp: interactive ? (_) => setState(() => _pressed = false) : null,
          onTapCancel: interactive
              ? () => setState(() => _pressed = false)
              : null,
          onTap: interactive ? _activate : null,
          child: row,
        ),
      ),
    );
  }
}

/// The face, title and secondary (subtitle and leading glyph) colours a
/// [CruxListRow] draws in [state].
({Color face, Color title, Color secondary}) cruxListRowLook(
  CruxControlStyle style,
  CruxPressState state, {
  required bool selected,
}) {
  const clear = Color(0x00000000);
  final base = selected ? style.selectedFill : clear;
  if (!state.enabled) {
    return (
      face: selected ? style.disabled(base) : clear,
      title: style.labelDisabled,
      secondary: style.labelDisabled,
    );
  }
  return (
    face: state.pressed
        ? style.pressed(base)
        : state.hovered
        ? style.hover(base)
        : base,
    title: selected ? style.onSelected : style.label,
    secondary: selected ? style.onSelected : style.labelSecondary,
  );
}
