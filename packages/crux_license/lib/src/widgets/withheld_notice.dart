// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';

import 'package:crux_ide_layout/crux_ide_layout.dart'
    show CruxButton, CruxButtonVariant;
import 'package:crux_license/src/license_tier.dart';
import 'package:crux_license/src/widgets/feature_tier_badge.dart';
import 'package:crux_license/src/widgets/license_badge_strings.dart';
import 'package:crux_license/src/widgets/upgrade_dialog.dart';
import 'package:crux_license/src/widgets/upgrade_dialog_strings.dart';
import 'package:crux_license/src/withheld_notice_strings.dart';
import 'package:crux_material/crux_material.dart';

/// The suite's withheld-notice strings for [context]'s locale (English when
/// there is none, or for a language the suite does not translate).
CruxWithheldNoticeStrings cruxWithheldNoticeStringsOf(BuildContext context) =>
    CruxWithheldNoticeStrings.forLanguage(
      (Localizations.maybeLocaleOf(context) ?? const Locale('en')).languageCode,
    );

/// The product-qualified prose name of the tier [cruxWithheldNoticeTier]
/// picks for [requiredTier], from the product's upgrade-dialog binding.
String cruxWithheldNoticeTierName(
  LicenseTier requiredTier,
  CruxUpgradeDialogStrings dialogStrings,
) => switch (cruxWithheldNoticeTier(requiredTier)) {
  LicenseTier.enterprise => dialogStrings.tierNameEnterprise,
  _ => dialogStrings.tierNamePro,
};

/// Builds a withheld notice's tier badge for [tier], which is always
/// [LicenseTier.pro] or [LicenseTier.enterprise] (see
/// [cruxWithheldNoticeTier]).
typedef CruxWithheldBadgeBuilder = Widget Function(LicenseTier tier);

Widget _badge(
  LicenseTier requiredTier,
  LicenseBadgeStrings strings,
  CruxWithheldBadgeBuilder? builder,
) {
  final tier = cruxWithheldNoticeTier(requiredTier);
  return builder?.call(tier) ??
      FeatureTierBadge(requiredTier: tier, strings: strings);
}

/// How much room a [CruxWithheldNotice] has, and so how it says its sentence.
enum CruxWithheldNoticeLayout {
  /// A body with room to spare, such as a tile or a card: the sentence, the
  /// tier badge, and See pricing when the build can sell.
  panel,

  /// One line, such as a list row: a lock, the sentence and the tier badge.
  /// A tap opens the upgrade dialog.
  row,

  /// A few dozen pixels beside a value that is still shown: a lock and the
  /// tier badge, with the sentence as the tooltip and the spoken label. A tap
  /// opens the upgrade dialog.
  chip,
}

/// The one GUI shape of "withheld": an item the user has (a restored item, a
/// project file, a policy key) that the licence left out, drawn where the
/// item would have been.
///
/// It says [CruxWithheldNoticeStrings.item] (the item requires a tier, was
/// left out, and the rest stands), which is what the agent form's
/// `licence.withheld` warning says, with the upgrade dialog's verb. The tier
/// is the product-qualified name from the product's one
/// [CruxUpgradeDialogStrings] binding, and the badge and the name both come
/// from [cruxWithheldNoticeTier].
///
/// **Where it is drawn.** In place of, or directly above, what was withheld,
/// and only when something the user has was withheld. Never for a feature
/// the user did not reach for (nothing is stated at Open Core), and never
/// for ambient per-row output with no action behind it, whose refusal is
/// said where the user reaches for the feature. Several items above one
/// surface are a [CruxWithheldBanner].
///
/// The notice decides nothing about admission: the gate lives beside the
/// code that has the capability, reads the beta flag and the tier, and the
/// caller draws this only when that gate withheld the item.
class CruxWithheldNotice extends StatelessWidget {
  /// Creates the notice for the item labelled [featureName], which needs
  /// [requiredTier].
  const CruxWithheldNotice({
    required this.featureName,
    required this.requiredTier,
    required this.badgeStrings,
    required this.dialogStrings,
    this.layout = CruxWithheldNoticeLayout.panel,
    this.onSeePricing,
    this.onActivate,
    this.strings,
    this.badgeBuilder,
    super.key,
  });

  /// Localized label of the withheld item, as the surface it sits on names
  /// it.
  final String featureName;

  /// Builds the tier badge for the tier [cruxWithheldNoticeTier] picked; a
  /// product whose badge records an impression passes its own. Defaults to
  /// [FeatureTierBadge] with [badgeStrings].
  final CruxWithheldBadgeBuilder? badgeBuilder;

  /// The tier that unlocks the item; see [cruxWithheldNoticeTier].
  final LicenseTier requiredTier;

