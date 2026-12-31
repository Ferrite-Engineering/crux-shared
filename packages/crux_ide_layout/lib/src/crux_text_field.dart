// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_a11y/crux_a11y.dart';
import 'package:crux_ide_layout/src/crux_button.dart'
    show kCruxButtonTouchHeight;
import 'package:crux_ide_layout/src/crux_control_style.dart';
import 'package:crux_ide_layout/src/crux_desktop_tokens.dart';
import 'package:crux_material/crux_material.dart';
import 'package:flutter/services.dart';

/// The side padding of a [CruxTextField]'s text.
const double kCruxTextFieldPadding = 8;

/// The caret width of a [CruxTextField].
const double kCruxTextFieldCursorWidth = 1.5;

/// The alpha of a [CruxTextField]'s selection over the primary colour.
const double kCruxTextFieldSelectionAlpha = 0.3;

/// The vertical padding of a multi-line [CruxTextField]'s text.
const double kCruxTextFieldMultilinePadding = 6;

/// The alpha of an inline [CruxTextField]'s placeholder over the colour of
/// its own text style.
const double kCruxTextFieldInlinePlaceholderAlpha = 0.45;

/// The gap between a [CruxTextField]'s frame and the helper or error line
/// under it.
const double kCruxTextFieldMessageGap = 4;

/// How a [CruxTextField] is drawn.
enum CruxTextFieldVariant {
  /// The owned frame: face, border, focus ring and the control height.
  framed,

  /// No face, border, ring, padding or minimum height: the text sits in its
  /// host as written, in the colour of its own style, for a field edited in
  /// place (a note on a canvas, a comment in a list row). The caret is its
  /// focus indicator, and the host's row is its target.
  inline,
}

/// The border, ring and text colours a [CruxTextField] draws for its state.
///
/// The decision is a function of the state alone, so the tests can drive it
/// without pumping a field.
({Color face, Color border, Color? ring, Color text}) cruxTextFieldLook(
  CruxControlStyle style, {
  required bool enabled,
  required bool focused,
  required bool hovered,
  required bool hasError,
}) {
  if (!enabled) {
    return (
      face: style.disabled(style.face),
      border: style.disabled(hasError ? style.error : style.border),
      ring: null,
      text: style.labelDisabled,
    );
  }
  final Color border;
  if (hasError) {
    border = style.error;
  } else if (focused) {
    border = style.focus;
  } else if (hovered) {
    border = style.borderStrong;
  } else {
    border = style.border;
  }
  return (
    face: style.face,
    border: border,
    ring: focused ? (hasError ? style.error : style.focus) : null,
    text: style.label,
  );
}

