// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_a11y/src/crux_pressable.dart';
import 'package:crux_material/crux_material.dart';

/// The height of a Crux Desktop slider: the overlay box the thumb and its
/// ring sit in, which also insets the track by half of it at each end.
const double kCruxSliderHeight = 24;

/// The thumb radius of a Crux Desktop slider (a 12 px thumb).
const double kCruxSliderThumbRadius = 6;

/// A [Slider] that stays accessible inside dialogs and pushed routes, and
/// draws the Crux Desktop focus ring under the desktop theme.
///
/// **Hosting.** [Slider] always wraps its value indicator in an
/// `OverlayPortal`, whatever [Slider.showValueIndicator] says. When the slider
/// sits in a pushed route the overlay child is serialized as a semantics node
/// that no parent claims, and the desktop accessibility bridge rejects the
/// whole update — from then on a screen reader keeps describing the screen as
/// it was before the dialog opened (flutter/flutter#190357). Hosting the
/// slider in its own [Overlay] keeps the portal's child inside the slider's
/// own semantics subtree, which removes the orphan without changing how the
/// slider looks, focuses or announces. The overlay is sized to the slider and
/// does not clip, so the value indicator still paints above the track.
///
/// **Look.** Under a theme whose `sliderTheme` uses [CruxSliderOverlayShape]
/// (the Crux Desktop theme installs it), the slider draws the shared focus
/// ring around its thumb on keyboard focus (a click or a drag never focuses
/// it), in place of Material's translucent focus disc. While the pointer is
/// over the thumb a 6 % `onSurface` disc sits behind it, 12 % while dragged.
/// The ring is 1.5 px, or 2.5 px when the platform asks for high contrast.
/// Under any other theme (a phone or tablet layout) the slider is
/// Material's, unchanged.
///
/// **Keyboard and screen reader** are [Slider]'s: a Tab stop, the arrow keys
/// step it, and its node is a slider with increase and decrease actions.
class CruxSlider extends StatelessWidget {
  /// Creates a slider that is safe to host in a dialog or pushed route.
  const CruxSlider({
    required this.value,
    required this.onChanged,
    super.key,
    this.onChangeStart,
    this.onChangeEnd,
    this.min = 0.0,
    this.max = 1.0,
    this.divisions,
    this.label,
    this.activeColor,
    this.inactiveColor,
    this.thumbColor,
    this.semanticFormatterCallback,
    this.focusNode,
    this.autofocus = false,
  });

  /// See [Slider.value].
  final double value;

  /// See [Slider.onChanged].
  final ValueChanged<double>? onChanged;

  /// See [Slider.onChangeStart].
  final ValueChanged<double>? onChangeStart;

  /// See [Slider.onChangeEnd].
  final ValueChanged<double>? onChangeEnd;

  /// See [Slider.min].
  final double min;

  /// See [Slider.max].
  final double max;

  /// See [Slider.divisions].
  final int? divisions;

  /// See [Slider.label].
  final String? label;

  /// See [Slider.activeColor].
  final Color? activeColor;

  /// See [Slider.inactiveColor].
  final Color? inactiveColor;

  /// See [Slider.thumbColor].
  final Color? thumbColor;

  /// See [Slider.semanticFormatterCallback].
  final SemanticFormatterCallback? semanticFormatterCallback;

  /// See [Slider.focusNode].
  final FocusNode? focusNode;