  /// The product's badge strings, for the tier badge.
  final LicenseBadgeStrings badgeStrings;

  /// The product's upgrade-dialog binding: the tier names, See pricing, and
  /// the dialog [onActivate] opens by default.
  final CruxUpgradeDialogStrings dialogStrings;

  /// How much room the notice has.
  final CruxWithheldNoticeLayout layout;

  /// Opens the pricing page. The panel shows See pricing only when this is
  /// set, and the default dialog of the other layouts passes it on.
  final Future<void> Function()? onSeePricing;

  /// What a tap on a row or chip does. Defaults to the shared
  /// [CruxUpgradeDialog]; a product that records the gate hit passes its own
  /// opener.
  final VoidCallback? onActivate;

  /// The words; defaults to [cruxWithheldNoticeStringsOf].
  final CruxWithheldNoticeStrings? strings;

  /// The sentence this notice says for [featureName] and [requiredTier].
  static String sentence({
    required String featureName,
    required LicenseTier requiredTier,
    required CruxUpgradeDialogStrings dialogStrings,
    required CruxWithheldNoticeStrings strings,
  }) => strings.item(
    cruxFeatureNameInProse(featureName),
    cruxWithheldNoticeTierName(requiredTier, dialogStrings),
  );

  @override
  Widget build(BuildContext context) {
    final message = sentence(
      featureName: featureName,
      requiredTier: requiredTier,
      dialogStrings: dialogStrings,
      strings: strings ?? cruxWithheldNoticeStringsOf(context),
    );
    final badge = _badge(requiredTier, badgeStrings, badgeBuilder);
    return switch (layout) {
      CruxWithheldNoticeLayout.panel => _Panel(
        message: message,
        badge: badge,
        seePricingLabel: dialogStrings.seePricingLabel,
        onSeePricing: onSeePricing,
      ),
      CruxWithheldNoticeLayout.row ||
      CruxWithheldNoticeLayout.chip => _Tappable(
        message: message,
        showMessage: layout == CruxWithheldNoticeLayout.row,
        badge: badge,
        onTap: onActivate ?? () => unawaited(_openDialog(context)),
      ),
    };
  }

  Future<void> _openDialog(BuildContext context) => CruxUpgradeDialog.show(
    context,
    featureName: featureName,
    requiredTier: cruxWithheldNoticeTier(requiredTier),
    strings: badgeStrings,
    l10n: dialogStrings,
    onSeePricing: onSeePricing,
  );
}

class _Panel extends StatelessWidget {
  const _Panel({
    required this.message,
    required this.badge,
    required this.seePricingLabel,
    required this.onSeePricing,
  });