/// The Crux Desktop text field: an owned frame and focus ring around
/// Material's [TextField], which keeps doing the editing.
///
/// - **Look.** 28 px tall for a single line
///   (`CruxDesktopTokens.controlHeight`), or 24 px with [dense]; under a
///   theme without `CruxDesktopTokens` (a phone or tablet layout) a 40 px
///   frame in a 48 px target. 8 px each side of
///   the text, a 4 px radius, the neutral control face and a 1 px
///   `outlineVariant` border that lifts to `outline` on hover (one step up
///   each in high contrast). The caret is 1.5 px of the primary colour and the
///   selection the primary colour at 30 %. A multi-line field ([maxLines]
///   other than 1) grows from the same height with 6 px above and below the
///   text. Each height is a minimum: at a large text scale the frame grows
///   around the text.
/// - **Focus.** While the field holds focus (by click or by keyboard, since
///   the caret shows either way) the border turns primary and the shared ring
///   is drawn 2 px outside the frame, painted over the layout so focusing
///   never moves anything. The ring is outside the frame: a parent that clips
///   at the field's edge (a `ClipRect`, a scroll view's edge) must leave it
///   4 px of room, 5 px in high contrast (the 2.5 px stroke reaches 4.5 px
///   out).
/// - **Filling a box.** With [expands] (and [maxLines] and [minLines] null)
///   the field fills the height its parent gives it, frame and ring around
///   the whole box, with the text at the top ([textAlignVertical] moves it):
///   an editor that takes a tab. Its parent must bound the height, as for
///   [TextField.expands].
/// - **Helper.** A [helperText] is a line under the frame in the secondary
///   label colour; a screen reader hears it after the field's name, as it
///   does for Material's `InputDecoration.helperText`. A non-empty
///   [errorText] takes its place.
/// - **Error.** A non-null [errorText] draws the error border (and an error
///   ring while focused) and, when it is not empty, the message under the
///   frame; a screen reader hears it as the field's hint, as it does for
///   Material's `InputDecoration.errorText`.
/// - **Inline.** [CruxTextFieldVariant.inline] drops the face, border, ring,
///   padding and minimum height, and keeps the colour of [style]; see the
///   variant.
/// - **Editing.** Everything [TextField] does is kept: IME composition, the
///   selection toolbar, undo ([undoController]), spell check
///   ([spellCheckConfiguration]), autofill ([autofillHints]), [obscureText],
///   [maxLines], [inputFormatters], [controller] and [focusNode],
///   [onSubmitted], [onTapOutside]. Escape is never handled here, so a
///   dialog around the field still closes on it. [onFocusLost] is called
///   each time the field loses focus, however it lost it.
/// - **Screen reader.** One text field node with the text as its value,
///   named [semanticLabel] (inside a `CruxFormRow` the row's label names
///   it), [placeholder] as its hint, obscured with [obscureText]. The node
///   covers the frame between [leading] and [trailing] (a trailing button
///   stays a node of its own), so a tap-target check measures the frame,
///   not the line of text inside it.
/// - **Disabled** when [enabled] is false: the text at 38 % and the face and
///   border at half alpha.
///
/// The field fills the width its parent gives it, as [TextField] does: in a
/// `Row` give it an `Expanded` or a `SizedBox`.
class CruxTextField extends StatefulWidget {
  /// Creates a text field.
  const CruxTextField({
    this.controller,
    this.focusNode,
    this.undoController,
    this.placeholder,
    this.semanticLabel,
    this.errorText,
    this.leading,
    this.trailing,
    this.onChanged,
    this.onSubmitted,
    this.onEditingComplete,
    this.inputFormatters,
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.textAlign = TextAlign.start,
    this.style,
    this.obscureText = false,
    this.autocorrect = true,
    this.enableSuggestions = true,
    this.spellCheckConfiguration,
    this.autofillHints = const <String>[],
    this.maxLines = 1,
    this.minLines,
    this.maxLength,
    this.enabled = true,
    this.readOnly = false,
    this.autofocus = false,
    this.dense = false,
    this.expands = false,
    this.textAlignVertical,
    this.helperText,
    this.variant = CruxTextFieldVariant.framed,
    this.onFocusLost,
    this.onTapOutside,
    super.key,
  }) : assert(
         !expands || (maxLines == null && minLines == null),
         'An expanding CruxTextField takes maxLines: null and minLines: null.',
       ),
       assert(
         !expands || !obscureText,
         'An obscured CruxTextField is one line; it cannot expand.',
       );

  /// The text; null lets the field keep its own.
  final TextEditingController? controller;

  /// An optional focus node.
  final FocusNode? focusNode;

  /// An optional undo controller, for an Undo and Redo of the field's own
  /// history in a menu.
  final UndoHistoryController? undoController;

  /// The localized text shown while the field is empty.
  final String? placeholder;

  /// The accessible name. Leave it null inside a `CruxFormRow`, whose label
  /// names the field.
  final String? semanticLabel;

  /// The validation message: non-null draws the error border, and a
  /// non-empty message is shown under the field.
  final String? errorText;

  /// An optional glyph inside the frame before the text, such as a search
  /// magnifier: 16 px in the secondary label colour.
  final Widget? leading;

  /// An optional widget inside the frame after the text, such as a clear
  /// button.
  final Widget? trailing;

  /// Called with the text after each edit.
  final ValueChanged<String>? onChanged;

  /// Called with the text when the user submits it (Enter in a single-line
  /// field, or the keyboard's action button).
  final ValueChanged<String>? onSubmitted;

  /// Called when the user finishes editing, before [onSubmitted].
  final VoidCallback? onEditingComplete;

  /// Input formatters, run on each edit.
  final List<TextInputFormatter>? inputFormatters;

  /// The keyboard type.
  final TextInputType? keyboardType;

  /// The keyboard's action button.
  final TextInputAction? textInputAction;

  /// Automatic capitalization.
  final TextCapitalization textCapitalization;

  /// The text's alignment.
  final TextAlign textAlign;

