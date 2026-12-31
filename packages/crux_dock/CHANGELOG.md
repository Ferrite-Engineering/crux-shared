# Changelog

## Unreleased

- **The action cluster draws owned icon buttons, and its tooltips are never null.** Split, maximize, pop-out and collapse are 28 px `CruxIconButton`s with a 16 px glyph on every theme, each named by its tooltip. `collapseTooltip`, `maximizeTooltip`, `restoreTooltip`, `splitTooltip` and `unsplitTooltip` are `String`, not `String?`: a button can no longer be nameless. Each defaults to the English label every product already localizes (`kCruxDockCollapseTooltipEn` "Hide Panel", `kCruxDockMaximizeTooltipEn` "Maximize Panel", `kCruxDockRestoreTooltipEn` "Restore Panel Size", `kCruxDockSplitTooltipEn` "Split: Keep This Tab on the Right", `kCruxDockUnsplitTooltipEn` "Close Split") so a dock that omits one still compiles; a product passes its own string for every button it shows. A caller that passed a `String?` variable must now pass a `String`.

- `CruxInspectorApplyBar` draws Revert as a normal `CruxButton` and Apply as a primary one, in place of Material's `TextButton` and `FilledButton`.

- Under high contrast the tab strip's drop cue is a 2 px outline round the
  strip, and the strip keeps its own fill. The high-contrast scheme's primary
  container is light on dark and dark on light, so the tab labels fell to
  about 2:1 on the old fill.

- `CruxInspector` pins one action bar to its bottom edge, outside the
  scrolling list and under a divider, like a dialog's button row. A
  `CruxInspectorSection.footer` (a `CruxInspectorApplyBar` or a section's own
  button row) is drawn there instead of at the end of its section, so a tall
  section no longer hides its commit buttons. Sections keep declaring their
  footer and may sit inside any widget; no call site changes. When several
  sections on a selection have Apply bars, the one bar applies (or reverts)
  every enabled one; other footers stack in section order. A fade over the
  list's bottom edge shows while rows continue below it. Sections are kept
  alive while scrolled away so their buttons stay live. `CruxInspectorSection`
  is now a `StatefulWidget`.
- `CruxDock` can split: with `onSplitChanged` set, the action cluster's
  split button keeps the active tab open in a second pane on the right
  (`splitId`) and activates the next tab on the left, with a draggable
  divider between the two (double-click centres it). Both tabs read as
  selected in the strip; choosing the right pane's tab swaps the panes, and
  the button closes the split again. Below `splitMinWidth`
  (640 by default) the dock shows its active tab alone
  and the split returns when it widens. Without `onSplitChanged` nothing
  changes.
- **Export namespace narrowed by 2 symbols.** `kCruxDockRestoreBarThickness`, `kCruxInspectorLabelWidth` left the barrel. No product build and no other package referenced them, so none was deprecated first; the declarations are unchanged and stay under `lib/src/`.

- A dock tab is announced as one button named after its entry, with its
  selected state and its badge count as the value (it was plain text with no
  role or state). Its close button stays a separate named button. Product
  focus-walk transcripts that walk a multi-entry dock change from
  `<label> text` to `<label> button` (and `selected` on the active tab).
- `CruxInspector`, the dock tab that shows and edits the current canvas
  selection's properties: selection-bound, built inside the dock's provider
  scope (never a route), sections from host and Pro seam builders,
  `CruxInspectorController.open()` for opening it with focus, Escape back to
  the canvas, held drafts with `CruxInspectorApplyBar`, the panel empty state.
  `CruxInspectorSection`, `CruxInspectorListSection` and
  `CruxInspectorValueRow` are its rows. `crux_ide_layout` and
  `crux_settings_ui` become dependencies.
- `CruxDock` is a `CruxRegionHintHost`: an empty panel inside it (a
  `CruxPanelEmptyState`) becomes the dock's description while the dock's name
  stays `semanticsLabel`. `crux_a11y` moves from a dev dependency to a
  dependency.

## 0.1.1

- `CruxDockRestoreBar` buttons are named buttons. An icon `InkWell` with only
  a tooltip merged into the bar's region node, so a screen reader announced
  the region name as bare text ("Panel dock, text") instead of the tab it
  restores.

## 0.1.0

- Initial release. `CruxDock` — the cross-suite VSCode-style tabbed region
  container for `CruxIdeLayout` regions: tab strip with `Badge.count` badges
  and per-tab close, auto-hiding single-pinned-entry header presentation,
  collapse / maximize / pop-out action cluster, and post-frame auto-reveal of
  newly appearing on-demand entries.
- `CruxDockEntry` — host-assembled tab descriptor whose `onClose` carries the
  suite's presence semantics (pinned vs. on-demand), generalized from
  WaveCrux's `BottomDockTab` plugin seam.
- `CruxDockPopOut` — the multi-window pop-out affordance configuration,
  rendered-but-disabled until Flutter multi-window reaches stable.