  final String message;
  final Widget badge;
  final String seePricingLabel;
  final Future<void> Function()? onSeePricing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final seePricing = onSeePricing;
    final lock = Icon(
      Icons.lock_outline,
      size: 14,
      color: theme.colorScheme.onSurfaceVariant,
    );
    // A tile can resize down to a few dozen pixels. The column lays out at
    // its natural height inside a viewport that clips instead of overflowing,
    // and takes no scroll gestures, so the tile's own drag still moves it. The
    // sentence comes first, so it is what a tile too small for the rest keeps.
    // In a card or a list the height is unbounded, and the column takes its
    // natural height.
    //
    // With room for it, the lock, the badge and See pricing share one line,
    // and the button's label ellipsizes rather than the button wrapping to a
    // second line: a wrapped button sits a line lower, and in a small tile
    // under the touch metrics (a 48 px target) that line is the one clipped.
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: constraints.hasBoundedWidth ? constraints.maxWidth : 0,
            minHeight: constraints.hasBoundedHeight ? constraints.maxHeight : 0,
          ),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 6),
                  if (seePricing != null &&
                      constraints.hasBoundedWidth &&
                      constraints.maxWidth >= _panelOneLineMinWidth)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        lock,
                        const SizedBox(width: 6),
                        badge,
                        const SizedBox(width: 6),
                        Flexible(
                          child: CruxButton(
                            dense: true,
                            onPressed: seePricing,
                            label: seePricingLabel,
                          ),
                        ),
                      ],
                    )
                  else
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 6,
                      runSpacing: 4,
                      children: <Widget>[
                        lock,
                        badge,
                        if (seePricing != null)
                          CruxButton(
                            dense: true,
                            onPressed: seePricing,
                            label: seePricingLabel,
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// From this width a [CruxWithheldNoticeLayout.panel] puts the lock, the
/// badge and See pricing on one line; narrower, they wrap, and the button
/// takes a line of its own.
const double _panelOneLineMinWidth = 200;

/// Below this width a [CruxWithheldNoticeLayout.row] drops its badge rather
/// than squeeze the sentence to nothing.
const double _rowBadgeMinWidth = 120;

class _Tappable extends StatelessWidget {
  const _Tappable({
    required this.message,
    required this.showMessage,
    required this.badge,
    required this.onTap,
  });

  final String message;
  final bool showMessage;
  final Widget badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    // One node: the sentence as the label, the InkWell's focus and tap merged
    // into it, so Tab lands on a stop that speaks and a screen reader's
    // activation opens the upgrade dialog rather than whatever tap the
    // surrounding row offers. The visible text and badge are excluded (the
    // label already says them), and so is the tooltip, which says the same
    // sentence a second time.
    return MergeSemantics(
      child: Semantics(
        button: true,
        label: message,
        child: Tooltip(
          message: message,
          excludeFromSemantics: true,
          waitDuration: const Duration(milliseconds: 600),
          child: InkWell(
            onTap: onTap,
            child: ExcludeSemantics(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: showMessage
                    ? LayoutBuilder(
                        // A narrow row keeps the lock and the sentence and
                        // drops the badge, which the sentence already says.
                        builder: (context, constraints) => Row(
                          children: <Widget>[
                            Icon(Icons.lock_outline, size: 14, color: muted),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                message,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: muted,
                                ),
                              ),
                            ),
                            if (constraints.maxWidth >=
                                _rowBadgeMinWidth) ...<Widget>[
                              const SizedBox(width: 6),
                              badge,
                            ],
                          ],
                        ),
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(Icons.lock_outline, size: 14, color: muted),
                          const SizedBox(width: 4),
                          badge,
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Several withheld items above the one surface they changed: a title that
/// says [CruxWithheldNoticeStrings.list] (these items require a tier, were
/// left out, and the rest stands), one line per item, See pricing when the
/// build can sell, and Dismiss.
///
/// For a surface whose content a gate changed without a screen in front of
/// it (a run that skipped a project's licensed files), where one item per
/// [CruxWithheldNotice] would stack several notices on one table. Renders
/// nothing when [items] is empty, so a caller passes the withheld set as is
/// and an admitting tier or the beta draws nothing.
///
/// Dismissal lasts for the life of this widget's state (the session, for a
/// banner mounted once above a surface): a lapsed licence is a standing
/// condition, and the reminder returns on the next launch.
class CruxWithheldBanner extends StatefulWidget {
  /// Creates the banner over [items], which need [requiredTier].
  const CruxWithheldBanner({
    required this.items,
    required this.requiredTier,
    required this.badgeStrings,
    required this.dialogStrings,
    this.onSeePricing,
    this.strings,
    this.badgeBuilder,
    super.key,
  });

  /// Builds the tier badge; see [CruxWithheldNotice.badgeBuilder].
  final CruxWithheldBadgeBuilder? badgeBuilder;

  /// One localized line per withheld item, in the order to show them. The
  /// caller orders them by something stable (an enum), so two runs that
  /// found the same items never reshuffle the lines.
  final List<String> items;

  /// The tier that unlocks the items; see [cruxWithheldNoticeTier].
  final LicenseTier requiredTier;

  /// The product's badge strings, for the tier badge.
  final LicenseBadgeStrings badgeStrings;

  /// The product's upgrade-dialog binding: the tier names and See pricing.
  final CruxUpgradeDialogStrings dialogStrings;

  /// Opens the pricing page; See pricing is shown only when this is set.
  final Future<void> Function()? onSeePricing;

  /// The words; defaults to [cruxWithheldNoticeStringsOf].
  final CruxWithheldNoticeStrings? strings;

  @override
  State<CruxWithheldBanner> createState() => _CruxWithheldBannerState();
}

class _CruxWithheldBannerState extends State<CruxWithheldBanner> {
  bool _dismissed = false;

  @override
  Widget build(BuildContext context) {
    if (_dismissed || widget.items.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final strings = widget.strings ?? cruxWithheldNoticeStringsOf(context);
    final seePricing = widget.onSeePricing;
    return MaterialBanner(
      backgroundColor: theme.colorScheme.surfaceContainerHighest,
      leading: _badge(
        widget.requiredTier,
        widget.badgeStrings,
        widget.badgeBuilder,
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            strings.list(
              cruxWithheldNoticeTierName(
                widget.requiredTier,
                widget.dialogStrings,
              ),
            ),
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: 4),
          for (final item in widget.items) Text(item),
        ],
      ),
      actions: <Widget>[
        if (seePricing != null)
          CruxButton(
            variant: CruxButtonVariant.tertiary,
            onPressed: seePricing,
            label: widget.dialogStrings.seePricingLabel,
          ),
        CruxButton(
          variant: CruxButtonVariant.tertiary,
          onPressed: () => setState(() => _dismissed = true),
          label: strings.dismissLabel,
        ),
      ],
    );
  }
}
