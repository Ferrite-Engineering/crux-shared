# Changelog

## Unreleased

- `CruxCalloutInlineEditor` is the owned `CruxTextField` in its inline variant (no frame, the balloon's text colour, the placeholder at 45 % of it), so the package now depends on `crux_ide_layout`. Enter commits, Shift+Enter breaks the line, Escape reverts and leaving the field commits, as before.
- Initial release (0.1.0), lifted from WaveCrux's annotation layer so NetCrux can draw
  the same callouts on its schematic. The package boundary and the anchor
  contract are recorded in ADR 0006.
- `CruxAnnotationAnchor` and `CruxAnnotationWitness`: the anchor in the
  product's data coordinates and the witness slot (`kCruxAnnotationWitnessKey`).
- `CruxAnnotationStatus`, `cruxAnnotationStatusOf`, `isDrawable`,
  `kCruxAnnotationDriftedColor`, `CruxAnnotationStatusGroups` and
  `cruxGroupByStatus`. The value names are WaveCrux's, so its exports keep
  their vocabulary.
- `CruxCalloutPlacement`: label offset and fold, with a tolerant record codec
  in the shape WaveCrux documents already carry.
- `CruxCalloutGeometry`, `CruxCalloutDetail` and the size constants.
- `crux_annotations_core.dart`: the `dart:ui`-free subset for domain models
  and headless builds.
- Widgets: `CruxCalloutBalloon`, `CruxCalloutNumberDot`, `CruxCalloutAnchorDot`,
  `CruxCalloutInlineEditor`, `CruxCalloutDraggable`,
  `CruxCalloutDoubleTapRegion`, `CruxCalloutLeader`,
  `CruxCalloutLeadersPainter` and `CruxAnnotationGroup`.