  /// The text style over the default 13 px regular, such as the monospace
  /// face for a technical value. On the framed field its colour is ignored
  /// (the field's state sets it); the inline variant keeps it while enabled.
  final TextStyle? style;

  /// Whether the text is hidden, as for a password.
  final bool obscureText;

  /// Whether autocorrection is on.
  final bool autocorrect;

  /// Whether the platform's suggestions are shown.
  final bool enableSuggestions;

  /// Spell checking; null leaves it off.
  final SpellCheckConfiguration? spellCheckConfiguration;

  /// Autofill hints; empty leaves the field out of autofill.
  final Iterable<String>? autofillHints;

  /// The most lines shown; null grows without limit. Anything other than 1
  /// is a multi-line field.
  final int? maxLines;

  /// The fewest lines shown.
  final int? minLines;

  /// The most characters accepted; no counter is drawn.
  final int? maxLength;

  /// Whether the field takes input.
  final bool enabled;

  /// Whether the text can be selected and copied but not changed.
  final bool readOnly;

  /// Whether the field takes focus when first built.
  final bool autofocus;

  /// Whether the field takes the dense height of dock strips.
  final bool dense;

  /// Whether the field fills the height its parent gives it. Needs
  /// [maxLines] and [minLines] null and a parent that bounds the height.
  final bool expands;

  /// Where the text sits in a field taller than its text, such as an
  /// [expands] field; null puts it at the top.
  final TextAlignVertical? textAlignVertical;

  /// An optional localized line under the field, such as what to paste or
  /// type; a non-empty [errorText] replaces it.
  final String? helperText;

  /// The framed field or the inline one.
  final CruxTextFieldVariant variant;

  /// Called each time the field loses focus: a Tab away, a click elsewhere,
  /// a window losing focus. A host that saves on leaving the field uses it.
  final VoidCallback? onFocusLost;

  /// Called for a pointer down outside the field; null keeps [TextField]'s
  /// default (on a desktop, the field gives up focus).
  final TapRegionCallback? onTapOutside;

  @override
  State<CruxTextField> createState() => _CruxTextFieldState();
}

class _CruxTextFieldState extends State<CruxTextField> {
  FocusNode? _ownFocus;
  bool _focused = false;
  bool _hovered = false;

  FocusNode get _focus => widget.focusNode ?? (_ownFocus ??= FocusNode());

