// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_ide_layout/crux_ide_layout.dart'
    show CruxButton, CruxButtonVariant, CruxIconButton;
import 'package:crux_material/crux_material.dart';
import 'package:crux_updates/src/crux_update_strings.dart';
import 'package:crux_updates/src/widgets/update_banner_metrics.dart';

/// Non-intrusive "an update is available" strip rendered above the routed app
/// content when `updateStatusProvider` reports an available version.
///
/// A dumb leaf widget: it takes the version string, the mandatory flag, the
/// localized [strings], the host [metrics], and the action callbacks, and
/// renders the strip. The hosting `UpdateBanner` owns the status provider, the
/// dismissal state, and the URL launches — so this widget stays trivially
/// testable without providers or platform channels.
///
/// When [mandatory] is `true` the [onDismiss] affordance is omitted, making the
/// strip non-dismissible (a forced update for a critical fix, or a build below
/// the manifest's min-supported floor). [onViewChanges] is omitted (the button
/// hidden) when no changelog URL is available.
class UpdateAvailableBanner extends StatelessWidget {
  /// Creates the update-available strip.
  const UpdateAvailableBanner({
    required this.version,
    required this.mandatory,
    required this.strings,
    required this.onUpdateNow,
    this.metrics = const CruxUpdateBannerMetrics(),
    this.onViewChanges,
    this.onDismiss,
    super.key,
  });

  /// The available version string, rendered into the banner message.
  final String version;

  /// Whether the update is forced (no dismiss affordance is shown).
  final bool mandatory;

  /// Localized labels for the message and the three actions.
  final CruxUpdateStrings strings;

  /// Host-supplied touch-target, icon and font sizing.
  final CruxUpdateBannerMetrics metrics;

  /// Invoked when the user taps the "Update Now" action.
  final VoidCallback onUpdateNow;

  /// Invoked when the user taps the "View Changes" action. When `null` the
  /// button is hidden (no changelog URL was supplied).
  final VoidCallback? onViewChanges;

  /// Invoked when the user dismisses the strip. When `null` (including whenever
  /// [mandatory] is `true`) no dismiss affordance is shown.
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final showDismiss = !mandatory && onDismiss != null;

    // Its own semantics container, so the message is announced as the
    // strip's name when focus enters it rather than merging into whatever
    // node lies above the Navigator (the window's, in a product).
    return Semantics(
      container: true,
      child: Material(
        color: scheme.secondaryContainer,
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Row(
              children: [
                Icon(
                  Icons.system_update_alt_outlined,
                  size: metrics.iconSize,
                  color: scheme.onSecondaryContainer,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    strings.bannerMessage(version),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: metrics.bodyFontSize,
                      color: scheme.onSecondaryContainer,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                // Tertiary actions in the strip's own foreground, each at
                // least the touch target tall (the face stays 28 px on a
                // desktop theme).
                if (onViewChanges != null)
                  CruxButton(
                    variant: CruxButtonVariant.tertiary,
                    onPressed: onViewChanges,
                    foregroundColor: scheme.onSecondaryContainer,
                    minTargetHeight: metrics.touchTarget,
                    label: strings.viewChangesAction,
                  ),
                CruxButton(
                  variant: CruxButtonVariant.tertiary,
                  onPressed: onUpdateNow,
                  foregroundColor: scheme.onSecondaryContainer,
                  minTargetHeight: metrics.touchTarget,
                  label: strings.updateNowAction,
                ),
                // No Tooltip here: this strip renders *above* the app's
                // Navigator (a sibling of the routed content in
                // `MaterialApp.builder`), so the Navigator's Overlay is not an
                // ancestor and a Tooltip would throw "No Overlay widget found".
                // `showTooltip: false` keeps the dismiss label as the name of
                // the button's own focusable node, with no Tooltip.
                if (showDismiss)
                  CruxIconButton(
                    onPressed: onDismiss,
                    showTooltip: false,
                    tooltip: strings.dismissLabel,
                    size: metrics.touchTarget,
                    iconSize: metrics.iconSize,
                    color: scheme.onSecondaryContainer,
                    // Excluded under the button's node, which carries the
                    // name; kept for hosts that read it from the widget.
                    icon: Icon(
                      Icons.close,
                      semanticLabel: strings.dismissLabel,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
