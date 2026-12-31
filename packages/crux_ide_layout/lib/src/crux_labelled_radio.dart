// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_ide_layout/src/crux_checkbox.dart';
import 'package:crux_ide_layout/src/crux_control_style.dart';
import 'package:crux_ide_layout/src/crux_desktop_tokens.dart';
import 'package:crux_material/crux_material.dart';
import 'package:flutter/foundation.dart';

/// The gap between a [CruxLabelledRadio]'s radio and its text.
const double kCruxLabelledRadioGap = 8;

/// One labelled choice of a [RadioGroup]: a [CruxRadio] with its [title]
/// (and an optional [subtitle]) after it, drawn by the suite where
/// Material's `RadioListTile` was.
///
/// - **Look.** The 16 px radio, 8 px, then the title in the 13 px control
///   text and the subtitle under it in the 12 px secondary colour, each
///   wrapping; 4 px above and below. Under a theme without
///   `CruxDesktopTokens` (a phone or tablet layout) the radio sits in its
///   48 px target and the text lines up with its middle.
/// - **Pointer.** A click anywhere on the row chooses [value], as the tile
///   did; choosing the value already chosen does nothing. The click cursor
///   on Windows and Linux, the arrow on macOS.
/// - **Keyboard.** The radio carries it: the group is one Tab stop, the
///   arrow keys move the choice, Space and Enter choose. The text is no
///   Tab stop.
/// - **Screen reader.** One radio button per choice, named by the title
///   (then the subtitle, after a full stop) and checked when chosen; the
///   visible text adds no node of its own.
/// - **Disabled** when [enabled] is false: the text at 38 %, clicks
///   ignored, and the radio skipped by Tab and the arrows.
class CruxLabelledRadio<T> extends StatelessWidget {
  /// Creates the choice of [value].
  const CruxLabelledRadio({
    required this.value,
    required this.title,
    this.subtitle,
    this.enabled = true,
    this.focusNode,
    this.autofocus = false,
    super.key,
  });

  /// The value this choice stands for.
  final T value;

  /// The localized choice text, also the radio's accessible name.
  final String title;

  /// An optional localized second line, such as what the choice costs.
  final String? subtitle;

  /// Whether the choice takes input.
  final bool enabled;

  /// An optional focus node for the radio.
  final FocusNode? focusNode;

  /// Whether the radio takes focus when first built.
  final bool autofocus;

  /// The radio's accessible name: the title, then the subtitle.
  String get _semanticLabel {
    final second = subtitle;
    return second == null || second.isEmpty ? title : '$title. $second';
  }

  @override
  Widget build(BuildContext context) {
    final style = CruxControlStyle.of(context);
    final desktop = CruxDesktopTokens.of(context);
    final tokens = desktop ?? const CruxDesktopTokens();
    final group = RadioGroup.maybeOf<T>(context);
    final interactive = enabled && group != null;
    final mac = defaultTargetPlatform == TargetPlatform.macOS;
    final second = subtitle;
    final text = ExcludeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            title,
            style: style.value.copyWith(
              color: enabled ? style.label : style.labelDisabled,
            ),
          ),
          if (second != null && second.isNotEmpty)
            Text(
              second,
              style: style.value.copyWith(
                fontSize: tokens.secondaryFontSize,
                color: enabled ? style.labelSecondary : style.labelDisabled,
              ),
            ),
        ],
      ),
    );
    final row = Padding(
      padding: EdgeInsets.symmetric(vertical: desktop == null ? 0 : 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          CruxRadio<T>(
            value: value,
            enabled: enabled,
            semanticLabel: _semanticLabel,
            focusNode: focusNode,
            autofocus: autofocus,
          ),
          const SizedBox(width: kCruxLabelledRadioGap),
          Expanded(
            child: Padding(
              // On desktop the 16 px radio lines up with the title's first
              // line; off it the radio sits in a 48 px target, so the text
              // drops to its middle.
              padding: EdgeInsets.only(top: desktop == null ? 14 : 0),
              child: text,
            ),
          ),
        ],
      ),
    );
    return MouseRegion(
      cursor: interactive && !mac
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        // The radio carries the tap action for a screen reader.
        excludeFromSemantics: true,
        onTap: interactive
            ? () {
                if (group.groupValue != value) group.onChanged(value);
              }
            : null,
        child: row,
      ),
    );
  }
}
