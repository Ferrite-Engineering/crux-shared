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
/// - **Error.** A non-null [errorText] draws the error border (and an error
///   ring while focused) and, when it is not empty, the message under the
///   frame; a screen reader hears it as the field's hint, as it does for
///   Material's `InputDecoration.errorText`.
/// - **Editing.** Everything [TextField] does is kept: IME composition, the
///   selection toolbar, undo ([undoController]), spell check
///   ([spellCheckConfiguration]), autofill ([autofillHints]), [obscureText],
///   [maxLines], [inputFormatters], [controller] and [focusNode],
///   [onSubmitted]. Escape is never handled here, so a dialog around the
///   field still closes on it.
/// - **Screen reader.** One text field node with the text as its value,
///   named [semanticLabel] (inside a `CruxFormRow` the row's label names
///   it), [placeholder] as its hint, obscured with [obscureText].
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
    super.key,
  });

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
  /// face for a technical value. Its colour is ignored: the field's state
  /// sets it.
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
    if (_focused != _focus.hasFocus) setState(() => _focused = _focus.hasFocus);
  }

  void _setHovered(bool value) {
    if (_hovered != value) setState(() => _hovered = value);
  }

  @override
  Widget build(BuildContext context) {
    final style = CruxControlStyle.of(context, dense: widget.dense);
    final theme = Theme.of(context);
    final touch = !CruxDesktopTokens.isDesktop(context);
    final height = touch ? kCruxButtonTouchHeight : style.height;
    final error = widget.errorText;
    final look = cruxTextFieldLook(
      style,
      enabled: widget.enabled,
      focused: _focused,
      hovered: _hovered,
      hasError: error != null,
    );
    final text = style.value.merge(widget.style).copyWith(color: look.text);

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
            hintStyle: text.copyWith(
              color: widget.enabled
                  ? style.labelSecondary
                  : style.labelDisabled,
            ),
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
      maxLength: widget.maxLength,
      maxLengthEnforcement: widget.maxLength == null
          ? null
          : MaxLengthEnforcement.enforced,
      buildCounter: _noCounter,
      enabled: widget.enabled,
      readOnly: widget.readOnly,
      autofocus: widget.autofocus,
    );

    // One text field node: the name and the error join the field's own node
    // (value, obscured, focus) rather than sitting beside it.
    final named = MergeSemantics(
      child: Semantics(
        label: widget.semanticLabel,
        hint: error == null || error.isEmpty ? null : error,
        child: TextSelectionTheme(
          data: theme.textSelectionTheme.copyWith(
            cursorColor: style.focus,
            selectionColor: style.focus.withValues(
              alpha: kCruxTextFieldSelectionAlpha,
            ),
          ),
          child: field,
        ),
      ),
    );

    // Always a Row, with the field keyed inside it: a leading or trailing
    // widget that comes and goes (a clear button shown only while there is
    // text) never moves the field's element, so its focus, IME composition
    // and own controller survive.
    final content = Row(
      crossAxisAlignment: _multiline
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: <Widget>[
        if (widget.leading case final Widget leading) ...<Widget>[
          IconTheme.merge(
            data: IconThemeData(size: 16, color: style.labelSecondary),
            child: leading,
          ),
          const SizedBox(width: 6),
        ],
        Expanded(key: const ValueKey<String>('crux-text-field'), child: named),
        if (widget.trailing case final Widget trailing) ...<Widget>[
          const SizedBox(width: 4),
          trailing,
        ],
      ],
    );

    final frame = CruxFocusRing(
      focused: look.ring != null,
      color: look.ring ?? style.focus,
      radius: style.radius,
      child: Container(
        // A minimum, never a fixed height: at a large text scale the frame
        // grows around the text rather than letting it paint over the border.
        constraints: BoxConstraints(minHeight: height),
        padding: EdgeInsets.symmetric(
          horizontal: kCruxTextFieldPadding,
          vertical: _multiline ? kCruxTextFieldMultilinePadding : 0,
        ),
        alignment: _multiline
            ? AlignmentDirectional.topStart
            : AlignmentDirectional.centerStart,
        decoration: BoxDecoration(
          color: look.face,
          borderRadius: BorderRadius.circular(style.radius),
        ),
        // Painted over the face rather than laid out, so focus and error
        // change no metric of the text.
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(style.radius),
          border: Border.all(color: look.border),
        ),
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
    if (touch) {
      target = Padding(
        padding: const EdgeInsets.symmetric(
          vertical: (kMinInteractiveDimension - kCruxButtonTouchHeight) / 2,
        ),
        child: target,
      );
    }

    // The message sits under the frame as a later sibling, so it appearing
    // or going never rebuilds the field's element: an IME composition and
    // the focus survive validation.
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        target,
        if (error != null && error.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: ExcludeSemantics(
              child: Text(
                error,
                style: theme.textTheme.bodySmall?.copyWith(color: style.error),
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