  bool get _multiline => !widget.obscureText && widget.maxLines != 1;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
    _focused = _focus.hasFocus;
  }

  @override
  void didUpdateWidget(CruxTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget.focusNode ?? _ownFocus;
    if (!identical(old, _focus)) {
      old?.removeListener(_onFocus);
      _focus.addListener(_onFocus);
      _focused = _focus.hasFocus;
    }
    if (widget.focusNode != null && _ownFocus != null) {
      _ownFocus!.dispose();
      _ownFocus = null;
    }
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocus);
    _ownFocus?.dispose();
    super.dispose();
  }

  void _onFocus() {
    final focused = _focus.hasFocus;
    if (_focused == focused) return;
    setState(() => _focused = focused);
    if (!focused) widget.onFocusLost?.call();
  }

  void _setHovered(bool value) {
    if (_hovered != value) setState(() => _hovered = value);
  }

  @override
  Widget build(BuildContext context) {
    final style = CruxControlStyle.of(context, dense: widget.dense);
    final theme = Theme.of(context);
    final touch = !CruxDesktopTokens.isDesktop(context);
    final framed = widget.variant == CruxTextFieldVariant.framed;
    final multiline = _multiline;
    final expands = widget.expands;
    final height = !framed
        ? 0.0
        : touch
        ? kCruxButtonTouchHeight
        : style.height;
    final sidePadding = framed ? kCruxTextFieldPadding : 0.0;
    final linePadding = framed && multiline
        ? kCruxTextFieldMultilinePadding
        : 0.0;
    final error = widget.errorText;
    final look = cruxTextFieldLook(
      style,
      enabled: widget.enabled,
      focused: _focused,
      hovered: _hovered,
      hasError: error != null,
    );
    // An inline field keeps the colour of its own style (a note in its
    // annotation's colour); the framed field's state sets it.
    final ownColor = framed ? null : widget.style?.color;
    final textColor = widget.enabled && ownColor != null ? ownColor : look.text;
    final text = style.value.merge(widget.style).copyWith(color: textColor);
    final Color placeholderColor;
    if (!widget.enabled) {
      placeholderColor = style.labelDisabled;
    } else if (ownColor != null) {
      placeholderColor = ownColor.withValues(
        alpha: ownColor.a * kCruxTextFieldInlinePlaceholderAlpha,
      );
    } else {
      placeholderColor = style.labelSecondary;
    }

    final field = TextField(
      controller: widget.controller,
      focusNode: _focus,
      undoController: widget.undoController,
      // Collapsed: no padding, no label, and every border off, so the
      // theme's field decoration (its outline, fill and 28 px minimum) never
      // draws a second frame inside this one.
      decoration:
          InputDecoration.collapsed(
            hintText: widget.placeholder,
            hintStyle: text.copyWith(color: placeholderColor),
            constraints: const BoxConstraints(),
          ).copyWith(
            enabledBorder: InputBorder.none,
            disabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            errorBorder: InputBorder.none,
            focusedErrorBorder: InputBorder.none,
          ),
      style: text,
      cursorColor: style.focus,
      cursorWidth: kCruxTextFieldCursorWidth,
      onChanged: widget.onChanged,
      onSubmitted: widget.onSubmitted,
      onEditingComplete: widget.onEditingComplete,
      inputFormatters: widget.inputFormatters,
      keyboardType: widget.keyboardType,
      textInputAction: widget.textInputAction,
      textCapitalization: widget.textCapitalization,
      textAlign: widget.textAlign,
      obscureText: widget.obscureText,
      autocorrect: widget.autocorrect,
      enableSuggestions: widget.enableSuggestions,
      spellCheckConfiguration: widget.spellCheckConfiguration,
      autofillHints: widget.autofillHints,
      maxLines: widget.obscureText ? 1 : widget.maxLines,
      minLines: widget.minLines,
      expands: expands,
      textAlignVertical: widget.textAlignVertical,
      onTapOutside: widget.onTapOutside,
      maxLength: widget.maxLength,
      maxLengthEnforcement: widget.maxLength == null
          ? null
          : MaxLengthEnforcement.enforced,
      buildCounter: _noCounter,
      enabled: widget.enabled,
      readOnly: widget.readOnly,
      autofocus: widget.autofocus,
    );

    final leading = widget.leading;
    final trailing = widget.trailing;
    final helper = widget.helperText;
    final showsError = error != null && error.isNotEmpty;
    final showsHelper = !showsError && helper != null && helper.isNotEmpty;

    // The field's cell: the text with the frame's padding around it, at
    // least the frame's height. The padding is inside the cell rather than
    // on the frame, so the cell, and with it the field's semantics node, is
    // the whole frame between the leading and trailing widgets: a tap-target
    // check measures the frame, not the line of text.
    Widget cell = Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        leading == null ? sidePadding : 6,
        linePadding,
        trailing == null ? sidePadding : 4,
        linePadding,
      ),
      child: TextSelectionTheme(
        data: theme.textSelectionTheme.copyWith(
          cursorColor: style.focus,
          selectionColor: style.focus.withValues(
            alpha: kCruxTextFieldSelectionAlpha,
          ),
        ),
        child: field,
      ),
    );
    if (!expands) {
      cell = ConstrainedBox(
        // A minimum, never a fixed height: at a large text scale the frame
        // grows around the text rather than letting it paint over the
        // border.
        constraints: BoxConstraints(minHeight: height),
        child: Align(
          alignment: multiline
              ? AlignmentDirectional.topStart
              : AlignmentDirectional.centerStart,
          heightFactor: 1,
          child: cell,
        ),
      );
    }

    // One text field node: the name, the helper and the error join the
    // field's own node (value, obscured, focus) rather than sitting beside
    // it. The helper follows the name, as Material's helper text does.
    final label = <String>[
      if (widget.semanticLabel case final String name when name.isNotEmpty)
        name,
      if (showsHelper) helper,
    ].join('\n');
    final named = MergeSemantics(
      child: Semantics(
        label: label.isEmpty ? null : label,
        hint: showsError ? error : null,
        child: cell,
      ),
    );

    // A multi-line field's glyph and trailing widget sit at its first line.
    Widget side(Widget child) => multiline
        ? Padding(
            padding: EdgeInsets.only(top: linePadding),
            child: Align(
              alignment: AlignmentDirectional.topCenter,
              widthFactor: 1,
              heightFactor: 1,
              child: child,
            ),
          )
        : child;

    // Always a Row, with the field keyed inside it: a leading or trailing
    // widget that comes and goes (a clear button shown only while there is
    // text) never moves the field's element, so its focus, IME composition
    // and own controller survive.
    final content = Row(
      crossAxisAlignment: expands
          ? CrossAxisAlignment.stretch
          : multiline
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: <Widget>[
        if (leading != null) ...<Widget>[
          SizedBox(width: sidePadding),
          side(
            IconTheme.merge(
              data: IconThemeData(size: 16, color: style.labelSecondary),
              child: leading,
            ),
          ),
        ],
        Expanded(key: const ValueKey<String>('crux-text-field'), child: named),
        if (trailing != null) ...<Widget>[
          side(trailing),
          SizedBox(width: sidePadding),
        ],
      ],
    );

    final frame = CruxFocusRing(
      focused: framed && look.ring != null,
      color: look.ring ?? style.focus,
      radius: style.radius,
      child: Container(
        constraints: BoxConstraints(minHeight: height),
        // An expanding field fills its box; any other takes its content's
        // height, at least the frame's.
        alignment: expands
            ? null
            : multiline
            ? AlignmentDirectional.topStart
            : AlignmentDirectional.centerStart,
        decoration: framed
            ? BoxDecoration(
                color: look.face,
                borderRadius: BorderRadius.circular(style.radius),
              )
            : null,
        // Painted over the face rather than laid out, so focus and error
        // change no metric of the text.
        foregroundDecoration: framed
            ? BoxDecoration(
                borderRadius: BorderRadius.circular(style.radius),
                border: Border.all(color: look.border),
              )
            : null,
        child: content,
      ),
    );

    // The whole frame is the field: a click in the padding focuses it, and
    // counts as inside the field's tap region, so it does not unfocus it. On
    // a desktop layout the click focuses on the way down, as the editor does;
    // on a touch layout only a completed tap focuses, as Material's field
    // does, so a scroll or a long press that starts on the field never raises
    // the soft keyboard. The tap loses the arena to the editor's own gestures
    // and to a trailing button, so it acts in the padding only.
    final focusing = touch
        ? GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTap: widget.enabled ? _focus.requestFocus : null,
            child: frame,
          )
        : Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: widget.enabled ? (_) => _focus.requestFocus() : null,
            child: frame,
          );
    Widget target = TextFieldTapRegion(
      child: MouseRegion(
        cursor: widget.enabled
            ? SystemMouseCursors.text
            : SystemMouseCursors.basic,
        onEnter: (_) => _setHovered(true),
        onExit: (_) => _setHovered(false),
        child: focusing,
      ),
    );
    if (touch && framed) {
      target = Padding(
        padding: const EdgeInsets.symmetric(
          vertical: (kMinInteractiveDimension - kCruxButtonTouchHeight) / 2,
        ),
        child: target,
      );
    }

    // The message sits under the frame as a later sibling, so it appearing
    // or going never rebuilds the field's element: an IME composition and
    // the focus survive validation. It is read with the field's node (the
    // error as its hint, the helper after its name), never as a second node.
    final message = showsError
        ? (error, style.error)
        : showsHelper
        ? (helper, style.labelSecondary)
        : null;
    return Column(
      mainAxisSize: expands ? MainAxisSize.max : MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (expands) Expanded(child: target) else target,
        if (message case (final String line, final Color color))
          Padding(
            padding: const EdgeInsets.only(top: kCruxTextFieldMessageGap),
            child: ExcludeSemantics(
              child: Text(
                line,
                style: theme.textTheme.bodySmall?.copyWith(color: color),
              ),
            ),
          ),
      ],
    );
  }
}