  /// See [Slider.autofocus].
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final sliderTheme = SliderTheme.of(context);
    final shape = sliderTheme.overlayShape;
    Widget slider = Slider(
      value: value,
      onChanged: onChanged,
      onChangeStart: onChangeStart,
      onChangeEnd: onChangeEnd,
      min: min,
      max: max,
      divisions: divisions,
      label: label,
      activeColor: activeColor,
      inactiveColor: inactiveColor,
      thumbColor: thumbColor,
      semanticFormatterCallback: semanticFormatterCallback,
      focusNode: focusNode,
      autofocus: autofocus,
      // The slider's focused state is its keyboard focus highlight (a click
      // or a drag does not focus it), so the ring is keyboard-only.
      overlayColor: shape is CruxSliderOverlayShape
          ? WidgetStateProperty.resolveWith(
              (states) => cruxSliderOverlayColor(
                Theme.of(context).colorScheme,
                states,
              ),
            )
          : null,
    );
    if (shape is CruxSliderOverlayShape) {
      // The ring width follows the platform's high contrast, as every owned
      // control's does, whichever theme slot the app chose.
      slider = SliderTheme(
        data: sliderTheme.copyWith(
          overlayShape: CruxSliderOverlayShape(
            thumbRadius: shape.thumbRadius,
            height: shape.height,
            ringWidth: cruxFocusRingWidth(context),
          ),
        ),
        child: slider,
      );
    }
    return Overlay.wrap(
      alwaysSizeToContent: true,
      clipBehavior: Clip.none,
      child: slider,
    );
  }
}

/// The overlay colour a Crux Desktop slider resolves for [states]: the focus
/// ring's `primary` (opaque, so [CruxSliderOverlayShape] draws a ring) while
/// focused; `onSurface` at 12 % while dragged and 6 % while hovered
/// (translucent, drawn as a disc); otherwise nothing. A drag wins over focus.
Color cruxSliderOverlayColor(ColorScheme scheme, Set<WidgetState> states) {
  const clear = Color(0x00000000);
  if (states.contains(WidgetState.disabled)) return clear;
  if (states.contains(WidgetState.dragged)) {
    return scheme.onSurface.withValues(alpha: 0.12);
  }
  if (states.contains(WidgetState.focused)) {
    return scheme.primary.withValues(alpha: 1);
  }
  if (states.contains(WidgetState.hovered)) {
    return scheme.onSurface.withValues(alpha: 0.06);
  }
  return clear;
}

/// The Crux Desktop slider overlay: the shared focus ring around the thumb
/// when the slider's overlay colour is opaque, a disc of the overlay colour
/// behind the thumb when it is translucent, nothing when it is clear.
///
/// The Crux Desktop theme puts it in its `sliderTheme`; its presence there
/// is what tells [CruxSlider] it is under the desktop layer. Its preferred
/// size, [height] square, is the slider's height and insets the track by
/// half of it at each end.
@immutable
class CruxSliderOverlayShape extends SliderComponentShape {
  /// Creates the shape.
  const CruxSliderOverlayShape({
    this.thumbRadius = kCruxSliderThumbRadius,
    this.height = kCruxSliderHeight,
    this.ringWidth = 1.5,
  });

  /// The radius of the thumb the ring goes around.
  final double thumbRadius;

  /// The side of the overlay box: the slider's height.
  final double height;

  /// The ring's stroke width: 1.5 px, 2.5 px in high contrast.
  final double ringWidth;

  /// The radius of the ring's stroke centre: [kCruxFocusRingGap] outside the
  /// thumb.
  double get ringRadius => thumbRadius + kCruxFocusRingGap + ringWidth / 2;

  /// The radius of the hover and drag disc.
  double get discRadius => thumbRadius + 4;

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => Size.square(height);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final color = sliderTheme.overlayColor;
    if (color == null || color.a == 0) return;
    final canvas = context.canvas;
    if (color.a >= 1) {
      canvas.drawCircle(
        center,
        ringRadius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = ringWidth
          ..color = color,
      );
      return;
    }
    canvas.drawCircle(center, discRadius, Paint()..color = color);
  }

  // Built at runtime (the ring width follows high contrast), so equality by
  // value keeps a rebuilt SliderTheme from reporting a change and repainting.
  @override
  bool operator ==(Object other) =>
      other is CruxSliderOverlayShape &&
      other.runtimeType == runtimeType &&
      other.thumbRadius == thumbRadius &&
      other.height == height &&
      other.ringWidth == ringWidth;

  @override
  int get hashCode => Object.hash(thumbRadius, height, ringWidth);
}