Widget? _noCounter(
  BuildContext context, {
  required int currentLength,
  required int? maxLength,
  required bool isFocused,
}) => null;

/// The [CruxTextField] of a [Form]: validation, saving and reset, with the
/// error message under the field and the error border on it.
///
/// Use it where a `TextFormField` took a validator or sat in a form that is
/// saved or reset; elsewhere a [CruxTextField] is enough. Give it a
/// [controller] or an [initialValue], not both. Reset restores the
/// [initialValue], or with a [controller] the text it held when the field was
/// created (or when it was given that controller), however often the host
/// rebuilds in between.
class CruxTextFormField extends FormField<String> {
  /// Creates a form field.
  CruxTextFormField({
    this.controller,
    String? initialValue,
    FocusNode? focusNode,
    String? placeholder,
    String? semanticLabel,
    Widget? leading,
    Widget? trailing,
    this.onChanged,
    ValueChanged<String>? onFieldSubmitted,
    VoidCallback? onEditingComplete,
    super.onSaved,
    super.validator,
    super.autovalidateMode,
    super.enabled,
    List<TextInputFormatter>? inputFormatters,
    TextInputType? keyboardType,
    TextInputAction? textInputAction,
    TextStyle? style,
    bool obscureText = false,
    bool autocorrect = true,
    bool enableSuggestions = true,
    Iterable<String>? autofillHints = const <String>[],
    int? maxLines = 1,
    int? minLines,
    int? maxLength,
    bool readOnly = false,
    bool autofocus = false,
    bool dense = false,
    super.key,
  }) : assert(
         initialValue == null || controller == null,
         'Give a CruxTextFormField a controller or an initialValue, not both.',
       ),
       super(
         initialValue: controller?.text ?? initialValue ?? '',
         builder: (field) {
           final state = field as _CruxTextFormFieldState;
           return CruxTextField(
             controller: state._effectiveController,
             focusNode: focusNode,
             placeholder: placeholder,
             semanticLabel: semanticLabel,
             errorText: field.errorText,
             leading: leading,
             trailing: trailing,
             onChanged: onChanged,
             onSubmitted: onFieldSubmitted,
             onEditingComplete: onEditingComplete,
             inputFormatters: inputFormatters,
             keyboardType: keyboardType,
             textInputAction: textInputAction,
             style: style,
             obscureText: obscureText,
             autocorrect: autocorrect,
             enableSuggestions: enableSuggestions,
             autofillHints: autofillHints,
             maxLines: maxLines,
             minLines: minLines,
             maxLength: maxLength,
             enabled: field.widget.enabled,
             readOnly: readOnly,
             autofocus: autofocus,
             dense: dense,
           );
         },
       );

  /// The text; null lets the field keep its own, starting at the initial
  /// value.
  final TextEditingController? controller;

  /// Called with the text after each edit by the user.
  final ValueChanged<String>? onChanged;

  @override
  FormFieldState<String> createState() => _CruxTextFormFieldState();
}

class _CruxTextFormFieldState extends FormFieldState<String> {
  TextEditingController? _own;

  /// A given controller's text when the field took it. The widget's
  /// `initialValue` cannot hold it: the constructor reads the controller's
  /// current text again on every rebuild of the host.
  String _controllerStart = '';

  CruxTextFormField get _field => super.widget as CruxTextFormField;

  TextEditingController get _effectiveController => _field.controller ?? _own!;

  String get _resetText =>
      _field.controller == null ? widget.initialValue ?? '' : _controllerStart;

  @override
  void initState() {
    super.initState();
    if (_field.controller case final TextEditingController given) {
      _controllerStart = given.text;
    } else {
      _own = TextEditingController(text: widget.initialValue);
    }
    _effectiveController.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(CruxTextFormField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_field.controller == oldWidget.controller) return;
    (oldWidget.controller ?? _own)?.removeListener(_onControllerChanged);
    if (oldWidget.controller != null && _field.controller == null) {
      _own = TextEditingController(text: oldWidget.controller!.text);
    }
    if (_field.controller != null) {
      _controllerStart = _field.controller!.text;
      setValue(_field.controller!.text);
      if (oldWidget.controller == null) {
        _own?.dispose();
        _own = null;
      }
    }
    _effectiveController.addListener(_onControllerChanged);
  }

  @override
  void dispose() {
    _effectiveController.removeListener(_onControllerChanged);
    _own?.dispose();
    super.dispose();
  }

  @override
  void didChange(String? value) {
    super.didChange(value);
    if (_effectiveController.text != value) {
      _effectiveController.text = value ?? '';
    }
  }

  @override
  void reset() {
    final text = _resetText;
    // The controller first; the base reset then clears the interaction its
    // listener recorded, and takes the widget's initial value, which with a
    // controller is the text as of the last rebuild, so the value is set to
    // the start text after it.
    _effectiveController.value = TextEditingValue(text: text);
    super.reset();
    setValue(text);
  }

  void _onControllerChanged() {
    // The controller's text is the field's value, whether the user typed it
    // or the host set it.
    if (_effectiveController.text != value) {
      didChange(_effectiveController.text);
    }
  }
}
